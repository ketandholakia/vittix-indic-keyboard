# Dedicated hook thread — design write-up (item 3, stage b)

Status: **designed, not implemented — re-evaluated after the raw-input
migration (items 1–5, 2026-11-21) and deliberately deferred again.** See
"Re-evaluation" at the end for what changed, what still blocks, and why the
risk/reward still favors the watchdog-only recovery.

Stage a (the watchdog) is implemented and committed; this document is the
structural stage b design. It was originally not attempted because keeping
every existing test green while the hook, its message loop and the whole
engine move to another thread requires synchronization around every global
the current tests touch synchronously — a risk/reward trade-off the
watchdog already de-risked (the worst outcome of a stalled UI hook today is
a logged, throttled, automatic re-install, not permanent typing loss).

## Why the hook is currently on the UI thread

`WH_KEYBOARD_LL` is dispatched to the thread that installed it **via that
thread's message loop**. Today `InstallKeyboardHook` runs in
`TfrmTray.FormCreate`, so:

- every keystroke is decoded on the main/UI thread;
- any UI stall (layout reload, modal dialog, `ShellExecute`, file I/O in a
  click handler) also stalls the LL callback. Windows silently removes the
  hook when the callback exceeds its timeout (`LowLevelHooksTimeout`,
  default ~300 ms per event, cumulative removal after repeats);
- engine state (`gEngineState`, `ShreeLipi.Engine` globals,
  `KeyboardHook` policy globals) is touched from exactly one thread, so
  there is no synchronization anywhere — and none is needed today.

Update (raw-input migration): `WH_MOUSE_LL` no longer exists — the mouse
click reset and the watchdog's liveness signal ride Raw Input
(`RIDEV_INPUTSINK` on the tray window, delivered as `WM_INPUT` on the same
message loop). The keyboard LL hook (plus the out-of-context WinEvent
foreground subscription) is therefore the **only hook left**, which shrinks
what stage b has to move.

Stage a reduced the *consequence* of that architecture (auto re-install,
session/power restarts). Stage b removes the *cause* (UI stalls reaching the
hook at all).

## Target architecture

```
UI thread (VCL)                          Hook thread (TKeyboardHookThread)
────────────────                         ─────────────────────────────────
frmTray / frmSettings / OSK              message loop ( GetMessage )
  |  mutations only via                    |
  |  THookCommandQueue                     ├─ WM_KEY event dispatch:
  +------------------------------------->  |   DecodeKeyContext
        (PostThreadMessage)                |   HandleKeyEvent (engine)
                                           |   KeyHandler -> output
  engine/layout/settings MUTATION          |   SendInputHelper (inject)
  happens ON the hook thread, or           |
  under a single engine critical           └─ heartbeat tick (watchdog)
  section — never concurrently
```

### 1. Thread and message loop

- `TKeyboardHookThread = class(TThread)` created suspended, free-on-terminate
  **off** (explicit shutdown order), owning:
  - `InstallKeyboardHook` (runs inside Execute, before the loop);
  - a `GetMessage` loop terminated by `WM_QUIT` (or `PostThreadMessage(id, WM_QUIT)`).
- The hook handle becomes thread-local: only the hook thread installs/unhooks.
  The watchdog's `EnsureKeyboardHookInstalled`/`RestartKeyboardHook` must be
  rewritten as commands *posted to the hook thread*, never called
  cross-thread (SetWindowsHookEx from the UI thread would put the hook back
  on the UI thread — the exact bug being removed).

### 2. Marshaling mutations (the part that decides the schedule)

Every public mutator currently called from the UI thread must become a
command to the hook thread:

