unit Tests.Keyboard.PassThroughReset;

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Winapi.Messages,
  EngineState,
  SendInputHelper,
  ShreeLipi.Engine,
  KeyboardHook,
  LayoutModel;

type
  // Items 3 & 4 regression coverage. Item 3: keys that pass through the hook
  // must clear the engine's pending prebase/reph/cluster state, so a stale
  // matra can never be emitted into the next field. Item 4: unmapped keys
  // (space, digits, Tab/Enter with nothing pending) pass through natively with
  // no SendInput call at all, while a pending prebase is flushed and then
  // re-injected. End-to-end through HandleKeyEvent with the real engine wired
  // as the key handler: no real hook, no foreground app, no real keystrokes
  // (working rule #4).
  [TestFixture]
  TPassThroughResetTests = class
  strict private
    FLayout: TKeyboardLayout;
    FEvents: TStringList;
    // TOnKeyChar is a method pointer, so the engine handler lives on the class.
    function EngineKey(const AChar: string): TInjectionOutcome;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure LeftArrow_AfterPendingPrebase_NoMatraLeak;
    [Test]
    procedure Escape_CancelsPending;
    [Test]
    procedure CtrlCombo_CancelsPending;
    [Test]
    procedure KeyUp_DoesNotClearPending;
    [Test]
    procedure ShiftKeyDown_DoesNotClearPending;
    [Test]
    procedure ForegroundChange_CancelsPending;
    [Test]
    procedure DeleteKey_CancelsPending;
    [Test]
    procedure Space_NoPending_PassesThrough_WithoutSendInput;
    [Test]
    procedure Digit_NoPending_PassesThrough_WithoutSendInput;
    [Test]
    procedure Tab_NoPending_PassesThrough_WithoutSendInput;
    [Test]
    procedure Enter_NoPending_PassesThrough_WithoutSendInput;
    [Test]
    procedure Space_WithPendingPrebase_FlushesThenReinjects;
    [Test]
    procedure Tab_WithPendingPrebase_FlushesThenReinjectsVKTab;
    [Test]
    procedure MouseLeftButton_Click_ClearsPendingAndStack;
    [Test]
    procedure MouseMove_DoesNotClearPending;
    [Test]
    procedure MouseRightAndMiddleButtons_ClearPending;
    [Test]
    procedure MouseClick_DoesNotReArmInjectionLatch;
    [Test]
    procedure RawMouseButtonDownFlags_ClearPending;
    [Test]
    procedure RawMouseMoveWheelAndButtonUp_DoNotClearPending;
    [Test]
    procedure RawKeyboardPacket_RefreshesLiveness;
    [Test]
    procedure OwnRawKeyboardPacket_DoesNotRefreshLiveness;
    [Test]
    procedure RawMousePacket_ClearsPendingWithoutRefreshingKeyboardLiveness;
  end;

implementation

type
  // Independent SDK-layout packets: test the OS adapter as well as policy.
  TTestRawHeader = record
    Kind, Size: DWORD;
    Device: THandle;
    WParam: WPARAM;
  end;
  TTestRawKeyboard = record
    MakeCode, Flags, Reserved, VKey: WORD;
    Msg, ExtraInformation: DWORD;
  end;
  TTestRawMouse = record
    Flags: WORD;
    Buttons, RawButtons: ULONG;
    LastX, LastY: LONG;
    ExtraInformation: ULONG;
  end;
  TTestRawInput = record
    Header: TTestRawHeader;
    case Integer of
      0: (Keyboard: TTestRawKeyboard);
      1: (Mouse: TTestRawMouse);
  end;

var
  GFakeProcess: string;
  GFakeModifiers: TKeyModifierState;
  GFakeVKChar: string;
  GSendInputCalls: Integer;
  GEvents: TStringList = nil;
  GTestRawInput: TTestRawInput;

