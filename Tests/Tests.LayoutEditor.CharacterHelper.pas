unit Tests.LayoutEditor.CharacterHelper;

interface

uses
  DUnitX.TestFramework,
  System.Classes,
  LayoutModel;

type
  [TestFixture]
  TCharacterHelperTests = class
  private
    FLayout: TKeyboardLayout;
    FEvents: TStringList;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure Catalog_ContainsAllAssignedGujaratiCharacters;
    [Test] procedure Search_FindsCodePointCharacterAndHalantAlias;
    [Test] procedure CombiningMark_DottedCircleIsDisplayOnly;
    [Test] procedure Composer_BuildsHalfFormAndConjunctInLogicalOrder;
    [Test] procedure Composer_RejectsRepeatedOrMisplacedHalant;
    [Test] procedure CodePoints_AndRemoveLast_HandleSupplementaryCharacters;
    [Test] procedure Assignment_PreservesNormalShiftAndUnrelatedMappings;
    [Test] procedure Assignment_UpdatesClassificationWithoutOptingInOtherLayouts;
    [Test] procedure Assignment_RejectsLegacyAndInvalidTextWithoutMutation;
    [Test] procedure Assignment_ContextualKeyIsProtected;
    [Test] procedure AssignmentIndex_IncludesContextualMapsButNotDeprecatedSequences;
    [Test] procedure Serialization_RestoresAssignmentAndClassification;
    [Test] procedure Engine_HalfFormThenConsonant_DoesNotDuplicateHalant;
    [Test] procedure Engine_ConjunctMapping_EmitsOneStringAndDeletesAllUnits;
    [Test] procedure Frame_SearchAndCompose_UsesRealUnicodeOutput;
    [Test] procedure Frame_ContextRefresh_TracksAssignmentsAndProtectsRules;
    [Test] procedure Frame_UnsupportedLayouts_DisableAssignment;
    [Test] procedure Editor_RapidAssignmentsUndoSeparatelyAndPreserveFilteredMappings;
    [Test] procedure Keyboard_NormalAndShiftViewsResolveDifferentOutputs;
    [Test] procedure Editor_DoubleClickAssignsSelectedCharacterAndSupportsUndo;
  end;

implementation

uses
  System.SysUtils,
  System.Generics.Collections,
  Vcl.Forms,
  fraCharacterHelper,
  frmEditorMain,
  VittixKeyboardView,
  UnicodeCharacterCatalog,
  CharacterComposer,
  CharacterAssignment,
  LayoutJson,
  EngineState,
  ShreeLipi.Engine,
  SendInputHelper;

var
  CapturedEvents: TStringList;

function CreateHostedHelper(out Host: TForm): TfraCharacterHelper;
var
  Step: string;
begin
  Host := TForm.CreateNew(nil);
  Step := 'frame construction';
  try
    Result := TfraCharacterHelper.Create(Host);
    Step := 'parent assignment';
    Result.Parent := Host;
    Step := 'host handle';
    Host.HandleNeeded;
    Step := 'frame handle';
    Result.HandleNeeded;
  except
    on E: Exception do
    begin
      Host.Free;
      raise Exception.Create(Step + ': ' + E.Message);
    end;
  end;
end;

procedure CaptureCharacterOutput(const Action: TEngineOutputAction; const Text: string);
begin
  if not Assigned(CapturedEvents) then
    Exit;
  case Action of
    eoEmitText: CapturedEvents.Add('Text:' + Text);
    eoEmitBackspace: CapturedEvents.Add('Backspace:' + Text);
    eoResetState: CapturedEvents.Add('Reset');
  end;
end;

procedure TCharacterHelperTests.Setup;
begin
  InitEngineState;
  SetEngineEnabled(True);
  FEvents := TStringList.Create;
  CapturedEvents := FEvents;
  SetEngineOutputHandler(CaptureCharacterOutput);
  FLayout := TKeyboardLayout.Create;
  FLayout.Script := 'Gujarati';
  FLayout.Encoding := 'unicode';
  FLayout.LayoutType := 'standard';
end;

procedure TCharacterHelperTests.TearDown;
begin
  ResetEngineState;
  SetActiveLayout(nil);
  SetEngineOutputHandler(nil);
  CapturedEvents := nil;
  FEvents.Free;
  FLayout.Free;
end;

procedure TCharacterHelperTests.Catalog_ContainsAllAssignedGujaratiCharacters;
var
  Items: TArray<TUnicodeCharacter>;
  Item: TUnicodeCharacter;
  Seen: TDictionary<Cardinal, Boolean>;
  Code: Cardinal;
  ExpectedAssigned: Boolean;
