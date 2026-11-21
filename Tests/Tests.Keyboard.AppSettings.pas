unit Tests.Keyboard.AppSettings;

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.IniFiles,
  System.IOUtils,
  Winapi.Windows,
  AppSettings;

type
  // M2.3 regression coverage: settings path injection. Every test constructs
  // TAppSettings against its own isolated temporary directory, so no settings
  // operation can reach the real user profile. Construction is proven
  // side-effect-free and distinct from explicit persistence (Save /
  // SaveDefaultLayoutID), and the normal settings lifecycle is verified
  // end-to-end through the injected path.
  [TestFixture]
  TAppSettingsTests = class
  strict private
    FDir: string;
    FIniPath: string;
    FSettings: TAppSettings;
    function NewSettings: TAppSettings;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure Create_WithTempPath_PerformsNoWrite;
    [Test]
    procedure Save_WritesInjectedPath;
    [Test]
    procedure SaveDefaultLayoutID_PersistsToInjectedPath;
    [Test]
    procedure RoundTrip_SecondInstanceReadsSavedValues;
    [Test]
    procedure FreshTempLocation_YieldsDocumentedDefaults;
    [Test]
    procedure LegacyActionHotkeyKey_IsIgnoredAndKept;
    [Test]
    procedure SavedProcessValues_AreKeptAcrossUpgrade;
    [Test]
    procedure ParseHotkey_UnmodifiedKey_RemainsRejected;
  end;

  // Review fix (issue 6) follow-up: the resolution CORE moved to the shared
  // LayoutsPathResolver unit and its tests to Tests.Shared.LayoutsPathResolver.
  // What remains here is the keyboard-side one-argument wrapper: it derives
  // the app-data root from the SettingsPathProvider seam, so a test host gets
  // everything inside its sandbox.
  [TestFixture]
  TLayoutsPathResolutionTests = class
  strict private
    FDir: string;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    procedure ProviderOwnedAppDataRoot_IsUsed;
  end;

implementation

uses
  SettingsPathProvider;

var
  // Sandbox for the provider-seam test; TSettingsPathProvider is a plain
  // function type, so the fake needs a unit-level variable to capture it.
  GProviderSandbox: string = '';

function FakeProviderSettingsIni(out ALegacyPath: string): string;
begin
  ALegacyPath := '';
  Result := TPath.Combine(GProviderSandbox, 'settings.ini');
end;