function FakeReadRawInput(AHandle: THandle; ACommand: UINT; AData: Pointer;
  var ASize: UINT; AHeaderSize: UINT): UINT; stdcall;
begin
  Assert.AreEqual(UINT($10000003), ACommand,
    'GetRawInputData requires the SDK RID_INPUT command');
  Assert.AreEqual(THandle(123), AHandle, 'dispatch must forward the input handle');
  Assert.AreEqual(UINT(SizeOf(TTestRawHeader)), AHeaderSize,
    'the native header size must match the packet ABI');
  Assert.IsTrue(ASize >= GTestRawInput.Header.Size,
    'the native buffer must fit the packet');
  Move(GTestRawInput, AData^, GTestRawInput.Header.Size);
  ASize := GTestRawInput.Header.Size;
  Result := ASize;
end;

function FakeForegroundProcess: string;
begin
  Result := GFakeProcess;
end;

function FakeModifierState: TKeyModifierState;
begin
  Result := GFakeModifiers;
end;

// Deterministic conversion: exactly the characters the test feeds in, empty
// for the keys a real US ToUnicode cannot convert (navigation keys).
function FakeVKToUnicode(VKCode: DWORD; ScanCode: DWORD;
  const Modifiers: TKeyModifierState): string;
begin
  Result := GFakeVKChar;
end;

function FakeSendInput(cInputs: UINT; pInputs: PInput;
  cbSize: Integer): UINT; stdcall;
begin
  Inc(GSendInputCalls);
  Result := cInputs;   // always fully accepted
end;

// Item (mouse click reset): a value the fixture can flip to simulate a
// failing SendInput so the latch can be tripped inside these tests.
function FailingSendInput(cInputs: UINT; pInputs: PInput;
  cbSize: Integer): UINT; stdcall;
begin
  Inc(GSendInputCalls);
  Result := 0;
end;

function TPassThroughResetTests.EngineKey(const AChar: string): TInjectionOutcome;
begin
  Result := ProcessKeyChar(AChar);
end;

procedure CaptureAction(const AAction: TEngineOutputAction; const AText: string);
begin
  if not Assigned(GEvents) then
    Exit;
  case AAction of
    eoEmitText:      GEvents.Add('T:' + AText);
    eoEmitBackspace: GEvents.Add('B');
    eoResetState:    GEvents.Add('R');
  end;
end;

function MakeKey(VK: DWORD; AKeyDown: Boolean): TKeyContext;
begin
  Result := Default(TKeyContext);
  Result.VKCode := VK;
  Result.ScanCode := 0;
  Result.IsKeyDown := AKeyDown;
  Result.IsInjected := False;
end;

procedure TPassThroughResetTests.Setup;
var
  Deps: THookPolicyDependencies;
  Prebase: TKeyMapping;
begin
  InitEngineState;
  SetEngineEnabled(True);
  ClearConsumedKeySet;   // item 8a state is process-global: fresh per test

  // ASCII layout: 'i' is the prebase matra (pending 'I'), 'k' the direct
  // consonant 'K', 'a' the postbase matra 'A'.
  FLayout := TKeyboardLayout.Create;
  FLayout.DirectMap.Add('k', 'K');
  Prebase := Default(TKeyMapping);
  Prebase.Key := 'i';
  Prebase.Glyph := 'I';
  Prebase.MapType := 'prebase';
  FLayout.PrebaseMap.Add('i', Prebase);
  FLayout.PostbaseMap.Add('a', 'A');
  SetActiveLayout(FLayout);

  FEvents := TStringList.Create;
  GEvents := FEvents;
  SetEngineOutputHandler(CaptureAction);
  SetKeyHandler(EngineKey);

  GFakeProcess := 'notepad.exe';
  GFakeModifiers := Default(TKeyModifierState);
  GFakeVKChar := '';

  SetAllowedProcessNames('notepad.exe');
  SetTargetProcessName('');

  Deps := Default(THookPolicyDependencies);
  Deps.GetForegroundProcessName := FakeForegroundProcess;
  Deps.GetModifierState := FakeModifierState;
  Deps.VKToUnicode := FakeVKToUnicode;
  Deps.IsInjectionHealthy := nil;   // production wiring reads M1.2 status
  SetHookPolicyDependencies(Deps);

  GFakeVKChar := '';
  GSendInputCalls := 0;
  SetSendInputHook(FakeSendInput);
  ResetInjectionStatus;
  FEvents.Clear;
