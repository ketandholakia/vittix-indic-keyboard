unit UnicodeCharacterCatalog;

interface

type
  TCharacterCategory = (ccVowel, ccConsonant, ccMatra, ccSign, ccDigit, ccExtended);

  TUnicodeCharacter = record
    CodePoint: Cardinal;
    Text: string;
    Name: string;
    Aliases: string;
    Category: TCharacterCategory;
    Combining: Boolean;
    function DisplayText: string;
    function Matches(const Search: string): Boolean;
  end;

const
  CHARACTER_CATALOG_UNICODE_VERSION = '18.0.0';

// Offline catalog: all 91 assigned characters in the Gujarati block.
// Source: https://www.unicode.org/Public/18.0.0/ucd/UnicodeData.txt
// Grouping and search aliases are editor data, not Unicode properties.
function GujaratiCharacters: TArray<TUnicodeCharacter>;
function CharacterCategoryName(Category: TCharacterCategory): string;
function IsGujaratiConsonant(CodePoint: Cardinal): Boolean;
function IsGujaratiVowel(CodePoint: Cardinal): Boolean;
function UnicodeCodePoints(const Text: string): string;

implementation

uses
  System.SysUtils,
  System.Generics.Collections;

function TUnicodeCharacter.DisplayText: string;
begin
  if Combining then
    Result := #$25CC + Text
  else
    Result := Text;
end;

function TUnicodeCharacter.Matches(const Search: string): Boolean;
var
  Needle: string;
begin
  Needle := LowerCase(Trim(Search));
  Result := (Needle = '') or (Pos(Needle, LowerCase(Name)) > 0) or
    (Pos(Needle, LowerCase(Aliases)) > 0) or (Pos(Needle, Text) > 0) or
    (Pos(Needle, LowerCase('U+' + IntToHex(CodePoint, 4))) > 0);
end;

function CharacterCategoryName(Category: TCharacterCategory): string;
begin
  case Category of
    ccVowel: Result := 'Vowels';
    ccConsonant: Result := 'Consonants';
    ccMatra: Result := 'Matras';
    ccSign: Result := 'Signs';
    ccDigit: Result := 'Digits';
    ccExtended: Result := 'Extended';
  else
    Result := '';
  end;
end;

function IsGujaratiConsonant(CodePoint: Cardinal): Boolean;
begin
  Result := ((CodePoint >= $0A95) and (CodePoint <= $0AA8)) or
    ((CodePoint >= $0AAA) and (CodePoint <= $0AB0)) or
    (CodePoint = $0AB2) or (CodePoint = $0AB3) or
    ((CodePoint >= $0AB5) and (CodePoint <= $0AB9)) or (CodePoint = $0AF9);
end;

function IsGujaratiVowel(CodePoint: Cardinal): Boolean;
begin
  Result := ((CodePoint >= $0A85) and (CodePoint <= $0A8D)) or
    (CodePoint = $0A8F) or (CodePoint = $0A90) or (CodePoint = $0A91) or
    (CodePoint = $0A93) or (CodePoint = $0A94) or
    (CodePoint = $0AE0) or (CodePoint = $0AE1);
end;

function UnicodeCodePoints(const Text: string): string;
var
  I: Integer;
  Code: Cardinal;
begin
  Result := '';
  I := 1;
  while I <= Length(Text) do
  begin
    Code := Ord(Text[I]);
    if (Code >= $D800) and (Code <= $DBFF) and (I < Length(Text)) and
      (Ord(Text[I + 1]) >= $DC00) and (Ord(Text[I + 1]) <= $DFFF) then
    begin
      Code := $10000 + (Code - $D800) * $400 + Ord(Text[I + 1]) - $DC00;
      Inc(I);
    end;
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + 'U+' + IntToHex(Code, 4);
    Inc(I);
  end;
end;