procedure TAppSettingsTests.Setup;
begin
  FDir := TPath.Combine(TPath.GetTempPath,
    'VittixSettingsTests_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FDir);
  FIniPath := TPath.Combine(FDir, 'settings.ini');
  FSettings := nil;
end;

procedure TAppSettingsTests.TearDown;
begin
  FreeAndNil(FSettings);
  try
    if TDirectory.Exists(FDir) then
      TDirectory.Delete(FDir, True);
  except
    // Best-effort cleanup: never fail the suite over a locked temp file.
  end;
  FDir := '';
  FIniPath := '';
end;

function TAppSettingsTests.NewSettings: TAppSettings;
begin
  Result := TAppSettings.Create(FIniPath);
end;

procedure TAppSettingsTests.Create_WithTempPath_PerformsNoWrite;
begin
  FSettings := NewSettings;

  Assert.AreEqual(FIniPath, FSettings.IniPath,
    'the injected path must be used verbatim');
  Assert.IsFalse(TFile.Exists(FIniPath),
    'construction must not create the settings file');
  Assert.AreEqual(0, Length(TDirectory.GetFiles(FDir)),
    'construction must not write anything into the injected location');
end;

procedure TAppSettingsTests.Save_WritesInjectedPath;
var
  Ini: TIniFile;
begin
  FSettings := NewSettings;
  FSettings.EnableKeyboard := False;
  FSettings.TargetProcessName := 'TestApp.exe';
  FSettings.AllowedProcessesText := 'App1.exe, App2.exe';
  FSettings.PreviewFontSize := 20;

  FSettings.Save;   // explicit persistence

  Assert.IsTrue(TFile.Exists(FIniPath), 'explicit Save must create the INI');
  Ini := TIniFile.Create(FIniPath);
  try
    Assert.IsFalse(Ini.ReadBool('General', 'EnableKeyboard', True));
    Assert.AreEqual('TestApp.exe', Ini.ReadString('General', 'TargetProcessName', ''));
    Assert.AreEqual('App1.exe, App2.exe',
      Ini.ReadString('General', 'AllowedProcesses', ''));
    Assert.AreEqual(20, Ini.ReadInteger('Font', 'PreviewSize', 0));
  finally
    Ini.Free;
  end;
end;

procedure TAppSettingsTests.SaveDefaultLayoutID_PersistsToInjectedPath;
var
  Ini: TIniFile;
begin
  FSettings := NewSettings;

  FSettings.SaveDefaultLayoutID('custom_layout_1');   // explicit persistence

  Assert.IsTrue(TFile.Exists(FIniPath));
  Ini := TIniFile.Create(FIniPath);
  try
    Assert.AreEqual('custom_layout_1', Ini.ReadString('Layouts', 'DefaultLayout', ''));
  finally
    Ini.Free;
  end;
end;

procedure TAppSettingsTests.RoundTrip_SecondInstanceReadsSavedValues;
var
  Second: TAppSettings;
begin
  FSettings := NewSettings;
  FSettings.EnableKeyboard := False;
  FSettings.IgnoreInjectedInput := False;
  FSettings.StartElevated := True;
  FSettings.TargetProcessName := 'TestApp.exe';
  FSettings.AllowedProcessesText := 'App1.exe, App2.exe';
  FSettings.ToggleHotkeyText := 'Ctrl+Shift+F12';
  FSettings.CycleHotkeyText := 'Ctrl+Alt+L';
  FSettings.FallbackFont := 'Arial';
  FSettings.PreviewFontSize := 22;
  FSettings.Save;
  FreeAndNil(FSettings);

  Second := TAppSettings.Create(FIniPath);
  try
    Second.Load;
    Assert.IsFalse(Second.EnableKeyboard);
    Assert.IsFalse(Second.IgnoreInjectedInput,
      'QW3: the injected-input preference must persist');
    Assert.IsTrue(Second.StartElevated,
      'item 4: the elevated-autostart preference must persist');
    Assert.AreEqual('TestApp.exe', Second.TargetProcessName);
    Assert.AreEqual('App1.exe, App2.exe', Second.AllowedProcessesText);
    Assert.AreEqual('Ctrl+Shift+F12', Second.ToggleHotkeyText);
    Assert.AreEqual('Ctrl+Alt+L', Second.CycleHotkeyText,
      'C.2: the layout-cycle hotkey must persist');
    Assert.AreEqual('Arial', Second.FallbackFont);
    Assert.AreEqual(22, Second.PreviewFontSize);
  finally
    Second.Free;
  end;
end;

procedure TAppSettingsTests.FreshTempLocation_YieldsDocumentedDefaults;
begin
  FSettings := NewSettings;
  Assert.IsFalse(TFile.Exists(FIniPath));

  FSettings.Load;

  Assert.IsTrue(FSettings.EnableKeyboard);
  Assert.IsFalse(FSettings.StartWithWindows);
  Assert.IsFalse(FSettings.StartElevated,
    'item 4: elevated autostart must be opt-in (default off)');
  Assert.IsTrue(FSettings.IgnoreInjectedInput,
    'QW3: default must preserve the hook behavior of ignoring injected input');
  // Item 8d: neutral defaults - a fresh install points at NO app (fail
  // closed) instead of shipping a hardcoded CorelDRW.exe target.
  Assert.AreEqual('', FSettings.TargetProcessName);
  Assert.AreEqual('', FSettings.AllowedProcessesText);
  Assert.AreEqual('Ctrl+Alt+K', FSettings.ToggleHotkeyText);
  // Item 8c: the action hotkey no longer exists as a setting.
  Assert.AreEqual('', FSettings.CycleHotkeyText,
    'C.2: the layout-cycle hotkey defaults to disabled (no surprise global binding)');
  Assert.AreEqual('', FSettings.DefaultLayoutID);
  Assert.AreEqual('Segoe UI', FSettings.FallbackFont);
  Assert.AreEqual(16, FSettings.PreviewFontSize);
  Assert.IsFalse(TFile.Exists(FIniPath), 'Load must remain read-only');
end;

// Item 8c (INI backward compatibility): an older settings.ini carrying the
// removed [Hotkey] Action key loads fine; the value is ignored, never
// deleted, and not rewritten.
procedure TAppSettingsTests.LegacyActionHotkeyKey_IsIgnoredAndKept;
var
  Ini: TIniFile;
begin
  // Write a legacy-shaped INI by hand (the current Save no longer writes it).
  FSettings := NewSettings;
  FSettings.ToggleHotkeyText := 'Ctrl+Alt+K';
  FSettings.CycleHotkeyText := '';
  FSettings.Save;
  FreeAndNil(FSettings);
  Ini := TIniFile.Create(FIniPath);
  try
    Ini.WriteString('Hotkey', 'Action', 'Ctrl+Alt+Z');
  finally
    Ini.Free;
  end;

  FSettings := TAppSettings.Create(FIniPath);
  FSettings.Load;
  FreeAndNil(FSettings);

  Assert.IsTrue(TFile.Exists(FIniPath));
  Ini := TIniFile.Create(FIniPath);
  try
    Assert.AreEqual('Ctrl+Alt+Z', Ini.ReadString('Hotkey', 'Action', ''),
      'the legacy key must be kept on disk (ignored, not deleted)');
  finally
    Ini.Free;
  end;
end;

// Item 8d (existing users keep their saved values): an INI with a stored
// process list loads it as-is; the new empty defaults only apply when the
// keys are absent.
procedure TAppSettingsTests.SavedProcessValues_AreKeptAcrossUpgrade;
var
  Second: TAppSettings;
begin
  FSettings := NewSettings;
  FSettings.TargetProcessName := 'CorelDRW.exe';
  FSettings.AllowedProcessesText := 'CorelDRW.exe, notepad.exe';
  FSettings.Save;
  FreeAndNil(FSettings);

  Second := TAppSettings.Create(FIniPath);
  try
    Second.Load;
    Assert.AreEqual('CorelDRW.exe', Second.TargetProcessName,
      'a saved target process must survive the neutral-defaults change');
    Assert.AreEqual('CorelDRW.exe, notepad.exe', Second.AllowedProcessesText,
      'a saved allowed list must survive the neutral-defaults change');
  finally
    Second.Free;
  end;
end;

procedure TAppSettingsTests.ParseHotkey_UnmodifiedKey_RemainsRejected;
var
  Modifiers: UINT;
  VirtualKey: UINT;
begin
  FSettings := NewSettings;

  // M1.1: an unmodified hotkey must be rejected (would steal the key).
  Assert.IsFalse(FSettings.ParseHotkey('K', Modifiers, VirtualKey),
    'an unmodified hotkey must remain rejected');
  // M1.1: a malformed token must not silently bind to anything.
  Assert.IsFalse(FSettings.ParseHotkey('Ctrl+Foo', Modifiers, VirtualKey),
    'a malformed main-key token must be rejected');
  // A valid modified hotkey must still be accepted.
  Assert.IsTrue(FSettings.ParseHotkey('Ctrl+Alt+K', Modifiers, VirtualKey),
    'a valid modified hotkey must still be accepted');
end;

procedure TLayoutsPathResolutionTests.Setup;
begin
  FDir := TPath.Combine(TPath.GetTempPath,
    'VittixLayoutsResolveTests_' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FDir);
end;

procedure TLayoutsPathResolutionTests.TearDown;
begin
  try
    if TDirectory.Exists(FDir) then
      TDirectory.Delete(FDir, True);
  except
    // Best-effort cleanup.
  end;
  FDir := '';
end;

procedure TLayoutsPathResolutionTests.ProviderOwnedAppDataRoot_IsUsed;
var
  Sandbox, Resolved: string;
begin
  Sandbox := TPath.Combine(FDir, 'sandbox');
  TDirectory.CreateDirectory(Sandbox);

  GProviderSandbox := Sandbox;
  SetSettingsPathProvider(FakeProviderSettingsIni);
  try
    Resolved := ResolveLayoutsPath(TPath.Combine(FDir, 'NotThere'));

    Assert.AreEqual(TPath.Combine(Sandbox, 'layouts'), Resolved,
      'the provider-owned location must host the layouts folder');
    Assert.IsTrue(TDirectory.Exists(Resolved),
      'the per-user layouts folder is created on demand');
  finally
    SetSettingsPathProvider(nil);
    GProviderSandbox := '';
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TAppSettingsTests);
  TDUnitX.RegisterTestFixture(TLayoutsPathResolutionTests);

end.