unit Tests.Engine.UnicodePlacement;

interface

uses
  DUnitX.TestFramework,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  EngineState,
  ShreeLipi.Engine,
  LayoutModel,
  LayoutJson,
  Tests.Layouts.RealLayouts;

type
  // Unicode syllable placement. Typewriter (Remington / KrutiDev-style)
  // layouts are typed in VISUAL order: the i-matra key before its consonant,
  // the reph key after its syllable. Unicode stores LOGICAL order (कि = क + ि,
  // र्म = र + ् + म), so for "encoding": "unicode" layouts the engine places
  // the matra after the consonant cluster and moves the reph to the syllable
  // start. Legacy-font layouts keep emitting in visual order. Assertions use
  // a simulated text field (TypeOnScreen) because the reph move deletes and
  // retypes the syllable.
  [TestFixture]
  TUnicodePlacementTests = class
  private
    function CreateLayout(const AEncoding: string): TKeyboardLayout;
    procedure TypeIntoEvents(ALayout: TKeyboardLayout; const AKeys: string;
      AEvents: TStringList);
    procedure CheckScreen(const AEncoding, AKeys, AExpected, AMessage: string);
    procedure CheckFile(const AFile, AKeys, AExpected: string);
  public
    // Pre-base matra
    [Test]
    procedure Prebase_TypedFirst_IsStoredAfterTheConsonant;
    [Test]
    procedure Prebase_WaitsAcrossHalfForms;
    [Test]
    procedure Prebase_MovesBehindRaSubscript;
    [Test]
    procedure Prebase_MovesBehindNukta;
    [Test]
    procedure Prebase_HalantAfterConsonant_WaitsForNextConsonant;
    [Test]
    procedure Prebase_WithoutConsonant_StillCommitted;
    [Test]
    procedure Prebase_Backspace_DeletesMatraFirst;
    [Test]
    procedure Prebase_SecondPrebaseKey_CommitsTheFirst;

    // Reph
    [Test]
    procedure Reph_AfterSyllable_MovesToItsStart;
    [Test]
    procedure Reph_IncludesMatrasAndPlacedPrebase;
    [Test]
    procedure Reph_OnlyCoversTheLastSyllable;
    [Test]
    procedure Reph_TypedFirst_GoesBeforeNextConsonant;
    [Test]
    procedure Reph_AndPrebase_BothTypedFirst;
    [Test]
    procedure Reph_Retype_DeletesExactlyTheSyllable;
    [Test]
    procedure Reph_AfterPassThroughKey_WaitsInsteadOfRetyping;
    [Test]
    procedure Reph_Backspace_LogicalOrder;

    // Scope
    [Test]
    procedure LegacyEncoding_KeepsVisualOrder;
    [Test]
    procedure PhoneticAndInscript_OutputUnchanged;

    // Shipped layouts
    [Test]
    procedure Real_HindiRemingtonGailCbi;
    [Test]
    procedure Real_HindiKrutiDevUnicode;
    [Test]
    procedure Real_GujaratiRemingtonIndica;
    [Test]
    procedure Real_EveryUnicodeTypewriterLayout_PlacesPrebaseAndReph;
  end;

implementation

var
  GEvents: TStringList = nil;

procedure CaptureEvent(const AAction: TEngineOutputAction; const AText: string);
begin
  if not Assigned(GEvents) then
    Exit;
  case AAction of
    eoEmitText:      GEvents.Add(AText);
    eoEmitBackspace: GEvents.Add('<bs' + IntToStr(StrToIntDef(AText, 1)) + '>');
  end;
end;

// A small Devanagari typewriter layout:
//   k=क  e=म  t=थ  x=ष (consonants)   s=स् (half-form)
//   +=्र  .=़ (nukta)   A=ा  M=ं (signs)   1=१
//   f = pre-base ि   ` = halant   Z = reph र्
function TUnicodePlacementTests.CreateLayout(const AEncoding: string): TKeyboardLayout;
var
  KM: TKeyMapping;