begin
  Items := GujaratiCharacters;
  Assert.AreEqual(91, Length(Items));
  Seen := TDictionary<Cardinal, Boolean>.Create;
  try
    for Item in Items do
    begin
      Assert.IsFalse(Seen.ContainsKey(Item.CodePoint), 'Duplicate code point');
      Seen.Add(Item.CodePoint, True);
      Assert.AreEqual(1, Length(Item.Text));
      Assert.AreEqual(Integer(Item.CodePoint), Integer(Ord(Item.Text[1])));
    end;
    for Code := $0A80 to $0AFF do
    begin
      case Code of
        $0A80, $0A84, $0A8E, $0A92, $0AA9, $0AB1, $0AB4, $0ABA..$0ABB,
        $0AC6, $0ACA, $0ACE..$0ACF, $0AD1..$0ADF, $0AE4..$0AE5,
        $0AF2..$0AF8: ExpectedAssigned := False;
      else
        ExpectedAssigned := True;
      end;
      Assert.AreEqual(ExpectedAssigned, Seen.ContainsKey(Code), IntToHex(Code, 4));
    end;
  finally
    Seen.Free;
  end;
end;

procedure TCharacterHelperTests.Search_FindsCodePointCharacterAndHalantAlias;
var
  Item: TUnicodeCharacter;
  FoundCode, FoundCharacter, FoundAlias: Boolean;
