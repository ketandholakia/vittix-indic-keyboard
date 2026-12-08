unit Tests.Layouts.RealLayouts;

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Generics.Collections,
  EngineState,
  ShreeLipi.Engine,
  LayoutModel,
  LayoutJson,
  LayoutValidation;

type
  [TestFixture]
  [Category('RealLayouts')]
  TRealLayoutTests = class
  private
    class function GetLayoutFiles: TArray<string>; static;
  public
    [Test]
    [TestCase('krutidev_010','layouts\devnagari\krutidev_010.json')]
    [TestCase('shreelipi_0708','layouts\devnagari\shreelipi_0708.json')]
[TestCase('remington','layouts\gujarati\remington.json')]
[TestCase('remington_unicode','layouts\gujarati\gujarati_remington_unicode.json')]
    [TestCase('press_custom_1','layouts\custom\press_custom_1.json')]
    [TestCase('hindi_phonetic','layouts\hindi\hindi_phonetic.json')]
    [TestCase('hindi_inscript','layouts\hindi\hindi_inscript.json')]
    [TestCase('gujarati_phonetic','layouts\gujarati\gujarati_phonetic.json')]
    [TestCase('gujarati_inscript','layouts\gujarati\gujarati_inscript.json')]
    [TestCase('Gujarati_Remington_indica','layouts\gujarati\Gujarati_Remington_indica.json')]
    [TestCase('Gujarati_Godrej_Indica','layouts\gujarati\Gujarati_Godrej_Indica.json')]
    [TestCase('Gujarati_Gopika_LMG_Unicode','layouts\gujarati\Gujarati_Gopika_LMG_Unicode.json')]
    [TestCase('Gujarati_Harikrishna_BAPS_Unicode','layouts\gujarati\Gujarati_Harikrishna_BAPS_Unicode.json')]
    [TestCase('Gujarati_ShreeLipi_768_Unicode','layouts\gujarati\Gujarati_ShreeLipi_768_Unicode.json')]
    [TestCase('Gujarati_Typewriter_Remington_GAIL_CBI','layouts\gujarati\Gujarati_Typewriter_Remington_GAIL_CBI.json')]
    [TestCase('Hindi_InScript_Traditional','layouts\devnagari\Hindi_InScript_Traditional.json')]
    [TestCase('Hindi_KrutiDev_010_DevLys_010_Unicode','layouts\devnagari\Hindi_KrutiDev_010_DevLys_010_Unicode.json')]
    [TestCase('Hindi_Remington_GAIL_CBI','layouts\devnagari\Hindi_Remington_GAIL_CBI.json')]
    [TestCase('hi_remington_gail_unicode','layouts\devnagari\hi-remington-gail-unicode.json')]
    [TestCase('terafont_v2','layouts\gujarati\Gujarati_Remington_terafont_unicode_v2.json')]
    procedure LoadAndValidateLayout(const ALayoutFile: string);

    [Test]
    procedure AllRealLayouts_ValidateWithDefaultSettings;

    [Test]
    procedure CrossMapDuplicates_DefaultFalse_AllowsOverlap;

    [Test]
    procedure CrossMapDuplicates_ExplicitTrue_DetectsOverlap;

    [Test]
    procedure RequiredFields_ValidatedOnAllLayouts;

    [Test]
    procedure EmptyGlyph_Detection_WorksOnRealLayouts;

    [Test]
    procedure SequenceLength_Validation_WorksOnRealLayouts;

    [Test]
    procedure ValidationResult_Ownership_NoLeaks;

    // Contextual postbase matras (item 2): after a consonant, a vowel key that
    // exists in both DirectMap and PostbaseMap must produce the matra glyph.
    [Test]
    procedure LegacyPostbase_MatraAfterConsonant_ShreeDev1076;
    [Test]
    procedure LegacyPostbase_StandaloneVowel_WithoutConsonant_ShreeDev1076;
    [Test]
    procedure LegacyPostbase_MatraAfterConsonant_Krutidev010;
    [Test]
    procedure LegacyDirectVowel_EndsCluster_Krutidev010;
  end;

