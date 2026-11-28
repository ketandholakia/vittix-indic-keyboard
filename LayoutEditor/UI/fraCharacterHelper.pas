unit fraCharacterHelper;

interface

uses
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  Vcl.ExtCtrls,
  Vcl.Grids,
  LayoutModel,
  UnicodeCharacterCatalog;

type
  TCharacterAssignEvent = procedure(Sender: TObject;
    const KeyName, OutputText: string) of object;

  TfraCharacterHelper = class(TFrame)
    pnlFilters: TPanel;
    lblHelperStatus: TLabel;
    edtSearch: TEdit;
    cboCategory: TComboBox;
    chkUnassigned: TCheckBox;
    pnlComposer: TPanel;
    lblCharacter: TLabel;
    btnUse: TButton;
    btnAppend: TButton;
    edtOutput: TEdit;
    lblCodePoints: TLabel;
    btnHalant: TButton;
    btnRemove: TButton;
    btnClear: TButton;
    lblAssignments: TLabel;
    btnAssign: TButton;
    grdPalette: TDrawGrid;
    procedure FilterChange(Sender: TObject);
    procedure PaletteDrawCell(Sender: TObject; ACol, ARow: Integer;
      Rect: TRect; State: TGridDrawState);
    procedure PaletteSelectCell(Sender: TObject; ACol, ARow: Integer;
      var CanSelect: Boolean);
    procedure PaletteDblClick(Sender: TObject);
    procedure UseClick(Sender: TObject);
    procedure AppendClick(Sender: TObject);
    procedure OutputChange(Sender: TObject);
    procedure HalantClick(Sender: TObject);
    procedure RemoveClick(Sender: TObject);
    procedure ClearClick(Sender: TObject);
    procedure AssignClick(Sender: TObject);
  private
    FCharacters: TArray<TUnicodeCharacter>;
    FVisible: TArray<Integer>;
    FAssignments: TDictionary<string, string>;
    FSelected: Integer;
    FAvailable: Boolean;
    FReady: Boolean;
    FRebuilding: Boolean;
    FTargetKey: string;
    FTargetConflict: string;
    FGlyphFont: string;
    FOnAssign: TCharacterAssignEvent;
    procedure RebuildPalette;
    procedure UpdateDetails;
    function ItemAt(ACol, ARow: Integer): Integer;
  protected
    procedure Resize; override;
    procedure CreateWnd; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    // Copies assignment data; never retains a layout pointer across undo/open.
    procedure RefreshContext(Layout: TKeyboardLayout; const SelectedKey: string);
    property OnAssign: TCharacterAssignEvent read FOnAssign write FOnAssign;
  end;

implementation

uses
  Winapi.Windows,
  System.SysUtils,
  System.Math,
  Vcl.Graphics,
  Vcl.Themes,
  CharacterComposer,
  CharacterAssignment;

{$R *.dfm}

constructor TfraCharacterHelper.Create(AOwner: TComponent);
begin
  inherited;
  FSelected := -1;
  FCharacters := GujaratiCharacters;
  FAssignments := TDictionary<string, string>.Create;
  FGlyphFont := 'Nirmala UI';
end;

destructor TfraCharacterHelper.Destroy;
begin
  FreeAndNil(FAssignments);
  inherited;
end;

procedure TfraCharacterHelper.RefreshContext(Layout: TKeyboardLayout;
  const SelectedKey: string);
var
  NewAssignments: TDictionary<string, string>;
  Category: TCharacterCategory;