end;

procedure TPassThroughResetTests.TearDown;
begin
  ResetEngineState;
  SetActiveLayout(nil);
  SetEngineOutputHandler(nil);
  SetKeyHandler(nil);
  SetSendInputHook(nil);
  ClearConsumedKeySet;   // item 8a
  SetHookPolicyDependencies(Default(THookPolicyDependencies));
  GEvents := nil;
  FEvents.Free;
  FLayout.Free;
end;

// The spec scenario: pending prebase, then Left arrow, then a consonant.
// Expect no matra emitted.
procedure TPassThroughResetTests.LeftArrow_AfterPendingPrebase_NoMatraLeak;
begin
  GFakeVKChar := 'i';
  Assert.IsTrue(HandleKeyEvent(MakeKey($49, True)),
    'the prebase key must be consumed');
  Assert.AreEqual('', FEvents.Text, 'no output while the prebase is pending');

  GFakeVKChar := '';    // a real ToUnicode returns nothing for VK_LEFT
  Assert.IsFalse(HandleKeyEvent(MakeKey(VK_LEFT, True)),
    'the arrow key must pass through');
  Assert.AreEqual('', gEngineState.PendingPrebase,
    'navigation must cancel the pending prebase');

  GFakeVKChar := 'k';
  Assert.IsTrue(HandleKeyEvent(MakeKey($4B, True)),
    'the consonant must be consumed');
  Assert.AreEqual(1, FEvents.Count, 'only the consonant may be emitted');
  Assert.AreEqual('T:K', FEvents[0],
    'the pending matra must not be emitted after navigation');
end;

procedure TPassThroughResetTests.Escape_CancelsPending;
begin
  GFakeVKChar := 'i';
  HandleKeyEvent(MakeKey($49, True));

  Assert.IsFalse(HandleKeyEvent(MakeKey(VK_ESCAPE, True)),
    'Esc passes through');
  Assert.AreEqual('', gEngineState.PendingPrebase,
    'Esc must cancel the pending prebase');

  GFakeVKChar := 'k';
  HandleKeyEvent(MakeKey($4B, True));
  Assert.AreEqual(1, FEvents.Count, 'only the consonant may be emitted');
  Assert.AreEqual('T:K', FEvents[0], 'no stale matra after Esc');
end;

procedure TPassThroughResetTests.CtrlCombo_CancelsPending;
begin
  GFakeVKChar := 'i';
  HandleKeyEvent(MakeKey($49, True));

  GFakeModifiers.CtrlDown := True;
  Assert.IsFalse(HandleKeyEvent(MakeKey($41, True)),
    'Ctrl+A is an application shortcut and passes through');
  Assert.AreEqual('', gEngineState.PendingPrebase,
    'a Ctrl/Alt/Win combo must cancel the pending prebase');
end;

// A key-up must NOT clear pending state: its own key-down was consumed a
// moment ago and the pending matra belongs to the typing flow that continues
// with the NEXT key.
procedure TPassThroughResetTests.KeyUp_DoesNotClearPending;
begin
  GFakeVKChar := 'i';
  HandleKeyEvent(MakeKey($49, True));

  // Item 8a: the key-up of a CONSUMED key-down is consumed too (was: passed
  // through natively). The reset intent of this test is unchanged: a key-up
  // must not clear the pending prebase either way.
  Assert.IsTrue(HandleKeyEvent(MakeKey($49, False)),
    'the key-up of the consumed prebase key is consumed (8a)');

  // Tab commits whatever is pending: if the key-up had wrongly cleared the
  // pending prebase, nothing would be flushed here.
  GFakeVKChar := 'i';
  HandleKeyEvent(MakeKey(VK_TAB, True));
  Assert.IsTrue(FEvents.Text.Contains('T:I'),
    'the pending prebase must survive its own key-up and flush on Tab');