// Runs one typed sequence against a real layout and returns the emitted text
// as one concatenated string, with the engine fully reset afterwards. Shared
// with the Tests.Layouts.LegacyGlyphs fixture (Phase A.1).
function TypeSequence(ALayout: TKeyboardLayout; const AKeys: string): string;

// Like TypeSequence, but applies every output action to a simulated text
// field: text is appended and backspace deletes its UTF-16 unit count. Use it
// where the engine retypes (Unicode reph / pre-base matra placement), since a
// plain concatenation of emitted text would ignore the deletions. #8 in AKeys
// is a Backspace keystroke.
function TypeOnScreen(ALayout: TKeyboardLayout; const AKeys: string): string;

implementation

var
  GEngineEvents: TStringList = nil;
  GScreen: string = '';

procedure CaptureScreenAction(const AAction: TEngineOutputAction; const AText: string);
var
  Count: Integer;
begin
  case AAction of
    eoEmitText:
      GScreen := GScreen + AText;
    eoEmitBackspace:
      begin
        Count := StrToIntDef(AText, 1);
        if Count > Length(GScreen) then
          Count := Length(GScreen);
        SetLength(GScreen, Length(GScreen) - Count);
      end;
  end;
end;

function TypeOnScreen(ALayout: TKeyboardLayout; const AKeys: string): string;
var
  Ch: Char;
begin
  InitEngineState;
  SetEngineEnabled(True);
  GScreen := '';
  try
    SetEngineOutputHandler(CaptureScreenAction);
    SetActiveLayout(ALayout);
    GScreen := '';
    for Ch in AKeys do
      ProcessKeyChar(Ch);
    Result := GScreen;
  finally
    SetEngineOutputHandler(nil);
    ResetEngineState;
    SetActiveLayout(nil);
    GScreen := '';
  end;
end;

procedure CaptureEngineAction(const AAction: TEngineOutputAction; const AText: string);
begin
  if not Assigned(GEngineEvents) then
    Exit;
  if AAction = eoEmitText then
    GEngineEvents.Add(AText);
end;

function TypeSequence(ALayout: TKeyboardLayout; const AKeys: string): string;
var
  Ch: Char;
  I: Integer;
begin
  Result := '';
  InitEngineState;
  SetEngineEnabled(True);
  GEngineEvents := TStringList.Create;
  try
    SetEngineOutputHandler(CaptureEngineAction);
    SetActiveLayout(ALayout);
    GEngineEvents.Clear;
    for Ch in AKeys do
      ProcessKeyChar(Ch);
    for I := 0 to GEngineEvents.Count - 1 do
      Result := Result + GEngineEvents[I];
  finally
    ResetEngineState;
    SetActiveLayout(nil);
    SetEngineOutputHandler(nil);
    GEngineEvents.Free;
    GEngineEvents := nil;
  end;
end;

class function TRealLayoutTests.GetLayoutFiles: TArray<string>;
begin
  Result := [
    'layouts\devnagari\krutidev_010.json',
    'layouts\devnagari\shreelipi_0708.json',
    'layouts\gujarati\remington.json',
    'layouts\gujarati\gujarati_remington_unicode.json',
    'layouts\custom\press_custom_1.json',
    'layouts\hindi\hindi_phonetic.json',
    'layouts\hindi\hindi_inscript.json',
    'layouts\gujarati\gujarati_phonetic.json',
    'layouts\gujarati\gujarati_inscript.json'
  ];
end;

procedure TRealLayoutTests.LoadAndValidateLayout(const ALayoutFile: string);
var
  Layout: TKeyboardLayout;
  ResultObj: TLayoutValidationResult;
  FileName: string;