begin
  // Native combo box items create HWNDs. Wait until the frame is parented;
  // populating them in the constructor raises "has no parent window".
  if not Assigned(Parent) then
    Exit;
  if not FReady then
  begin
    cboCategory.Items.Add('All characters');
    for Category := Low(TCharacterCategory) to High(TCharacterCategory) do
      cboCategory.Items.Add(CharacterCategoryName(Category));
    cboCategory.ItemIndex := 0;
    FReady := True;
  end;
  FAvailable := SupportsCharacterHelper(Layout);
  FTargetKey := SelectedKey;
  FTargetConflict := CharacterAssignmentConflict(Layout, SelectedKey);
  NewAssignments := CharacterAssignmentIndex(Layout);
  FAssignments.Free;
  FAssignments := NewAssignments;
  FGlyphFont := 'Nirmala UI';
  if Assigned(Layout) and (Layout.FontFamily <> '') and FAvailable then
    FGlyphFont := Layout.FontFamily;
  edtOutput.Font.Name := FGlyphFont;
  edtOutput.Font.Size := 20;

  if not Assigned(Layout) then
    lblHelperStatus.Caption := 'Character helper - open or create a Gujarati Unicode layout.'
  else if not SameText(Layout.Encoding, 'unicode') then
    lblHelperStatus.Caption := 'Character helper - available for Unicode layouts; this layout uses legacy encoding.'
  else if not SameText(Layout.Script, 'Gujarati') then
    lblHelperStatus.Caption := 'Character helper - Gujarati is available in this version.'
  else
    lblHelperStatus.Caption := 'Gujarati character helper - choose a character, then double-click its destination key.';
  if FAvailable and (FTargetConflict <> '') then
    lblHelperStatus.Caption := 'Key ' + FTargetKey + ' uses ' + FTargetConflict +
      '. Edit its mapping tab or select another key.';

  edtSearch.Enabled := FAvailable;
  cboCategory.Enabled := FAvailable;
  chkUnassigned.Enabled := FAvailable;
  grdPalette.Enabled := FAvailable;
  edtOutput.Enabled := FAvailable;
  if not FAvailable then
    edtOutput.Clear;
  RebuildPalette;
end;

function TfraCharacterHelper.ItemAt(ACol, ARow: Integer): Integer;
var
  Index: Integer;
begin
  Index := ARow * grdPalette.ColCount + ACol;
  if (Index >= 0) and (Index < Length(FVisible)) then
    Result := FVisible[Index]
  else
    Result := -1;
end;

procedure TfraCharacterHelper.RebuildPalette;
var
  Items: TList<Integer>;
  I, Selection: Integer;
begin
  if FRebuilding or not FReady or not Assigned(FAssignments) or not HandleAllocated then
    Exit;
  FRebuilding := True;
  Items := TList<Integer>.Create;
  try
    for I := 0 to High(FCharacters) do
      if FAvailable and FCharacters[I].Matches(edtSearch.Text) and
        ((cboCategory.ItemIndex <= 0) or
         (Ord(FCharacters[I].Category) = cboCategory.ItemIndex - 1)) and
        (not chkUnassigned.Checked or
         not FAssignments.ContainsKey(FCharacters[I].Text)) then
        Items.Add(I);
    FVisible := Items.ToArray;
    grdPalette.ColCount := Max(1, grdPalette.ClientWidth div MulDiv(58, CurrentPPI, 96));
    grdPalette.DefaultColWidth := Max(1,
      (grdPalette.ClientWidth - grdPalette.ColCount) div grdPalette.ColCount);
    grdPalette.DefaultRowHeight := MulDiv(64, CurrentPPI, 96);
    grdPalette.RowCount := Max(1,
      (Length(FVisible) + grdPalette.ColCount - 1) div grdPalette.ColCount);
    Selection := Items.IndexOf(FSelected);
    if Selection < 0 then
      Selection := 0;
    if Length(FVisible) > 0 then
    begin
      FSelected := FVisible[Selection];
      grdPalette.Col := Selection mod grdPalette.ColCount;
      grdPalette.Row := Selection div grdPalette.ColCount;
    end
    else
      FSelected := -1;
    grdPalette.Invalidate;
  finally
    Items.Free;
    FRebuilding := False;
  end;
  UpdateDetails;
end;

procedure TfraCharacterHelper.FilterChange(Sender: TObject);
begin
  RebuildPalette;
end;

procedure TfraCharacterHelper.Resize;
begin
  inherited;
  RebuildPalette;
end;

procedure TfraCharacterHelper.CreateWnd;
begin
  inherited;
  RebuildPalette;
end;

procedure TfraCharacterHelper.PaletteDrawCell(Sender: TObject;
  ACol, ARow: Integer; Rect: TRect; State: TGridDrawState);
var
  Index: Integer;
  GlyphRect, CodeRect: TRect;
  Caption: string;