end;

// Plain modifier presses happen between every capital keystroke; they must
// never disturb the pending state.
procedure TPassThroughResetTests.ShiftKeyDown_DoesNotClearPending;
begin
  GFakeVKChar := 'i';
  HandleKeyEvent(MakeKey($49, True));

  GFakeVKChar := '';
  Assert.IsFalse(HandleKeyEvent(MakeKey(VK_SHIFT, True)),
    'Shift alone passes through');

  GFakeVKChar := 'i';
  HandleKeyEvent(MakeKey(VK_TAB, True));
  Assert.IsTrue(FEvents.Text.Contains('T:I'),
    'the pending prebase must survive a plain Shift press');
end;

procedure TPassThroughResetTests.ForegroundChange_CancelsPending;
begin
  GFakeVKChar := 'i';
  HandleKeyEvent(MakeKey($49, True));

  HandleForegroundChanged;
  Assert.AreEqual('', gEngineState.PendingPrebase,
    'a foreground change must cancel the pending prebase');

  GFakeVKChar := 'k';
  HandleKeyEvent(MakeKey($4B, True));
  Assert.AreEqual(1, FEvents.Count, 'only the consonant may be emitted');
  Assert.AreEqual('T:K', FEvents[0], 'no stale matra after a foreground change');
end;

procedure TPassThroughResetTests.DeleteKey_CancelsPending;
begin
  GFakeVKChar := 'i';
  HandleKeyEvent(MakeKey($49, True));

  GFakeVKChar := '';    // ToUnicode returns empty for VK_DELETE
  Assert.IsFalse(HandleKeyEvent(MakeKey(VK_DELETE, True)),
    'Delete passes through');
  Assert.AreEqual('', gEngineState.PendingPrebase,
    'Delete must cancel the pending prebase');
end;

// Item 4: with no pending state, an unmapped key (space, digits) and
// Tab/Enter must pass through NATIVELY — no emission, no reinjection, zero
// SendInput calls.
procedure TPassThroughResetTests.Space_NoPending_PassesThrough_WithoutSendInput;
begin
  GFakeVKChar := ' ';
  Assert.IsFalse(HandleKeyEvent(MakeKey(VK_SPACE, True)),
    'space with nothing pending must pass through');
  Assert.AreEqual(0, GSendInputCalls, 'pass-through must not call SendInput');
  Assert.AreEqual(0, FEvents.Count, 'pass-through must not emit anything');
end;

procedure TPassThroughResetTests.Digit_NoPending_PassesThrough_WithoutSendInput;
begin
  GFakeVKChar := '5';
  Assert.IsFalse(HandleKeyEvent(MakeKey($35, True)),
    'an unmapped digit with nothing pending must pass through');
  Assert.AreEqual(0, GSendInputCalls, 'pass-through must not call SendInput');
  Assert.AreEqual(0, FEvents.Count, 'pass-through must not emit anything');
end;

procedure TPassThroughResetTests.Tab_NoPending_PassesThrough_WithoutSendInput;
begin
  Assert.IsFalse(HandleKeyEvent(MakeKey(VK_TAB, True)),
    'Tab with nothing pending must pass through natively');
  Assert.AreEqual(0, GSendInputCalls,
    'the original Tab must go through, not be re-injected');
  Assert.AreEqual(0, FEvents.Count, 'nothing to flush means nothing to emit');
end;