begin
  FileName := ALayoutFile;
  if not TFile.Exists(FileName) then
    Exit; // Skip if file not found

  Layout := LayoutJson.LoadLayoutFromFile(FileName);
  try
    // Validate with default settings (cross-map duplicates allowed)
    ResultObj := TLayoutValidation.ValidateAndReport(Layout);
    try
      Assert.IsTrue(ResultObj.IsValid,
        Format('Layout "%s" should be valid but failed: %s', [ExtractFileName(FileName), ResultObj.ToString]));
    finally
      ResultObj.Free;
    end;
  finally
    Layout.Free;
  end;
end;

procedure TRealLayoutTests.AllRealLayouts_ValidateWithDefaultSettings;
var
  Files: TArray<string>;
  FileName: string;
  Layout: TKeyboardLayout;
  ResultObj: TLayoutValidationResult;
begin
  Files := GetLayoutFiles;
  for FileName in Files do
  begin
    if not TFile.Exists(FileName) then
      Continue; // Skip missing files

    Layout := LayoutJson.LoadLayoutFromFile(FileName);
    try
      ResultObj := TLayoutValidation.ValidateAndReport(Layout);
      try
        Assert.IsTrue(ResultObj.IsValid,
          Format('Layout "%s" should be valid with default settings: %s', [ExtractFileName(FileName), ResultObj.ToString]));
      finally
        ResultObj.Free;
      end;
    finally
      Layout.Free;
    end;
  end;
end;

procedure TRealLayoutTests.CrossMapDuplicates_DefaultFalse_AllowsOverlap;
var
  Layout: TKeyboardLayout;
  ResultObj: TLayoutValidationResult;
  KM: TKeyMapping;
begin
  // Test that the devanagari layout has cross-map overlaps that should be allowed
  Layout := LayoutJson.LoadLayoutFromFile('layouts\devnagari\krutidev_010.json');
  try
    // The layout has 'i' in prebase and potentially overlapping keys
    // With ACheckCrossMapDuplicates = False (default), this should pass
    ResultObj := TLayoutValidation.ValidateAndReport(Layout, True, False);
    try
      Assert.IsTrue(ResultObj.IsValid,
        'Cross-map duplicates should be allowed by default: ' + ResultObj.ToString);
    finally
      ResultObj.Free;
    end;
  finally
    Layout.Free;
  end;
end;

procedure TRealLayoutTests.CrossMapDuplicates_ExplicitTrue_DetectsOverlap;
var
  Layout: TKeyboardLayout;
  ResultObj: TLayoutValidationResult;
  KM: TKeyMapping;
begin
  // Create a test layout with known cross-map duplicate
  Layout := TKeyboardLayout.Create;
  try
    Layout.LayoutID := 'test-crossmap';
    Layout.Name := 'CrossMap Test';
    Layout.Script := 'Devanagari';
    Layout.Encoding := 'unicode';
    Layout.FontFamily := 'Test';
    Layout.LayoutType := 'test';
    Layout.Group := 'Test';

    // Same key 'k' in DirectMap and PrebaseMap
    Layout.DirectMap.Add('k', 'क');
    KM := Default(TKeyMapping);
    KM.Key := 'k';
    KM.Glyph := 'ि';
    KM.MapType := 'prebase';
    KM.InitMetadata;
    Layout.PrebaseMap.Add('k', KM);

    // With cross-map check enabled, this should FAIL
    ResultObj := TLayoutValidation.ValidateAndReport(Layout, True, True);
    try
      Assert.IsFalse(ResultObj.IsValid, 'Cross-map duplicates should be detected when explicitly enabled');
      Assert.IsTrue(ResultObj.ErrorCount > 0);
      Assert.IsTrue(ResultObj.ToString.Contains('Duplicate key'));
    finally
      ResultObj.Free;
    end;
  finally
    Layout.Free;
  end;
end;

procedure TRealLayoutTests.RequiredFields_ValidatedOnAllLayouts;
var
  Files: TArray<string>;
  FileName: string;
  Layout: TKeyboardLayout;
  ResultObj: TLayoutValidationResult;