function GujaratiCharacters: TArray<TUnicodeCharacter>;
var
  Items: TList<TUnicodeCharacter>;
  procedure Add(Code: Word; const Name: string; Category: TCharacterCategory;
    Combining: Boolean = False; const Aliases: string = '');
  var
    Item: TUnicodeCharacter;
  begin
    Item.CodePoint := Code;
    Item.Text := WideChar(Code);
    Item.Name := 'GUJARATI ' + Name;
    Item.Category := Category;
    Item.Combining := Combining;
    Item.Aliases := Aliases;
    Items.Add(Item);
  end;
begin
  Items := TList<TUnicodeCharacter>.Create;
  try
    Add($0A81, 'SIGN CANDRABINDU', ccSign, True, 'chandrabindu nasal');
    Add($0A82, 'SIGN ANUSVARA', ccSign, True, 'anuswar nasal');
    Add($0A83, 'SIGN VISARGA', ccSign, True);
    Add($0A85, 'LETTER A', ccVowel);
    Add($0A86, 'LETTER AA', ccVowel);
    Add($0A87, 'LETTER I', ccVowel);
    Add($0A88, 'LETTER II', ccVowel, False, 'ee');
    Add($0A89, 'LETTER U', ccVowel);
    Add($0A8A, 'LETTER UU', ccVowel, False, 'oo');
    Add($0A8B, 'LETTER VOCALIC R', ccVowel, False, 'ri sanskrit');
    Add($0A8C, 'LETTER VOCALIC L', ccVowel, False, 'sanskrit');
    Add($0A8D, 'VOWEL CANDRA E', ccVowel, False, 'chandra e');
    Add($0A8F, 'LETTER E', ccVowel);
    Add($0A90, 'LETTER AI', ccVowel);
    Add($0A91, 'VOWEL CANDRA O', ccVowel, False, 'chandra o');
    Add($0A93, 'LETTER O', ccVowel);
    Add($0A94, 'LETTER AU', ccVowel);
    Add($0A95, 'LETTER KA', ccConsonant);
    Add($0A96, 'LETTER KHA', ccConsonant);
    Add($0A97, 'LETTER GA', ccConsonant);
    Add($0A98, 'LETTER GHA', ccConsonant);
    Add($0A99, 'LETTER NGA', ccConsonant);
    Add($0A9A, 'LETTER CA', ccConsonant, False, 'cha');
    Add($0A9B, 'LETTER CHA', ccConsonant, False, 'chha');
    Add($0A9C, 'LETTER JA', ccConsonant);
    Add($0A9D, 'LETTER JHA', ccConsonant);
    Add($0A9E, 'LETTER NYA', ccConsonant);
    Add($0A9F, 'LETTER TTA', ccConsonant);
    Add($0AA0, 'LETTER TTHA', ccConsonant);
    Add($0AA1, 'LETTER DDA', ccConsonant);
    Add($0AA2, 'LETTER DDHA', ccConsonant);
    Add($0AA3, 'LETTER NNA', ccConsonant);
    Add($0AA4, 'LETTER TA', ccConsonant);
    Add($0AA5, 'LETTER THA', ccConsonant);
    Add($0AA6, 'LETTER DA', ccConsonant);
    Add($0AA7, 'LETTER DHA', ccConsonant);
    Add($0AA8, 'LETTER NA', ccConsonant);
    Add($0AAA, 'LETTER PA', ccConsonant);
    Add($0AAB, 'LETTER PHA', ccConsonant, False, 'fa');
    Add($0AAC, 'LETTER BA', ccConsonant);
    Add($0AAD, 'LETTER BHA', ccConsonant);
    Add($0AAE, 'LETTER MA', ccConsonant);
    Add($0AAF, 'LETTER YA', ccConsonant);
    Add($0AB0, 'LETTER RA', ccConsonant);
    Add($0AB2, 'LETTER LA', ccConsonant);
    Add($0AB3, 'LETTER LLA', ccConsonant);
    Add($0AB5, 'LETTER VA', ccConsonant);
    Add($0AB6, 'LETTER SHA', ccConsonant);
    Add($0AB7, 'LETTER SSA', ccConsonant, False, 'sha retroflex');
    Add($0AB8, 'LETTER SA', ccConsonant);
    Add($0AB9, 'LETTER HA', ccConsonant);
    Add($0ABC, 'SIGN NUKTA', ccSign, True);
    Add($0ABD, 'SIGN AVAGRAHA', ccSign);
    Add($0ABE, 'VOWEL SIGN AA', ccMatra, True);
    Add($0ABF, 'VOWEL SIGN I', ccMatra, True);
    Add($0AC0, 'VOWEL SIGN II', ccMatra, True, 'ee');
    Add($0AC1, 'VOWEL SIGN U', ccMatra, True);
    Add($0AC2, 'VOWEL SIGN UU', ccMatra, True, 'oo');
    Add($0AC3, 'VOWEL SIGN VOCALIC R', ccMatra, True, 'ri');
    Add($0AC4, 'VOWEL SIGN VOCALIC RR', ccMatra, True, 'sanskrit');
    Add($0AC5, 'VOWEL SIGN CANDRA E', ccMatra, True, 'chandra e');
    Add($0AC7, 'VOWEL SIGN E', ccMatra, True);
    Add($0AC8, 'VOWEL SIGN AI', ccMatra, True);
    Add($0AC9, 'VOWEL SIGN CANDRA O', ccMatra, True, 'chandra o');
    Add($0ACB, 'VOWEL SIGN O', ccMatra, True);
    Add($0ACC, 'VOWEL SIGN AU', ccMatra, True);
    Add($0ACD, 'SIGN VIRAMA', ccSign, True, 'halant half remove inherent vowel');
    Add($0AD0, 'OM', ccSign);
    Add($0AE0, 'LETTER VOCALIC RR', ccVowel, False, 'sanskrit');
    Add($0AE1, 'LETTER VOCALIC LL', ccVowel, False, 'sanskrit');
    Add($0AE2, 'VOWEL SIGN VOCALIC L', ccMatra, True, 'sanskrit');
    Add($0AE3, 'VOWEL SIGN VOCALIC LL', ccMatra, True, 'sanskrit');
    Add($0AE6, 'DIGIT ZERO', ccDigit, False, '0');
    Add($0AE7, 'DIGIT ONE', ccDigit, False, '1');
    Add($0AE8, 'DIGIT TWO', ccDigit, False, '2');
    Add($0AE9, 'DIGIT THREE', ccDigit, False, '3');
    Add($0AEA, 'DIGIT FOUR', ccDigit, False, '4');
    Add($0AEB, 'DIGIT FIVE', ccDigit, False, '5');
    Add($0AEC, 'DIGIT SIX', ccDigit, False, '6');
    Add($0AED, 'DIGIT SEVEN', ccDigit, False, '7');
    Add($0AEE, 'DIGIT EIGHT', ccDigit, False, '8');
    Add($0AEF, 'DIGIT NINE', ccDigit, False, '9');
    Add($0AF0, 'ABBREVIATION SIGN', ccSign);
    Add($0AF1, 'RUPEE SIGN', ccSign, False, 'currency');
    Add($0AF9, 'LETTER ZHA', ccExtended, False, 'avestan consonant');
    Add($0AFA, 'SIGN SUKUN', ccExtended, True, 'arabic');
    Add($0AFB, 'SIGN SHADDA', ccExtended, True, 'arabic');
    Add($0AFC, 'SIGN MADDAH', ccExtended, True, 'arabic');
    Add($0AFD, 'SIGN THREE-DOT NUKTA ABOVE', ccExtended, True);
    Add($0AFE, 'SIGN CIRCLE NUKTA ABOVE', ccExtended, True);
    Add($0AFF, 'SIGN TWO-CIRCLE NUKTA ABOVE', ccExtended, True);
    Result := Items.ToArray;
  finally
    Items.Free;
  end;
end;

end.
