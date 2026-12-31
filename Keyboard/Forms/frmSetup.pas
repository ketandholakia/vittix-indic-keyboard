unit frmSetup;

{ First-run setup: pick a layout, tick the apps to type in, try it. The form
  only collects choices; the tray applies them. }

interface

uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  Vcl.CheckLst,
  Vcl.Dialogs,
  SetupLogic;

type
  TSetupLayout = record
    ID: string;
    Name: string;
    FontFamily: string;
  end;

  TSetupLayoutChosen = reference to procedure(const ALayoutID: string);

  TfrmSetup = class(TForm)
    lblLayout: TLabel;
    cboLayout: TComboBox;
    lblFontNote: TLabel;
    lblApps: TLabel;
    lstApps: TCheckListBox;
    btnAddApp: TButton;
    lblTry: TLabel;
    memTry: TMemo;
    lblHotkey: TLabel;
    btnFinish: TButton;
    btnSkip: TButton;
    procedure cboLayoutChange(Sender: TObject);
    procedure lstAppsClickCheck(Sender: TObject);
    procedure btnAddAppClick(Sender: TObject);
  private
    FLayouts: TArray<TSetupLayout>;
    FApps: TArray<TSetupApp>;
    FOnLayoutChosen: TSetupLayoutChosen;
    procedure AddApp(const AApp: TSetupApp; AChecked: Boolean);
    procedure ShowLayoutFont;
    procedure UpdateFinish;
  public
    procedure Setup(const ALayouts: TArray<TSetupLayout>;
      const ASelectedID: string; const AApps: TArray<TSetupApp>;
      const ACheckedText, AToggleHotkey: string);
    function SelectedLayoutID: string;
    function ListedApps: TArray<string>;
    function CheckedApps: TArray<string>;
    property OnLayoutChosen: TSetupLayoutChosen
      read FOnLayoutChosen write FOnLayoutChosen;
  end;

implementation

{$R *.dfm}

procedure TfrmSetup.Setup(const ALayouts: TArray<TSetupLayout>;
  const ASelectedID: string; const AApps: TArray<TSetupApp>;
  const ACheckedText, AToggleHotkey: string);
var
  I: Integer;
  App: TSetupApp;
  Allowed: TArray<string>;
  Name: string;
  Checked: Boolean;
begin
  FLayouts := ALayouts;
  cboLayout.Items.Clear;
  for I := 0 to High(FLayouts) do
  begin
    cboLayout.Items.Add(FLayouts[I].Name);
    if SameText(FLayouts[I].ID, ASelectedID) then
      cboLayout.ItemIndex := I;
  end;
  if (cboLayout.ItemIndex < 0) and (cboLayout.Items.Count > 0) then
    cboLayout.ItemIndex := 0;

  Allowed := ACheckedText.Split([',', ';', #13, #10]);
  FApps := nil;
  lstApps.Items.Clear;
  for App in AApps do
  begin
    Checked := False;
    for Name in Allowed do
      Checked := Checked or SameText(Trim(Name), App.ExeName);
    AddApp(App, Checked);
  end;

  lblHotkey.Caption := AToggleHotkey + ' switches typing on and off.';
  ShowLayoutFont;
  UpdateFinish;
end;

procedure TfrmSetup.AddApp(const AApp: TSetupApp; AChecked: Boolean);
var
  Caption: string;
begin
  Caption := AApp.Title;
  if not SameText(AApp.Title, AApp.ExeName) then
    Caption := Caption + '  (' + AApp.ExeName + ')';
  FApps := FApps + [AApp];
  lstApps.Checked[lstApps.Items.Add(Caption)] := AChecked;
end;

procedure TfrmSetup.ShowLayoutFont;
var
  Font: string;
begin
  lblFontNote.Caption := '';
  memTry.Font.Name := 'Segoe UI';
  if cboLayout.ItemIndex < 0 then
  begin
    lblFontNote.Caption := 'No layouts were loaded.';
    Exit;
  end;

  Font := FLayouts[cboLayout.ItemIndex].FontFamily;
  if Font = '' then
    Exit;
  if Screen.Fonts.IndexOf(Font) >= 0 then
  begin
    memTry.Font.Name := Font;
    lblFontNote.Caption := 'Use the font "' + Font +
      '" in your documents with this layout.';
  end
  else
    lblFontNote.Caption := 'The font "' + Font + '" is not installed, so ' +
      'typed text will not look right. Install it or choose another layout.';
end;

procedure TfrmSetup.UpdateFinish;
begin
  // Without an app nothing is translated, which is what this window is for.
  btnFinish.Enabled := Length(CheckedApps) > 0;
end;

procedure TfrmSetup.cboLayoutChange(Sender: TObject);
begin
  ShowLayoutFont;
  memTry.Clear;
  if Assigned(FOnLayoutChosen) then
    FOnLayoutChosen(SelectedLayoutID);
end;

procedure TfrmSetup.lstAppsClickCheck(Sender: TObject);
begin
  UpdateFinish;
end;

procedure TfrmSetup.btnAddAppClick(Sender: TObject);
var
  Dialog: TOpenDialog;
  App: TSetupApp;
  I: Integer;
begin
  Dialog := TOpenDialog.Create(Self);
  try
    Dialog.Title := 'Choose an app to type in';
    Dialog.Filter := 'Applications (*.exe)|*.exe';
    Dialog.Options := Dialog.Options + [ofFileMustExist];
    if not Dialog.Execute then
      Exit;
    App.ExeName := ExtractFileName(Dialog.FileName);
    App.Title := App.ExeName;
  finally
    Dialog.Free;
  end;

  for I := 0 to High(FApps) do
    if SameText(FApps[I].ExeName, App.ExeName) then
    begin
      lstApps.Checked[I] := True;
      lstApps.ItemIndex := I;
      UpdateFinish;
      Exit;
    end;
  AddApp(App, True);
  lstApps.ItemIndex := lstApps.Items.Count - 1;
  UpdateFinish;
end;

function TfrmSetup.SelectedLayoutID: string;
begin
  Result := '';
  if cboLayout.ItemIndex >= 0 then
    Result := FLayouts[cboLayout.ItemIndex].ID;
end;

function TfrmSetup.ListedApps: TArray<string>;
var
  App: TSetupApp;
begin
  Result := nil;
  for App in FApps do
    Result := Result + [App.ExeName];
end;

function TfrmSetup.CheckedApps: TArray<string>;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to High(FApps) do
    if lstApps.Checked[I] then
      Result := Result + [FApps[I].ExeName];
end;

end.
