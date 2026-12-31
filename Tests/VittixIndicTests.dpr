program VittixIndicTests;

{$APPTYPE CONSOLE}

{$STRONGLINKTYPES ON}

uses
  System.SysUtils,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  DUnitX.TestRunner,
  LayoutModel in '..\Shared\LayoutModel.pas',
  LayoutResolver in '..\Shared\LayoutResolver.pas',
  LayoutJson in '..\Shared\LayoutJson.pas',
  LayoutValidation in '..\Shared\LayoutValidation.pas',
  LayoutsPathResolver in '..\Shared\LayoutsPathResolver.pas',
  Logger in '..\Keyboard\Utils\Logger.pas',
  SendInputHelper in '..\Keyboard\Utils\SendInputHelper.pas',
  EngineState in '..\Keyboard\Core\EngineState.pas',
  ShreeLipi.Engine in '..\Keyboard\Core\ShreeLipi.Engine.pas',
  OSKInput in '..\Keyboard\Core\OSKInput.pas',
  KeyboardHook in '..\Keyboard\Core\KeyboardHook.pas',
  SettingsPathProvider in '..\Keyboard\Config\SettingsPathProvider.pas',
  LayoutManager in '..\Keyboard\Layout\LayoutManager.pas',
  LayoutLoader in '..\Keyboard\Layout\LayoutLoader.pas',
  LayoutReload in '..\Keyboard\Layout\LayoutReload.pas',
  Tests.SettingsPath in 'Tests.SettingsPath.pas',
  AppSettings in '..\Keyboard\Config\AppSettings.pas',
  WinStartup in '..\Keyboard\Utils\WinStartup.pas',
  Tests.Keyboard.WinStartup in 'Tests.Keyboard.WinStartup.pas',
  Tests.Shared.LayoutValidation in 'Tests.Shared.LayoutValidation.pas',
  Tests.Shared.LayoutsPathResolver in 'Tests.Shared.LayoutsPathResolver.pas',
  Tests.Shared.LayoutJson in 'Tests.Shared.LayoutJson.pas',
  Tests.Shared.LayoutModel in 'Tests.Shared.LayoutModel.pas',
  Tests.Shared.LayoutResolver in 'Tests.Shared.LayoutResolver.pas',
  LayoutMappingSync in '..\LayoutEditor\Utils\LayoutMappingSync.pas',
  UnicodeCharacterCatalog in '..\LayoutEditor\Utils\UnicodeCharacterCatalog.pas',
  CharacterComposer in '..\LayoutEditor\Utils\CharacterComposer.pas',
  CharacterAssignment in '..\LayoutEditor\Utils\CharacterAssignment.pas',
  fraCharacterHelper in '..\LayoutEditor\UI\fraCharacterHelper.pas' {fraCharacterHelper: TFrame},
  frmEditorMain in '..\LayoutEditor\Forms\frmEditorMain.pas' {frmEditorMain},
  LayoutEditorSettings in '..\LayoutEditor\Utils\LayoutEditorSettings.pas',
  EditorTheme in '..\LayoutEditor\UI\EditorTheme.pas',
  VittixKeyboardView in '..\Shared\VittixKeyboardView.pas',
  Tests.LayoutEditor.CharacterHelper in 'Tests.LayoutEditor.CharacterHelper.pas',
  Tests.LayoutEditor.Document in 'Tests.LayoutEditor.Document.pas',
  BackupManager in '..\LayoutEditor\Utils\BackupManager.pas',
  Tests.LayoutEditor.MappingSync in 'Tests.LayoutEditor.MappingSync.pas',
  Tests.LayoutEditor.BackupManager in 'Tests.LayoutEditor.BackupManager.pas',
  Tests.Layouts.RealLayouts in 'Tests.Layouts.RealLayouts.pas',
  Tests.Layouts.LegacyGlyphs in 'Tests.Layouts.LegacyGlyphs.pas',
  Tests.Layouts.Phonetic in 'Tests.Layouts.Phonetic.pas',
  Tests.Layouts.Examples in 'Tests.Layouts.Examples.pas',
  Tests.Utils.Logger in 'Tests.Utils.Logger.pas',
  Tests.Engine.PendingState in 'Tests.Engine.PendingState.pas',
  Tests.Engine.UnicodePlacement in 'Tests.Engine.UnicodePlacement.pas',
  Tests.Engine.OutputBoundary in 'Tests.Engine.OutputBoundary.pas',
  Tests.Engine.InjectionOutcome in 'Tests.Engine.InjectionOutcome.pas',
  Tests.Utils.SendInputHelper in 'Tests.Utils.SendInputHelper.pas',
  InjectionLatch in '..\Keyboard\Utils\InjectionLatch.pas',
  Tests.Keyboard.InjectionLatch in 'Tests.Keyboard.InjectionLatch.pas',
  Tests.Keyboard.HookPolicy in 'Tests.Keyboard.HookPolicy.pas',
  Tests.Keyboard.ControlKeyOrdering in 'Tests.Keyboard.ControlKeyOrdering.pas',
  Tests.Keyboard.OSKInput in 'Tests.Keyboard.OSKInput.pas',
  SetupLogic in '..\Keyboard\Config\SetupLogic.pas',
  Tests.Keyboard.Setup in 'Tests.Keyboard.Setup.pas',
  Tests.Keyboard.PassThroughReset in 'Tests.Keyboard.PassThroughReset.pas',
  Tests.Keyboard.VKMapping in 'Tests.Keyboard.VKMapping.pas',
  Tests.Keyboard.AppSettings in 'Tests.Keyboard.AppSettings.pas',
  Tests.Engine.State in 'Tests.Engine.State.pas',
  Tests.Keyboard.Hotkeys in 'Tests.Keyboard.Hotkeys.pas',
  Tests.Keyboard.LayoutManager in 'Tests.Keyboard.LayoutManager.pas',
  Tests.Keyboard.AppSettingsMigration in 'Tests.Keyboard.AppSettingsMigration.pas',
  Tests.Keyboard.ProcessFilter in 'Tests.Keyboard.ProcessFilter.pas';

var
  runner: ITestRunner;
  results: IRunResults;
  logger: ITestLogger;

begin
  try
    // Create the runner
    runner := TDUnitX.CreateRunner;
    runner.UseRTTI := True;
    runner.FailsOnNoAsserts := True;

    // Console logger
    logger := TDUnitXConsoleLogger.Create(False);
    runner.AddLogger(logger);

    // Run tests
    results := runner.Execute;
    runner := nil;

    // Exit code for CI
    if not results.AllPassed then
      System.ExitCode := 1
    else
      System.ExitCode := 0;

    results := nil;

  except
    on E: Exception do
    begin
      System.Writeln(E.ClassName, ': ', E.Message);
      System.ExitCode := 2;
    end;
  end;
end.