procedure TPassThroughResetTests.Enter_NoPending_PassesThrough_WithoutSendInput;
begin
  Assert.IsFalse(HandleKeyEvent(MakeKey(VK_RETURN, True)),
    'Enter with nothing pending must pass through natively');
  Assert.AreEqual(0, GSendInputCalls,
    'the original Enter must go through, not be re-injected');
end;

// With a pending prebase the flush emits text, and the physical key —
// consumed by the translation — is re-injected afterwards (space re-emitted
// as literal text through the engine, Tab re-injected as a virtual key).
// The capture handler is detached so every emission reaches the (faked)
// SendInput and can be counted.
procedure TPassThroughResetTests.Space_WithPendingPrebase_FlushesThenReinjects;
begin
  SetEngineOutputHandler(nil);

  GFakeVKChar := 'i';
  Assert.IsTrue(HandleKeyEvent(MakeKey($49, True)), 'the prebase key is consumed');
  Assert.AreEqual(0, GSendInputCalls, 'storing the prebase injects nothing');

  GFakeVKChar := ' ';
  Assert.IsTrue(HandleKeyEvent(MakeKey(VK_SPACE, True)),
    'the space is consumed because the flush already emitted text');
  Assert.AreEqual(2, GSendInputCalls,
    'the flushed prebase and the literal space must have been injected');
end;

// Item (Tab/Enter ordering): with a pending prebase the flush emits text, so
// the physical Tab is CONSUMED and re-injected in order after the matra (the
// injected matra would otherwise land after the still-in-flight physical
// Tab, in the field the Tab just moved to). Nothing-pending Tabs stay native
// (see Tab_NoPending above).
procedure TPassThroughResetTests.Tab_WithPendingPrebase_FlushesThenReinjectsVKTab;
begin
  SetEngineOutputHandler(nil);

  GFakeVKChar := 'i';
  Assert.IsTrue(HandleKeyEvent(MakeKey($49, True)), 'the prebase key is consumed');
  Assert.AreEqual(0, GSendInputCalls, 'storing the prebase injects nothing');

  Assert.IsTrue(HandleKeyEvent(MakeKey(VK_TAB, True)),
    'Tab with a committed flush must be consumed (re-injected in order)');
  Assert.AreEqual(2, GSendInputCalls,
    'the flushed prebase AND the re-injected VK_TAB must have been injected');
end;

// --------------------------------------------------------------
// Item (mouse click reset): a click may move the caret into another field
// WITHOUT a foreground change, so the pending prebase/reph and the
// emitted-length stack must be cleared on button-down. Since item 2 the
// production adapter is Raw Input (HandleRawMouseInput maps WM_INPUT's
// usButtonFlags onto the same policy); nothing consumes or rewrites mouse
// input, so only the message-set decision and the engine effect are
// testable here (no real hook, no real raw registration).
// --------------------------------------------------------------

procedure TPassThroughResetTests.MouseLeftButton_Click_ClearsPendingAndStack;
begin
  GFakeVKChar := 'i';
  Assert.IsTrue(HandleKeyEvent(MakeKey($49, True)), 'the prebase key is consumed');
  Assert.AreEqual('I', gEngineState.PendingPrebase, 'precondition: prebase pending');

  HandleMouseClickReset(WM_LBUTTONDOWN);

  Assert.AreEqual('', gEngineState.PendingPrebase,
    'a click into another field must cancel the pending matra');
  Assert.AreEqual(0, Length(gEngineState.EmittedUnits),
    'the emitted-length stack belongs to the old caret position');

  // The next consonant must not flush a stale matra into the clicked field.
  GFakeVKChar := 'k';
  Assert.IsTrue(HandleKeyEvent(MakeKey($4B, True)));
  Assert.AreEqual(1, FEvents.Count, 'only the consonant is emitted');
  Assert.AreEqual('T:K', FEvents[0]);
end;

