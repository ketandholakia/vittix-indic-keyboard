unit InjectionLatch;

interface

uses
  System.SysUtils;

type
  // Item 3: the "post" half of the marshalling. Production is a PostMessage
  // to the tray window; tests install a counter. Must be safe to call from
  // the LL keyboard hook callback context: no logging, no UI, no
  // cross-process calls.
  TInjectionLatchPost = reference to procedure(AHealthy: Boolean);

  // Item 3: marshals injection-latch transitions off the LL keyboard hook
  // callback. SendInputHelper.MarkInjectionFailure invokes the status
  // callback synchronously INSIDE that callback, so the tray's reaction
  // (file logging, balloon + tray icon update - a cross-process
  // Shell_NotifyIcon round-trip) must not happen there. StatusChanged - the
  // only entry point called from the callback context - performs exactly
  // two things: a Boolean store and the injected post. The UI work happens
  // in whatever message handler the post wakes up.
  //
  // Once-per-episode semantics are guaranteed twice: SendInputHelper fires
  // the callback on healthy<->blocked transitions only, and StatusChanged
  // independently guards on its own state, so a misbehaving source cannot
  // spam posts.
  TInjectionLatchMarshaller = class
  private
    FBlocked: Boolean;
    FPost: TInjectionLatchPost;
  public
    constructor Create(APost: TInjectionLatchPost);

    // Callback-context path: Boolean store + post, nothing else.
    procedure StatusChanged(AHealthy: Boolean);

    // The marshalled blocked state. Committing it BEFORE the post mirrors
    // SendInputHelper's own state-before-notify ordering: a reader inside
    // the post already observes the new state.
    property Blocked: Boolean read FBlocked;
  end;

implementation

constructor TInjectionLatchMarshaller.Create(APost: TInjectionLatchPost);
begin
  inherited Create;
  FPost := APost;
end;

procedure TInjectionLatchMarshaller.StatusChanged(AHealthy: Boolean);
begin
  if AHealthy then
  begin
    if not FBlocked then
      Exit;   // healthy all along: nothing to marshal
    FBlocked := False;
  end
  else
  begin
    if FBlocked then
      Exit;   // duplicate trip within one episode: already marshalled
    FBlocked := True;
  end;
  FPost(AHealthy);
end;

end.
