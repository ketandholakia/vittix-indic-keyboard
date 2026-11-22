unit Tests.Keyboard.WinStartup;

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  WinStartup;

type
  // Argument builders and startup transitions are tested without changing
  // Windows state. The OS executors still need manual UAC verification.
  [TestFixture]
  TWinStartupElevatedTests = class
  public
    [Test]
    procedure CreateArgs_QuoteAndFlags;
    [Test]
    procedure CreateArgs_PathWithSpaces_StaysQuoted;
    [Test]
    procedure DeleteArgs_Force;
  end;

  [TestFixture]
  TStartupTransitionTests = class
  private
    FDependencies: TStartupDependencies;
  public
    [Setup]
    procedure Setup;
    [Test]
    procedure CreateFailure_PreservesRunEntry;
    [Test]
    procedure DeleteFailure_DoesNotEnableRunEntry;
    [Test]
    procedure DeleteFailure_DoesNotDisableRunEntry;
    [Test]
    procedure CreateSuccess_RemovesRunAfterTaskCreated;
    [Test]
    procedure DeleteSuccess_EnablesRunAfterTaskRemoved;
    [Test]
    procedure DisableAll_RemovesTaskBeforeRunEntry;
  end;

implementation

var
  StartupRunEnabled, StartupTaskEnabled, StartupTaskSucceeds: Boolean;
  StartupActions: string;

procedure FakeEnableRun(const AppName, AppPath: string);
begin
  StartupActions := StartupActions + 'enable-run;';
  StartupRunEnabled := True;
end;

procedure FakeDisableRun(const AppName: string);
begin
  StartupActions := StartupActions + 'disable-run;';
  StartupRunEnabled := False;
end;

function FakeEnableElevated(const AppName, AppPath: string): Boolean;
begin
  StartupActions := StartupActions + 'create-task;';
  Result := StartupTaskSucceeds;
  if Result then
    StartupTaskEnabled := True;
end;

function FakeDisableElevated(const AppName: string): Boolean;
begin
  StartupActions := StartupActions + 'delete-task;';
  Result := StartupTaskSucceeds;
  if Result then
    StartupTaskEnabled := False;
end;

procedure TStartupTransitionTests.Setup;
begin
  StartupRunEnabled := False;
  StartupTaskEnabled := False;
  StartupTaskSucceeds := True;
  StartupActions := '';
  FDependencies.EnableRun := FakeEnableRun;
  FDependencies.DisableRun := FakeDisableRun;
  FDependencies.EnableElevated := FakeEnableElevated;
  FDependencies.DisableElevated := FakeDisableElevated;
end;

procedure TStartupTransitionTests.CreateFailure_PreservesRunEntry;
begin
  StartupRunEnabled := True;
  StartupTaskSucceeds := False;  // cancelled UAC / failed creation
  Assert.IsFalse(ApplyStartupSettings('Vittix', 'Vittix.exe', True, True,
    FDependencies));
  Assert.IsTrue(StartupRunEnabled, 'keep the previous startup mechanism');
  Assert.IsFalse(StartupTaskEnabled);
  Assert.AreEqual('create-task;', StartupActions,
    'failed creation must not touch the Run entry');
end;

procedure TStartupTransitionTests.DeleteFailure_DoesNotEnableRunEntry;
begin
  StartupTaskEnabled := True;
  StartupTaskSucceeds := False;
  Assert.IsFalse(ApplyStartupSettings('Vittix', 'Vittix.exe', True, False,
    FDependencies));
  Assert.IsTrue(StartupTaskEnabled);
  Assert.IsFalse(StartupRunEnabled, 'do not leave two startup mechanisms');
  Assert.AreEqual('delete-task;', StartupActions);
end;

procedure TStartupTransitionTests.DeleteFailure_DoesNotDisableRunEntry;
begin
  StartupTaskEnabled := True;
  StartupRunEnabled := True;
  StartupTaskSucceeds := False;
  Assert.IsFalse(ApplyStartupSettings('Vittix', 'Vittix.exe', False, False,
    FDependencies));
  Assert.IsTrue(StartupRunEnabled, 'failure must preserve even pre-existing mixed state');
  Assert.IsTrue(StartupTaskEnabled);
  Assert.AreEqual('delete-task;', StartupActions);
end;

procedure TStartupTransitionTests.CreateSuccess_RemovesRunAfterTaskCreated;
begin
  StartupRunEnabled := True;
  Assert.IsTrue(ApplyStartupSettings('Vittix', 'Vittix.exe', True, True,
    FDependencies));
  Assert.IsTrue(StartupTaskEnabled);
  Assert.IsFalse(StartupRunEnabled);
  Assert.AreEqual('create-task;disable-run;', StartupActions,
    'create the replacement before removing the working startup entry');
end;

procedure TStartupTransitionTests.DeleteSuccess_EnablesRunAfterTaskRemoved;
begin
  StartupTaskEnabled := True;
  Assert.IsTrue(ApplyStartupSettings('Vittix', 'Vittix.exe', True, False,
    FDependencies));
  Assert.IsFalse(StartupTaskEnabled);
  Assert.IsTrue(StartupRunEnabled);
  Assert.AreEqual('delete-task;enable-run;', StartupActions);
end;

procedure TStartupTransitionTests.DisableAll_RemovesTaskBeforeRunEntry;
begin
  StartupTaskEnabled := True;
  StartupRunEnabled := True;
  Assert.IsTrue(ApplyStartupSettings('Vittix', 'Vittix.exe', False, False,
    FDependencies));
  Assert.IsFalse(StartupTaskEnabled);
  Assert.IsFalse(StartupRunEnabled);
  Assert.AreEqual('delete-task;disable-run;', StartupActions);
end;

procedure TWinStartupElevatedTests.CreateArgs_QuoteAndFlags;
var
  Args: string;
begin
  Args := BuildSchtasksCreateArgs('Vittix Indic Keyboard', 'C:\Apps\Vittix\VittixIndicKeyboard.exe');
  Assert.IsTrue(Args.Contains('/Create'), 'must create');
  Assert.IsTrue(Args.Contains('/F'), 'must force-overwrite (idempotent re-apply)');
  Assert.IsTrue(Args.Contains('/TN "Vittix Indic Keyboard"'),
    'the task name must be quoted (it contains spaces)');
  Assert.IsTrue(Args.Contains('/SC ONLOGON'), 'logon trigger');
  Assert.IsTrue(Args.Contains('/RL HIGHEST'), 'the whole point: highest run level');
end;

procedure TWinStartupElevatedTests.CreateArgs_PathWithSpaces_StaysQuoted;
var
  Args: string;
begin
  Args := BuildSchtasksCreateArgs('V', 'C:\Program Files\Vittix\VittixIndicKeyboard.exe');
  // schtasks needs the inner quotes backslash-escaped inside the quoted /TR
  // value, or a path with spaces arrives truncated.
  Assert.IsTrue(Args.Contains('/TR "\"C:\Program Files\Vittix\VittixIndicKeyboard.exe\""'),
    'the /TR value must be a quoted string containing the escaped, quoted '
    + 'exe path');
end;

procedure TWinStartupElevatedTests.DeleteArgs_Force;
begin
  Assert.AreEqual('/Delete /F /TN "Vittix Indic Keyboard"',
    BuildSchtasksDeleteArgs('Vittix Indic Keyboard'),
    'delete must force (no interactive confirmation can hang the apply)');
end;

initialization
  TDUnitX.RegisterTestFixture(TWinStartupElevatedTests);
  TDUnitX.RegisterTestFixture(TStartupTransitionTests);

end.