procedure TPassThroughResetTests.MouseMove_DoesNotClearPending;
begin
  GFakeVKChar := 'i';
  Assert.IsTrue(HandleKeyEvent(MakeKey($49, True)), 'the prebase key is consumed');

  HandleMouseClickReset(WM_MOUSEMOVE);
  HandleMouseClickReset(WM_LBUTTONUP);

  Assert.AreEqual('I', gEngineState.PendingPrebase,
    'a mouse move or button-up is not a caret jump; pending state survives');
end;

procedure TPassThroughResetTests.MouseRightAndMiddleButtons_ClearPending;
begin
  GFakeVKChar := 'i';
  Assert.IsTrue(HandleKeyEvent(MakeKey($49, True)));
  HandleMouseClickReset(WM_RBUTTONDOWN);
  Assert.AreEqual('', gEngineState.PendingPrebase, 'right button down resets');

  Assert.IsTrue(HandleKeyEvent(MakeKey($49, True)));
  HandleMouseClickReset(WM_MBUTTONDOWN);
  Assert.AreEqual('', gEngineState.PendingPrebase, 'middle button down resets');
end;

// A click is NOT a foreground change: the injection latch must stay down so
// a UIPI-blocked session is not re-armed (and re-notified) on every click.
procedure TPassThroughResetTests.MouseClick_DoesNotReArmInjectionLatch;
begin
  // Detach the capture handler so emissions reach the (faked) SendInput and
  // can actually trip the M1.2 latch; Setup/TearDown restore the capture.
  SetEngineOutputHandler(nil);
  SetSendInputHook(FailingSendInput);
  try
    GFakeVKChar := 'k';
    Assert.IsFalse(HandleKeyEvent(MakeKey($4B, True)),
      'zero-accepted output fails open: the key passes through');
    Assert.IsFalse(InjectionOK, 'precondition: the latch is tripped');

    HandleMouseClickReset(WM_LBUTTONDOWN);

    Assert.IsFalse(InjectionOK,
      'a click must not re-arm the injection latch (only a foreground change does)');
  finally
    SetSendInputHook(FakeSendInput);
  end;
end;

// Item 2: the Raw Input mouse adapter. usButtonFlags values mirror WinUser.h
// (RI_MOUSE_LEFT_BUTTON_DOWN $0001, RIGHT $0004, MIDDLE $0010, moves/wheel/
// button-ups carry none of these bits); the adapter must map exactly the
// button-downs onto the click-reset policy and ignore everything else.
procedure TPassThroughResetTests.RawMouseButtonDownFlags_ClearPending;
const
  RI_MOUSE_LEFT_BUTTON_DOWN = $0001;
  RI_MOUSE_RIGHT_BUTTON_DOWN = $0004;
  RI_MOUSE_MIDDLE_BUTTON_DOWN = $0010;
begin
  GFakeVKChar := 'i';
  Assert.IsTrue(HandleKeyEvent(MakeKey($49, True)), 'the prebase key is consumed');

  HandleRawMouseInput(RI_MOUSE_LEFT_BUTTON_DOWN);
  Assert.AreEqual('', gEngineState.PendingPrebase, 'left button down resets');

  Assert.IsTrue(HandleKeyEvent(MakeKey($49, True)));
  HandleRawMouseInput(RI_MOUSE_RIGHT_BUTTON_DOWN);
  Assert.AreEqual('', gEngineState.PendingPrebase, 'right button down resets');

  Assert.IsTrue(HandleKeyEvent(MakeKey($49, True)));
  HandleRawMouseInput(RI_MOUSE_MIDDLE_BUTTON_DOWN);
  Assert.AreEqual('', gEngineState.PendingPrebase, 'middle button down resets');
end;

procedure TPassThroughResetTests.RawMouseMoveWheelAndButtonUp_DoNotClearPending;
const
  RI_MOUSE_LEFT_BUTTON_UP = $0002;
  RI_MOUSE_BUTTON_4_DOWN = $0040;   // X-button: not a mapped reset trigger
  RI_MOUSE_WHEEL = $0400;
