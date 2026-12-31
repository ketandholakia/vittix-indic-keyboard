object frmSetup: TfrmSetup
  Left = 0
  Top = 0
  BorderStyle = bsDialog
  Caption = 'Set up Vittix Indic Keyboard'
  ClientHeight = 524
  ClientWidth = 480
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poScreenCenter
  TextHeight = 15
  object lblLayout: TLabel
    Left = 20
    Top = 16
    Width = 150
    Height = 15
    Caption = '1. Choose a keyboard layout'
    FocusControl = cboLayout
  end
  object cboLayout: TComboBox
    Left = 20
    Top = 36
    Width = 440
    Height = 23
    Style = csDropDownList
    DropDownCount = 16
    TabOrder = 0
    OnChange = cboLayoutChange
  end
  object lblFontNote: TLabel
    Left = 20
    Top = 64
    Width = 440
    Height = 32
    AutoSize = False
    WordWrap = True
  end
  object lblApps: TLabel
    Left = 20
    Top = 104
    Width = 250
    Height = 15
    Caption = '2. Tick the apps you want to type in'
    FocusControl = lstApps
  end
  object lstApps: TCheckListBox
    Left = 20
    Top = 124
    Width = 440
    Height = 170
    ItemHeight = 17
    TabOrder = 1
    OnClickCheck = lstAppsClickCheck
  end
  object btnAddApp: TButton
    Left = 20
    Top = 302
    Width = 160
    Height = 27
    Caption = '&Add another app...'
    TabOrder = 2
    OnClick = btnAddAppClick
  end
  object lblTry: TLabel
    Left = 20
    Top = 344
    Width = 200
    Height = 15
    Caption = '3. Try typing here'
    FocusControl = memTry
  end
  object memTry: TMemo
    Left = 20
    Top = 364
    Width = 440
    Height = 90
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -21
    Font.Name = 'Segoe UI'
    Font.Style = []
    ParentFont = False
    ScrollBars = ssVertical
    TabOrder = 3
  end
  object lblHotkey: TLabel
    Left = 20
    Top = 460
    Width = 440
    Height = 15
    AutoSize = False
  end
  object btnFinish: TButton
    Left = 288
    Top = 484
    Width = 82
    Height = 27
    Caption = 'Finish'
    ModalResult = 1
    TabOrder = 4
  end
  object btnSkip: TButton
    Left = 378
    Top = 484
    Width = 82
    Height = 27
    Cancel = True
    Caption = 'Skip'
    ModalResult = 2
    TabOrder = 5
  end
end
