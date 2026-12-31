unit KeyboardHook;

interface

uses
  Winapi.Windows,
  Winapi.Messages,
  System.StrUtils,
  System.SysUtils,
  EngineState,
  ShreeLipi.Engine,
  SendInputHelper,
  Logger;

type
  // Review note (issue 5): declared locally because the Delphi 12.3 RTL does
  // NOT export KBDLLHOOKSTRUCT (verified: no declaration anywhere under the
  // RTL source tree; WH_KEYBOARD_LL is in Winapi.Windows but the record is
  // not). Field layout matches the Win32 KBDLLHOOKSTRUCT exactly.
  TKBDLLHookStruct = record
    vkCode: DWORD;
    scanCode: DWORD;
    flags: DWORD;
    time: DWORD;
    dwExtraInfo: ULONG_PTR;
  end;
  PKBDLLHookStruct = ^TKBDLLHookStruct;

  TOnKeyChar = function(const AChar: string): TInjectionOutcome of object;

  // Item 4: fired at the END of HandleForegroundChanged - i.e. from the
  // WinEvent foreground sink (EVENT_SYSTEM_FOREGROUND, WINEVENT_OUTOFCONTEXT,
  // delivered on the installing thread's message loop), NEVER from inside
  // the keyboard LL callback. The tray uses it to surface the
  // elevated-foreground hint; handlers must stay cheap and marshal any UI
  // work back to their own message handler.
  TForegroundChangedNotification = reference to procedure;

  // M2.2: hook-policy dependencies. Every field is a narrow replaceable seam;
  // a nil field selects the production (Win32-backed) implementation. Tests
  // install deterministic fakes so the consume/pass-through policy can be
  // verified without a live foreground application, real keyboard state, or
  // actual input injection (working rule #4).

  // Snapshot of the physical modifier state needed by the policy and by the
  // Unicode key conversion.
  TKeyModifierState = record
    ShiftDown: Boolean;    // VK_SHIFT / VK_LSHIFT / VK_RSHIFT
    CtrlDown: Boolean;     // VK_CONTROL / VK_LCONTROL / VK_RCONTROL
    AltDown: Boolean;      // VK_MENU / VK_LMENU / VK_RMENU
    WinDown: Boolean;      // VK_LWIN / VK_RWIN
    CapsLockOn: Boolean;   // VK_CAPITAL toggle state
  end;

  TGetForegroundProcessName = function: string;
  TGetModifierState = function: TKeyModifierState;

  // Unicode key conversion (where practical): production feeds ToUnicode from
  // the modifier snapshot; tests substitute a deterministic mapping.
  TVKToUnicode = function(VKCode: DWORD; ScanCode: DWORD;
    const Modifiers: TKeyModifierState): string;

  // Item 9.2: scan-code to virtual-key resolution through the fixed US
  // layout (the positional mapping). Production uses MapVirtualKeyEx with
  // MAPVK_VSC_TO_VK_EX and falls back to FallbackVK when the scan cannot be
  // mapped. Tests substitute a deterministic mapping.
  TScanToVK = function(ScanCode: DWORD; FallbackVK: DWORD): DWORD;

  // Injection status: production reuses the M1.2 SendInputHelper status.
  TIsInjectionHealthy = function: Boolean;

  // Whether the mouse pointer is over our on-screen keyboard.
  TIsPointerOverOwnWindow = function: Boolean;

  // Narrow OS boundary for lifecycle tests; nil fields use the Windows API.
  TInstallHook = function: THandle;
  TRemoveHook = procedure(AHandle: THandle);
  // Replace only the OS read in dispatch tests; nil uses GetRawInputData.
  TRawInputDataReader = function(AHandle: THandle; ACommand: UINT;
    AData: Pointer; var ASize: UINT; AHeaderSize: UINT): UINT; stdcall;
  // Item 2: InstallMouse is gone with the WH_MOUSE_LL hook (Raw Input mouse
  // buttons replaced it); RemoveInput still releases the keyboard hook.
  THookLifecycleDependencies = record
    InstallKeyboard, InstallForeground: TInstallHook;
    RemoveInput, RemoveForeground: TRemoveHook;
  end;

  THookPolicyDependencies = record
    GetForegroundProcessName: TGetForegroundProcessName;
    GetModifierState: TGetModifierState;
    VKToUnicode: TVKToUnicode;
    IsInjectionHealthy: TIsInjectionHealthy;
    ScanToVK: TScanToVK;   // item 9.2: nil selects the production mapping
    IsPointerOverOwnWindow: TIsPointerOverOwnWindow;
  end;

  // One key event decoded from KBDLLHOOKSTRUCT + wParam, so the policy never
  // needs the raw hook parameters.
  TKeyContext = record
    VKCode: DWORD;
    ScanCode: DWORD;
    IsKeyDown: Boolean;    // WM_KEYDOWN or WM_SYSKEYDOWN
    IsInjected: Boolean;   // LLKHF_INJECTED
    IsOurs: Boolean;       // carries VITTIX_SENDINPUT_TAG (our own output)
    IsExtended: Boolean;   // LLKHF_EXTENDED (KBDLLHOOKSTRUCT flags bit 0)
  end;

procedure InstallKeyboardHook;
procedure RemoveKeyboardHook;
procedure SetKeyHandler(AHandler: TOnKeyChar);
procedure SetTargetProcessName(const AProcessName: string);
procedure SetAllowedProcessNames(const AProcessNames: string);
procedure SetHookPolicyDependencies(
  const ADependencies: THookPolicyDependencies);
procedure SetHookLifecycleDependencies(const ADependencies: THookLifecycleDependencies);
// Item 7: whether events injected by OTHER tools (on-screen keyboards, remote
// desktop) are translated. Default True = the historical behavior (all
// injected input passes through). Our own tagged events are always ignored,
// regardless of this setting.
procedure SetIgnoreInjectedInput(AValue: Boolean);
// The EVENT_SYSTEM_FOREGROUND sink: a foreground-window change cancels the
// engine's pending state so a stale matra never lands in the new field.
// Exposed as a plain procedure so tests can exercise it without a live
// window station; the WinEvent callback delegates to it.
procedure HandleForegroundChanged;

// Item (mouse click reset): a button click may reposition the caret into
// another field WITHOUT changing the foreground window, so the foreground
// sink never fires and a pending prebase/reph would be committed into the
// clicked position. Exposed so tests can pin which messages reset and which
// do not; the production caller since item 2 is HandleRawMouseInput (the
// WM_INPUT Raw Input mouse path), which maps RI_MOUSE_* button flags onto
// these messages.
procedure HandleMouseClickReset(AWParam: WPARAM);

// Item 4: subscribe to (or clear, nil) the end-of-foreground-change
// notification. The WinEvent sink is installed on the UI thread, so the
// notification runs there; it must not do UI or cross-process work inline.
procedure SetForegroundChangedNotification(
  ANotify: TForegroundChangedNotification);
// Item 4: whether the CURRENT foreground process is on the allowed list (or
// is the primary target) - the same decision the per-keystroke policy
// makes, exported for the tray's elevated-app hint. Runs through the policy
// seam, so tests see the faked foreground.
function IsForegroundAppAllowed: Boolean;

// Item 2: the Raw Input mouse adapter. AButtonFlags is RAWMOUSE's
// usButtonFlags word; button DOWNS map onto the click-reset policy above,
// everything else (moves, ups, wheel) is ignored. Allocation-free; called
// from the tray's WM_INPUT handler on the normal message loop, never inside
// an LL callback.
procedure HandleRawMouseInput(AButtonFlags: WORD);

// Item 8a (key-up symmetry): the VIRTUAL KEYS whose key-down this hook
// consumed. Their key-up must be consumed too (pass-through key-ups stay
// untouched), because some applications act on a key-up whose down never
// reached them. Fixed-size, allocation-free; cleared on the matching key-up
// and on foreground changes.
function IsConsumedKeyDown(AVKCode: DWORD): Boolean;
procedure ClearConsumedKeyDown(AVKCode: DWORD);
procedure ClearConsumedKeySet;

// The production VK-to-character conversion, mapping through a fixed US
// layout (item 5). Exported so tests can pin the deterministic mapping; the
// hook policy still overrides it via THookPolicyDependencies.VKToUnicode.
function ProductionVKToUnicode(VKCode: DWORD; ScanCode: DWORD;
  const Modifiers: TKeyModifierState): string;