begin
  FoundCode := False;
  FoundCharacter := False;
  FoundAlias := False;
  for Item in GujaratiCharacters do
  begin
    if Item.Matches('u+0a95') then
      FoundCode := Item.CodePoint = $0A95;
    if Item.Matches(#$0A95) then
      FoundCharacter := Item.CodePoint = $0A95;
    if Item.Matches('halant') then
      FoundAlias := Item.CodePoint = $0ACD;
  end;
  Assert.IsTrue(FoundCode);
  Assert.IsTrue(FoundCharacter);
  Assert.IsTrue(FoundAlias);
end;

procedure TCharacterHelperTests.CombiningMark_DottedCircleIsDisplayOnly;
var
  Item: TUnicodeCharacter;
begin
  for Item in GujaratiCharacters do
    if Item.CodePoint = $0ABF then
    begin
      Assert.AreEqual(string(#$25CC#$0ABF), Item.DisplayText);
      AssignCharacterOutput(FLayout, 'i', Item.Text);
      Assert.AreEqual(string(#$0ABF), FLayout.DirectMap['i']);
      Exit;
    end;
  Assert.Fail('I matra missing from catalog');
end;

procedure TCharacterHelperTests.Composer_BuildsHalfFormAndConjunctInLogicalOrder;
var
  HalfForm, Conjunct: string;
begin
  HalfForm := AddGujaratiHalant(#$0A95);
  Conjunct := HalfForm + #$0AB7;
  Assert.AreEqual('U+0A95 U+0ACD', UnicodeCodePoints(HalfForm));
  Assert.AreEqual('U+0A95 U+0ACD U+0AB7', UnicodeCodePoints(Conjunct));
  Assert.AreEqual('other', GujaratiOutputClass(HalfForm));
  Assert.AreEqual('consonant', GujaratiOutputClass(Conjunct));
  Assert.AreEqual('vowel', GujaratiOutputClass(#$0A86));
  Assert.AreEqual('other', GujaratiOutputClass(#$0A95#$0ABE));
end;

procedure TCharacterHelperTests.Composer_RejectsRepeatedOrMisplacedHalant;
begin
  Assert.IsFalse(CanAddGujaratiHalant(''));
  Assert.IsFalse(CanAddGujaratiHalant(#$0A85));
  Assert.IsFalse(CanAddGujaratiHalant(#$0A95#$0ABE));
  Assert.IsFalse(CanAddGujaratiHalant(#$0A95#$0ACD));
  Assert.WillRaise(procedure begin AddGujaratiHalant(#$0A95#$0ACD); end,
    EArgumentException, 'Invalid character helper operation must be rejected');
  Assert.IsTrue(CanAddGujaratiHalant(#$0AF9));
end;

procedure TCharacterHelperTests.CodePoints_AndRemoveLast_HandleSupplementaryCharacters;
begin
  Assert.AreEqual('U+1F600', UnicodeCodePoints(#$D83D#$DE00));
  Assert.AreEqual('x', RemoveLastCodePoint('x' + #$D83D#$DE00));
  Assert.AreEqual(string(#$0A95), RemoveLastCodePoint(#$0A95#$0ACD));
  Assert.AreEqual('', RemoveLastCodePoint(''));
end;

procedure TCharacterHelperTests.Assignment_PreservesNormalShiftAndUnrelatedMappings;
begin
  FLayout.DirectMap.Add('k', #$0A95);
  FLayout.DirectMap.Add('K', #$0A96);
  FLayout.PostbaseMap.Add('A', #$0ABE);
  AssignCharacterOutput(FLayout, 'k', #$0A95#$0ACD);
  Assert.AreEqual(string(#$0A95#$0ACD), FLayout.DirectMap['k']);
  Assert.AreEqual(string(#$0A96), FLayout.DirectMap['K']);
  Assert.AreEqual(string(#$0ABE), FLayout.PostbaseMap['A']);
end;

procedure TCharacterHelperTests.Assignment_UpdatesClassificationWithoutOptingInOtherLayouts;
begin
  AssignCharacterOutput(FLayout, 'k', #$0A95);
  Assert.AreEqual(0, FLayout.DirectClasses.Count);
  FLayout.DirectClasses.Add('k', 'consonant');
  AssignCharacterOutput(FLayout, 'h', #$0A95#$0ACD);
  Assert.AreEqual('other', FLayout.DirectClasses['h']);
  AssignCharacterOutput(FLayout, 'k', #$0A86);
  Assert.AreEqual('vowel', FLayout.DirectClasses['k']);
end;

procedure TCharacterHelperTests.Assignment_RejectsLegacyAndInvalidTextWithoutMutation;
begin
  FLayout.Encoding := 'legacy';
  Assert.WillRaise(procedure begin AssignCharacterOutput(FLayout, 'k', #$0A95); end,
    EArgumentException, 'Invalid character helper operation must be rejected');
  FLayout.Encoding := 'unicode';
  Assert.WillRaise(procedure begin AssignCharacterOutput(FLayout, 'k', #$25CC#$0ABF); end,
    EArgumentException, 'Invalid character helper operation must be rejected');
  Assert.WillRaise(procedure begin AssignCharacterOutput(FLayout, 'k', #$0A80); end,
    EArgumentException, 'Invalid character helper operation must be rejected');
  Assert.WillRaise(procedure begin AssignCharacterOutput(FLayout, 'Shift', #$0A95); end,
    EArgumentException, 'Invalid character helper operation must be rejected');
  Assert.AreEqual(0, FLayout.DirectMap.Count);
end;

procedure TCharacterHelperTests.Assignment_ContextualKeyIsProtected;
var
  Mapping: TKeyMapping;
begin
  Mapping := Default(TKeyMapping);
  Mapping.Key := 'i';
  Mapping.Glyph := #$0ABF;
  Mapping.MapType := 'i-matra';
  Mapping.InitMetadata;
  Mapping.Metadata.Add('custom', 'preserve');
  FLayout.PrebaseMap.Add('i', Mapping);
  Assert.WillRaise(procedure begin AssignCharacterOutput(FLayout, 'i', #$0A87); end,
    EArgumentException, 'Invalid character helper operation must be rejected');
  Assert.IsFalse(FLayout.DirectMap.ContainsKey('i'));
  Assert.AreEqual('preserve', FLayout.PrebaseMap['i'].Metadata['custom']);
  Assert.AreEqual('Prebase', CharacterAssignmentConflict(FLayout, 'i'));
end;

procedure TCharacterHelperTests.AssignmentIndex_IncludesContextualMapsButNotDeprecatedSequences;
var
  Index: TDictionary<string, string>;
begin
  FLayout.DirectMap.Add('k', #$0A95);
  FLayout.DirectMap.Add('K', #$0A95);
  FLayout.PostbaseMap.Add('A', #$0ABE);
  FLayout.Sequences.Add('xx', #$0A96);
  Index := CharacterAssignmentIndex(FLayout);
  try
    Assert.AreEqual('Direct K, Direct k', Index[string(#$0A95)]);
    Assert.AreEqual('Postbase A', Index[string(#$0ABE)]);
    Assert.IsFalse(Index.ContainsKey(#$0A96));
  finally
    Index.Free;
  end;
end;

procedure TCharacterHelperTests.Serialization_RestoresAssignmentAndClassification;
var
  Before, After: string;
  Restored: TKeyboardLayout;
begin
  FLayout.DirectMap.Add('k', #$0A95);
  FLayout.DirectClasses.Add('k', 'consonant');
  Before := LayoutToJson(FLayout);
  AssignCharacterOutput(FLayout, 'k', #$0A95#$0ACD);
  After := LayoutToJson(FLayout);
  Restored := LayoutFromJson(Before);
  try
    Assert.AreEqual(string(#$0A95), Restored.DirectMap['k']);
    Assert.AreEqual('consonant', Restored.DirectClasses['k']);
  finally
    Restored.Free;
  end;
  Restored := LayoutFromJson(After);
  try
    Assert.AreEqual(string(#$0A95#$0ACD), Restored.DirectMap['k']);
    Assert.AreEqual('other', Restored.DirectClasses['k']);
  finally
    Restored.Free;
  end;
end;

procedure TCharacterHelperTests.Engine_HalfFormThenConsonant_DoesNotDuplicateHalant;
var
  Mapping: TKeyMapping;
begin
  FLayout.LayoutType := 'phonetic';
  FLayout.DirectMap.Add('k', #$0A95);
  FLayout.DirectClasses.Add('k', 'consonant');
  Mapping := Default(TKeyMapping);
  Mapping.Key := '\';
  Mapping.Glyph := #$0ACD;
  Mapping.MapType := 'join_next';
  FLayout.Modifiers.Add('halant', Mapping);
  AssignCharacterOutput(FLayout, 'h', AddGujaratiHalant(#$0A95));
  SetActiveLayout(FLayout);
  ResetEngineState;
  FEvents.Clear;
  ProcessKeyChar('h');
  ProcessKeyChar('k');
  Assert.AreEqual(2, FEvents.Count);
  Assert.AreEqual('Text:' + #$0A95#$0ACD, FEvents[0]);
  Assert.AreEqual('Text:' + #$0A95, FEvents[1]);
end;

procedure TCharacterHelperTests.Engine_ConjunctMapping_EmitsOneStringAndDeletesAllUnits;
begin
  AssignCharacterOutput(FLayout, 'x', #$0A95#$0ACD#$0AB7);
  SetActiveLayout(FLayout);
  ResetEngineState;
  FEvents.Clear;
  ProcessKeyChar('x');
  Assert.AreEqual(1, FEvents.Count);
  Assert.AreEqual('Text:' + #$0A95#$0ACD#$0AB7, FEvents[0]);
  ProcessKeyChar(#8);
  Assert.AreEqual('Backspace:3', FEvents[1]);
end;

procedure TCharacterHelperTests.Frame_SearchAndCompose_UsesRealUnicodeOutput;
var
  Helper: TfraCharacterHelper;
  Host: TForm;
begin
  Helper := CreateHostedHelper(Host);
  try
    Helper.RefreshContext(FLayout, 'k');
    Helper.edtSearch.Text := 'U+0A95';
    Assert.AreEqual('GUJARATI LETTER KA', Helper.lblCharacter.Caption);
    Helper.btnUse.Click;
    Helper.btnHalant.Click;
    Assert.AreEqual(string(#$0A95#$0ACD), Helper.edtOutput.Text);
    Assert.AreEqual('U+0A95 U+0ACD', Helper.lblCodePoints.Caption);
    Assert.IsFalse(Helper.btnHalant.Enabled);
    Helper.edtSearch.Text := 'U+0AB7';
    Helper.btnAppend.Click;
    Assert.AreEqual(string(#$0A95#$0ACD#$0AB7), Helper.edtOutput.Text);
    Helper.edtSearch.Text := 'U+0ABF';
    Helper.btnUse.Click;
    Assert.AreEqual(string(#$0ABF), Helper.edtOutput.Text);
    Helper.edtSearch.Text := 'missing character';
    Assert.IsFalse(Helper.btnUse.Enabled);
    Assert.AreEqual(string(#$0ABF), Helper.edtOutput.Text);
  finally
    Host.Free;
  end;
end;

procedure TCharacterHelperTests.Frame_ContextRefresh_TracksAssignmentsAndProtectsRules;
var
  Helper: TfraCharacterHelper;
  Host: TForm;
begin
  Helper := CreateHostedHelper(Host);
  try
    Helper.RefreshContext(FLayout, 'k');
    Helper.edtSearch.Text := 'U+0A95';
    Helper.btnUse.Click;
    Assert.IsTrue(Helper.btnAssign.Enabled);
    AssignCharacterOutput(FLayout, 'k', Helper.edtOutput.Text);
    Helper.RefreshContext(FLayout, 'k');
    Assert.AreEqual('Assigned: Direct k', Helper.lblAssignments.Caption);
    Helper.chkUnassigned.Checked := True;
    Helper.FilterChange(nil);
    Assert.IsFalse(Helper.btnUse.Enabled, 'Assigned characters disappear from unassigned filter');
    FLayout.DirectMap.Clear;
    Helper.RefreshContext(FLayout, 'k');
    Assert.IsTrue(Helper.btnUse.Enabled, 'Undo/open must rebuild assignment coverage');
    FLayout.PostbaseMap.Add('k', #$0ABE);
    Helper.RefreshContext(FLayout, 'k');
    Assert.IsFalse(Helper.btnAssign.Enabled);
    Assert.IsTrue(Pos('Postbase', Helper.lblHelperStatus.Caption) > 0);
  finally
    Host.Free;
  end;
end;

procedure TCharacterHelperTests.Frame_UnsupportedLayouts_DisableAssignment;
var
  Helper: TfraCharacterHelper;
  Host: TForm;
begin
  Helper := CreateHostedHelper(Host);
  try
    Helper.RefreshContext(FLayout, 'k');
    Helper.edtSearch.Text := 'U+0A95';
    Helper.btnUse.Click;
    FLayout.Encoding := 'legacy';
    Helper.RefreshContext(FLayout, 'k');
    Assert.IsFalse(Helper.btnAssign.Enabled);
    Assert.IsFalse(Helper.grdPalette.Enabled);
    Assert.AreEqual('', Helper.edtOutput.Text);
    FLayout.Encoding := 'unicode';
    FLayout.Script := 'Devanagari';
    Helper.RefreshContext(FLayout, 'k');
    Assert.IsFalse(Helper.btnAssign.Enabled);
    Helper.RefreshContext(nil, '');
    Assert.IsFalse(Helper.edtSearch.Enabled);
  finally
    Host.Free;
  end;
end;

procedure TCharacterHelperTests.Editor_RapidAssignmentsUndoSeparatelyAndPreserveFilteredMappings;
var
  Editor: TfrmEditorMain;
  Helper: TfraCharacterHelper;
  Model: TKeyboardLayout;
begin
  Editor := TfrmEditorMain.Create(nil);
  try
    Editor.btnNewLayoutClick(nil);
    Model := Editor.vkvKeyboard.Layout;
    Assert.IsTrue(SupportsCharacterHelper(Model));
    Assert.IsTrue(Model.LayoutID <> '');
    Model.DirectMap.Add('j', #$0A9C);
    Editor.edtSearchDirect.Text := 'nothing-visible';
    Helper := Editor.FindComponent('CharacterHelper') as TfraCharacterHelper;
    Editor.PageControl.ActivePage := Editor.tabKeyboard;
    Editor.tabKeyboard.Realign;
    Assert.IsTrue(Helper.Top >= Editor.pnlKeyboardHeader.Height,
      Format('Helper top %d; height %d; visible %s; tab height %d; keyboard top %d height %d visible %s; align disabled %s',
        [Helper.Top, Helper.Height, BoolToStr(Helper.Visible, True), Editor.tabKeyboard.ClientHeight,
         Editor.vkvKeyboard.Top, Editor.vkvKeyboard.Height, BoolToStr(Editor.vkvKeyboard.Visible, True),
         BoolToStr(Editor.tabKeyboard.AlignDisabled, True)]));
    Assert.IsTrue(Editor.vkvKeyboard.Height > 0, 'Keyboard must remain visible above the palette');
    Helper.OnAssign(Helper, 'k', #$0A95#$0ACD);
    Helper.OnAssign(Helper, 't', #$0AA4);
    Model := Editor.vkvKeyboard.Layout;
    Assert.AreEqual(3, Model.DirectMap.Count);
    Editor.btnUndoClick(nil);
    Model := Editor.vkvKeyboard.Layout;
    Assert.IsFalse(Model.DirectMap.ContainsKey('t'));
    Assert.IsTrue(Model.DirectMap.ContainsKey('k'));
    Editor.btnUndoClick(nil);
    Model := Editor.vkvKeyboard.Layout;
    Assert.IsFalse(Model.DirectMap.ContainsKey('k'));
    Assert.AreEqual(string(#$0A9C), Model.DirectMap['j']);
    Editor.btnRedoClick(nil);
    Assert.AreEqual(string(#$0A95#$0ACD), Editor.vkvKeyboard.Layout.DirectMap['k']);
    Editor.btnRedoClick(nil);
    Assert.AreEqual(string(#$0AA4), Editor.vkvKeyboard.Layout.DirectMap['t']);
  finally
    // The editor owns its document for its application lifetime. This test
    // creates an additional editor, so release its final document explicitly.
    Model := Editor.vkvKeyboard.Layout;
    Editor.Free;
    Model.Free;
  end;
end;

procedure TCharacterHelperTests.Keyboard_NormalAndShiftViewsResolveDifferentOutputs;
var
  Host: TForm;
  Keyboard: TVittixKeyboardView;
  Glyph: string;
begin
  Host := TForm.CreateNew(nil);
  try
    Keyboard := TVittixKeyboardView.Create(Host);
    Keyboard.Parent := Host;
    Keyboard.Layout := FLayout;
    FLayout.DirectMap.Add('k', #$0A95);
    FLayout.DirectMap.Add('K', #$0A96);
    Assert.AreEqual('k', Keyboard.MappingKeyName('K'));
    Assert.IsTrue(Keyboard.CurrentMapping('K', Glyph));
    Assert.AreEqual(string(#$0A95), Glyph);
    Keyboard.ShiftState := True;
    Assert.AreEqual('K', Keyboard.MappingKeyName('K'));
    Assert.IsTrue(Keyboard.CurrentMapping('K', Glyph));
    Assert.AreEqual(string(#$0A96), Glyph);
  finally
    Host.Free;
  end;
end;

procedure TCharacterHelperTests.Editor_DoubleClickAssignsSelectedCharacterAndSupportsUndo;
var
  Editor: TfrmEditorMain;
  Helper: TfraCharacterHelper;
  Model: TKeyboardLayout;
begin
  Editor := TfrmEditorMain.Create(nil);
  try
    Editor.btnNewLayoutClick(nil);
    Model := Editor.vkvKeyboard.Layout;
    Helper := Editor.FindComponent('CharacterHelper') as TfraCharacterHelper;
    Helper.RefreshContext(Model, '');
    Helper.edtSearch.Text := 'U+0A95';
    Helper.PaletteDblClick(Helper.grdPalette);
    Assert.AreEqual(0, Model.DirectMap.Count, 'No selected key means preview only');
    Assert.AreEqual(string(#$0A95), Helper.edtOutput.Text);

    Helper.RefreshContext(Model, 'k');
    Helper.edtOutput.Text := #$0A95#$0ACD;
    Helper.PaletteDblClick(Helper.grdPalette);
    Assert.AreEqual(string(#$0A95), Model.DirectMap['k'],
      'Double-click assigns the selected tile, not an earlier composed output');
    Editor.btnUndoClick(nil);
    Assert.IsFalse(Editor.vkvKeyboard.Layout.DirectMap.ContainsKey('k'));
    Editor.btnRedoClick(nil);
    Model := Editor.vkvKeyboard.Layout;
    Assert.AreEqual(string(#$0A95), Model.DirectMap['k']);

    Editor.vkvKeyboard.OnKeyDoubleClick(Editor.vkvKeyboard, 'G', '');
    Assert.AreEqual(string(#$0A95), Model.DirectMap['g'],
      'Double-clicking a Normal-view key assigns the selected helper character');
    Assert.IsFalse(Model.DirectMap.ContainsKey('G'));
    Editor.vkvKeyboard.ShiftState := True;
    Editor.vkvKeyboard.OnKeyDoubleClick(Editor.vkvKeyboard, 'G', '');
    Assert.AreEqual(string(#$0A95), Model.DirectMap['G'],
      'Double-clicking a Shift-view key assigns its uppercase mapping');

    Helper.RefreshContext(Model, 't');
    Helper.edtSearch.Text := 'no matching character';
    Helper.PaletteDblClick(Helper.grdPalette);
    Assert.IsFalse(Model.DirectMap.ContainsKey('t'), 'No matching tile must not assign stale output');
    Model.PostbaseMap.Add('t', #$0ABE);
    Helper.RefreshContext(Model, 't');
    Helper.edtSearch.Text := 'U+0A95';
    Helper.PaletteDblClick(Helper.grdPalette);
    Assert.IsFalse(Model.DirectMap.ContainsKey('t'), 'Contextual keys remain protected');
    Assert.AreEqual(string(#$0ABE), Model.PostbaseMap['t']);
  finally
    Model := Editor.vkvKeyboard.Layout;
    Editor.Free;
    Model.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TCharacterHelperTests);

end.