begin
  Index := ItemAt(ACol, ARow);
  with grdPalette.Canvas do
  begin
    Brush.Color := grdPalette.Color;
    Font.Assign(grdPalette.Font);
    if (gdSelected in State) and (Index >= 0) then
    begin
      Brush.Color := StyleServices.GetSystemColor(clHighlight);
      Font.Color := StyleServices.GetSystemColor(clHighlightText);
    end;
    FillRect(Rect);
    if Index < 0 then
      Exit;
    GlyphRect := Rect;
    GlyphRect.Bottom := Rect.Bottom - MulDiv(19, CurrentPPI, 96);
    Font.Name := FGlyphFont;
    Font.Size := 20;
    Caption := FCharacters[Index].DisplayText;
    DrawText(Handle, PChar(Caption), Length(Caption), GlyphRect,
      DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
    CodeRect := Rect;
    CodeRect.Top := GlyphRect.Bottom;
    Font.Name := Self.Font.Name;
    Font.Size := 8;
    Caption := IntToHex(FCharacters[Index].CodePoint, 4);
    if FAssignments.ContainsKey(FCharacters[Index].Text) then
      Caption := Caption + ' *';
    DrawText(Handle, PChar(Caption), Length(Caption), CodeRect,
      DT_CENTER or DT_VCENTER or DT_SINGLELINE or DT_NOPREFIX);
  end;
end;

procedure TfraCharacterHelper.PaletteSelectCell(Sender: TObject;
  ACol, ARow: Integer; var CanSelect: Boolean);
begin
  if FRebuilding then
    Exit;
  CanSelect := ItemAt(ACol, ARow) >= 0;
  if CanSelect then
  begin
    FSelected := ItemAt(ACol, ARow);
    UpdateDetails;
  end;
end;

procedure TfraCharacterHelper.UpdateDetails;
var
  AssignedTo: string;
begin
  if not Assigned(FAssignments) then
    Exit;
  if FSelected >= 0 then
    lblCharacter.Caption := FCharacters[FSelected].Name
  else if FAvailable then
    lblCharacter.Caption := 'No matching characters.'
  else
    lblCharacter.Caption := 'Choose a Gujarati Unicode layout to use the palette.';
  lblCharacter.Hint := lblCharacter.Caption;
  btnUse.Enabled := FAvailable and (FSelected >= 0);
  btnAppend.Enabled := btnUse.Enabled;
  btnHalant.Enabled := FAvailable and CanAddGujaratiHalant(edtOutput.Text);
  btnRemove.Enabled := FAvailable and (edtOutput.Text <> '');
  btnClear.Enabled := btnRemove.Enabled;
  lblCodePoints.Caption := UnicodeCodePoints(edtOutput.Text);
  lblCodePoints.Hint := lblCodePoints.Caption;
  if edtOutput.Text = '' then
    lblAssignments.Caption := 'Tiles marked * already have assignments.'
  else if FAssignments.TryGetValue(edtOutput.Text, AssignedTo) then
    lblAssignments.Caption := 'Assigned: ' + AssignedTo
  else
    lblAssignments.Caption := 'This output is not assigned yet.';
  lblAssignments.Hint := lblAssignments.Caption;
  btnAssign.Enabled := FAvailable and (FTargetKey <> '') and
    (FTargetConflict = '') and (edtOutput.Text <> '');
  if FTargetKey = '' then
    btnAssign.Caption := 'Select a keyboard key first'
  else
    btnAssign.Caption := 'Assign direct output to ' + FTargetKey;
end;

procedure TfraCharacterHelper.PaletteDblClick(Sender: TObject);
begin
  if not FAvailable or (FSelected < 0) then
    Exit;
  UseClick(Sender);
  AssignClick(Sender);
end;

procedure TfraCharacterHelper.UseClick(Sender: TObject);
begin
  if FAvailable and (FSelected >= 0) then
    edtOutput.Text := FCharacters[FSelected].Text;
end;

procedure TfraCharacterHelper.AppendClick(Sender: TObject);
begin
  if FAvailable and (FSelected >= 0) then
    edtOutput.Text := edtOutput.Text + FCharacters[FSelected].Text;
end;

procedure TfraCharacterHelper.OutputChange(Sender: TObject);
begin
  UpdateDetails;
end;

procedure TfraCharacterHelper.HalantClick(Sender: TObject);
begin
  if FAvailable and CanAddGujaratiHalant(edtOutput.Text) then
    edtOutput.Text := AddGujaratiHalant(edtOutput.Text);
end;

procedure TfraCharacterHelper.RemoveClick(Sender: TObject);
begin
  edtOutput.Text := RemoveLastCodePoint(edtOutput.Text);
end;

procedure TfraCharacterHelper.ClearClick(Sender: TObject);
begin
  edtOutput.Clear;
end;

procedure TfraCharacterHelper.AssignClick(Sender: TObject);
var
  KeyName, OutputText: string;
begin
  if btnAssign.Enabled and Assigned(FOnAssign) then
  begin
    // The callback refreshes this frame. Keep its inputs stable even if that
    // refresh changes the selected key or the output during assignment.
    KeyName := FTargetKey;
    OutputText := edtOutput.Text;
    FOnAssign(Self, KeyName, OutputText);
  end;
end;

end.
