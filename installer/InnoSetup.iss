[Setup]
; Item (housekeeping): ONE source of truth for the version - the built exe's
; version resource (Keyboard/VittixIndicKeyboard.dproj). Building the exe
; first is required; compiling the installer without the binaries is an
; intentional preprocessor error instead of a stale hardcoded version.
#define AppVersion GetVersionNumbersString("..\\build\\Win32\\VittixIndicKeyboard.exe")
AppId={{5E5D1E1B-9430-4C3D-B91F-77EF1F7A5074}
AppName=Vittix Indic Keyboard
AppVersion={#AppVersion}
AppPublisher=Vittix
; Explicit: this is a machine install into Program Files and needs admin.
PrivilegesRequired=admin
; Item (mutex): matches the app's single-instance mutex (Local\ scope, per
; session - see Keyboard/VittixIndicKeyboard.dpr). Setup refuses to run while
; an instance is running, instead of leaving the exe locked.
AppMutex=VittixIndicKeyboardInstance
DefaultDirName={commonpf}\Vittix Indic Keyboard
DefaultGroupName=Vittix Indic Keyboard
AllowNoIcons=yes
LicenseFile=..\LICENSE.txt
OutputDir=..\build
; File name carries MAJOR.MINOR.PATCH (the fourth version field is dropped).
OutputBaseFilename=VittixIndicKeyboardSetup-{#Copy(AppVersion, 1, RPos(".", AppVersion) - 1)}
Compression=lzma
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64os

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\build\Win32\VittixIndicKeyboard.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\build\Win32\VittixIndicEditor.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\layouts\*"; DestDir: "{app}\layouts"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\docs\*"; DestDir: "{app}\docs"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\README.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\Vittix Indic Keyboard"; Filename: "{app}\VittixIndicKeyboard.exe"
Name: "{group}\Vittix Layout Editor"; Filename: "{app}\VittixIndicEditor.exe"
Name: "{group}\{cm:UninstallProgram,Vittix Indic Keyboard}"; Filename: "{uninstallexe}"
Name: "{commondesktop}\Vittix Indic Keyboard"; Filename: "{app}\VittixIndicKeyboard.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\VittixIndicKeyboard.exe"; Description: "{cm:LaunchProgram,Vittix Indic Keyboard}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\schtasks.exe"; Parameters: "/Delete /F /TN ""Vittix Indic Keyboard"""; Flags: runhidden; RunOnceId: "RemoveElevatedStartup"
Filename: "{cmd}"; Parameters: "/C taskkill /F /IM VittixIndicKeyboard.exe"; Flags: runhidden; RunOnceId: "StopKeyboard"
Filename: "{cmd}"; Parameters: "/C taskkill /F /IM VittixIndicEditor.exe"; Flags: runhidden; RunOnceId: "StopEditor"

[Code]
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Users: TArrayOfString;
  I: Integer;
  Key, Command, Expected: String;
begin
  if CurUninstallStep <> usUninstall then
    Exit;
  { Inspect loaded user hives: uninstall may run with a different admin account.
    Remove only entries pointing at this installation; preserve other paths. }
  Expected := '"' + ExpandConstant('{app}\VittixIndicKeyboard.exe') + '"';
  if RegGetSubkeyNames(HKU, '', Users) then
    for I := 0 to GetArrayLength(Users) - 1 do
    begin
      Key := Users[I] + '\Software\Microsoft\Windows\CurrentVersion\Run';
      if RegQueryStringValue(HKU, Key, 'Vittix Indic Keyboard', Command) then
        if CompareText(Command, Expected) = 0 then
          if not RegDeleteValue(HKU, Key, 'Vittix Indic Keyboard') then
            Log('Could not remove startup entry: ' + Key);
    end;
end;