// Item 3a (watchdog), reworked by item 1: hook liveness plumbing, exported
// for the tray's watchdog timer and for tests.
//   TouchHookHeartbeat      - updates the heartbeat tick (the LL callback
//                             calls this on every event; tests call it
//                             directly to simulate keystroke activity).
//   HookHeartbeatTick       - the last heartbeat tick.
//   NoteRawKeyboardInput    - records the tick of the last PHYSICAL key
//                             event seen through Raw Input (the tray's
//                             WM_INPUT handler calls this; our own injected
//                             output is excluded by its dwExtraInfo tag).
//   LastRawKeyboardTick     - that tick (0 = no physical key recorded yet).
//   DispatchRawInput        - the WM_INPUT body (keyboard liveness today);
//                             the tray forwards its WM_INPUT lParam here.
//   RegisterRawInputSinks   - registers the tray window for Raw Input
//                             keyboard events (RIDEV_INPUTSINK).
//   HookHeartbeatIsStale    - the PURE staleness decision: True means a
//                             recent PHYSICAL keystroke exists that the hook
//                             never saw, i.e. Windows silently removed it.
//   HookWatchdogShouldRestart - staleness AND the elevated-foreground guard.
//   WatchdogRestartAllowed  - the "one forced restart per 60 s" throttle.
//   KeyboardHookInstalled   - True while the LL hook is installed.
//   EnsureKeyboardHookInstalled - re-installs when missing; AForceRestart
//                             replaces stale nonzero handles too.
//   RestartKeyboardHook     - unconditional unhook+install (session unlock,
//                             resume from sleep); no-op when nothing is
//                             installed (first install stays with
//                             InstallKeyboardHook).
procedure TouchHookHeartbeat;
function HookHeartbeatTick: DWORD;
procedure NoteRawKeyboardInput(ATick: DWORD);
function LastRawKeyboardTick: DWORD;
procedure DispatchRawInput(AHRawInput: THandle;
  AReadData: TRawInputDataReader = nil);
function RegisterRawInputSinks(ATargetWnd: HWND): Boolean;
function HookHeartbeatIsStale(const ANowTick, AHeartbeatTick,
  ARawKeyTick: DWORD): Boolean;
function HookWatchdogShouldRestart(const ANowTick, AHeartbeatTick,
  ARawKeyTick: DWORD; AForegroundElevated: Boolean): Boolean;
function WatchdogRestartAllowed(const ANowTick,
  ALastForcedRestartTick: DWORD): Boolean;
function KeyboardHookInstalled: Boolean;
function EnsureKeyboardHookInstalled(const AReason: string;
  AForceRestart: Boolean = False): Boolean;
procedure RestartKeyboardHook;

// Item 9.2 production scan-to-VK resolution, exported for tests: derives the
// POSITIONAL VK from the scan code through the fixed US layout; falls back to
// the incoming VK when the scan cannot be mapped. The hook policy overrides
// it via THookPolicyDependencies.ScanToVK.
function ProductionScanToVK(ScanCode: DWORD; FallbackVK: DWORD): DWORD;

// Item 9.3: one-time init that resolves the fixed US layout BEFORE the hook
// goes live, so the first keystroke never pays LoadKeyboardLayout inside the
// LL hook callback. Exported so tests can assert the cached handle; the lazy
// fallback inside GetUSLayoutHKL stays as a safety net.
procedure PreloadUSLayout;

// Read access to the cached fixed US layout handle (0 = not resolved).
// Exported for tests; production callers go through ProductionScanToVK and
// ProductionVKToUnicode.
function GetUSLayoutHKL: HKL;

// Item 7 production dependencies, exported for tests only; production callers
// go through THookPolicyDependencies.GetForegroundProcessName.
function ProductionForegroundProcessName: string;
procedure InvalidateForegroundCache;

// Item 4 (detection half; the tray UX lands with item 4): whether a process
// runs elevated, and the cached verdict for the current foreground window.
//   IsProcessElevated          - the one-shot query (fail-open: ANY failure
//                                reports "not elevated").
//   UpdateForegroundElevationCache - recomputes the verdict; called once per
//                                foreground change from
//                                HandleForegroundChanged, never per keystroke.
//   ForegroundIsElevated       - the cached verdict (False until the first
//                                foreground change fills it).
function IsProcessElevated(APid: DWORD): Boolean;
procedure UpdateForegroundElevationCache;
function ForegroundIsElevated: Boolean;

// Item 8e: the first child window of AFrameWnd owned by a different PID
// (0 = none). Exported for tests only.
function UWPChildCandidate(AFrameWnd: HWND; AFramePid: DWORD): HWND;

// The consume/pass-through decision for one key event, kept separate from
// CallNextHookEx so it can be unit tested (M2.2). Returns True when the event
// has been consumed (the hook reports it handled); False when it must be
// passed through.
function HandleKeyEvent(const AKey: TKeyContext): Boolean;

// Review fix (issue 3): decodes a raw KBDLLHOOKSTRUCT event into the
// policy's TKeyContext, so the flag decoding (injected / lower-IL injected /
// extended / ours-tagged) is unit testable without a live hook. The hook
// procedure delegates to it.
function DecodeKeyContext(const KBD: TKBDLLHookStruct;
  AIsKeyDown: Boolean): TKeyContext;

implementation

var
  KBHook: HHOOK = 0;
  ForegroundEventHook: THandle = 0;
  // Item 3a: GetTickCount of the most recent LL hook callback, the watchdog's
  // liveness heartbeat.
  gHookHeartbeat: DWORD = 0;
  // Item 1: GetTickCount of the most recent PHYSICAL keystroke seen through
  // Raw Input (WM_INPUT in the tray). 0 = nothing recorded yet, which the
  // staleness rule treats as "cannot judge" (never stale).
  gLastRawKeyTick: DWORD = 0;
  // Item 3a: True while recovery of this process's hook is wanted.
  // The watchdog re-installs only hooks this process owned and lost; hosts
  // that deliberately run hook-less (tests) are never touched.
  gHookEverInstalled: Boolean = False;
  KeyHandler: TOnKeyChar = nil;
  TargetProcessName: string = '';
  AllowedProcessNames: string = '';
  // Item 4: the tray's foreground-change subscriber (elevated-app hint).
  OnForegroundChangedNotify: TForegroundChangedNotification = nil;
  // Review fix (issue 2): the allowed list is parsed ONCE when it is set,
  // never on the per-keystroke path. Entries are already Trim'd and
  // non-empty; matching below is a plain iteration over this cache.
  AllowedProcessList: TArray<string> = [];
  Policy: THookPolicyDependencies;
  Lifecycle: THookLifecycleDependencies;
  // Item 7: default True preserves the historical fail-open behavior (ignore
  // ALL injected input). Flipping it lets other tools' injected keys reach the
  // translation pipeline; our own tagged events are always excluded.
  IgnoreInjectedInput: Boolean = True;
  // Item 8a: the consumed key-down set. Small fixed capacity - the user can
  // only hold so many keys; overflow silently ignores further tracking (the
  // next key-up pass-through asymmetry is bounded to one event).
  gConsumedVKs: array[0..15] of DWORD;
  gConsumedVKCount: Integer = 0;

const
  PROCESS_QUERY_LIMITED_INFORMATION = $1000;

  // KBDLLHOOKSTRUCT.flags bit indicating the event was generated by
  // SendInput/keybd_event (ours or anyone else's) rather than real hardware.
  LLKHF_INJECTED = $10;

  // Review fix (issue 3): KBDLLHOOKSTRUCT.flags bit indicating the event was
  // injected by a process at a LOWER integrity level (e.g. a UIPI-restricted
  // tool). Synthetic input either way, so the injected filter must cover it.
  LLKHF_LOWER_IL_INJECTED = $02;

  // KBDLLHOOKSTRUCT.flags bit indicating an extended key (arrow/nav keys,
  // right-hand modifiers): the scan code carries the $E0 prefix.
  LLKHF_EXTENDED = $01;

  // The extended-key prefix byte, embedded in the high byte of the scan code
  // passed to MapVirtualKeyEx(MAPVK_VSC_TO_VK_EX) (item 9.2).
  SCANCODE_EXTENDED_PREFIX = $E0;

  // Item 1 (watchdog): a physical key seen by Raw Input within the last ~10 s
  // counts as "the user is typing right now"; an older raw key proves
  // nothing about hook liveness. This is what finally separates mouse-only
  // sessions from missed keystrokes: the mouse never touches the raw
  // KEYBOARD tick.
  RAW_KEY_RECENT_MS = 10000;

  // Item 1 (watchdog): WM_INPUT is posted AFTER the LL hook callback saw the
  // same event, so a healthy hook's heartbeat trails the raw key by
  // milliseconds. Trailing by more than ~5 s means keystrokes reached Windows
  // that the hook never saw - Windows silently removed it.
  HEARTBEAT_LAG_MS = 5000;

  // Item 1 (watchdog): forced (stale-handle) restarts are throttled to at
  // most one per minute, so even a misdetection can never thrash re-installs.
  WATCHDOG_FORCED_RESTART_MIN_MS = 60000;