begin
  Result := TKeyboardLayout.Create;
  Result.LayoutID := 'synthetic-typewriter';
  Result.Name := 'Synthetic Typewriter';
  Result.Script := 'Devanagari';
  Result.Encoding := AEncoding;
  Result.FontFamily := 'Arial';
  Result.LayoutType := 'remington';

  Result.DirectMap.Add('k', 'क');
  Result.DirectMap.Add('e', 'म');
  Result.DirectMap.Add('t', 'थ');
  Result.DirectMap.Add('x', 'ष');
  Result.DirectMap.Add('s', 'स्');
  Result.DirectMap.Add('+', '्र');
  Result.DirectMap.Add('.', '़');
  Result.DirectMap.Add('A', 'ा');
  Result.DirectMap.Add('M', 'ं');
  Result.DirectMap.Add('1', '१');

  KM := Default(TKeyMapping);
  KM.Key := 'f';
  KM.Glyph := 'ि';
  KM.MapType := 'prebase';
  KM.InitMetadata;
  Result.PrebaseMap.Add('f', KM);

  KM := Default(TKeyMapping);
  KM.Key := '`';
  KM.Glyph := '्';
  KM.MapType := 'join_next';
  KM.InitMetadata;
  Result.Modifiers.Add('halant', KM);

  KM := Default(TKeyMapping);
  KM.Key := 'Z';
  KM.Glyph := 'र्';
  KM.MapType := 'move_to_cluster_start';
  KM.InitMetadata;
  Result.Modifiers.Add('reph', KM);
end;

procedure TUnicodePlacementTests.TypeIntoEvents(ALayout: TKeyboardLayout;
  const AKeys: string; AEvents: TStringList);
var
  Ch: Char;
begin
  InitEngineState;
  SetEngineEnabled(True);
  GEvents := AEvents;
  try
    SetEngineOutputHandler(CaptureEvent);
    SetActiveLayout(ALayout);
    AEvents.Clear;
    for Ch in AKeys do
      ProcessKeyChar(Ch);
  finally
    SetEngineOutputHandler(nil);
    ResetEngineState;
    SetActiveLayout(nil);
    GEvents := nil;
  end;
end;

procedure TUnicodePlacementTests.CheckScreen(const AEncoding, AKeys,
  AExpected, AMessage: string);
var
  Layout: TKeyboardLayout;
begin
  Layout := CreateLayout(AEncoding);
  try
    Assert.AreEqual(AExpected, TypeOnScreen(Layout, AKeys), AMessage);
  finally
    Layout.Free;
  end;
end;

procedure TUnicodePlacementTests.CheckFile(const AFile, AKeys, AExpected: string);
var
  Layout: TKeyboardLayout;
begin
  Layout := LayoutJson.LoadLayoutFromFile(AFile);
  try
    Assert.AreEqual(AExpected, TypeOnScreen(Layout, AKeys),
      Format('%s: keys "%s"', [ExtractFileName(AFile), AKeys]));
  finally
    Layout.Free;
  end;
end;

{ ---------------- Pre-base matra ---------------- }

procedure TUnicodePlacementTests.Prebase_TypedFirst_IsStoredAfterTheConsonant;
begin
  CheckScreen('unicode', 'fk', 'कि', 'ि typed before क must be stored as क + ि');
  CheckScreen('unicode', 'fkfe', 'किमि', 'each matra goes with its own consonant');
end;

procedure TUnicodePlacementTests.Prebase_WaitsAcrossHalfForms;
begin
  CheckScreen('unicode', 'fst', 'स्थि', 'the matra waits for the full consonant after a half-form');
  CheckScreen('unicode', 'sft', 'स्थि', 'half-form typed before the matra key gives the same result');
end;

procedure TUnicodePlacementTests.Prebase_MovesBehindRaSubscript;
begin
  CheckScreen('unicode', 'fk+', 'क्रि', 'a ra-subscript extends the cluster; the matra moves behind it');
