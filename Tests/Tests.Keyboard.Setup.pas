unit Tests.Keyboard.Setup;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TSetupTests = class
  public
    [Test] procedure FirstRun_OnlyWhenNothingIsConfigured;
    [Test] procedure AppList_ShowsAllowedInstalledAndRunningApps;
    [Test] procedure AppList_LeavesOutShellAndOwnProcesses;
    [Test] procedure Merge_KeepsUnlistedAppsAndDropsUnchecked;
    [Test] procedure Completed_IsRememberedAcrossSettingsInstances;
  end;

implementation

uses
  System.SysUtils,
  System.IOUtils,
  AppSettings,
  SetupLogic;

function Names(const AApps: TArray<TSetupApp>): string;
var
  App: TSetupApp;
begin
  Result := '';
  for App in AApps do
    Result := Result + App.ExeName + ';';
end;

function OnlyWordIsInstalled(const AExeName: string): Boolean;
begin
  Result := SameText(AExeName, 'winword.exe');
end;

procedure TSetupTests.FirstRun_OnlyWhenNothingIsConfigured;
begin
  Assert.IsTrue(NeedsFirstRunSetup(False, '', '  '));
  Assert.IsFalse(NeedsFirstRunSetup(True, '', ''), 'already done or skipped');
  Assert.IsFalse(NeedsFirstRunSetup(False, 'notepad.exe', ''), 'existing user');
  Assert.IsFalse(NeedsFirstRunSetup(False, '', 'CorelDRW.exe'), 'existing user');
end;

procedure TSetupTests.AppList_ShowsAllowedInstalledAndRunningApps;
begin
  Assert.AreEqual('winword.exe;notepad.exe;custom.exe;other.exe;',
    Names(BuildSetupAppList('custom.exe',
      TArray<string>.Create('NOTEPAD.EXE', 'other.exe'), OnlyWordIsInstalled)));
end;

procedure TSetupTests.AppList_LeavesOutShellAndOwnProcesses;
begin
  Assert.AreEqual('winword.exe;',
    Names(BuildSetupAppList('',
      TArray<string>.Create('explorer.exe', 'ApplicationFrameHost.exe',
        ExtractFileName(ParamStr(0))), OnlyWordIsInstalled)));
end;

procedure TSetupTests.Merge_KeepsUnlistedAppsAndDropsUnchecked;
begin
  Assert.AreEqual('hidden.exe' + sLineBreak + 'word.exe',
    MergeAllowedApps('hidden.exe, notepad.exe',
      TArray<string>.Create('Notepad.exe', 'word.exe'),
      TArray<string>.Create('word.exe')));
end;

procedure TSetupTests.Completed_IsRememberedAcrossSettingsInstances;
var
  FileName: string;
  Settings: TAppSettings;
begin
  FileName := TPath.Combine(TPath.GetTempPath,
    'vittix-setup-' + TGUID.NewGuid.ToString + '.ini');
  try
    Settings := TAppSettings.Create(FileName);
    try
      Settings.Load;
      Assert.IsFalse(Settings.SetupCompleted);
      Settings.SetupCompleted := True;
      Settings.Save;
    finally
      Settings.Free;
    end;
    Settings := TAppSettings.Create(FileName);
    try
      Settings.Load;
      Assert.IsTrue(Settings.SetupCompleted);
    finally
      Settings.Free;
    end;
  finally
    TFile.Delete(FileName);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TSetupTests);

end.
