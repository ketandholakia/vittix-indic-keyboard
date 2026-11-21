unit WinStartup;

interface

uses
  System.SysUtils,
  Winapi.Windows,
  Winapi.ShellAPI,
  System.Win.Registry;   // fully qualified: the console test host resolves no unit scopes

{ --------------------------------------------------
  Windows Startup helper
-------------------------------------------------- }

procedure EnableStartup(const AppName, AppPath: string);
procedure DisableStartup(const AppName: string);
function IsStartupEnabled(const AppName: string): Boolean;

{ --------------------------------------------------
  Item 4: elevated autostart ("Start elevated", default off).

  A Run-key entry starts the app unelevated, and an unelevated low-level
  hook is not called for elevated windows - so typing in elevated apps needs
  the app itself elevated. The option registers a logon scheduled task at
  /RL HIGHEST instead of the Run key. Trade-offs (UAC, security) are in
  docs/ELEVATED_APPS.md. The argument builders are pure and unit-tested;
  the executors shell out to schtasks.exe.
-------------------------------------------------- }

// The exact /Create arguments EnableStartupElevated passes to schtasks.exe
// (quoted task name and app path, logon trigger, highest privileges, force
// overwrite so re-applying settings is idempotent).
function BuildSchtasksCreateArgs(const ATaskName, AAppPath: string): string;
// The exact /Delete arguments (force, so a missing confirmation cannot hang).
function BuildSchtasksDeleteArgs(const ATaskName: string): string;

// Registers (or replaces) the elevated logon task. Creating a /RL HIGHEST
// task requires administrator rights, so schtasks runs with the 'runas'
// verb: the user sees ONE UAC prompt per apply. True only when schtasks
// completed with exit code 0.
function EnableStartupElevated(const AppName, AppPath: string): Boolean;
// Removes the elevated logon task (query first, so a never-registered task
// is a quiet success, and deleting a /RL HIGHEST task elevates via UAC).
// True when the task is gone.
function DisableStartupElevated(const AppName: string): Boolean;
// Whether the elevated logon task exists (plain query, no elevation).
function IsStartupElevatedEnabled(const AppName: string): Boolean;

implementation

const
  RUN_KEY = '\Software\Microsoft\Windows\CurrentVersion\Run';
  SCHTASKS_EXE = 'schtasks.exe';
  // A UAC prompt can wait for the user; 60 s is generous without hanging
  // the settings apply forever on an abandoned prompt.
  SCHTASKS_WAIT_MS = 60000;

function BuildSchtasksCreateArgs(const ATaskName, AAppPath: string): string;
begin
  Result := Format('/Create /F /TN "%s" /TR "\"%s\"" /SC ONLOGON /RL HIGHEST',
    [ATaskName, AAppPath]);
end;

function BuildSchtasksDeleteArgs(const ATaskName: string): string;
begin
  Result := Format('/Delete /F /TN "%s"', [ATaskName]);
end;

{ Run schtasks.exe with the given arguments and report whether it exited 0.
  AElevated = True uses the 'runas' verb (one UAC prompt); otherwise the
  process runs hidden at the caller's integrity level. Fail-open return:
  any launch or wait failure is False, never an exception. }
function RunSchtasks(const AArgs: string; AElevated: Boolean): Boolean;
var
  Sei: TShellExecuteInfo;
  WaitResult: DWORD;
  ExitCode: DWORD;
begin
  Result := False;
  FillChar(Sei, SizeOf(Sei), 0);
  Sei.cbSize := SizeOf(Sei);
  Sei.fMask := SEE_MASK_NOCLOSEPROCESS;
  Sei.Wnd := 0;
  if AElevated then
    Sei.lpVerb := 'runas';
  Sei.lpFile := SCHTASKS_EXE;
  Sei.lpParameters := PChar(AArgs);
  Sei.nShow := SW_HIDE;
  if not ShellExecuteEx(@Sei) then
    Exit;
  if Sei.hProcess = 0 then
    Exit;
  try
    WaitResult := WaitForSingleObject(Sei.hProcess, SCHTASKS_WAIT_MS);
    if WaitResult <> WAIT_OBJECT_0 then
      Exit;   // timeout / failure: treat as not applied
    if not GetExitCodeProcess(Sei.hProcess, ExitCode) then
      Exit;
    Result := ExitCode = 0;
  finally
    CloseHandle(Sei.hProcess);
  end;
end;

function EnableStartupElevated(const AppName, AppPath: string): Boolean;
begin
  Result := RunSchtasks(BuildSchtasksCreateArgs(AppName, AppPath), True);
end;

function IsStartupElevatedEnabled(const AppName: string): Boolean;
begin
  // /Query on a missing task exits non-zero, so exit code 0 == exists.
  Result := RunSchtasks(Format('/Query /TN "%s"', [AppName]), False);
end;

function DisableStartupElevated(const AppName: string): Boolean;
begin
  if not IsStartupElevatedEnabled(AppName) then
    Exit(True);   // nothing registered: already gone, quiet success
  Result := RunSchtasks(BuildSchtasksDeleteArgs(AppName), True);
end;

{ --------------------------------------------------
  Enable app at startup (HKCU)
-------------------------------------------------- }

procedure EnableStartup(const AppName, AppPath: string);
var
  Reg: TRegistry;
begin
  Reg := TRegistry.Create(KEY_WRITE);
  try
    Reg.RootKey := HKEY_CURRENT_USER;

    if Reg.OpenKey(RUN_KEY, True) then
      Reg.WriteString(AppName, '"' + AppPath + '"');
  finally
    Reg.Free;
  end;
end;

{ --------------------------------------------------
  Disable app at startup
-------------------------------------------------- }

procedure DisableStartup(const AppName: string);
var
  Reg: TRegistry;
begin
  Reg := TRegistry.Create(KEY_WRITE);
  try
    Reg.RootKey := HKEY_CURRENT_USER;

    if Reg.OpenKey(RUN_KEY, False) then
      if Reg.ValueExists(AppName) then
        Reg.DeleteValue(AppName);
  finally
    Reg.Free;
  end;
end;

{ --------------------------------------------------
  Check startup status
-------------------------------------------------- }

function IsStartupEnabled(const AppName: string): Boolean;
var
  Reg: TRegistry;
begin
  Result := False;

  Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;

    if Reg.OpenKey(RUN_KEY, False) then
      Result := Reg.ValueExists(AppName);
  finally
    Reg.Free;
  end;
end;

end.

