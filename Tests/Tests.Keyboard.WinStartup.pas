unit Tests.Keyboard.WinStartup;

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  WinStartup;

type
  // Item 4: the "Start elevated" option shells out to schtasks.exe. Only
  // the ARGUMENT BUILDERS are unit-tested - they are pure strings, and the
  // exact quoting is what breaks silently (an unquoted path with spaces
  // becomes a broken /TR). The executors (EnableStartupElevated /
  // DisableStartupElevated) run real schtasks with UAC prompts and are
  // manual-verification material (docs/ELEVATED_APPS.md); the Run-key
  // helpers write real registry state and stay untested for the same
  // reason (working rule #4: no real system mutation from tests).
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

implementation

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

end.
