unit CharacterComposer;

interface

function CanAddGujaratiHalant(const Text: string): Boolean;
function AddGujaratiHalant(const Text: string): string;
function RemoveLastCodePoint(const Text: string): string;
function GujaratiOutputClass(const Text: string): string;

implementation

uses
  System.SysUtils,
  UnicodeCharacterCatalog;

function CanAddGujaratiHalant(const Text: string): Boolean;
begin
  Result := (Text <> '') and IsGujaratiConsonant(Ord(Text[Length(Text)]));
end;

function AddGujaratiHalant(const Text: string): string;
begin
  if not CanAddGujaratiHalant(Text) then
    raise EArgumentException.Create('Add halant after a Gujarati consonant.');
  Result := Text + #$0ACD;
end;

function RemoveLastCodePoint(const Text: string): string;
var
  Count: Integer;
begin
  Count := Length(Text);
  if Count = 0 then
    Exit('');
  if (Count > 1) and (Ord(Text[Count]) >= $DC00) and
    (Ord(Text[Count]) <= $DFFF) and (Ord(Text[Count - 1]) >= $D800) and
    (Ord(Text[Count - 1]) <= $DBFF) then
    Dec(Count);
  Result := Copy(Text, 1, Count - 1);
end;

function GujaratiOutputClass(const Text: string): string;
begin
  // A trailing halant or matra ends the engine's consonant context. In
  // particular, marking C+halant as a consonant would add a second halant
  // before the next consonant in an auto-halant phonetic layout.
  Result := 'other';
  if Text = '' then
    Exit;
  if IsGujaratiConsonant(Ord(Text[Length(Text)])) then
    Result := 'consonant'
  else if (Length(Text) = 1) and IsGujaratiVowel(Ord(Text[1])) then
    Result := 'vowel';
end;

end.