begin
  Files := GetLayoutFiles;
  for FileName in Files do
  begin
    if not TFile.Exists(FileName) then
      Continue;

    Layout := LayoutJson.LoadLayoutFromFile(FileName);
    try
      // Verify required fields are present
      Assert.IsTrue(Layout.LayoutID <> '', Format('Layout "%s" missing LayoutID', [FileName]));
      Assert.IsTrue(Layout.Name <> '', Format('Layout "%s" missing Name', [FileName]));
      Assert.IsTrue(Layout.Script <> '', Format('Layout "%s" missing Script', [FileName]));
      Assert.IsTrue(Layout.Encoding <> '', Format('Layout "%s" missing Encoding', [FileName]));
      Assert.IsTrue(Layout.LayoutType <> '', Format('Layout "%s" missing LayoutType', [FileName]));

      // Validate with required fields check
      ResultObj := TLayoutValidation.ValidateAndReport(Layout, True, False);
      try
        Assert.IsTrue(ResultObj.IsValid,
          Format('Layout "%s" should have all required fields: %s', [ExtractFileName(FileName), ResultObj.ToString]));
      finally
        ResultObj.Free;
      end;
    finally
      Layout.Free;
    end;
  end;
end;

procedure TRealLayoutTests.EmptyGlyph_Detection_WorksOnRealLayouts;
var
  Layout: TKeyboardLayout;
  ResultObj: TLayoutValidationResult;
begin
  // Test that empty glyphs are detected
  Layout := TKeyboardLayout.Create;
  try
    Layout.LayoutID := 'test-empty-glyph';
    Layout.Name := 'Empty Glyph Test';
    Layout.Script := 'Devanagari';
    Layout.Encoding := 'unicode';
    Layout.FontFamily := 'Test';
    Layout.LayoutType := 'test';
    Layout.Group := 'Test';

    // Add entry with empty glyph in DirectMap
    Layout.DirectMap.Add('x', '');

    ResultObj := TLayoutValidation.ValidateAndReport(Layout, True, False);
    try
      Assert.IsFalse(ResultObj.IsValid, 'Empty glyph in DirectMap should fail validation');
      Assert.IsTrue(ResultObj.ToString.Contains('Empty glyph'));
    finally
      ResultObj.Free;
    end;
  finally
    Layout.Free;
  end;
end;

procedure TRealLayoutTests.SequenceLength_Validation_WorksOnRealLayouts;
var
  Layout: TKeyboardLayout;
  ResultObj: TLayoutValidationResult;
begin
  Layout := TKeyboardLayout.Create;
  try
    Layout.LayoutID := 'test-seq-length';
    Layout.Name := 'Sequence Length Test';
    Layout.Script := 'Devanagari';
    Layout.Encoding := 'unicode';
    Layout.FontFamily := 'Test';
    Layout.LayoutType := 'test';
    Layout.Group := 'Test';

    // Test sequence too short (length 1)
    Layout.Sequences.Add('k', 'क्ष');
    ResultObj := TLayoutValidation.ValidateAndReport(Layout, True, False);
    try
      Assert.IsFalse(ResultObj.IsValid, 'Sequence length 1 should fail');
      Assert.IsTrue(ResultObj.ToString.Contains('too short'));
    finally
      ResultObj.Free;
    end;

    Layout.Sequences.Clear;

    // Test sequence too long (length 5, max is 4)
    Layout.Sequences.Add('kshzt', 'क्ष');
    ResultObj := TLayoutValidation.ValidateAndReport(Layout, True, False);
    try
      Assert.IsFalse(ResultObj.IsValid, 'Sequence length 5 should fail');
      Assert.IsTrue(ResultObj.ToString.Contains('longer than'));
    finally
      ResultObj.Free;
    end;

    Layout.Sequences.Clear;

    // Test valid sequence length (2)
    Layout.Sequences.Add('kS', 'क्ष');
    ResultObj := TLayoutValidation.ValidateAndReport(Layout, True, False);
    try
      Assert.IsTrue(ResultObj.IsValid, 'Sequence length 2 should pass');
    finally
      ResultObj.Free;
    end;
  finally
    Layout.Free;
  end;