{ Item 7: kernel32's QueryFullProcessImageName is not declared in the RTL. It
  works with PROCESS_QUERY_LIMITED_INFORMATION and resolves image paths across
  32/64-bit process boundaries, unlike GetModuleFileNameEx. }
function QueryFullProcessImageNameW(
  ProcessHandle: THandle;
  dwFlags: DWORD;
  lpExeName: PChar;
  var lpdwSize: DWORD
): BOOL; stdcall; external kernel32 name 'QueryFullProcessImageNameW';

{ --------------------------------------------------
  Production dependency implementations (Win32-backed)
-------------------------------------------------- }

var
  // Item 7: per-keystroke cache of the foreground process name. The LL hook
  // runs for every key event; OpenProcess + a full image query per keystroke
  // is measurable. Same foreground HWND/PID -> same name, so the pair is the
  // cache key and the EVENT_SYSTEM_FOREGROUND hook (which fires exactly when
  // the foreground window changes) invalidates it.
  CachedForegroundWnd: HWND = 0;
  CachedForegroundPid: DWORD = 0;
  CachedForegroundName: string = '';
  // Item 4: elevation verdict for the foreground window, refreshed once per
  // foreground change - never per keystroke. Deliberately SEPARATE from the
  // name cache above: HandleForegroundChanged invalidates the name, but the
  // watchdog must keep reading the (old or new) elevation verdict until the
  // change handler recomputes it, so it carries its own window identity.
  CachedForegroundElevatedWnd: HWND = 0;
  CachedForegroundElevatedPid: DWORD = 0;
  CachedForegroundElevated: Boolean = False;

{ Item 4: whether a process runs elevated. OpenProcess +
  PROCESS_QUERY_LIMITED_INFORMATION works from an unelevated caller against
  elevated processes (unlike full-query rights), and OpenProcessToken with
  TOKEN_QUERY on that handle answers TokenElevation. EVERY failure path
  returns False - fail-open, matching the hook's philosophy: a wrong "not
  elevated" costs at most a conservative watchdog, a wrong "elevated" would
  blind it. Exported so tests can pin the fail-open contract. }
function IsProcessElevated(APid: DWORD): Boolean;
var
  ProcessHandle, TokenHandle: THandle;
  Elevation: TTokenElevation;
  ReturnLength: DWORD;
begin
  Result := False;
  ProcessHandle := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, APid);
  if ProcessHandle = 0 then
    Exit;
  try
    if not OpenProcessToken(ProcessHandle, TOKEN_QUERY, TokenHandle) then
      Exit;
    try
      ReturnLength := 0;
      if not GetTokenInformation(TokenHandle, TokenElevation,
        @Elevation, SizeOf(Elevation), ReturnLength) then
        Exit;
      Result := Elevation.TokenIsElevated <> 0;
    finally
      CloseHandle(TokenHandle);
    end;
  finally
    CloseHandle(ProcessHandle);
  end;
end;

{ Item 4: recompute the elevation verdict for the CURRENT foreground window.
  Called from HandleForegroundChanged (the WinEvent sink, once per change)
  and never from the per-keystroke path: OpenProcess + a token query per key
  would be measurable. A missing foreground window keeps the last verdict -
  no verdict is strictly safer than a wrong one here. }
procedure UpdateForegroundElevationCache;
var
  Wnd: HWND;
  Pid: DWORD;
begin
  Wnd := GetForegroundWindow;
  if Wnd = 0 then
    Exit;
  GetWindowThreadProcessId(Wnd, Pid);
  if (Wnd = CachedForegroundElevatedWnd) and (Pid = CachedForegroundElevatedPid) then
    Exit;
  CachedForegroundElevated := IsProcessElevated(Pid);
  CachedForegroundElevatedWnd := Wnd;
  CachedForegroundElevatedPid := Pid;
end;

function ForegroundIsElevated: Boolean;
begin
  Result := CachedForegroundElevated;
end;

procedure InvalidateForegroundCache;
begin
  CachedForegroundWnd := 0;
  CachedForegroundPid := 0;
  CachedForegroundName := '';
end;

{ Item 8e (UWP): UML-hosted apps (Calculator, Photos, ...) all run inside
  ApplicationFrameHost.exe, so the allow-list would have to match the host
  instead of the app. The real app lives in a CHILD window owned by a
  different PID; EnumChildWindows finds the first such child and the
  process name is resolved from it. Scratch state is unit-level so the
  stdcall callback needs no closure; the result is cached by the frame
  HWND/PID exactly like a normal foreground name. }
var
  gEnumFramePid: DWORD;
  gEnumChildWnd: HWND;

function EnumUWPChildProc(Wnd: HWND; LParam: LPARAM): BOOL; stdcall;
var
  Pid: DWORD;
begin
  GetWindowThreadProcessId(Wnd, Pid);
  if (Pid <> 0) and (Pid <> gEnumFramePid) then
  begin
    gEnumChildWnd := Wnd;
    Result := False;   // first different-PID child wins; stop enumerating
  end
  else
    Result := True;
end;

// The first child window of AFrameWnd owned by a PID different from AFramePid
// (0 when there is none). Exported so tests can pin the same-PID-skip
// behavior with real windows; production callers go through
// ProductionForegroundProcessName.
function UWPChildCandidate(AFrameWnd: HWND; AFramePid: DWORD): HWND;
begin
  gEnumFramePid := AFramePid;
  gEnumChildWnd := 0;
  EnumChildWindows(AFrameWnd, @EnumUWPChildProc, 0);
  Result := gEnumChildWnd;
end;

function ProcessNameFromPid(APid: DWORD): string;
var
  ProcessHandle: THandle;
  Buffer: array[0..1023] of Char;
  Len: DWORD;
begin
  Result := '';
  if APid = 0 then
    Exit;
  ProcessHandle := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, APid);
  if ProcessHandle = 0 then
    Exit;
  try
    Len := Length(Buffer);
    if QueryFullProcessImageNameW(ProcessHandle, 0, Buffer, Len) and (Len > 0) then
      Result := ExtractFileName(Buffer);
  finally
    CloseHandle(ProcessHandle);
  end;
end;

function ProductionForegroundProcessName: string;
var
  ForegroundWnd: HWND;
  ProcessId, ChildPid: DWORD;
  ChildWnd: HWND;
  ResolvedName: string;
begin
  ForegroundWnd := GetForegroundWindow;
  if ForegroundWnd = 0 then
    Exit('');

  GetWindowThreadProcessId(ForegroundWnd, ProcessId);
  if ProcessId = 0 then
    Exit('');

  if (ForegroundWnd = CachedForegroundWnd) and
     (ProcessId = CachedForegroundPid) and
     (CachedForegroundName <> '') then
    Exit(CachedForegroundName);

  ResolvedName := ProcessNameFromPid(ProcessId);
  if ResolvedName = '' then
    Exit('');   // fail open: unresolvable name -> pass keys through

  // Item 8e: resolve through the app's own child window when the frame host
  // is fronting a UWP app. Failure to find one (or to open it) keeps the
  // host name - fail-open, same as today.
  if SameText(ResolvedName, 'ApplicationFrameHost.exe') then
  begin
    ChildWnd := UWPChildCandidate(ForegroundWnd, ProcessId);
    if ChildWnd <> 0 then
    begin
      GetWindowThreadProcessId(ChildWnd, ChildPid);
      if (ChildPid <> 0) and (ChildPid <> ProcessId) then
      begin
        var AppName := ProcessNameFromPid(ChildPid);
        if AppName <> '' then
          ResolvedName := AppName;
      end;
    end;
  end;

  CachedForegroundWnd := ForegroundWnd;
  CachedForegroundPid := ProcessId;
  CachedForegroundName := ResolvedName;
  Result := CachedForegroundName;