| Today (UI thread, synchronous)   | Stage b                                      |
|----------------------------------|----------------------------------------------|
| `SetEngineEnabled`               | posted command `cmdSetEngineEnabled`         |
| `SetActiveLayout`                | posted command `cmdSetActiveLayout`          |
| `SetAllowedProcessNames`         | posted command `cmdSetAllowedProcessNames`   |
| `SetTargetProcessName`           | posted command                               |
| `SetIgnoreInjectedInput`         | posted command                               |
| `ResetInjectionStatus`           | posted command (or engine-lock body)         |
| `ResetEngineState`               | posted command                               |
| `gLayoutManager.Initialize`      | load into a NEW list on the UI thread; hand over via command; hook thread swaps the pointer under lock |
| `EngineEnabled` / `EngineHasActiveLayout` / settings reads | read under the engine lock (cheap; no I/O) |

Command shape: `PostThreadMessage(HookThreadId, WM_APP+x, wParam, lParam)`
with small payloads carried in a pooled record, **or** — simpler and
preferred — a `TThreadedQueue<THookCommand>` (lock-free enough, built-in)
plus a `PostMessage` wake-up, because `GetMessage` blocks even when the
queue has data.

The OSK's click-to-type path (`OSKInput` → `ProcessKeyChar`) and the tray's
`HandleRawKey` are *engine calls from the UI thread*: they become posted
commands too (the OSK path is latency-tolerant; it already goes through the
same engine).

### 3. Locking discipline

One process-wide `TCriticalSection` (`gEngineLock`) guarding:
`gEngineState`, `ShreeLipi.Engine`'s `ActiveLayout`/`OnOutput`,
`KeyboardHook`'s `KeyHandler`/`Policy`/`AllowedProcessList`,
`SendInputHelper`'s `gInjectionOK`/hooks.

Rules:

- The LL callback holds the lock for the whole `HandleKeyEvent` call. That
  is acceptable *on the hook thread*: the callback must stay fast, and the
  only things that could contend are posted commands (queued, not executed
  inline) and a UI thread reader that momentarily waits.
- The UI thread takes the lock ONLY for short reads (`EngineEnabled`,
  capture-current-settings) and for command enqueue. **Never** inside a VCL
  event handler that itself calls into engine state twice (check-then-act
  must become one posted command).
- The output handler (`SetEngineOutputHandler`) runs on the hook thread in
  stage b. The production handler is pure SendInput — thread-safe. Any
  future handler that touches VCL must marshal back (PostMessage to the
  main form), enforced by convention and a comment contract on the type.

### 4. Test impact (the acceptance gate)

- All 337 tests call `HandleKeyEvent`/`ProcessKeyChar`/`SetEngineEnabled`
  synchronously. With the locking discipline above, synchronous calls from
  the test thread still work (the lock is uncontended in a single-threaded
  host) — this is precisely why every existing test can stay green.
- `InstallKeyboardHook` is never called in tests (no real hooks); the
  thread is likewise never started in tests — the seam is that
  `HandleKeyEvent` remains a plain function callable from any thread.
- New tests to add when implementing:
  - two threads hammering `HandleKeyEvent` + posted commands produce no
    state corruption (cluster/pending invariants);
  - a queued `cmdSetActiveLayout` is observed by the next `HandleKeyEvent`;
  - shutdown with pending commands does not deadlock or leak the hook.

### 5. Rollout order

1. Introduce `gEngineLock` and lock the mutators + reads. Commit (tests
   must stay green; behavior identical, single-threaded).
2. Add `TKeyboardHookThread` + command queue; move install/callback onto it;
   rewrite watchdog entries as commands. Commit.
3. Move OSK/tray raw-key paths through the queue. Commit.
4. Remove the stage-a heartbeat's UI-thread assumption: the watchdog timer
   stays on the UI thread but its restart requests become posted commands.

### 6. Known sharp edges

- ~~`ResetInjectionStatus`/latch callback now fires on the hook thread; the
  tray balloon must marshal to the UI thread~~ — **solved by item 3**: the
  latch notification is a Boolean store + `PostMessage`
  (`TInjectionLatchMarshaller`), already safe to fire from any thread. The
  elevated-foreground hint (item 4) posts the same way.
- `LowLevelHooksTimeout` protects the hook thread too, but engine work on
  the hook thread must still avoid I/O (layout reload stays on the UI
  thread; only the pointer swap is marshaled).