begin
  GFakeVKChar := 'i';
  Assert.IsTrue(HandleKeyEvent(MakeKey($49, True)), 'the prebase key is consumed');

  // A pure move carries no button flags at all; wheel, button-ups and
  // X-buttons are not caret jumps either.
  HandleRawMouseInput(0);
  HandleRawMouseInput(RI_MOUSE_LEFT_BUTTON_UP);
  HandleRawMouseInput(RI_MOUSE_WHEEL);
  HandleRawMouseInput(RI_MOUSE_BUTTON_4_DOWN or RI_MOUSE_WHEEL);

  Assert.AreEqual('I', gEngineState.PendingPrebase,
    'moves, wheel, button-ups and X-buttons must leave the pending state intact');
end;

procedure TPassThroughResetTests.RawKeyboardPacket_RefreshesLiveness;
var
  BeforeTick, PreviousRawTick: DWORD;
begin
  GTestRawInput := Default(TTestRawInput);
  GTestRawInput.Header.Kind := 1;  // RIM_TYPEKEYBOARD
  GTestRawInput.Header.Size := SizeOf(TTestRawHeader) + SizeOf(TTestRawKeyboard);
  PreviousRawTick := LastRawKeyboardTick;
  try
    NoteRawKeyboardInput(0);
    BeforeTick := GetTickCount;
    DispatchRawInput(123, FakeReadRawInput);
    Assert.IsTrue(DWORD(LastRawKeyboardTick - BeforeTick) <=
      DWORD(GetTickCount - BeforeTick), 'a valid keyboard packet records a current tick');
  finally
    NoteRawKeyboardInput(PreviousRawTick);
  end;
end;

procedure TPassThroughResetTests.OwnRawKeyboardPacket_DoesNotRefreshLiveness;
var
  PreviousRawTick: DWORD;
begin
  GTestRawInput := Default(TTestRawInput);
  GTestRawInput.Header.Kind := 1;
  GTestRawInput.Header.Size := SizeOf(TTestRawHeader) + SizeOf(TTestRawKeyboard);
  GTestRawInput.Keyboard.ExtraInformation := ULONG(VITTIX_SENDINPUT_TAG);
  PreviousRawTick := LastRawKeyboardTick;
  try
    NoteRawKeyboardInput(12345);
    DispatchRawInput(123, FakeReadRawInput);
    Assert.AreEqual(DWORD(12345), LastRawKeyboardTick,
      'our injected keyboard output must not count as physical activity');
  finally
    NoteRawKeyboardInput(PreviousRawTick);
  end;
end;

procedure TPassThroughResetTests.RawMousePacket_ClearsPendingWithoutRefreshingKeyboardLiveness;
var
  PreviousRawTick: DWORD;
begin
  GFakeVKChar := 'i';
  Assert.IsTrue(HandleKeyEvent(MakeKey($49, True)));
  Assert.AreEqual('I', gEngineState.PendingPrebase);
  GTestRawInput := Default(TTestRawInput);
  GTestRawInput.Header.Size := SizeOf(TTestRawHeader) + SizeOf(TTestRawMouse);
  GTestRawInput.Mouse.Buttons := $0001;  // RI_MOUSE_LEFT_BUTTON_DOWN
  PreviousRawTick := LastRawKeyboardTick;
  try
    NoteRawKeyboardInput(12345);
    DispatchRawInput(123, FakeReadRawInput);
    Assert.AreEqual('', gEngineState.PendingPrebase,
      'a real-format mouse packet must reach the click-reset policy');
    Assert.AreEqual(DWORD(12345), LastRawKeyboardTick,
      'mouse packets must not refresh keyboard liveness');
  finally
    NoteRawKeyboardInput(PreviousRawTick);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TPassThroughResetTests);

end.