end;

function GetForegroundWindowTitle: string;
var
  ForegroundWnd: HWND;
  Buffer: array[0..MAX_PATH - 1] of Char;
begin
  Result := '';
  ForegroundWnd := GetForegroundWindow;
  if ForegroundWnd = 0 then
    Exit;
  if GetWindowText(ForegroundWnd, Buffer, Length(Buffer)) > 0 then
    Result := Buffer;
end;

function ProductionModifierState: TKeyModifierState;
  function Down(VK: Integer): Boolean;
  begin
    Result := GetAsyncKeyState(VK) < 0;
  end;
begin
  // Use GetAsyncKeyState (physical state), matching the key conversion.
  // GetKeyState reads this thread message queue, which an LL hook does not
  // receive in step with the current keystroke, so modifier state can lag and
  // a Ctrl/Alt/Win shortcut can be eaten by the hook (wrong-glyph injection
  // instead of the shortcut). Caps Lock uses the toggle bit via GetKeyState.
  Result.ShiftDown := Down(VK_SHIFT) or Down(VK_LSHIFT) or Down(VK_RSHIFT);
  Result.CtrlDown := Down(VK_CONTROL) or Down(VK_LCONTROL) or Down(VK_RCONTROL);
  Result.AltDown := Down(VK_MENU) or Down(VK_LMENU) or Down(VK_RMENU);
  Result.WinDown := Down(VK_LWIN) or Down(VK_RWIN);
  // The toggle bit (bit 0) is the Caps Lock state; the high bit only says the
  // key is currently held down and made the old "> 0" check wrong while the
  // key was pressed.
  Result.CapsLockOn := (GetKeyState(VK_CAPITAL) and 1) <> 0;
end;

var
  // Cached fixed US layout (item 5): mapping must not depend on the user's
  // default input language. Loaded once, without activating it for this
  // thread or notifying the shell; 0 on failure (fail-open fallback below).
  gUSLayoutHKL: HKL = 0;

procedure PreloadUSLayout;
begin
  // Item 9.3: called once from InstallKeyboardHook (before SetWindowsHookEx)
  // and idempotent afterwards — the cache guard in GetUSLayoutHKL makes every
  // later call a pure read, never a second LoadKeyboardLayout round.
  if GetUSLayoutHKL = 0 then
    LogError('US layout preload failed: fixed-layout key conversion falls back '
      + 'to per-keystroke lazy loading');
end;

function GetUSLayoutHKL: HKL;
begin
  // Lazy fallback (item 9.3): in normal use the cache is filled by
  // PreloadUSLayout before the hook is installed, so this load path is never
  // the first call in the LL callback.
  if gUSLayoutHKL = 0 then
    gUSLayoutHKL := LoadKeyboardLayout('00000409', KLF_NOTELLSHELL);
  Result := gUSLayoutHKL;
end;

{ Item 9.2: positional scan-to-VK resolution. MAPVK_VSC_TO_VK_EX maps the
  PHYSICAL key (scan code) to the US-layout VK; it understands the $E0
  extended-key prefix embedded by HandleKeyEvent in the high byte. Extended
  and untabled scans fall back to the incoming VK (fail-open). }
function ProductionScanToVK(ScanCode: DWORD; FallbackVK: DWORD): DWORD;
begin
  Result := MapVirtualKeyEx(ScanCode, MAPVK_VSC_TO_VK_EX, GetUSLayoutHKL);
  if Result = 0 then
    Result := FallbackVK;
end;

function ScanToVKDispatch(ScanCode: DWORD; FallbackVK: DWORD): DWORD;
begin
  if Assigned(Policy.ScanToVK) then
    Result := Policy.ScanToVK(ScanCode, FallbackVK)
  else
    Result := ProductionScanToVK(ScanCode, FallbackVK);
  // Fail-open: an unmappable scan (from a fake or a broken table) must never
  // resolve to VK 0 — fall back to the incoming VK so conversion continues.
  if Result = 0 then
    Result := FallbackVK;
end;

function ProductionVKToUnicode(VKCode: DWORD; ScanCode: DWORD;
  const Modifiers: TKeyModifierState): string;
var
  KeyboardState: TKeyboardState;
  WideBuf: array[0..3] of WideChar;
  Len: Integer;
  LayoutHKL: HKL;
  EffectiveVK: DWORD;
begin
  Result := '';

  FillChar(KeyboardState, SizeOf(KeyboardState), 0);

  // ToUnicode consults the base modifier bytes; the snapshot is already the
  // normalized left/right-independent state.
  if Modifiers.ShiftDown then
    KeyboardState[VK_SHIFT] := $80;
  if Modifiers.CtrlDown then
    KeyboardState[VK_CONTROL] := $80;
  if Modifiers.AltDown then
    KeyboardState[VK_MENU] := $80;
  if Modifiers.CapsLockOn then
    KeyboardState[VK_CAPITAL] := 1;

  // Item 9.2: the incoming VK was computed by the focused application with
  // ITS layout, so on a non-US physical keyboard (German QWERTZ, InScript,
  // Remington) the VK is already shifted relative to the physical key.
  // Re-derive it from the scan code through the fixed US layout so positional
  // layouts stay positional. Falls back to the incoming VK when the scan
  // cannot be mapped.
  EffectiveVK := ScanToVKDispatch(ScanCode, VKCode);

  // Map through the fixed US layout so results are deterministic regardless
  // of the user's default input language. Flag $4 leaves the dead-key state
  // untouched, so no throwaway second call is needed.
  // Item 8b: MapVirtualKeyEx above keeps the FULL scan (the $E0 extended-key
  // prefix selects the extended mapping), but ToUnicodeEx must receive the
  // LOW BYTE only: in its wScan parameter bit 15 means "key is released",
  // and the $E0 prefix sits in the high byte - passing it through made every
  // extended key (arrows, numpad /, numpad Enter) convert as if it were a
  // key-UP, yielding no text where the US layout has one (numpad '/').
  LayoutHKL := GetUSLayoutHKL;
  if LayoutHKL <> 0 then
    Len := ToUnicodeEx(EffectiveVK, ScanCode and $FF, KeyboardState, WideBuf,
      Length(WideBuf), $4, LayoutHKL)
  else
    Len := ToUnicode(EffectiveVK, ScanCode and $FF, KeyboardState, WideBuf,
      Length(WideBuf), $4);

  // Handle surrogate pairs (Len can be 2 for SMP characters)
  if Len = 1 then
    Result := WideBuf[0]
  else if Len > 1 then
    SetString(Result, PWideChar(@WideBuf[0]), Len);
  // Len < 0: this key is a dead key. The dead key itself is passed through
  // (Result = '') and its residue was not modified (flag $4).
end;

function ProductionInjectionHealthy: Boolean;
begin
  // M1.2 injection status is the single source of truth; never re-implement it.
  Result := InjectionOK;
end;

{ --------------------------------------------------
  Dependency dispatch (nil = production implementation)
-------------------------------------------------- }

function ForegroundProcessName: string;
begin
  if Assigned(Policy.GetForegroundProcessName) then
    Result := Policy.GetForegroundProcessName()
  else
    Result := ProductionForegroundProcessName;
end;

function CurrentModifierState: TKeyModifierState;
begin
  if Assigned(Policy.GetModifierState) then
    Result := Policy.GetModifierState()
  else
    Result := ProductionModifierState;
end;

function VKToChar(VKCode: DWORD; ScanCode: DWORD;
  const Modifiers: TKeyModifierState): string;
begin
  if Assigned(Policy.VKToUnicode) then
    Result := Policy.VKToUnicode(VKCode, ScanCode, Modifiers)
  else
    Result := ProductionVKToUnicode(VKCode, ScanCode, Modifiers);
end;

function InjectionHealthy: Boolean;
begin
  if Assigned(Policy.IsInjectionHealthy) then
    Result := Policy.IsInjectionHealthy()
  else
    Result := ProductionInjectionHealthy;
end;

