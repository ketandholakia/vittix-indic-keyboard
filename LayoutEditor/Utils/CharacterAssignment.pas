unit CharacterAssignment;

interface

uses
  System.Generics.Collections,
  LayoutModel;

function SupportsCharacterHelper(Layout: TKeyboardLayout): Boolean;
function CharacterAssignmentConflict(Layout: TKeyboardLayout; const KeyName: string): string;
function CharacterAssignmentIndex(Layout: TKeyboardLayout): TDictionary<string, string>;
procedure ValidateCharacterAssignment(Layout: TKeyboardLayout;
  const KeyName, OutputText: string);
procedure AssignCharacterOutput(Layout: TKeyboardLayout;
  const KeyName, OutputText: string);

implementation

uses
  System.SysUtils,
  System.Generics.Defaults,
  UnicodeCharacterCatalog,
  CharacterComposer;

function SupportsCharacterHelper(Layout: TKeyboardLayout): Boolean;
begin
  Result := Assigned(Layout) and SameText(Layout.Script, 'Gujarati') and
    SameText(Layout.Encoding, 'unicode');
end;

function CharacterAssignmentConflict(Layout: TKeyboardLayout; const KeyName: string): string;
var
  Mapping: TKeyMapping;
begin
  Result := '';
  if not Assigned(Layout) or (KeyName = '') then
    Exit;
  if Layout.PrebaseMap.ContainsKey(KeyName) then
    Exit('Prebase');
  if Layout.PostbaseMap.ContainsKey(KeyName) then
    Exit('Postbase');
  for Mapping in Layout.Modifiers.Values do
    if Mapping.Key = KeyName then
      Exit('Modifiers');
end;

function CharacterAssignmentIndex(Layout: TKeyboardLayout): TDictionary<string, string>;
var
  Keys: TArray<string>;
  Key: string;
  Mapping: TKeyMapping;
  procedure Add(const Text, Description: string);
  var
    Previous: string;
  begin
    if Text = '' then
      Exit;
    if Result.TryGetValue(Text, Previous) then
      Result[Text] := Previous + ', ' + Description
    else
      Result.Add(Text, Description);
  end;
begin
  Result := TDictionary<string, string>.Create;
  try
    if not Assigned(Layout) then
      Exit;
    Keys := Layout.DirectMap.Keys.ToArray;
    TArray.Sort<string>(Keys, TStringComparer.Ordinal);
    for Key in Keys do
      Add(Layout.DirectMap[Key], 'Direct ' + Key);
    Keys := Layout.PrebaseMap.Keys.ToArray;
    TArray.Sort<string>(Keys, TStringComparer.Ordinal);
    for Key in Keys do
      Add(Layout.PrebaseMap[Key].Glyph, 'Prebase ' + Layout.PrebaseMap[Key].Key);
    Keys := Layout.PostbaseMap.Keys.ToArray;
    TArray.Sort<string>(Keys, TStringComparer.Ordinal);
    for Key in Keys do
      Add(Layout.PostbaseMap[Key], 'Postbase ' + Key);
    Keys := Layout.Modifiers.Keys.ToArray;
    TArray.Sort<string>(Keys, TStringComparer.Ordinal);
    for Key in Keys do
    begin
      Mapping := Layout.Modifiers[Key];
      if (Key = 'halant') or (Key = 'reph') or
        SameText(Mapping.MapType, 'join_next') or
        SameText(Mapping.MapType, 'move_to_cluster_start') then
        Add(Mapping.Glyph, 'Modifier ' + Mapping.Key);
    end;
    // Deprecated multi-key sequences are deliberately excluded: the runtime
    // does not execute them, so they must not mark a character as available.
  except
    Result.Free;
    raise;
  end;
end;

procedure ValidateCharacterAssignment(Layout: TKeyboardLayout;
  const KeyName, OutputText: string);
var
  Item: TUnicodeCharacter;
  ValidChars: string;
  Ch: Char;
begin
  if not SupportsCharacterHelper(Layout) then
    raise EArgumentException.Create('The character helper requires a Gujarati Unicode layout.');
  if (Length(KeyName) <> 1) or (Ord(KeyName[1]) < 33) or
    (Ord(KeyName[1]) > 126) then
    raise EArgumentException.Create('Select a printable keyboard key first.');
  if OutputText = '' then
    raise EArgumentException.Create('Choose a character or build an output first.');
  if CharacterAssignmentConflict(Layout, KeyName) <> '' then
    raise EArgumentException.Create('This key has contextual behavior. Edit its ' +
      CharacterAssignmentConflict(Layout, KeyName) + ' mapping or choose another key.');
  ValidChars := '';
  for Item in GujaratiCharacters do
    ValidChars := ValidChars + Item.Text;
  for Ch in OutputText do
    if Pos(Ch, ValidChars) = 0 then
      raise EArgumentException.Create('Output must contain assigned Gujarati characters only.');
end;

procedure AssignCharacterOutput(Layout: TKeyboardLayout;
  const KeyName, OutputText: string);
begin
  ValidateCharacterAssignment(Layout, KeyName, OutputText);
  Layout.DirectMap.AddOrSetValue(KeyName, OutputText);
  // Preserve the behavior of layouts that do not opt into classification.
  // For classified layouts, replacing a vowel with a half-consonant must not
  // retain a stale vowel class or introduce duplicate automatic halants.
  if Layout.DirectClasses.Count > 0 then
    Layout.DirectClasses.AddOrSetValue(KeyName, GujaratiOutputClass(OutputText));
end;

end.