end;

procedure TUnicodePlacementTests.Prebase_MovesBehindNukta;
begin
  CheckScreen('unicode', 'fk.', 'क़ि', 'a nukta extends the consonant; the matra moves behind it');
end;

procedure TUnicodePlacementTests.Prebase_HalantAfterConsonant_WaitsForNextConsonant;
begin
  CheckScreen('unicode', 'fk`x', 'क्षि',
    'a halant turns क into a half-form, so the matra goes after the next consonant');
end;

procedure TUnicodePlacementTests.Prebase_WithoutConsonant_StillCommitted;
begin
  // Fail-safe: a consumed matra key is never lost, even with no consonant.
  CheckScreen('unicode', 'f1', 'ि१', 'a matra with no consonant is committed before the next glyph');
  CheckScreen('unicode', 'fA', 'िा', 'a matra before a vowel sign keeps the historical order');
end;

procedure TUnicodePlacementTests.Prebase_Backspace_DeletesMatraFirst;
begin
  CheckScreen('unicode', 'fk'#8, 'क', 'Backspace deletes the placed matra (logical last) first');
  CheckScreen('unicode', 'fk'#8#8, '', 'a second Backspace deletes the consonant');
  CheckScreen('unicode', 'f'#8'k', 'क', 'Backspace cancels a pending matra without output');
end;

procedure TUnicodePlacementTests.Prebase_SecondPrebaseKey_CommitsTheFirst;
begin
  CheckScreen('unicode', 'ffk', 'िकि', 'a second matra key commits the first one as typed');
end;

{ ---------------- Reph ---------------- }

procedure TUnicodePlacementTests.Reph_AfterSyllable_MovesToItsStart;
begin
  CheckScreen('unicode', 'eZ', 'र्म', 'reph typed after म is stored before it');
  CheckScreen('unicode', 'stZ', 'र्स्थ', 'reph covers the whole conjunct cluster');
end;

procedure TUnicodePlacementTests.Reph_IncludesMatrasAndPlacedPrebase;
begin
  CheckScreen('unicode', 'eAZ', 'र्मा', 'reph after म + ा');
  CheckScreen('unicode', 'eMZ', 'र्मं', 'reph after म + ं');
  CheckScreen('unicode', 'feZ', 'र्मि', 'reph after a placed ि');
  CheckScreen('unicode', 'fk+Z', 'र्क्रि', 'reph after a re-placed ि');
end;

procedure TUnicodePlacementTests.Reph_OnlyCoversTheLastSyllable;
begin
  CheckScreen('unicode', 'keZ', 'कर्म', 'कर्म: the reph belongs to म only');
  CheckScreen('unicode', 'keAZ', 'कर्मा', 'कर्मा');
end;

procedure TUnicodePlacementTests.Reph_TypedFirst_GoesBeforeNextConsonant;
begin
  CheckScreen('unicode', 'Zk', 'र्क', 'reph typed first waits for the consonant');
  CheckScreen('unicode', 'Zke', 'र्कम', 'and the next consonant starts a new syllable');
end;

procedure TUnicodePlacementTests.Reph_AndPrebase_BothTypedFirst;
begin
  CheckScreen('unicode', 'Zfk', 'र्कि', 'reph, matra, consonant');
  CheckScreen('unicode', 'fZk', 'र्कि', 'matra, reph, consonant');
  CheckScreen('unicode', 'fkZ', 'र्कि', 'matra, consonant, reph');
end;

procedure TUnicodePlacementTests.Reph_Retype_DeletesExactlyTheSyllable;
var
  Layout: TKeyboardLayout;
  Events: TStringList;
begin
  Layout := CreateLayout('unicode');
  Events := TStringList.Create;
  try
    TypeIntoEvents(Layout, 'keAZ', Events);
    // क | म ा | delete 2 units | र् म ा
    Assert.AreEqual('क|म|ा|<bs2>|र्|म|ा', String.Join('|', Events.ToStringArray));
  finally
    Events.Free;
    Layout.Free;
  end;
end;

procedure TUnicodePlacementTests.Reph_AfterPassThroughKey_WaitsInsteadOfRetyping;
var
  Layout: TKeyboardLayout;
  Events: TStringList;
begin
  // The space passes through natively, so nothing the engine typed is next
  // to the caret: the reph must not delete anything and waits for म.
  Layout := CreateLayout('unicode');
  Events := TStringList.Create;
  try
    TypeIntoEvents(Layout, 'k Ze', Events);
    Assert.AreEqual('क|र्|म', String.Join('|', Events.ToStringArray));
  finally
    Events.Free;
    Layout.Free;
  end;
end;

procedure TUnicodePlacementTests.Reph_Backspace_LogicalOrder;
begin
  CheckScreen('unicode', 'eZ'#8, 'र्', 'Backspace after the reph move deletes म first');
  CheckScreen('unicode', 'eZ'#8#8, '', 'then the whole reph (2 units) in one press');
end;

{ ---------------- Scope ---------------- }

procedure TUnicodePlacementTests.LegacyEncoding_KeepsVisualOrder;
begin
  // Legacy fonts store text in visual order: nothing is reordered.
  CheckScreen('legacy', 'fk', 'िक', 'legacy: the matra is emitted before the consonant');
  CheckScreen('legacy', 'eZk', 'मर्क', 'legacy: the reph flushes before the next glyph');
  CheckScreen('', 'fk', 'िक', 'no declared encoding behaves as legacy');
end;

procedure TUnicodePlacementTests.PhoneticAndInscript_OutputUnchanged;
const
  Files: array[0..3] of string = (
    'layouts\hindi\hindi_phonetic.json',
    'layouts\gujarati\gujarati_phonetic.json',
    'layouts\hindi\hindi_inscript.json',
    'layouts\gujarati\gujarati_inscript.json');
var
  FileName, Keys, Joined: string;
  Layout: TKeyboardLayout;
  Pair: TPair<string, string>;
  Events: TStringList;
begin
  // These layouts have no prebase or reph rules, so placement may never
  // delete or retype anything: every key's output is emitted as-is (their
  // exact values stay pinned by the phonetic and real-layout fixtures).
  for FileName in Files do
  begin
    Layout := LayoutJson.LoadLayoutFromFile(FileName);
    Events := TStringList.Create;
    try
      Assert.AreEqual(0, Layout.PrebaseMap.Count, FileName);
      Keys := '';
      for Pair in Layout.DirectMap do
        Keys := Keys + Pair.Key;
      TypeIntoEvents(Layout, Keys + Keys, Events);
      Joined := String.Join('|', Events.ToStringArray);
      Assert.IsFalse(Joined.Contains('<bs'), FileName + ': unexpected deletion: ' + Joined);
      Assert.AreEqual(TypeSequence(Layout, Keys + Keys), TypeOnScreen(Layout, Keys + Keys),
        FileName + ': screen differs from the plain emission sequence');
    finally
      Events.Free;
      Layout.Free;
    end;
  end;
end;

{ ---------------- Shipped layouts ---------------- }

procedure TUnicodePlacementTests.Real_HindiRemingtonGailCbi;
const
  F = 'layouts\devnagari\Hindi_Remington_GAIL_CBI.json';
begin
  CheckFile(F, 'fd', 'कि');
  CheckFile(F, 'deZ', 'कर्म');
  CheckFile(F, 'eAZ', 'र्मा');
  CheckFile(F, 'fLF', 'स्थि');
  CheckFile(F, 'fd+', 'क्रि');
  CheckFile(F, 'fd`''', 'क्षि');
end;

procedure TUnicodePlacementTests.Real_HindiKrutiDevUnicode;
const
  F = 'layouts\devnagari\Hindi_KrutiDev_010_DevLys_010_Unicode.json';
begin
  CheckFile(F, 'fd', 'कि');
  CheckFile(F, 'fd`', 'क़ि');
  CheckFile(F, 'dekZ', 'कर्मा');
end;

procedure TUnicodePlacementTests.Real_GujaratiRemingtonIndica;
const
  F = 'layouts\gujarati\Gujarati_Remington_indica.json';
begin
  CheckFile(F, 'Ls', 'કિ');
  CheckFile(F, 'sd%', 'કર્મ');
  CheckFile(F, 'L:y', 'સ્થિ');
  CheckFile(F, 'd~%', 'ર્મં');
end;

procedure TUnicodePlacementTests.Real_EveryUnicodeTypewriterLayout_PlacesPrebaseAndReph;
const
  Files: array[0..10] of string = (
    'layouts\devnagari\Hindi_KrutiDev_010_DevLys_010_Unicode.json',
    'layouts\devnagari\Hindi_Remington_GAIL_CBI.json',
    'layouts\devnagari\hi-remington-gail-unicode.json',
    'layouts\gujarati\Gujarati_Godrej_Indica.json',
    'layouts\gujarati\Gujarati_Gopika_LMG_Unicode.json',
    'layouts\gujarati\Gujarati_Harikrishna_BAPS_Unicode.json',
    'layouts\gujarati\Gujarati_Remington_indica.json',
    'layouts\gujarati\Gujarati_Remington_terafont_unicode_v2.json',
    'layouts\gujarati\Gujarati_ShreeLipi_768_Unicode.json',
    'layouts\gujarati\Gujarati_Typewriter_Remington_GAIL_CBI.json',
    'layouts\gujarati\remington.json');
var
  FileName, PreKey, ConsKey, Glyph: string;
  Layout: TKeyboardLayout;
  Pre: TPair<string, TKeyMapping>;
  Cls: TPair<string, string>;
  Reph: TKeyMapping;
  Found: Boolean;
begin
  for FileName in Files do
  begin
    Layout := LayoutJson.LoadLayoutFromFile(FileName);
    try
      Assert.AreEqual('unicode', Layout.Encoding, FileName);
      Assert.IsTrue(Layout.Modifiers.TryGetValue('reph', Reph),
        FileName + ': a Unicode typewriter layout must declare its reph rule');
      Assert.AreEqual('move_to_cluster_start', Reph.MapType, FileName);
      Assert.IsFalse(Layout.PostbaseMap.ContainsValue(Reph.Glyph),
        FileName + ': the reph must not also be a plain postbase string');

      PreKey := '';
      for Pre in Layout.PrebaseMap do
        PreKey := Pre.Key;
      Assert.AreNotEqual('', PreKey, FileName + ': no prebase key');

      // Any single-character consonant key that no other rule shadows.
      Found := False;
      for Cls in Layout.DirectClasses do
        if SameText(Cls.Value, 'consonant') and (Cls.Key <> Reph.Key) and
           not Layout.PrebaseMap.ContainsKey(Cls.Key) and
           not Layout.PostbaseMap.ContainsKey(Cls.Key) and
           Layout.DirectMap.TryGetValue(Cls.Key, Glyph) and (Length(Glyph) = 1) then
        begin
          ConsKey := Cls.Key;
          Found := True;
          Break;
        end;
      Assert.IsTrue(Found, FileName + ': no plain consonant key');

      Assert.AreEqual(Glyph + Layout.PrebaseMap[PreKey].Glyph,
        TypeOnScreen(Layout, PreKey + ConsKey),
        FileName + ': matra typed first must follow the consonant');
      Assert.AreEqual(Reph.Glyph + Glyph,
        TypeOnScreen(Layout, ConsKey + Reph.Key),
        FileName + ': reph typed after the consonant must precede it');
    finally
      Layout.Free;
    end;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TUnicodePlacementTests);

end.