{ Review fix (issue 3): one place decodes the raw event into the policy's
  TKeyContext. IsInjected covers BOTH injection bits: LLKHF_INJECTED ($10)
  and LLKHF_LOWER_IL_INJECTED ($02), so IgnoreInjectedInput filters all
  synthetic input regardless of the injecting process's integrity level.
  The IsOurs dwExtraInfo tag is decoded here too but is checked FIRST in
  HandleKeyEvent, exactly as before. }
function DecodeKeyContext(const KBD: TKBDLLHookStruct;
  AIsKeyDown: Boolean): TKeyContext;
begin
  Result := Default(TKeyContext);
  Result.VKCode := KBD.vkCode;
  Result.ScanCode := KBD.scanCode;
  Result.IsKeyDown := AIsKeyDown;
  Result.IsInjected := (KBD.flags and (LLKHF_INJECTED or LLKHF_LOWER_IL_INJECTED)) <> 0;
  Result.IsExtended := (KBD.flags and LLKHF_EXTENDED) <> 0;
  // One comparison per event, no allocation: our SendInput helper tags every
  // record with VITTIX_SENDINPUT_TAG, so our own output is recognized exactly.
  Result.IsOurs := KBD.dwExtraInfo = VITTIX_SENDINPUT_TAG;
end;

function IsProcessAllowed(const ProcessName: string): Boolean;
var
  Entry: string;
begin
  // Review fix (issue 2): no per-keystroke Split/allocation — the parsed
  // entries were precomputed in SetAllowedProcessNames.
  Result := False;
  if Length(AllowedProcessList) = 0 then
    Exit(False);
  for Entry in AllowedProcessList do
    if SameText(Entry, ProcessName) then
      Exit(True);
end;

{ Item 8a: the consumed key-down set. A key whose DOWN the hook consumed
  must have its UP consumed as well - some applications act on a key-up
  whose down never reached them. Fixed-size, allocation-free, cleared on the
  matching key-up and on foreground changes. }
procedure TrackConsumedKeyDown(AVKCode: DWORD);
begin
  // Auto-repeat generates multiple downs followed by a single up.
  if IsConsumedKeyDown(AVKCode) then
    Exit;
  if gConsumedVKCount < Length(gConsumedVKs) then
  begin
    gConsumedVKs[gConsumedVKCount] := AVKCode;
    Inc(gConsumedVKCount);
  end;
end;

function IsConsumedKeyDown(AVKCode: DWORD): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to gConsumedVKCount - 1 do
    if gConsumedVKs[I] = AVKCode then
      Exit(True);
end;

procedure ClearConsumedKeyDown(AVKCode: DWORD);
var
  I, J: Integer;
begin
  for I := 0 to gConsumedVKCount - 1 do
    if gConsumedVKs[I] = AVKCode then
    begin
      for J := I to gConsumedVKCount - 2 do
        gConsumedVKs[J] := gConsumedVKs[J + 1];
      Dec(gConsumedVKCount);
      Exit;
    end;
end;

procedure ClearConsumedKeySet;
begin
  gConsumedVKCount := 0;
end;

function IsTargetAppActive: Boolean;
var
  ActiveProcessName: string;
begin
  ActiveProcessName := ForegroundProcessName;
  Result := IsProcessAllowed(ActiveProcessName) or
    ((TargetProcessName <> '') and SameText(ActiveProcessName, TargetProcessName));
end;

function IsModifierComboActive(const Modifiers: TKeyModifierState): Boolean;
begin
  // Ctrl/Alt/Win combos are application shortcuts and pass through untouched.
  // Shift alone must still reach the engine because layouts use it for
  // shifted keys.
  Result := Modifiers.CtrlDown or Modifiers.AltDown or Modifiers.WinDown;
end;

{ --------------------------------------------------
  Consume/pass-through policy (M2.2)
  Pure decision + engine dispatch, independent of CallNextHookEx.
  Returns True when the event is consumed, False to pass through.
  The pipeline order below is the original hook order, preserved.
-------------------------------------------------- }
function HandleKeyEvent(const AKey: TKeyContext): Boolean;
var
  Modifiers: TKeyModifierState;
  Ch: string;
  Outcome: TInjectionOutcome;
  Scan: DWORD;
