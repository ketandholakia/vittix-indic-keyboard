# Elevated apps and Vittix (item 4)

Why typing sometimes does not work in apps "running as administrator", what
Vittix does about it, and what the optional **Start elevated** setting trades
away. Written for users; the mechanics sections are for maintainers.

## What actually happens

Vittix translates keystrokes through two mechanisms, and Windows blocks both
against processes at a higher integrity level than Vittix itself:

1. **The low-level keyboard hook is not called.** A `WH_KEYBOARD_LL` hook
   installed by an unelevated process does not receive keystrokes destined
   for an elevated window (UIPI). The user types; Vittix never sees a key.
2. **SendInput does not report the block.** When injection is attempted
   anyway, `SendInput`'s return value does not distinguish a UIPI block from
   success-by-count, so "it failed because of admin rights" cannot be
   proven from the return value.

Earlier builds guessed: the injection latch tripped and the balloon claimed
"probably because it is running as administrator". That guess was sometimes
wrong (any injection failure trips the latch) and is now gone.

## What Vittix does now

- **Proactive detection, no guessing.** On every foreground change, Vittix
  queries the new foreground process's token (`OpenProcess` +
  `PROCESS_QUERY_LIMITED_INFORMATION`, `OpenProcessToken`, `GetTokenInformation
  (TokenElevation)`) - once per change, never per keystroke, and fail-open:
  any query failure reads as "not elevated".
- **A one-time balloon per window episode.** When Vittix itself is
  unelevated, the foreground app *is* elevated, and the app is on the allowed
  list (or is the primary target), the tray shows:
  *"This app runs as administrator. Run Vittix as administrator to type here."*
  once per foreground window; the tray hint carries the same information
  until the foreground changes away. Keystrokes keep passing through
  natively - nothing is consumed.
- **The watchdog stays quiet.** The elevated-foreground verdict also feeds
  the hook watchdog: a stale heartbeat while the user types in an elevated
  app is *expected* (the hook is legitimately not called) and must not
  trigger a restart loop.
- **The latch balloon no longer blames admin rights.** It now says only
  *"Typing could not be injected into this app. Keys pass through
  unchanged."* - the actual cause of an injection failure is unknowable from
  `SendInput`'s return value.

## "Start elevated" (Settings, default off)

Relaunching Vittix as administrator fixes elevated apps but has to be done
by hand after every logon. The optional **Start elevated at Windows startup**
checkbox automates it:

- **On:** autostart is a logon scheduled task -
  `schtasks /Create /F /TN "Vittix Indic Keyboard" /TR "<exe>" /SC ONLOGON /RL HIGHEST`
  - instead of the HKCU `Run` key (the Run key cannot start a process
  elevated). Applying the setting shows **one UAC prompt** (creating or
  deleting a `/RL HIGHEST` task requires administrator rights); the prompt
  is cancelled or the task operation fails, the existing Run entry and
  saved startup preferences are kept, and the tray says so. The Run entry
  is removed only after the elevated task is successfully registered.
- **Off (default):** the task is removed (with its own UAC prompt if it
  existed) before the normal "Start with Windows" Run-key behavior applies.
  Cancelling deletion keeps the task and its saved preference; it does not
  add a second startup mechanism.
- Existing installs are untouched until the user opts in; both mechanisms
  are never registered at once.

### Trade-offs - read before enabling

- **UAC prompts.** Toggling the option requires elevation each time it is
  applied. This is by design (only an administrator may register an
  elevated task).
- **A keystroke-logging surface runs as administrator.** Vittix holds a
  global keyboard hook; elevated, it also sees keystrokes typed into other
  elevated applications. That is exactly the point of the option - but it
  widens the process's reach, so only enable it if you actually type Indic
  text into elevated apps.
- **The task starts at logon for every user logon event** on the machine
  (like the Run key), running with full admin rights. Removing it is one
  checkbox (or deleting the scheduled task in `taskschd.msc`).
- **Silent auto-elevation is impossible by design.** Windows offers no way
  to autostart an elevated process without the one-time UAC consent captured
  at setup time; this option is the standard compromise.

## Manual verification

See `docs/MANUAL_VERIFICATION.md` - "Injection latch + notification" step 1
(Notepad-as-administrator with the allowed list) and the elevated sections of
the watchdog and mouse-reset checklists.
