unit SetupLogic;

{ Decisions behind the first-run setup window: when to show it, which apps to
  offer, and how the choice changes the allowed list. }

interface

type
  TSetupApp = record
    Title: string;    // what the user sees
    ExeName: string;  // what goes on the allowed list
  end;

  TIsAppInstalled = function(const AExeName: string): Boolean;

function NeedsFirstRunSetup(ACompleted: Boolean;
  const AAllowedText, ATargetProcess: string): Boolean;

// Known apps that are allowed, installed or running, then anything else that
// is allowed or running. AIsInstalled is a parameter so tests need no registry.
function BuildSetupAppList(const AAllowedText: string;
  const ARunning: TArray<string>;
  AIsInstalled: TIsAppInstalled): TArray<TSetupApp>;

// The new allowed list: entries the window did not show are kept, shown
// entries are kept only if checked. One name per line.
function MergeAllowedApps(const ACurrentText: string;
  const AListed, AChecked: TArray<string>): string;

// Production lookups.
function IsAppInstalled(const AExeName: string): Boolean;
function RunningWindowApps: TArray<string>;

implementation

uses
  Winapi.Windows,
  System.SysUtils,
  System.Win.Registry,
  System.Generics.Collections;

const
  KNOWN_APPS: array[0..11] of array[0..1] of string = (
    ('Microsoft Word', 'winword.exe'),
    ('Microsoft Excel', 'excel.exe'),
    ('Microsoft PowerPoint', 'powerpnt.exe'),
    ('Microsoft Outlook', 'outlook.exe'),
    ('Notepad', 'notepad.exe'),
    ('CorelDRW', 'CorelDRW.exe'),
    ('Adobe Photoshop', 'Photoshop.exe'),
    ('Adobe InDesign', 'InDesign.exe'),
    ('Adobe Illustrator', 'Illustrator.exe'),
    ('Google Chrome', 'chrome.exe'),
    ('Microsoft Edge', 'msedge.exe'),
    ('Mozilla Firefox', 'firefox.exe'));

  // Own windows of the shell; offering them would only confuse.
  SHELL_APPS: array[0..5] of string = (
    'explorer.exe', 'applicationframehost.exe', 'textinputhost.exe',
    'systemsettings.exe', 'searchhost.exe', 'shellexperiencehost.exe');

function SplitApps(const AText: string): TArray<string>;
var
  Raw: string;
begin
  Result := nil;
  for Raw in AText.Split([',', ';', #13, #10]) do
    if Trim(Raw) <> '' then
      Result := Result + [Trim(Raw)];
end;

function IndexOfName(const ANames: TArray<string>; const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(ANames) do
    if SameText(ANames[I], AName) then
      Exit(I);
  Result := -1;
end;

function NeedsFirstRunSetup(ACompleted: Boolean;
  const AAllowedText, ATargetProcess: string): Boolean;
begin
  Result := (not ACompleted) and (Length(SplitApps(AAllowedText)) = 0) and
    (Trim(ATargetProcess) = '');
end;

function BuildSetupAppList(const AAllowedText: string;
  const ARunning: TArray<string>;
  AIsInstalled: TIsAppInstalled): TArray<TSetupApp>;
var
  Allowed, Used: TArray<string>;
  I: Integer;
  Name: string;

  procedure Add(const ATitle, AExeName: string);
  var
    App: TSetupApp;
  begin
    if IndexOfName(Used, AExeName) >= 0 then
      Exit;
    Used := Used + [AExeName];
    App.Title := ATitle;
    App.ExeName := AExeName;
    Result := Result + [App];
  end;

begin
  Result := nil;
  Used := nil;
  Allowed := SplitApps(AAllowedText);

  for I := Low(KNOWN_APPS) to High(KNOWN_APPS) do
  begin
    Name := KNOWN_APPS[I][1];
    if (IndexOfName(Allowed, Name) >= 0) or (IndexOfName(ARunning, Name) >= 0)
      or AIsInstalled(Name) then
      Add(KNOWN_APPS[I][0], Name);
  end;

  for Name in Allowed do
    Add(Name, Name);

  for Name in ARunning do
  begin
    I := High(SHELL_APPS);
    while (I >= 0) and not SameText(SHELL_APPS[I], Name) do
      Dec(I);
    if (I < 0) and not SameText(Name, ExtractFileName(ParamStr(0))) then
      Add(Name, Name);
  end;
end;

function MergeAllowedApps(const ACurrentText: string;
  const AListed, AChecked: TArray<string>): string;
var
  Kept: TArray<string>;
  Name: string;
begin
  Kept := nil;
  for Name in SplitApps(ACurrentText) do
    if (IndexOfName(AListed, Name) < 0) and (IndexOfName(Kept, Name) < 0) then
      Kept := Kept + [Name];
  for Name in AChecked do
    if IndexOfName(Kept, Name) < 0 then
      Kept := Kept + [Name];
  Result := string.Join(sLineBreak, Kept);
end;

function IsAppInstalled(const AExeName: string): Boolean;
const
  APP_PATHS = 'SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\';
var
  Registry: TRegistry;

  function ExistsUnder(ARoot: HKEY): Boolean;
  begin
    Registry.RootKey := ARoot;
    Result := Registry.KeyExists(APP_PATHS + AExeName);
  end;

begin
  Registry := TRegistry.Create(KEY_READ);
  try
    Result := ExistsUnder(HKEY_CURRENT_USER) or ExistsUnder(HKEY_LOCAL_MACHINE);
  finally
    Registry.Free;
  end;
end;

// Not declared by Winapi.Windows.
function QueryFullProcessImageName(hProcess: THandle; dwFlags: DWORD;
  lpExeName: PWideChar; var lpdwSize: DWORD): BOOL; stdcall;
  external kernel32 name 'QueryFullProcessImageNameW';

function ProcessFileName(APid: DWORD): string;
const
  PROCESS_QUERY_LIMITED_INFORMATION = $1000;
var
  Handle: THandle;
  Buffer: array[0..1023] of Char;
  Size: DWORD;
begin
  Result := '';
  Handle := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, APid);
  if Handle = 0 then
    Exit;
  try
    Size := Length(Buffer);
    if QueryFullProcessImageName(Handle, 0, Buffer, Size) then
      Result := ExtractFileName(string(Buffer));
  finally
    CloseHandle(Handle);
  end;
end;

function CollectWindowApp(AWnd: HWND; AList: LPARAM): BOOL; stdcall;
var
  Pid: DWORD;
  Name: string;
begin
  Result := True;
  // Top-level windows a user would recognise: visible, titled, unowned.
  if (not IsWindowVisible(AWnd)) or (GetWindowTextLength(AWnd) = 0) or
     (GetWindow(AWnd, GW_OWNER) <> 0) or
     ((GetWindowLong(AWnd, GWL_EXSTYLE) and WS_EX_TOOLWINDOW) <> 0) then
    Exit;
  Pid := 0;
  GetWindowThreadProcessId(AWnd, Pid);
  Name := ProcessFileName(Pid);
  if (Name <> '') and (TList<string>(AList).IndexOf(Name) < 0) then
    TList<string>(AList).Add(Name);
end;

function RunningWindowApps: TArray<string>;
var
  List: TList<string>;
begin
  List := TList<string>.Create;
  try
    EnumWindows(@CollectWindowApp, LPARAM(List));
    List.Sort;
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

end.