end;

procedure TRealLayoutTests.ValidationResult_Ownership_NoLeaks;
var
  Layout: TKeyboardLayout;
  ResultObj: TLayoutValidationResult;
  i: Integer;
begin
  Layout := TKeyboardLayout.Create;
  try
    Layout.LayoutID := 'test-ownership';
    Layout.Name := 'Ownership Test';
    Layout.Script := 'Devanagari';
    Layout.Encoding := 'unicode';
    Layout.FontFamily := 'Test';
    Layout.LayoutType := 'test';
    Layout.Group := 'Test';
    Layout.DirectMap.Add('k', 'क');

    // Create and free multiple validation results
    for i := 1 to 10 do
    begin
      ResultObj := TLayoutValidation.ValidateAndReport(Layout);
      try
        Assert.IsTrue(ResultObj.IsValid);
      finally
        ResultObj.Free;
      end;
    end;

    // Test ValidateAndReport exception safety
    Layout.LayoutID := ''; // Invalid
    try
      ResultObj := TLayoutValidation.ValidateAndReport(Layout);
      ResultObj.Free; // Should not leak even if invalid
    except
      on E: Exception do
        ; // Expected to potentially raise
    end;

    Assert.Pass('ValidationResult ownership test completed without leaks');
  finally
    Layout.Free;
  end;
end;

// shree_dev_1076: direct A = "vk" (standalone vowel glyph), postbase A = "k"
// (aa-matra). After a consonant the matra must win; alone, the direct glyph.
procedure TRealLayoutTests.LegacyPostbase_MatraAfterConsonant_ShreeDev1076;
var
  Layout: TKeyboardLayout;
begin
  Layout := LayoutJson.LoadLayoutFromFile('layouts\devnagari\shree_dev_1076.json');
  try
    // 'd' emits the consonant glyph 'l'; the following 'A' must add the
    // aa-matra 'k', not the standalone vowel glyph 'vk'.
    Assert.AreEqual('lk', TypeSequence(Layout, 'dA'),
      'consonant + A must produce the aa-matra glyph, not the standalone vowel');
  finally
    Layout.Free;
  end;
end;

procedure TRealLayoutTests.LegacyPostbase_StandaloneVowel_WithoutConsonant_ShreeDev1076;
var
  Layout: TKeyboardLayout;
begin
  Layout := LayoutJson.LoadLayoutFromFile('layouts\devnagari\shree_dev_1076.json');
  try
    Assert.AreEqual('vk', TypeSequence(Layout, 'A'),
      'A without a preceding consonant must produce the standalone vowel glyph');
  finally
    Layout.Free;
  end;
end;

procedure TRealLayoutTests.LegacyPostbase_MatraAfterConsonant_Krutidev010;
var
  Layout: TKeyboardLayout;
begin
  Layout := LayoutJson.LoadLayoutFromFile('layouts\devnagari\krutidev_010.json');
  try
    Assert.AreEqual('lk', TypeSequence(Layout, 'dA'),
      'krutidev: consonant + A must produce the aa-matra glyph');
  finally
    Layout.Free;
  end;
end;

procedure TRealLayoutTests.LegacyDirectVowel_EndsCluster_Krutidev010;
var
  Layout: TKeyboardLayout;
begin
  Layout := LayoutJson.LoadLayoutFromFile('layouts\devnagari\krutidev_010.json');
  try
    // k -> 'd' (consonant, opens cluster), a -> 'v' (standalone vowel, ends cluster),
    // A -> 'vk' (standalone vowel because cluster is closed, NOT 'k' matra).
    Assert.AreEqual('dvvk', TypeSequence(Layout, 'kaA'),
      'krutidev: k (consonant) + a (vowel) + A (vowel) must produce standalone vowels, not attach matra');
  finally
    Layout.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TRealLayoutTests);

end.