begin
  Result := False;   // default: pass through
  Outcome := ioNoOutput;

  // Item 7: never reprocess events injected by THIS process. Every key we
  // inject below comes back through this same global hook; without this check,
  // injecting a real VK_TAB/VK_RETURN/VK_BACK to pass a key through feeds it
  // straight back into the handler that injected it, forever. The dwExtraInfo
  // tag makes the distinction exact: events from OTHER tools (on-screen
  // keyboards, remote desktop) are filtered only by IgnoreInjectedInput.
  if AKey.IsOurs then
    Exit;

  if AKey.IsInjected and IgnoreInjectedInput then
    Exit;

  // Item 8a: the key-up of a key-down this hook consumed is consumed too.
  // Checked BEFORE the engine state: the down may have been consumed while
  // the engine was enabled, and the pair must stay symmetric regardless of
  // what happened between (disable, latch trip, process switch). Key-ups of
  // never-consumed keys still pass through untouched.
  if not AKey.IsKeyDown then
  begin
    Result := IsConsumedKeyDown(AKey.VKCode);
    if Result then
      ClearConsumedKeyDown(AKey.VKCode);
    Exit;
  end;

  if not EngineEnabled then
    Exit;

  // Fail open: if no layout is active (e.g. loading failed at startup),
  // do not intercept and discard keystrokes; let them through untouched.
  if not EngineHasActiveLayout then
    Exit;

  if not IsTargetAppActive then
    Exit;

  // Fail open: if our own injection is failing (e.g. UIPI blocks targeting a
  // window at a higher integrity level), stop consuming keys so the user's
  // typing is not silently eaten.
  if not InjectionHealthy then
    Exit;

  // Ignore modifier & control keys. Plain modifier presses (Shift/Ctrl/Alt/
  // Win/Caps alone) must NOT reset pending state: Shift happens between every
  // capital keystroke and would kill the cluster context mid-word.
  case AKey.VKCode of
    VK_SHIFT, VK_LSHIFT, VK_RSHIFT,
    VK_CONTROL, VK_LCONTROL, VK_RCONTROL,
    VK_MENU, VK_LMENU, VK_RMENU,
    VK_CAPITAL:
      Exit;
    VK_ESCAPE:
      begin
        // Esc cancels the current input flow (menus, dialogs); the pending
        // matra/reph belongs to it and must not leak anywhere else.
        ResetPendingOnPassThrough;
        Exit;
      end;
  end;

  Modifiers := CurrentModifierState;

  // Let Ctrl/Alt/Win combos (app shortcuts) pass through untouched. The
  // shortcut ends the typing flow: cancel pending state so it cannot leak.
  if IsModifierComboActive(Modifiers) then
  begin
    ResetPendingOnPassThrough;
    Exit;
  end;

  if (AKey.VKCode = VK_TAB) or (AKey.VKCode = VK_RETURN) then
  begin
    if Assigned(KeyHandler) then
    begin
      if AKey.VKCode = VK_TAB then
        Outcome := KeyHandler(#9)
      else
        Outcome := KeyHandler(#13);
    end;

    // Item (Tab/Enter ordering): when the engine COMMITTED the pending
    // matra/reph (ioSuccess), the injected text is queued after the physical
    // Tab/Enter that is still in flight — injected input from inside an LL
    // hook lands after the current event, so the matra would appear in the
    // field the Tab/Enter just MOVED TO. Consume the physical key and
    // re-inject it in order, after the text, with Shift preserved so
    // Shift+Tab still moves focus backwards.
    //
    // With NOTHING pending (ioPassThrough / ioNoOutput / a zero- or
    // partially-accepted flush) the physical control key passes through
    // NATIVELY as before: the hook only replaces a key it could actually
    // emit text for — fail-open, never eating a key it cannot replace.
    if Outcome = ioSuccess then
    begin
      // Shift's physical down already reached the target. Do not inject a
      // Shift-up: that would release a modifier the user is still holding.
      Outcome := SendVirtualKey(AKey.VKCode);
      if Outcome = ioZeroAccepted then
        Exit(False);  // no replacement control key exists: retain the native key
      // A fully injected down/up pair needs no physical up. If only the
      // replacement down was accepted, let the physical up release it.
      if Outcome = ioSuccess then
        TrackConsumedKeyDown(AKey.VKCode);
      Result := True;
      Exit;
    end;

    Result := False;
    Exit;
  end;

  // Handle BACKSPACE explicitly
  if AKey.VKCode = VK_BACK then
  begin
    if Assigned(KeyHandler) then
    begin
      Outcome := KeyHandler(#8);  // ASCII Backspace
      Result := (Outcome <> ioZeroAccepted) and (Outcome <> ioPassThrough);
      if Result then
        TrackConsumedKeyDown(AKey.VKCode);   // item 8a
      Exit;
    end;
  end;

  // Convert VK to Unicode character. Item 9.2: extended keys (flags bit 0)
  // carry the $E0 prefix in the high byte of the scan code so the positional
  // scan-to-VK translation can resolve them; KBDLLHOOKSTRUCT.scanCode may
  // already include it, so only add it when absent. An empty conversion is a
  // navigation or non-text key (arrows, Home/End, Delete, F-keys, dead keys):
  // it moves the caret or leaves the flow, so pending state is cancelled
  // rather than emitted into wherever the caret lands next.
  Scan := AKey.ScanCode;
  if AKey.IsExtended and ((Scan shr 8) <> SCANCODE_EXTENDED_PREFIX) then
    Scan := Scan or (SCANCODE_EXTENDED_PREFIX shl 8);
  Ch := VKToChar(AKey.VKCode, Scan, Modifiers);
  if Ch = '' then
  begin
    ResetPendingOnPassThrough;
    Exit;
  end;

  // Pass to engine
  if Assigned(KeyHandler) then
  begin
    Outcome := KeyHandler(Ch);
    // Zero accepted records and explicit pass-through outcomes are safe to
    // pass through (ioPassThrough means the engine emitted and consumed
    // nothing, so the original key goes through natively). Partial acceptance
    // is deliberately consumed because some synthetic input may already exist.
    Result := (Outcome <> ioZeroAccepted) and (Outcome <> ioPassThrough);
    if Result then
      TrackConsumedKeyDown(AKey.VKCode);   // item 8a: its key-up is consumed too
    Exit;
  end;

  Result := False;   // no handler: pass through
end;

{ --------------------------------------------------
  Item 3a / item 1: hook liveness plumbing. The heartbeat is one GetTickCount
  store per keystroke (allocation-free, no I/O). The liveness signal is the
  Raw Input KEYBOARD tick recorded by the tray's WM_INPUT handler: unlike the
  retired GetLastInputInfo probe it ignores mouse activity, so a mouse-only
  session can never look like missed keystrokes. Windows silently removes
  WH_KEYBOARD_LL hooks whose callback exceeds the timeout, so a UI stall can
  kill system-wide typing; the tray's timer uses these to re-install.
-------------------------------------------------- }
procedure TouchHookHeartbeat;
begin
  gHookHeartbeat := GetTickCount;
end;

function HookHeartbeatTick: DWORD;
begin
  Result := gHookHeartbeat;
end;

procedure NoteRawKeyboardInput(ATick: DWORD);
begin
  // Item 1: one DWORD store, called from the tray's message loop (WM_INPUT)
  // - never from an LL callback. Monotonicity is the caller's concern; a
  // late-delivered older tick can only make the watchdog MORE conservative.
  gLastRawKeyTick := ATick;
end;

function LastRawKeyboardTick: DWORD;
begin
  Result := gLastRawKeyTick;
end;

{ Pure staleness decision, tick arithmetic wrap-safe via Integer subtraction.
  Stale means: a PHYSICAL key was seen through Raw Input recently (the user
  IS typing) AND the hook heartbeat trails that key by more than the lag
  window (WM_INPUT is posted after the LL callback; a healthy hook trails by
  milliseconds), i.e. keystrokes reached Windows that the hook never saw.
  Mouse-only activity never moves ARawKeyTick, and ARawKeyTick = 0 (Raw
  Input registration failed, or no key since startup) can never be stale:
  absence of keystrokes proves nothing, so the watchdog degrades to the
  handle-missing check instead of guessing. }
function HookHeartbeatIsStale(const ANowTick, AHeartbeatTick,
  ARawKeyTick: DWORD): Boolean;
begin
  Result := (ARawKeyTick <> 0) and
    (Integer(ANowTick - ARawKeyTick) <= RAW_KEY_RECENT_MS) and
    (Integer(ARawKeyTick - AHeartbeatTick) > HEARTBEAT_LAG_MS);
end;

{ Item 1/4: the watchdog's complete pure decision. An unelevated WH_KEYBOARD_
  LL hook is legitimately NOT called while an elevated window has focus
  (UIPI), so a heartbeat going stale while the user types there is expected
  behavior, not a dead hook - never restart. }
function HookWatchdogShouldRestart(const ANowTick, AHeartbeatTick,
  ARawKeyTick: DWORD; AForegroundElevated: Boolean): Boolean;
begin
  Result := (not AForegroundElevated) and
    HookHeartbeatIsStale(ANowTick, AHeartbeatTick, ARawKeyTick);
end;

{ Item 1: at most one forced restart per WATCHDOG_FORCED_RESTART_MIN_MS. The
  tray seeds ALastForcedRestartTick with its creation tick, which doubles as
  a startup grace period; 0 (never restarted, fresh boot) blocks only while
  the machine has been up for less than a minute. }
function WatchdogRestartAllowed(const ANowTick,
  ALastForcedRestartTick: DWORD): Boolean;
begin
  Result := (Integer(ANowTick - ALastForcedRestartTick) >=
    WATCHDOG_FORCED_RESTART_MIN_MS);
end;

function KeyboardHookInstalled: Boolean;
begin
  Result := KBHook <> 0;
end;

{ Re-install when the hook vanished. Returns True when the hook is (now)
  installed. A reinstall failure is logged and retried on the next watchdog
  tick - fail-open, never fatal.
  NO-OP when a hook is already installed unless AForceRestart is requested,
  and ALSO no-op when this process
  never had a hook at all (gHookEverInstalled=False): the watchdog's job is
  to restore a hook WE owned and lost, not to install one in a host that
  deliberately runs without one (test executables). }
function EnsureKeyboardHookInstalled(const AReason: string;
  AForceRestart: Boolean): Boolean;
begin
  if (KBHook <> 0) and not AForceRestart then
    Exit(True);
  if not gHookEverInstalled then
    Exit(False);

  // Item 1: routine watchdog restarts are information, not errors - the
  // re-install failure path below stays at error level.
  LogInfo('Keyboard hook watchdog: recovery requested (' + AReason +
    '); re-installing');
  try
    if (KBHook <> 0) and AForceRestart then
      RestartKeyboardHook
    else
      InstallKeyboardHook;
    Result := KBHook <> 0;
  except
    on E: Exception do
    begin
      LogError('Keyboard hook watchdog re-install failed: ' + E.Message);
      Result := False;
    end;
  end;
end;

{ Unconditional unhook + re-install for session unlock / resume from sleep:
  those transitions can leave the hook silently dead even though the handle
  still looks valid, so the tray restarts it rather than trusting it. No-op
  when nothing is installed (the first install belongs to
  InstallKeyboardHook; tests never install real hooks). }
procedure RestartKeyboardHook;
begin
  if KBHook = 0 then
    Exit;

  LogInfo('Keyboard hook restart requested');
  // Release the foreground subscription too; replacing its handle without
  // unhooking leaks a callback on every unlock/resume/watchdog restart.
  RemoveKeyboardHook;
  gHookEverInstalled := True;
  EnsureKeyboardHookInstalled('restart');
end;

{ --------------------------------------------------
  Item 1: Raw Input keyboard liveness (WM_INPUT on the tray window).

  The Delphi 12.3 RTL declares none of the Raw Input API (no RAWINPUTDEVICE,
  RAWINPUT, GetRawInputData or RegisterRawInputDevices anywhere under the RTL
  source tree - the same gap as KBDLLHOOKSTRUCT above), so the needed
  declarations live here. Field layouts match the Win32 records exactly.
-------------------------------------------------- }
type
  TRawInputDevice = record
    usUsagePage: USHORT;
    usUsage: USHORT;
    dwFlags: DWORD;
    hwndTarget: HWND;
  end;

  TRawInputHeader = record
    dwType: DWORD;
    dwSize: DWORD;
    hDevice: THandle;
    wParam: WPARAM;
  end;

  // Win32 RAWMOUSE overlays the button state as a union
  // { ULONG ulButtons; struct { USHORT usButtonFlags; USHORT usButtonData; }; }
  // A Delphi variant part must end the record, so the ULONG is declared
  // directly and the button flags are read as its low word (little-endian
  // Win32) - exactly how the C union overlays them.
  TRawMouse = record
    usFlags: USHORT;
    ulButtons: ULONG;
    ulRawButtons: ULONG;
    lLastX: LONG;
    lLastY: LONG;
    ulExtraInformation: ULONG;
  end;

  TRawKeyboard = record
    MakeCode: USHORT;
    Flags: USHORT;        // RI_KEY_MAKE/BREAK/E0/E1 only - no injected bit
    Reserved: USHORT;
    VKey: USHORT;
    uMessage: UINT;
    ExtraInformation: ULONG;
  end;

  TRawInput = record
    Header: TRawInputHeader;
    case Integer of
      0: (Mouse: TRawMouse);
      1: (Keyboard: TRawKeyboard);
  end;

const
  RIDEV_INPUTSINK = $00000100;   // deliver WM_INPUT even when not foreground
  RID_INPUT = $10000003;         // WinUser.h: read the complete raw packet
  RIM_TYPEMOUSE = 0;
  RIM_TYPEKEYBOARD = 1;
  // RAWMOUSE.usButtonFlags values (WinUser.h); only the downs matter here.
  RI_MOUSE_LEFT_BUTTON_DOWN = $0001;
  RI_MOUSE_RIGHT_BUTTON_DOWN = $0004;
  RI_MOUSE_MIDDLE_BUTTON_DOWN = $0010;

function RegisterRawInputDevices(pRawInputDevices: Pointer;
  uiNumberDevices: UINT; cbSize: UINT): BOOL; stdcall;
  external user32 name 'RegisterRawInputDevices';
function GetRawInputData(hRawInput: THandle; uiCommand: UINT; pData: Pointer;
  var pcbSize: UINT; cbSizeHeader: UINT): UINT; stdcall;
  external user32 name 'GetRawInputData';

{ Item 1 + item 2: register the tray window for Raw Input KEYBOARD and MOUSE
  events with RIDEV_INPUTSINK: WM_INPUT arrives even while the window is not
  foreground. The keyboard feed is the watchdog's physical-keystroke signal
  (unlike the retired GetLastInputInfo probe it ignores mouse activity); the
  mouse feed replaced WH_MOUSE_LL, so mouse moves no longer round-trip
  through this process and a UI stall can no longer freeze the pointer.
  Called once from the tray at startup; on failure the raw tick stays 0 (the
  staleness rule can never fire, handle-missing checks remain) and the click
  reset is simply absent - never thrashing restarts. }
function RegisterRawInputSinks(ATargetWnd: HWND): Boolean;
var
  Devices: array[0..1] of TRawInputDevice;
begin
  ZeroMemory(@Devices, SizeOf(Devices));
  Devices[0].usUsagePage := 1;   // generic desktop
  Devices[0].usUsage := 6;       // keyboard
  Devices[0].dwFlags := RIDEV_INPUTSINK;
  Devices[0].hwndTarget := ATargetWnd;
  Devices[1].usUsagePage := 1;   // generic desktop
  Devices[1].usUsage := 2;       // mouse
  Devices[1].dwFlags := RIDEV_INPUTSINK;
  Devices[1].hwndTarget := ATargetWnd;
  Result := RegisterRawInputDevices(@Devices[0], Length(Devices),
    SizeOf(TRawInputDevice));
end;

{ Item 1 + item 2: the WM_INPUT body, invoked by the tray on its normal
  message loop - never inside an LL callback. Keyboard events refresh the
  physical-keystroke tick; mouse events drive the click reset. Keyboard
  injected-filter note: "ignore events flagged as injected where the data
  allows" - RAWKEYBOARD.Flags has no injected bit (only MAKE/BREAK/E0/E1 per
  the Win32 docs), but our own SendInput output is recognizable exactly by
  its dwExtraInfo tag, which Raw Input carries through as ExtraInformation -
  so it is excluded and our injected text never refreshes the "physical key"
  signal. Foreign injected events cannot be told apart and count as input,
  which errs toward (conservative) detection. }
procedure DispatchRawInput(AHRawInput: THandle; AReadData: TRawInputDataReader);
var
  Raw: TRawInput;
  Size: UINT;
begin
  if not Assigned(AReadData) then
    AReadData := GetRawInputData;
  Size := SizeOf(Raw);
  if AReadData(AHRawInput, RID_INPUT, @Raw, Size,
    SizeOf(TRawInputHeader)) = UINT($FFFFFFFF) then
    Exit;   // query failed: this event proves nothing, fail-open
  if Raw.Header.dwType = RIM_TYPEKEYBOARD then
  begin
    if Raw.Keyboard.ExtraInformation <> ULONG(VITTIX_SENDINPUT_TAG) then
      NoteRawKeyboardInput(GetTickCount);
  end
  else if Raw.Header.dwType = RIM_TYPEMOUSE then
    // usButtonFlags is the low word of the ulButtons union (see TRawMouse).
    HandleRawMouseInput(PWORD(@Raw.Mouse.ulButtons)^);
end;

{ --------------------------------------------------
  Low-level keyboard hook procedure (thin Win32 adapter)
-------------------------------------------------- }
function LowLevelKeyboardProc(
  nCode: Integer;
  wParam: WPARAM;
  lParam: LPARAM
): LRESULT; stdcall;
var
  KBD: PKBDLLHookStruct;
  Key: TKeyContext;
begin
  // Item 3a: the watchdog's liveness signal - one tick store per callback,
  // before any decision work. Allocation-free.
  TouchHookHeartbeat;

  // If Windows says ignore, pass it on
  if nCode <> HC_ACTION then
    Exit(CallNextHookEx(KBHook, nCode, wParam, lParam));

  KBD := PKBDLLHookStruct(lParam);

  try
    Key := DecodeKeyContext(KBD^,
      (wParam = WM_KEYDOWN) or (wParam = WM_SYSKEYDOWN));

    if HandleKeyEvent(Key) then
      Result := 1   // consumed: do NOT call CallNextHookEx
    else
      Result := CallNextHookEx(KBHook, nCode, wParam, lParam);
  except
    on E: Exception do
    begin
      LogError('LowLevelKeyboardProc failed: ' + E.Message);
      Result := CallNextHookEx(KBHook, nCode, wParam, lParam);
    end;
  end;
end;

{ --------------------------------------------------
  Public API
-------------------------------------------------- }

procedure SetKeyHandler(AHandler: TOnKeyChar);
begin
  KeyHandler := AHandler;
end;

procedure SetIgnoreInjectedInput(AValue: Boolean);
begin
  IgnoreInjectedInput := AValue;
end;

procedure SetTargetProcessName(const AProcessName: string);
begin
  TargetProcessName := Trim(AProcessName);
end;

procedure SetAllowedProcessNames(const AProcessNames: string);
var
  Names: TArray<string>;
  RawName, Entry: string;
  Count: Integer;
begin
  // Review fix (issue 2): parse the list ONCE into trimmed, non-empty
  // entries. Called on settings changes only, never per keystroke; setting
  // an empty string clears the cache entirely.
  AllowedProcessNames := Trim(AProcessNames);
  SetLength(AllowedProcessList, 0);
  if AllowedProcessNames = '' then
    Exit;

  Names := AllowedProcessNames.Split([',', ';', #13, #10]);
  Count := 0;
  SetLength(AllowedProcessList, Length(Names));
  for RawName in Names do
  begin
    Entry := Trim(RawName);
    if Entry = '' then
      Continue;
    AllowedProcessList[Count] := Entry;
    Inc(Count);
  end;
  SetLength(AllowedProcessList, Count);
end;

procedure SetHookPolicyDependencies(
  const ADependencies: THookPolicyDependencies);
begin
  // nil fields restore the production implementations.
  Policy := ADependencies;
end;

procedure SetHookLifecycleDependencies(const ADependencies: THookLifecycleDependencies);
begin
  Lifecycle := ADependencies;
end;

procedure HandleForegroundChanged;
begin
  // Item 4: refresh the elevation verdict for the NEW foreground window
  // first (once per change, never per keystroke; OpenProcess + a token query
  // in this WinEvent callback is cheap and runs on change only). The watchdog
  // then reads a verdict that matches the window it is judging.
  UpdateForegroundElevationCache;
  // The typing flow does not survive a foreground switch: whatever was
  // consumed but not yet emitted belongs to the old field, so cancel it
  // without emitting. Also drops the cached foreground process name (item 7),
  // which belongs to the old foreground window. Both operations clear state
  // with no I/O or allocation, keeping the callback fast.
  InvalidateForegroundCache;
  // Item 8a: tracked consumed key-downs belong to the old window's typing
  // flow; their key-ups must not be eaten in the new one.
  ClearConsumedKeySet;
  // Item (injection latch): the SendInput-failure latch is PER FOREGROUND
  // WINDOW. A UIPI block against an elevated app must not poison typing in
  // every other app: a foreground change re-arms the latch, so the next key
  // in the new window gets a fresh chance (and a fresh failure re-trips it,
  // with its own one-time notification). ResetInjectionStatus is a state
  // write with no I/O, keeping the callback fast.
  ResetInjectionStatus;
  try
    ResetPendingOnPassThrough;
  except
    on E: Exception do
      LogError('Foreground-change reset failed: ' + E.Message);
  end;
  // Item 4: the tray's subscriber (elevated-app hint) runs here - in the
  // WinEvent foreground sink on the message loop, NOT in the keyboard LL
  // callback. A failing subscriber must not break the reset chain above.
  if Assigned(OnForegroundChangedNotify) then
    try
      OnForegroundChangedNotify();
    except
      on E: Exception do
        LogError('Foreground-change notification failed: ' + E.Message);
    end;
end;

procedure SetForegroundChangedNotification(
  ANotify: TForegroundChangedNotification);
begin
  OnForegroundChangedNotify := ANotify;
end;

function IsForegroundAppAllowed: Boolean;
begin
  // The per-keystroke allow decision, exported for the tray's one-time
  // elevated-app balloon: only apps the user actually expects translation in
  // deserve the "run Vittix as administrator" hint. Through the policy seam,
  // so tests observe their faked foreground process.
  Result := IsTargetAppActive;
end;

{ Item (mouse click reset): the click policy. Only button DOWNS reset — a
  mouse MOVE inside a field must not kill the typing flow, and button-UPS
  carry no caret action of their own. The reset is the engine-owned
  ResetPendingOnPassThrough (clears pending prebase/reph AND the
  emitted-length stack): the caret may have jumped anywhere, so backspacing
  into pre-click text must fail safe to one unit. Deliberately NOT
  HandleForegroundChanged: a click does not re-arm the injection latch and
  need not drop the foreground process-name cache — the foreground window
  usually did not change. Allocation-free. }
procedure HandleMouseClickReset(AWParam: WPARAM);
begin
  case AWParam of
    WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN:
      try
        ResetPendingOnPassThrough;
      except
        on E: Exception do
          LogError('Mouse-click reset failed: ' + E.Message);
      end;
  end;
end;

{ Item 2: the Raw Input mouse adapter, replacing the retired WH_MOUSE_LL
  hook. Every mouse MOVE no longer round-trips through this process (a UI
  stall used to freeze the system pointer); Raw Input delivers only the
  events we registered for, on our own message loop. Button-down flags map
  onto the click-reset policy; moves, ups and wheel carry no caret action
  and are ignored. Never consumes or rewrites mouse input. }
function PointerOverOwnWindow: Boolean;
var
  Point: TPoint;
  Wnd: HWND;
  Pid: DWORD;
begin
  if Assigned(Policy.IsPointerOverOwnWindow) then
    Exit(Policy.IsPointerOverOwnWindow());

  Result := False;
  if not GetCursorPos(Point) then
    Exit;
  Wnd := WindowFromPoint(Point);
  if Wnd = 0 then
    Exit;
  Pid := 0;
  GetWindowThreadProcessId(Wnd, Pid);
  // Only windows that never take focus (the on-screen keyboard). A click in
  // any other window of ours, such as the setup typing box, does move a caret.
  Result := (Pid = GetCurrentProcessId) and
    ((GetWindowLong(GetAncestor(Wnd, GA_ROOT), GWL_EXSTYLE) and
      WS_EX_NOACTIVATE) <> 0);
end;

procedure HandleRawMouseInput(AButtonFlags: WORD);
begin
  if (AButtonFlags and (RI_MOUSE_LEFT_BUTTON_DOWN or
    RI_MOUSE_RIGHT_BUTTON_DOWN or RI_MOUSE_MIDDLE_BUTTON_DOWN)) = 0 then
    Exit;
  // A click on our own on-screen keyboard types into the other app without
  // moving its caret, so it must not reset the typing state.
  if PointerOverOwnWindow then
    Exit;

  if (AButtonFlags and RI_MOUSE_LEFT_BUTTON_DOWN) <> 0 then
    HandleMouseClickReset(WM_LBUTTONDOWN)
  else if (AButtonFlags and RI_MOUSE_RIGHT_BUTTON_DOWN) <> 0 then
    HandleMouseClickReset(WM_RBUTTONDOWN)
  else if (AButtonFlags and RI_MOUSE_MIDDLE_BUTTON_DOWN) <> 0 then
    HandleMouseClickReset(WM_MBUTTONDOWN);
end;

// WinEvent callback. Both hooks are installed on the main thread, so this
// serializes with the keyboard hook callback; the work below is a state
// clear with no I/O or allocation, keeping the callback fast.
procedure ForegroundWinEventProc(
  hWinEventHook: THandle;
  Event: DWORD;
  hwnd: HWND;
  idObject: LONG;
  idChild: LONG;
  idEventThread: DWORD;
  dwmsEventTime: DWORD
); stdcall;
begin
  if Event = EVENT_SYSTEM_FOREGROUND then
    HandleForegroundChanged;
end;

procedure InstallKeyboardHook;
begin
  if KBHook <> 0 then
    Exit;

  // Item 9.3: resolve the fixed US layout before the hook goes live, so no
  // keystroke ever pays LoadKeyboardLayout inside the LL callback.
  PreloadUSLayout;

  LogInfo('Installing keyboard hook');
  if Assigned(Lifecycle.InstallKeyboard) then
    KBHook := Lifecycle.InstallKeyboard()
  else
    KBHook := SetWindowsHookEx(
      WH_KEYBOARD_LL,
      @LowLevelKeyboardProc,
      HInstance,
      0
    );

  if KBHook = 0 then
  begin
    LogError('Keyboard hook installation failed');
    RaiseLastOSError;
  end;

  // Item 3a: a fresh install counts as alive; the watchdog compares against
  // this tick, so it must never see a zero heartbeat right after install.
  gHookHeartbeat := GetTickCount;
  gHookEverInstalled := True;

  // Foreground-window changes cancel pending engine state (item 3). Installed
  // and removed together with the keyboard hook; failures are logged, not
  // fatal — the stale-state reset is an extra guard, not a safety requirement.
  if Assigned(Lifecycle.InstallForeground) then
    ForegroundEventHook := Lifecycle.InstallForeground()
  else
    ForegroundEventHook := SetWinEventHook(
      EVENT_SYSTEM_FOREGROUND,
      EVENT_SYSTEM_FOREGROUND,
      0,
      @ForegroundWinEventProc,
      0,
      0,
      WINEVENT_OUTOFCONTEXT
    );
  if ForegroundEventHook = 0 then
    LogError('Foreground event hook installation failed');

  // Item 2: no WH_MOUSE_LL anymore. The mouse click reset rides the same
  // Raw Input registration as the watchdog's keyboard liveness (see
  // RegisterRawInputSinks); there is nothing extra to install here.
end;

procedure RemoveKeyboardHook;
begin
  gHookEverInstalled := False;
  ClearConsumedKeySet;
  if ForegroundEventHook <> 0 then
  begin
    if Assigned(Lifecycle.RemoveForeground) then
      Lifecycle.RemoveForeground(ForegroundEventHook)
    else
      UnhookWinEvent(ForegroundEventHook);
    ForegroundEventHook := 0;
  end;

  if KBHook <> 0 then
  begin
    LogInfo('Removing keyboard hook');
    if Assigned(Lifecycle.RemoveInput) then
      Lifecycle.RemoveInput(KBHook)
    else
      UnhookWindowsHookEx(KBHook);
    KBHook := 0;
  end;
end;

end.
