unit Tests.Keyboard.InjectionLatch;

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  SendInputHelper,
  InjectionLatch,
  Winapi.Windows;

type
  // Item 3 regression coverage: the injection-latch notification must be
  // MARSHALLED out of the LL keyboard hook callback. SendInputHelper invokes
  // the status callback synchronously inside the hook, so the tray-side
  // reaction has to be "record a Boolean and PostMessage" - the logging,
  // balloon and tray-icon work belongs to the message handler. The
  // marshaller here is that contract, pinned with a fake post:
  //   - exactly one post per healthy<->blocked episode (never per failing
  //     keystroke, never per duplicate callback);
  //   - the state is committed BEFORE the post fires (a reader inside the
  //     post sees the new state), mirroring SendInputHelper's ordering;
  //   - the callback path has no other observable effect (the post IS the
  //     only thing it does - that is the "no UI work inside the callback"
  //     guarantee, made testable).
  // The end-to-end test drives the REAL SendInputHelper latch through a
  // failing fake SendInput (M1.2 seam); no real input is ever sent.
  [TestFixture]
  TInjectionLatchTests = class
  strict private
    FPostCount: Integer;
    FPostedHealthy: TStringList;
    FBlockedInsidePost: TStringList;
    FMarshaller: TInjectionLatchMarshaller;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure TripAndReArm_PostExactlyOncePerEpisode;
    [Test]
    procedure DuplicateTripAndDuplicateReArm_AreNotPosted;
    [Test]
    procedure StateIsCommittedBeforeThePost;
    [Test]
    procedure RealLatchTripThroughSendInput_PostsOncePerTrip;
  end;

implementation

var
  GFakeSendReturn: UINT;

function FakeSendInput(cInputs: UINT; pInputs: PInput;
  cbSize: Integer): UINT; stdcall;
begin
  Result := GFakeSendReturn;
end;

procedure TInjectionLatchTests.Setup;
begin
  FPostCount := 0;
  FPostedHealthy := TStringList.Create;
  FBlockedInsidePost := TStringList.Create;

  FMarshaller := TInjectionLatchMarshaller.Create(
    procedure(AHealthy: Boolean)
    begin
      // The fake post: records what crossed the boundary. It also snapshots
      // the marshaller state AS SEEN FROM INSIDE the post, which pins the
      // commit-before-notify ordering. It deliberately does nothing else -
      // if StatusChanged performed any additional work, the once-per-episode
      // and ordering assertions below would be the wrong place to hide it.
      Inc(FPostCount);
      if AHealthy then
        FPostedHealthy.Add('1')
      else
        FPostedHealthy.Add('0');
      FBlockedInsidePost.Add(BoolToStr(FMarshaller.Blocked, True));
    end);
end;

procedure TInjectionLatchTests.TearDown;
begin
  SetInjectionStatusCallback(nil);
  SetSendInputHook(nil);
  ResetInjectionStatus;
  FreeAndNil(FMarshaller);
  FreeAndNil(FPostedHealthy);
  FreeAndNil(FBlockedInsidePost);
end;

procedure TInjectionLatchTests.TripAndReArm_PostExactlyOncePerEpisode;
begin
  FMarshaller.StatusChanged(False);   // latch trip
  FMarshaller.StatusChanged(True);    // re-arm (new episode)
  FMarshaller.StatusChanged(False);   // next trip (new episode)

  Assert.AreEqual(3, FPostCount, 'one post per healthy<->blocked transition');
  Assert.AreEqual('0,1,0', FPostedHealthy.CommaText,
    'posts must carry the state: trip, re-arm, trip');
end;

procedure TInjectionLatchTests.DuplicateTripAndDuplicateReArm_AreNotPosted;
begin
  FMarshaller.StatusChanged(True);    // healthy before any trip: no post
  FMarshaller.StatusChanged(False);   // trip
  FMarshaller.StatusChanged(False);   // duplicate trip: same episode
  FMarshaller.StatusChanged(False);
  FMarshaller.StatusChanged(True);    // re-arm
  FMarshaller.StatusChanged(True);    // duplicate re-arm: no post

  Assert.AreEqual(2, FPostCount,
    'duplicates within an episode must not cross the boundary');
  Assert.IsTrue(FMarshaller.Blocked = False,
    'the marshaller ends healthy after the re-arm');
end;

procedure TInjectionLatchTests.StateIsCommittedBeforeThePost;
begin
  FMarshaller.StatusChanged(False);
  FMarshaller.StatusChanged(True);

  Assert.AreEqual('True,False', FBlockedInsidePost.CommaText,
    'inside the post, Blocked must already hold the NEW state '
    + '(commit before notify)');
end;

// End-to-end through the real M1.2 latch: a failing fake SendInput trips
// SendInputHelper's latch, whose status callback is the marshaller - exactly
// the production wiring of frmTray, minus the PostMessage. Repeated failing
// batches stay inside one episode; the explicit reset opens the next one.
procedure TInjectionLatchTests.RealLatchTripThroughSendInput_PostsOncePerTrip;
begin
  SetSendInputHook(FakeSendInput);
  SetInjectionStatusCallback(FMarshaller.StatusChanged);
  try
    GFakeSendReturn := 0;             // SendInput accepts nothing
    SendUnicodeText('A');
    Assert.IsFalse(InjectionOK, 'precondition: the latch is tripped');
    SendUnicodeText('B');             // still failing, same episode
    SendUnicodeText('C');
    Assert.AreEqual(1, FPostCount,
      'exactly one post per latch trip, never per failing keystroke');
    Assert.AreEqual('0', FPostedHealthy.CommaText);

    ResetInjectionStatus;             // re-arm: the healthy post
    Assert.AreEqual(2, FPostCount);
    Assert.AreEqual('0,1', FPostedHealthy.CommaText);

    GFakeSendReturn := 2;             // fully accepted: no state change
    SendUnicodeText('D');
    Assert.AreEqual(2, FPostCount,
      'a successful SendInput must not post anything');
  finally
    SetInjectionStatusCallback(nil);
    SetSendInputHook(nil);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TInjectionLatchTests);

end.