- SendInput from a non-UI thread is legal (the injection tag already
  disambiguates our events).
- The DUnitX host never starts the thread, so a regression that only
  manifests with a live message loop will not be caught by the suite; the
  manual hooks-integration test (Tests/manual, item 9) is the guard.

## Re-evaluation after items 1–5 (2026-11-21) — still blocked, by less

The raw-input migration changed the calculus this design was written
against. Re-checked against the code as it stands now.

### What got EASIER

1. **The keyboard LL hook is the only hook left.** `WH_MOUSE_LL` is gone
   (item 2): mouse clicks and the watchdog's liveness signal arrive as
   `WM_INPUT` messages on the tray window, a message-based, thread-agnostic
   mechanism by design. Stage b no longer has to budget for a second LL
   hook's latency at all.
2. **Two of the sharp edges are already solved** (see §6 above): the latch
   and elevated-foreground notifications post instead of touching UI, and
   the output handler was always pure SendInput.
3. **The worst stall consequence is smaller.** A UI stall can no longer
   freeze the system pointer (mouse moves bypass this process entirely),
   and the keyboard-hook removal it can still cause is recovered by the
   watchdog within one 30 s tick, throttled to one forced restart per
   60 s, with the elevated-foreground guard suppressing false recoveries.

### What still BLOCKS implementation without breaking the existing tests

1. **The lifecycle seams are synchronous and synchronously asserted.**
   `THookWatchdogTests` drives `InstallKeyboardHook` /
   `EnsureKeyboardHookInstalled` / `RestartKeyboardHook` through
   `THookLifecycleDependencies` fakes and asserts install/remove COUNTS
   immediately afterwards. Stage b turns those entry points into commands
   posted to the hook thread (§1); the counts become observable only after
   the thread processes them, and the DUnitX host has no message loop to
   pump. Either the tests break, or they stop testing the real path.
2. **Every engine mutator is called synchronously from the UI thread AND
   from the test thread with immediate effect.** `SetEngineEnabled`,
   `SetActiveLayout`, `ResetEngineState`, `ResetInjectionStatus`,
   `SetAllowedProcessNames`, `HandleForegroundChanged` are asserted by
   dozens of tests right after invocation (pending state cleared, latch
   re-armed, buffers reset). Rollout step #1 (a plain lock) would keep them
   green, but steps #2–#4 move the foreground WinEvent sink and the LL
   callback onto the hook thread — at which point `HandleForegroundChanged`
   (reset + re-arm) races the test thread's next keystroke assertion unless
   every test synchronizes with a thread it was never meant to start.
3. **Raw Input would create the first genuine cross-thread engine
   access.** Today `DispatchRawInput` (mouse click reset) and the LL
   callback run on the same UI thread, touching engine state lock-free.
   With the LL hook on a dedicated thread, `WM_INPUT` still arrives on the
   tray window's thread, so `HandleRawMouseInput → ResetPendingOnPassThrough`
   would mutate engine state from the UI thread while `HandleKeyEvent`
   reads it on the hook thread. The single `gEngineLock` (§3) becomes a
   correctness requirement rather than a discipline — and it must cover the
   pending-state reads the current tests perform without any lock.
4. **Nothing in the suite exercises a live message loop.** A stage b
   regression (deadlock at install, a command observed late, a missed
   WM_QUIT during shutdown) would be invisible to the entire suite; the
   manual hooks integration test is the only guard, and it drives the
   current UI-thread install.

### Verdict

Deferred again, with the design updated rather than the code. The remaining
payoff — a UI stall never even temporarily removing the keyboard hook — is
real but bounded (the watchdog now recovers it in ≤30 s, quietly, and
mouse-free UI stalls are rarer with the pointer out of this process), while
the blocking work is exactly the synchronously-asserted seam surface
described above. If stage b is taken up later, the rollout order in §5 is
unchanged, with one addition as step #0: make `DispatchRawInput`'s click
reset a posted command too, so no engine mutation happens on the tray
thread at all before the lock lands.
