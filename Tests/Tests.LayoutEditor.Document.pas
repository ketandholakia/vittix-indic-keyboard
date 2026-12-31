unit Tests.LayoutEditor.Document;

{ Regressions for the editor's document handling: saving, undo history, key
  case and failed opens. Every test works on temporary files and saves before
  switching documents, so no unsaved-changes dialog can block the run. }

interface

uses
  DUnitX.TestFramework,
  frmEditorMain;

type
  [TestFixture]
  TEditorDocumentTests = class
  private
    FDir: string;
    FEditor: TfrmEditorMain;
    function WriteLayout(const AName, AFont, AGlyph: string): string;
    procedure ApplyInInspector(const AKey, AValue: string);
    function SavedGlyph(const AFileName, AKey: string): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Save_KeepsFontThatIsNotInstalled;
    [Test] procedure Undo_DoesNotCrossIntoThePreviousDocument;
    [Test] procedure Apply_UnmappedKeyKeepsTheEnteredValue;
    [Test] procedure Apply_UppercaseKeyLeavesLowercaseKeyAlone;
    [Test] procedure Clear_RemovesLowercaseKeyWhenUppercaseExists;
    [Test] procedure FailedOpen_KeepsTheCurrentDocument;
  end;

implementation

uses
  System.SysUtils,
  System.IOUtils,
  LayoutModel,
  LayoutJson;

const
  MISSING_FONT = 'Vittix Missing Legacy Font';

procedure TEditorDocumentTests.Setup;
begin
  FDir := TPath.Combine(TPath.GetTempPath, 'vittix-editor-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FDir);
  FEditor := TfrmEditorMain.Create(nil);
end;

procedure TEditorDocumentTests.TearDown;
var
  Model: TKeyboardLayout;
begin
  Model := FEditor.vkvKeyboard.Layout;
  FreeAndNil(FEditor);
  Model.Free;
  TDirectory.Delete(FDir, True);
end;

function TEditorDocumentTests.WriteLayout(const AName, AFont, AGlyph: string): string;
var
  Layout: TKeyboardLayout;
begin
  Result := TPath.Combine(FDir, AName + '.json');
  Layout := TKeyboardLayout.Create;
  try
    Layout.LayoutID := AName;
    Layout.Name := AName;
    Layout.Script := 'Gujarati';
    Layout.Encoding := 'legacy';
    Layout.FontFamily := AFont;
    Layout.LayoutType := 'standard';
    Layout.DirectMap.Add('k', AGlyph);
    SaveLayoutToFile(Layout, Result);
  finally
    Layout.Free;
  end;
end;

procedure TEditorDocumentTests.ApplyInInspector(const AKey, AValue: string);
begin
  FEditor.edtInspectorKey.Text := AKey;
  FEditor.edtInspectorValue.Text := AValue;
  FEditor.btnInspectorApplyClick(nil);
end;

function TEditorDocumentTests.SavedGlyph(const AFileName, AKey: string): string;
var
  Layout: TKeyboardLayout;
begin
  Layout := LoadLayoutFromFile(AFileName);
  try
    if not Layout.DirectMap.TryGetValue(AKey, Result) then
      Result := '';
  finally
    Layout.Free;
  end;
end;

procedure TEditorDocumentTests.Save_KeepsFontThatIsNotInstalled;
var
  FileName: string;
  Layout: TKeyboardLayout;
begin
  FileName := WriteLayout('font', MISSING_FONT, 'x');
  FEditor.OpenLayoutFile(FileName);
  FEditor.btnSaveClick(nil);
  Layout := LoadLayoutFromFile(FileName);
  try
    Assert.AreEqual(MISSING_FONT, Layout.FontFamily);
  finally
    Layout.Free;
  end;
end;

procedure TEditorDocumentTests.Undo_DoesNotCrossIntoThePreviousDocument;
var
  First, Second: string;
begin
  First := WriteLayout('first', 'Arial', 'a');
  Second := WriteLayout('second', 'Arial', 'b');
  FEditor.OpenLayoutFile(First);
  ApplyInInspector('j', 'z');
  FEditor.btnSaveClick(nil);
  FEditor.OpenLayoutFile(Second);
  FEditor.btnUndoClick(nil);
  Assert.AreEqual('second', FEditor.vkvKeyboard.Layout.LayoutID);
end;

procedure TEditorDocumentTests.Apply_UnmappedKeyKeepsTheEnteredValue;
var
  FileName: string;
begin
  FileName := WriteLayout('new', 'Arial', 'x');
  FEditor.OpenLayoutFile(FileName);
  ApplyInInspector('j', 'z');
  FEditor.btnSaveClick(nil);
  Assert.AreEqual('z', SavedGlyph(FileName, 'j'));
end;

procedure TEditorDocumentTests.Apply_UppercaseKeyLeavesLowercaseKeyAlone;
var
  FileName: string;
begin
  FileName := WriteLayout('case', 'Arial', 'x');
  FEditor.OpenLayoutFile(FileName);
  ApplyInInspector('K', 'y');
  FEditor.btnSaveClick(nil);
  // Reload so both rows exist, then edit each one in turn.
  FEditor.OpenLayoutFile(FileName);
  ApplyInInspector('K', 'z');
  FEditor.btnSaveClick(nil);
  Assert.AreEqual('x', SavedGlyph(FileName, 'k'), 'k after editing K');
  Assert.AreEqual('z', SavedGlyph(FileName, 'K'), 'K after editing K');
  ApplyInInspector('k', 'w');
  FEditor.btnSaveClick(nil);
  Assert.AreEqual('w', SavedGlyph(FileName, 'k'), 'k after editing k');
  Assert.AreEqual('z', SavedGlyph(FileName, 'K'), 'K after editing k');
end;

procedure TEditorDocumentTests.Clear_RemovesLowercaseKeyWhenUppercaseExists;
var
  FileName: string;
begin
  FileName := WriteLayout('clear', 'Arial', 'x');
  FEditor.OpenLayoutFile(FileName);
  ApplyInInspector('K', 'y');
  FEditor.edtInspectorKey.Text := 'k';
  FEditor.btnInspectorClearClick(nil);
  FEditor.btnSaveClick(nil);
  Assert.AreEqual('', SavedGlyph(FileName, 'k'), 'cleared mapping');
  Assert.AreEqual('y', SavedGlyph(FileName, 'K'), 'other case must survive');
end;

procedure TEditorDocumentTests.FailedOpen_KeepsTheCurrentDocument;
var
  Good, Bad: string;
  Before: TKeyboardLayout;
  Raised: Boolean;
begin
  Good := WriteLayout('good', 'Arial', 'x');
  Bad := TPath.Combine(FDir, 'bad.json');
  TFile.WriteAllText(Bad, '{ not json');
  FEditor.OpenLayoutFile(Good);
  Before := FEditor.vkvKeyboard.Layout;

  Raised := False;
  try
    FEditor.OpenLayoutFile(Bad);
  except
    on Exception do
      Raised := True;
  end;
  Assert.IsTrue(Raised, 'the invalid file must be reported');

  // Saving only works while the editor still owns a document.
  ApplyInInspector('j', 'z');
  FEditor.btnSaveClick(nil);
  Assert.AreSame(Before, FEditor.vkvKeyboard.Layout);
  Assert.AreEqual('z', SavedGlyph(Good, 'j'));
end;

initialization
  TDUnitX.RegisterTestFixture(TEditorDocumentTests);

end.
