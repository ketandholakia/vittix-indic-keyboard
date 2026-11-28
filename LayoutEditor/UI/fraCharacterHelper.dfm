object fraCharacterHelper: TfraCharacterHelper
  Left = 0
  Top = 0
  Width = 612
  Height = 338
  TabOrder = 0
  object pnlFilters: TPanel
    Left = 0
    Top = 0
    Width = 612
    Height = 64
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 0
    object lblHelperStatus: TLabel
      Left = 8
      Top = 4
      Width = 596
      Height = 23
      Anchors = [akLeft, akTop, akRight]
      AutoSize = False
      Caption = 'Gujarati character helper'
      WordWrap = True
    end
    object edtSearch: TEdit
      Left = 8
      Top = 32
      Width = 224
      Height = 24
      Anchors = [akLeft, akTop, akRight]
      TabOrder = 0
      TextHint = 'Search character, name, or U+0A95'
      OnChange = FilterChange
    end
    object cboCategory: TComboBox
      Left = 240
      Top = 32
      Width = 136
      Height = 24
      Style = csDropDownList
      Anchors = [akTop, akRight]
      TabOrder = 1
      OnChange = FilterChange
    end
    object chkUnassigned: TCheckBox
      Left = 388
      Top = 34
      Width = 216
      Height = 21
      Anchors = [akTop, akRight]
      Caption = 'Unassigned only'
      TabOrder = 2
      OnClick = FilterChange
    end
  end
  object pnlComposer: TPanel
    Left = 340
    Top = 64
    Width = 272
    Height = 274
    Align = alRight
    BevelOuter = bvNone
    TabOrder = 2
    object lblCharacter: TLabel
      Left = 8
      Top = 0
      Width = 256
      Height = 32
      AutoSize = False
      ParentShowHint = False
      ShowHint = True
      WordWrap = True
    end
    object lblCodePoints: TLabel
      Left = 8
      Top = 108
      Width = 256
      Height = 30
      AutoSize = False
      ParentShowHint = False
      ShowHint = True
      WordWrap = True
    end
    object lblAssignments: TLabel
      Left = 8
      Top = 200
      Width = 256
      Height = 30
      AutoSize = False
      ParentShowHint = False
      ShowHint = True
      WordWrap = True
    end
    object btnUse: TButton
      Left = 8
      Top = 34
      Width = 124
      Height = 26
      Caption = 'Use character'
      TabOrder = 0
      OnClick = UseClick
    end
    object btnAppend: TButton
      Left = 140
      Top = 34
      Width = 124
      Height = 26
      Caption = 'Append character'
      TabOrder = 1
      OnClick = AppendClick
    end
    object edtOutput: TEdit
      Left = 8
      Top = 66
      Width = 256
      Height = 38
      AutoSize = False
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -27
      Font.Name = 'Nirmala UI'
      Font.Style = []
      ParentFont = False
      TabOrder = 2
      OnChange = OutputChange
    end
    object btnHalant: TButton
      Left = 8
      Top = 140
      Width = 256
      Height = 26
      Hint = 'Remove the inherent vowel. The visible half-form depends on context and font.'
      Caption = 'Add halant / remove inherent vowel'
      ParentShowHint = False
      ShowHint = True
      TabOrder = 3
      OnClick = HalantClick
    end
    object btnRemove: TButton
      Left = 8
      Top = 172
      Width = 124
      Height = 26
      Caption = 'Remove last'
      TabOrder = 4
      OnClick = RemoveClick
    end
    object btnClear: TButton
      Left = 140
      Top = 172
      Width = 124
      Height = 26
      Caption = 'Clear output'
      TabOrder = 5
      OnClick = ClearClick
    end
    object btnAssign: TButton
      Left = 8
      Top = 236
      Width = 256
      Height = 30
      Caption = 'Select a keyboard key first'
      TabOrder = 6
      OnClick = AssignClick
    end
  end
  object grdPalette: TDrawGrid
    Left = 0
    Top = 64
    Width = 340
    Height = 274
    Align = alClient
    ColCount = 5
    DefaultColWidth = 64
    DefaultRowHeight = 64
    DefaultDrawing = False
    FixedCols = 0
    FixedRows = 0
    RowCount = 1
    Options = [goDrawFocusSelected, goThumbTracking]
    ScrollBars = ssVertical
    TabOrder = 1
    OnDblClick = PaletteDblClick
    OnDrawCell = PaletteDrawCell
    OnSelectCell = PaletteSelectCell
  end
end
