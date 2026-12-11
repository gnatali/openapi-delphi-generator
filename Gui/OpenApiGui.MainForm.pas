unit OpenApiGui.MainForm;

(* Fenetre de OpenApiDelphiGenGui (decision D35) : charger un parametrage et son swagger, cocher les endpoints,
  signaler ceux qui sont coches mais absents du swagger, editer les valeurs du parametrage par formulaires
  (un onglet par section de OpenApiGui.Sections, et le formulaire de l'endpoint selectionne sous la liste),
  enregistrer, verifier, generer. Un onglet JSON permet d'editer le texte brut (valide a l'application).

  La fiche est construite en code (pas de .dfm) et ne contient aucune logique : tout l'etat est dans
  OpenApiGui.Session. Une valeur est enregistree dans la session quand son champ perd le focus (ou, pour
  une liste deroulante, quand elle change). Textes de l'interface en anglais, comme les messages du
  generateur (D36). *)

interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.UITypes,
  System.Generics.Collections,
  Vcl.Graphics, Vcl.Forms, Vcl.Controls, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Dialogs, Vcl.Menus, Vcl.Grids, Vcl.ImgList,
  OpenApiGen.Logging,
  OpenApiGen.Project,
  OpenApiGen.SettingsEditor,
  OpenApiGui.Grids,
  OpenApiGui.Sections,
  OpenApiGui.Session;

type
  /// <summary>Un controle de saisie et le champ de section qu'il edite.</summary>
  TFieldBinding = record
    Section, FieldIndex: Integer;
    Row: TPanel;
    CaptionLabel: TLabel;
    Control: TWinControl;
    /// <summary>Derniere valeur lue de la session ou enregistree dans celle-ci.</summary>
    Last: string;
  end;

  TMainForm = class(TForm)
  strict private
    FSession: TGuiSession;
    FUpdating: Boolean;
    FSections: TArray<TGuiSection>;
    FBindings: TArray<TFieldBinding>;
    FDynCombos: TArray<TComboBox>;
    FSectionTabs: TArray<TTabSheet>;
    FAdvancedTab: TTabSheet;
    FAdvancedPages: TPageControl;
    FGridMenu: TPopupMenu;
    FGridTimer: TTimer;
    FPendingBinding: Integer;
    FDetailPanel: TPanel;
    FDetailSplitter: TSplitter;
    FEndpointHint: TLabel;
    FPanelTop: TPanel;
    FTopLine: TBevel;
    FNew, FOpen, FSave, FCheck, FGenerate: TButton;
    FMenu: TMainMenu;
    FFragmentsItem: TMenuItem;
    FRecentMenu: TMenuItem;
    FTargetLabel: TLabel;
    FTargets: TComboBox;
    FMessages: TMemo;
    FBottom: TPageControl;
    FTabMessages, FTabFiles: TTabSheet;
    FFiles: TListView;
    FFilesPanel: TPanel;
    FOpenFolder: TButton;
    FFilesSummary: TLabel;
    FMsgRefs: TArray<TLogMessage>;
    FInvalid, FInvalidSection: Integer;
    FSplitter: TSplitter;
    FPages: TPageControl;
    FTabEndpoints, FTabJson: TTabSheet;
    FFilterPanel: TPanel;
    FFilterLabel: TLabel;
    FFilter: TEdit;
    FTickAll, FUntickAll, FInvert, FCompleteAll: TButton;
    FGroupBy, FOnlyTicked: TCheckBox;
    FListMenu: TPopupMenu;
    FMenuTickTag, FMenuUntickTag, FMenuRename, FMenuComplete: TMenuItem;
    FNameTimer: TTimer;
    FTagOfKey: TDictionary<string, string>;
    FSummary: TLabel;
    FList: TListView;
    FRowImages: TImageList;
    FJson: TMemo;
    FJsonPanel: TPanel;
    FApplyJson: TButton;
    FOpenDialog: TOpenDialog;
    function AddButton(const Caption: string; Left: Integer; Handler: TNotifyEvent): TButton;
    procedure BuildControls;
    procedure BuildSection(Index: Integer; Parent: TWinControl);
    procedure AddFieldRow(SectionIndex, FieldIndex: Integer; Box: TWinControl; var Y: Integer);
    procedure FieldCommit(Sender: TObject);
    procedure GridResize(Sender: TObject);
    procedure GridEdited(Sender: TObject; ACol, ARow: Integer; const Value: string);
    procedure GridTimerTick(Sender: TObject);
    procedure AddRowClick(Sender: TObject);
    procedure SuggestClick(Sender: TObject);
    procedure RemoveRowClick(Sender: TObject);
    procedure AddNamedRow(BindingIndex: Integer; const Name: string);
    procedure ShowMessageList(const Lines: TArray<string>; const Refs: TArray<TLogMessage>);
    procedure MessageClick(Sender: TObject);
    procedure Navigate(const Loc: TGuiLocation);
    procedure MarkLocation(const Msg: TLogMessage);
    procedure ClearMark;
    procedure ShowFiles(const Outcome: TProjectResult);
    procedure FilesCustomDraw(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure OpenFolderClick(Sender: TObject);
    procedure RefreshHints;
    procedure RefreshTabMarks;
    procedure FlushEdit;
    procedure DynamicChange(Sender: TObject);
    procedure DynamicAdd(Sender: TObject);
    procedure DynamicRemove(Sender: TObject);
    procedure ListSelectItem(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure ListSubItemDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure ListDblClick(Sender: TObject);
    procedure ListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ListMenuPopup(Sender: TObject);
    procedure TickVisible(Mode: Integer);
    procedure TickAllClick(Sender: TObject);
    procedure UntickAllClick(Sender: TObject);
    procedure InvertClick(Sender: TObject);
    procedure GroupByClick(Sender: TObject);
    procedure TickTagClick(Sender: TObject);
    procedure UntickTagClick(Sender: TObject);
    procedure SetTagChecked(const Tag: string; Checked: Boolean);
    procedure RenameClick(Sender: TObject);
    procedure CompleteEndpointClick(Sender: TObject);
    procedure CompleteAllClick(Sender: TObject);
    procedure NameTimerTick(Sender: TObject);
    procedure RefreshNamesNow;
    procedure ScheduleNames;
    procedure RefreshNameColumn;
    procedure RefreshGroupHeaders;
    function ConfirmLoss(const Keys: TArray<string>): Boolean;
    function SelectedTag: string;
    function SelectedKey: string;
    procedure ContextOf(SectionIndex: Integer; out Enabled: Boolean; out Key, Dyn: string);
    procedure RefreshDynamics(const Select: string);
    procedure RefreshFields;
    procedure RefreshTargetNames;
    procedure BuildMenu;
    procedure UpdateRecentMenu;
    procedure RememberRecent(const FileName: string);
    procedure NewClick(Sender: TObject);
    procedure RecentClick(Sender: TObject);
    procedure ExitClick(Sender: TObject);
    procedure NewFromSwagger(const Swagger: string);
    procedure OpenAny(const FileName: string);
    procedure WMDropFiles(var Msg: TWMDropFiles); message WM_DROPFILES;
    procedure OpenClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure CheckClick(Sender: TObject);
    procedure FragmentsClick(Sender: TObject);
    procedure EditFragmentClick(Sender: TObject);
    procedure OpenFragments(const InitialFile: string);
    procedure GenerateClick(Sender: TObject);
    procedure ApplyJsonClick(Sender: TObject);
    procedure TargetChange(Sender: TObject);
    procedure FilterChange(Sender: TObject);
    procedure ItemChecked(Sender: TObject; Item: TListItem);
    procedure ListCustomDraw(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure RestoreWindow;
    procedure FocusFilterClick(Sender: TObject);
    procedure FilterKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure LoadFile(const FileName: string);
    function Confirmed: Boolean;
    function EnsureSaved: Boolean;
    function SaveSettings: Boolean;
    function CurrentTarget: Integer;
    procedure RefreshAll;
    procedure RefreshList;
    procedure RefreshState;
    procedure ShowMessageText(const Text: string);
    procedure ShowValidation;
    procedure RunProject(Mode: TProjectMode);
  protected
    procedure CreateWnd; override;
    procedure DestroyWnd; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure OpenFile(const FileName: string);
{$IFDEF DEBUG}
    /// <summary>Verification visuelle (Debug seulement) : image PNG de la fiche, page et ligne choisies.</summary>
    procedure DebugShot(const FileName: string; Page, Row: Integer; const Action: string);
    procedure DebugShotNew(const Swagger, FileName: string);
    procedure DebugShotFragments(const NodePath, FileName: string);
{$ENDIF}
  end;

var
  MainForm: TMainForm;

implementation

uses
  Winapi.ShellAPI, System.IOUtils, System.Types, System.StrUtils,
{$IFDEF DEBUG}
  Vcl.Imaging.pngimage,
{$ENDIF}
  OpenApiGen.Init,
  OpenApiGui.FragmentForm,
  OpenApiGui.NewForm,
  OpenApiGui.Prefs;

{$R *.dfm}

const
  AppTitle = 'OpenApiDelphiGenGui';
  // Espacement sur une grille de 8 px (mise a l'echelle ensuite par ScaleForPPI)
  Gap = 8;
  ButtonW = 88;
  ButtonH = 27;
  // Couleurs d'etat, contraste >= 4,5:1 sur fond clair (clGrayText et clRed purs sont trop pales)
  ColMuted = TColor($00595959);
  ColError = TColor($000000C0);
  ColWarn = TColor($0000579C);
  ColOk = TColor($00327D2E);

type
  // acces a OnResize, protege dans TStringGrid
  TGridAccess = class(TStringGrid);

{ TMainForm }

constructor TMainForm.Create(AOwner: TComponent);
var
  Dpi: Integer;
begin
  // le .dfm ne porte que le minimum (titre, taille, position, police) ; les controles sont construits en code
  inherited Create(AOwner);
  // police de l'interface Windows ; la fiche est construite a 96 dpi puis mise a l'echelle de l'ecran (ScaleForPPI)
  Font.PixelsPerInch := 96;
  Font.Name := 'Segoe UI';
  Font.Size := 9;
  PixelsPerInch := 96;
  FSession := TGuiSession.Create;
  FTagOfKey := TDictionary<string, string>.Create;
  FPendingBinding := -1;
  FInvalid := -1;
  FInvalidSection := -1;
  // icone explicite (grande et petite) : la barre des taches ne depend plus de l'icone de classe de fenetre
  Icon.Assign(Application.Icon);
  // en dessous, les rangees de boutons et les colonnes se chevauchent
  Constraints.MinWidth := 860;
  Constraints.MinHeight := 620;
  OnCloseQuery := FormCloseQuery;
  OnClose := FormClose;
  BuildControls;
  BuildMenu;
  Dpi := Screen.PixelsPerInch;
{$IFDEF DEBUG}
  if FindCmdLineSwitch('dpi144') then
    Dpi := 144;
{$ENDIF}
  if Dpi <> 96 then
    ScaleForPPI(Dpi);
  RestoreWindow;
  RefreshAll;
end;

destructor TMainForm.Destroy;
begin
  FTagOfKey.Free;
  FSession.Free;
  inherited;
end;

function TMainForm.AddButton(const Caption: string; Left: Integer; Handler: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := FPanelTop;
  Result.SetBounds(Left, Gap, ButtonW, ButtonH);
  Result.Caption := Caption;
  Result.OnClick := Handler;
end;

// Libelle gris discret (aides, resumes) : meme couleur partout
procedure Mute(Control: TLabel);
begin
  Control.Font.Color := ColMuted;
end;

procedure TMainForm.BuildControls;
var
  Column: TListColumn;
  Tab: TTabSheet;
  I: Integer;
begin
  FOpenDialog := TOpenDialog.Create(Self);
  FOpenDialog.Filter := 'Settings or swagger (*.json)|*.json|All files (*.*)|*.*';
  FOpenDialog.Title := 'Open a settings file (or a swagger to create one)';

  FPanelTop := TPanel.Create(Self);
  FPanelTop.Parent := Self;
  FPanelTop.Align := alTop;
  FPanelTop.Height := 44;
  FPanelTop.BevelOuter := bvNone;
  FPanelTop.ParentBackground := False;

  // trois groupes : fichier | actions sur le parametrage | cible (a droite)
  FNew := AddButton('New...', Gap, NewClick);
  FOpen := AddButton('Open...', Gap + 96, OpenClick);
  FSave := AddButton('Save', Gap + 192, SaveClick);
  FCheck := AddButton('Verify', Gap + 312, CheckClick);
  FGenerate := AddButton('Generate', Gap + 408, GenerateClick);
  FGenerate.Font.Style := [fsBold];
  FTopLine := TBevel.Create(Self);
  FTopLine.Parent := FPanelTop;
  FTopLine.Shape := bsTopLine;
  FTopLine.Align := alBottom;
  FTopLine.Height := 2;
  FTargets := TComboBox.Create(Self);
  FTargets.Parent := FPanelTop;
  FTargets.SetBounds(FPanelTop.ClientWidth - Gap - 240, 10, 240, 23);
  FTargets.Anchors := [akTop, akRight];
  FTargets.Style := csDropDownList;
  FTargets.OnChange := TargetChange;
  FTargetLabel := TLabel.Create(Self);
  FTargetLabel.Parent := FPanelTop;
  FTargetLabel.SetBounds(FTargets.Left - 8 - 40, 14, 40, 15);
  FTargetLabel.Anchors := [akTop, akRight];
  FTargetLabel.Caption := 'Target:';

  FBottom := TPageControl.Create(Self);
  FBottom.Parent := Self;
  FBottom.Align := alBottom;
  FBottom.Height := 170;
  FTabMessages := TTabSheet.Create(Self);
  FTabMessages.PageControl := FBottom;
  FTabMessages.Caption := 'Messages';
  FTabFiles := TTabSheet.Create(Self);
  FTabFiles.PageControl := FBottom;
  FTabFiles.Caption := 'Files';

  FMessages := TMemo.Create(Self);
  FMessages.Parent := FTabMessages;
  FMessages.Align := alClient;
  FMessages.ReadOnly := True;
  FMessages.Color := clWindow;
  FMessages.BorderStyle := bsNone;
  FMessages.ScrollBars := ssBoth;
  FMessages.WordWrap := False;
  FMessages.Hint := 'Click a message that names a field or an endpoint to go to it';
  FMessages.ShowHint := True;
  FMessages.OnClick := MessageClick;

  FFilesPanel := TPanel.Create(Self);
  FFilesPanel.Parent := FTabFiles;
  FFilesPanel.Align := alTop;
  FFilesPanel.Height := 32;
  FFilesPanel.BevelOuter := bvNone;
  FFilesPanel.ParentBackground := False;
  FOpenFolder := TButton.Create(Self);
  FOpenFolder.Parent := FFilesPanel;
  FOpenFolder.SetBounds(6, 3, 130, 25);
  FOpenFolder.Caption := 'Open the folder';
  FOpenFolder.OnClick := OpenFolderClick;
  FOpenFolder.Enabled := False;
  FFilesSummary := TLabel.Create(Self);
  FFilesSummary.Parent := FFilesPanel;
  FFilesSummary.SetBounds(150, 9, 700, 15);
  Mute(FFilesSummary);
  FFilesSummary.Caption := 'Verify or Generate to list the files here.';
  FFiles := TListView.Create(Self);
  FFiles.Parent := FTabFiles;
  FFiles.Align := alClient;
  FFiles.ViewStyle := vsReport;
  FFiles.ReadOnly := True;
  FFiles.RowSelect := True;
  FFiles.HideSelection := False;
  FFiles.Columns.Add.Caption := 'Target';
  FFiles.Columns[0].Width := 120;
  FFiles.Columns.Add.Caption := 'File';
  FFiles.Columns[1].Width := 260;
  FFiles.Columns.Add.Caption := 'Status';
  FFiles.Columns[2].Width := 110;
  FFiles.Columns.Add.Caption := 'Folder';
  FFiles.Columns[3].Width := 420;
  FFiles.OnCustomDrawItem := FilesCustomDraw;
  FFiles.OnDblClick := OpenFolderClick;

  FSplitter := TSplitter.Create(Self);
  FSplitter.Parent := Self;
  FSplitter.Align := alBottom;
  FSplitter.Top := FBottom.Top - 1;
  FSplitter.Height := 6;

  FPages := TPageControl.Create(Self);
  FPages.Parent := Self;
  FPages.Align := alClient;

  FTabEndpoints := TTabSheet.Create(Self);
  FTabEndpoints.PageControl := FPages;
  FTabEndpoints.Caption := 'Endpoints';

  // un onglet par section de la cible, entre les endpoints et le JSON
  FSections := GuiSections;
  SetLength(FDynCombos, Length(FSections));
  SetLength(FSectionTabs, Length(FSections));
  for I := 0 to High(FSections) do
    if not FSections[I].ForEndpoint then
    begin
      Tab := TTabSheet.Create(Self);
      if FSections[I].Advanced then
      begin
        // les sections rarement utiles sont regroupees sous un onglet Advanced
        if FAdvancedTab = nil then
        begin
          FAdvancedTab := TTabSheet.Create(Self);
          FAdvancedTab.PageControl := FPages;
          FAdvancedTab.Caption := 'Advanced';
          FAdvancedPages := TPageControl.Create(Self);
          FAdvancedPages.Parent := FAdvancedTab;
          FAdvancedPages.Align := alClient;
        end;
        Tab.PageControl := FAdvancedPages;
      end
      else
        Tab.PageControl := FPages;
      Tab.Caption := FSections[I].Caption;
      FSectionTabs[I] := Tab;
      BuildSection(I, Tab);
    end;
  FGridMenu := TPopupMenu.Create(Self);
  FGridTimer := TTimer.Create(Self);
  FGridTimer.Enabled := False;
  FGridTimer.Interval := 900;
  FGridTimer.OnTimer := GridTimerTick;

  FTabJson := TTabSheet.Create(Self);
  FTabJson.PageControl := FPages;
  FTabJson.Caption := 'JSON';

  FFilterPanel := TPanel.Create(Self);
  FFilterPanel.Parent := FTabEndpoints;
  FFilterPanel.Align := alTop;
  FFilterPanel.Height := 72;
  FFilterPanel.BevelOuter := bvNone;
  FFilterPanel.ParentBackground := False;
  // ligne 1 : recherche, actions de coche, puis (a droite) l'action d'ecriture des noms
  // ligne 2 : options d'affichage, puis le resume
  FFilterLabel := TLabel.Create(Self);
  FFilterLabel.Parent := FFilterPanel;
  FFilterLabel.SetBounds(Gap, 14, 40, 15);
  FFilterLabel.Caption := 'Filter:';
  FFilter := TEdit.Create(Self);
  FFilter.Parent := FFilterPanel;
  FFilter.SetBounds(54, 10, 240, 23);
  FFilter.TextHint := 'path, operationId, name...';
  FFilter.OnChange := FilterChange;
  FFilter.OnKeyDown := FilterKeyDown;
  FTickAll := TButton.Create(Self);
  FTickAll.Parent := FFilterPanel;
  FTickAll.SetBounds(310, 8, 84, ButtonH);
  FTickAll.Caption := 'Tick all';
  FTickAll.Hint := 'Tick every endpoint shown by the filter';
  FTickAll.ShowHint := True;
  FTickAll.OnClick := TickAllClick;
  FUntickAll := TButton.Create(Self);
  FUntickAll.Parent := FFilterPanel;
  FUntickAll.SetBounds(400, 8, 84, ButtonH);
  FUntickAll.Caption := 'Untick all';
  FUntickAll.Hint := 'Untick every endpoint shown by the filter';
  FUntickAll.ShowHint := True;
  FUntickAll.OnClick := UntickAllClick;
  FInvert := TButton.Create(Self);
  FInvert.Parent := FFilterPanel;
  FInvert.SetBounds(490, 8, 84, ButtonH);
  FInvert.Caption := 'Invert';
  FInvert.OnClick := InvertClick;
  FOnlyTicked := TCheckBox.Create(Self);
  FOnlyTicked.Parent := FFilterPanel;
  FOnlyTicked.SetBounds(Gap, 42, 104, 19);
  FOnlyTicked.Caption := 'Ticked only';
  FOnlyTicked.Hint := 'Show only the ticked endpoints';
  FOnlyTicked.ShowHint := True;
  FOnlyTicked.OnClick := GroupByClick;
  FGroupBy := TCheckBox.Create(Self);
  FGroupBy.Parent := FFilterPanel;
  FGroupBy.SetBounds(120, 42, 112, 19);
  FGroupBy.Caption := 'Group by tag';
  FGroupBy.Checked := True;
  FGroupBy.OnClick := GroupByClick;
  FCompleteAll := TButton.Create(Self);
  FCompleteAll.Parent := FFilterPanel;
  FCompleteAll.SetBounds(FFilterPanel.ClientWidth - Gap - 176, 8, 176, ButtonH);
  FCompleteAll.Anchors := [akTop, akRight];
  FCompleteAll.Caption := 'Write the default names';
  FCompleteAll.Hint := 'Write into the settings the Delphi names (service, method, parameters) that are only implicit today, so that they are visible and frozen';
  FCompleteAll.ShowHint := True;
  FCompleteAll.OnClick := CompleteAllClick;

  FSummary := TLabel.Create(Self);
  FSummary.Parent := FFilterPanel;
  // sur la ligne des options, apres elles ; le texte n'est jamais coupe : il suit la largeur de la fiche
  FSummary.AutoSize := False;
  FSummary.SetBounds(250, 43, FFilterPanel.ClientWidth - 250 - Gap, 15);
  FSummary.Anchors := [akLeft, akTop, akRight];
  FSummary.Caption := '';

  // formulaire de l'endpoint selectionne, sous la liste (le plus bas), separe d'elle par un diviseur
  FDetailPanel := TPanel.Create(Self);
  FDetailPanel.Parent := FTabEndpoints;
  FDetailPanel.BevelOuter := bvNone;
  FDetailPanel.Height := 330;
  FDetailPanel.Top := 10000;
  FDetailPanel.Align := alBottom;
  FDetailSplitter := TSplitter.Create(Self);
  FDetailSplitter.Parent := FTabEndpoints;
  FDetailSplitter.Align := alBottom;
  FDetailSplitter.Height := 6;
  // le diviseur doit etre juste au-dessus du panneau : l'ordre des alBottom suit leur Top
  FDetailSplitter.Top := FDetailPanel.Top - 1;
  FEndpointHint := TLabel.Create(Self);
  FEndpointHint.Parent := FDetailPanel;
  FEndpointHint.Align := alTop;
  FEndpointHint.AlignWithMargins := True;
  FEndpointHint.Margins.SetBounds(Gap, 6, Gap, 4);
  Mute(FEndpointHint);
  FEndpointHint.Caption := '';
  for I := 0 to High(FSections) do
    if FSections[I].ForEndpoint then
      BuildSection(I, FDetailPanel);

  FList := TListView.Create(Self);
  FList.Parent := FTabEndpoints;
  FList.Align := alClient;
  FList.ViewStyle := vsReport;
  FList.Checkboxes := True;
  FList.ReadOnly := True;
  FList.RowSelect := True;
  FList.HideSelection := False;
  // lignes plus hautes (24 px) : une image vide de cette hauteur fixe la hauteur des lignes
  FRowImages := TImageList.Create(Self);
  FRowImages.Width := 1;
  FRowImages.Height := 24;
  FList.SmallImages := FRowImages;
  Column := FList.Columns.Add;
  Column.Caption := 'Endpoint';
  Column.Width := 300;
  Column := FList.Columns.Add;
  Column.Caption := 'Delphi name (grey: default, not written yet)';
  Column.Width := 290;
  Column := FList.Columns.Add;
  Column.Caption := 'operationId';
  Column.Width := 170;
  Column := FList.Columns.Add;
  Column.Caption := 'Note';
  Column.Width := 190;
  FList.GroupView := True;
  FList.OnItemChecked := ItemChecked;
  FList.OnCustomDrawItem := ListCustomDraw;
  FList.OnCustomDrawSubItem := ListSubItemDraw;
  FList.OnSelectItem := ListSelectItem;
  FList.OnDblClick := ListDblClick;
  FList.OnKeyDown := ListKeyDown;
  FListMenu := TPopupMenu.Create(Self);
  FListMenu.OnPopup := ListMenuPopup;
  FMenuTickTag := TMenuItem.Create(Self);
  FMenuTickTag.OnClick := TickTagClick;
  FListMenu.Items.Add(FMenuTickTag);
  FMenuUntickTag := TMenuItem.Create(Self);
  FMenuUntickTag.OnClick := UntickTagClick;
  FListMenu.Items.Add(FMenuUntickTag);
  FMenuRename := TMenuItem.Create(Self);
  FMenuRename.Caption := 'Rename the method... (F2)';
  FMenuRename.OnClick := RenameClick;
  FListMenu.Items.Add(FMenuRename);
  FMenuComplete := TMenuItem.Create(Self);
  FMenuComplete.Caption := 'Write the default names of this endpoint';
  FMenuComplete.OnClick := CompleteEndpointClick;
  FListMenu.Items.Add(FMenuComplete);
  FList.PopupMenu := FListMenu;
  FNameTimer := TTimer.Create(Self);
  FNameTimer.Enabled := False;
  FNameTimer.Interval := 700;
  FNameTimer.OnTimer := NameTimerTick;

  FJsonPanel := TPanel.Create(Self);
  FJsonPanel.Parent := FTabJson;
  FJsonPanel.Align := alTop;
  FJsonPanel.Height := 38;
  FJsonPanel.BevelOuter := bvNone;
  FJsonPanel.ParentBackground := False;
  FApplyJson := TButton.Create(Self);
  FApplyJson.Parent := FJsonPanel;
  FApplyJson.SetBounds(8, 7, 120, 25);
  FApplyJson.Caption := 'Apply JSON';
  FApplyJson.OnClick := ApplyJsonClick;
  FJson := TMemo.Create(Self);
  FJson.Parent := FTabJson;
  FJson.Align := alClient;
  FJson.ScrollBars := ssBoth;
  FJson.WordWrap := False;
  FJson.Font.Name := 'Consolas';
end;

function FieldHint(const Field: TGuiField): string;
begin
  case Field.Kind of
    fkList: Result := 'One per line';
    fkIntList: Result := 'Integers, one per line';
  else
    Result := '';
  end;
  if Result <> '' then
    Result := Result + ' (e.g. ' + Field.Example + ')';
end;

function IsGrid(Kind: TFieldKind): Boolean;
begin
  Result := Kind in [fkTable, fkPairArray, fkKeyedArray];
end;

function IsMultiLine(Kind: TFieldKind): Boolean;
begin
  Result := Kind in [fkList, fkIntList, fkTable, fkPairArray, fkKeyedArray];
end;

function GridRows(Grid: TStringGrid): TArray<TGridRow>;
var
  I: Integer;
begin
  SetLength(Result, Grid.RowCount - 1);
  for I := 1 to Grid.RowCount - 1 do
  begin
    Result[I - 1].Name := Grid.Cells[0, I];
    Result[I - 1].Value := Grid.Cells[1, I];
  end;
end;

procedure SetGridRows(Grid: TStringGrid; const Rows: TArray<TGridRow>);
var
  I: Integer;
begin
  Grid.RowCount := Length(Rows) + 2;
  for I := 1 to Grid.RowCount - 1 do
  begin
    Grid.Cells[0, I] := '';
    Grid.Cells[1, I] := '';
  end;
  for I := 0 to High(Rows) do
  begin
    Grid.Cells[0, I + 1] := Rows[I].Name;
    Grid.Cells[1, I + 1] := Rows[I].Value;
  end;
end;

function ControlValue(Control: TWinControl): string;
begin
  if Control is TStringGrid then
    Result := RowsToText(GridRows(TStringGrid(Control)))
  else if Control is TMemo then
    Result := TrimRight(TMemo(Control).Text)
  else if Control is TComboBox then
    Result := TComboBox(Control).Text
  else
    Result := Trim(TEdit(Control).Text);
end;

procedure SetControlValue(Control: TWinControl; const Value: string);
var
  Combo: TComboBox;
  Index: Integer;
begin
  if Control is TStringGrid then
    SetGridRows(TStringGrid(Control), TextToRows(Value))
  else if Control is TMemo then
    TMemo(Control).Text := Value
  else if Control is TComboBox then
  begin
    Combo := TComboBox(Control);
    if Combo.Style = csDropDown then
    begin
      Combo.Text := Value;
      Exit;
    end;
    Index := Combo.Items.IndexOf(Value);
    if Index < 0 then
      Index := Combo.Items.Add(Value);
    Combo.ItemIndex := Index;
  end
  else
    TEdit(Control).Text := Value;
end;

procedure TMainForm.AddFieldRow(SectionIndex, FieldIndex: Integer; Box: TWinControl; var Y: Integer);
var
  Field: TGuiField;
  Row: TPanel;
  Caption: TLabel;
  Hint: TLabel;
  Control: TWinControl;
  Combo: TComboBox;
  Memo: TMemo;
  Edit: TEdit;
  Grid: TStringGrid;
  Side: TPanel;
  Button: TButton;
  Choice: string;
  Binding: TFieldBinding;
begin
  Field := FSections[SectionIndex].Fields[FieldIndex];
  Row := TPanel.Create(Self);
  Row.Parent := Box;
  Row.BevelOuter := bvNone;
  Row.ShowCaption := False;
  if IsGrid(Field.Kind) then
    Row.Height := 120
  else if IsMultiLine(Field.Kind) then
    Row.Height := 62
  else
    Row.Height := 30;
  Row.Top := Y;
  Row.Align := alTop;
  Inc(Y, Row.Height);

  Caption := TLabel.Create(Self);
  Caption.Parent := Row;
  Caption.AutoSize := False;
  Caption.SetBounds(Gap, 8, 176, 15);
  Caption.Caption := Field.Caption;
  if Field.Hint <> '' then
  begin
    Caption.Hint := Field.Hint;
    Caption.ShowHint := True;
  end;
  if IsMultiLine(Field.Kind) then
  begin
    Hint := TLabel.Create(Self);
    Hint.Parent := Row;
    Hint.AutoSize := False;
    Hint.WordWrap := True;
    Hint.Font.Color := ColMuted;
    if IsGrid(Field.Kind) then
    begin
      Hint.SetBounds(8, 22, 176, 90);
      Hint.Caption := Field.Hint;
    end
    else
    begin
      Hint.SetBounds(8, 22, 176, 38);
      Hint.Caption := FieldHint(Field);
    end;
  end;

  if Length(Field.Choices) > 0 then
  begin
    Combo := TComboBox.Create(Self);
    Combo.Parent := Row;
    Combo.Style := csDropDownList;
    Combo.Items.Add('');
    for Choice in Field.Choices do
      Combo.Items.Add(Choice);
    Combo.OnChange := FieldCommit;
    Control := Combo;
  end
  else if IsGrid(Field.Kind) then
  begin
    Grid := TStringGrid.Create(Self);
    Grid.Parent := Row;
    Grid.ColCount := 2;
    Grid.RowCount := 2;
    Grid.FixedRows := 1;
    Grid.FixedCols := 0;
    Grid.DefaultRowHeight := 21;
    Grid.ScrollBars := ssVertical;
    Grid.Options := [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goColSizing, goEditing, goTabs];
    if Field.Col1 <> '' then
      Grid.Cells[0, 0] := Field.Col1
    else
      Grid.Cells[0, 0] := 'Name';
    if Field.Col2 <> '' then
      Grid.Cells[1, 0] := Field.Col2
    else
      Grid.Cells[1, 0] := 'Value';
    TGridAccess(Grid).OnResize := GridResize;
    Grid.OnExit := FieldCommit;
    Grid.OnSetEditText := GridEdited;
    Control := Grid;
  end
  else if IsMultiLine(Field.Kind) then
  begin
    Memo := TMemo.Create(Self);
    Memo.Parent := Row;
    Memo.ScrollBars := ssVertical;
    Memo.WordWrap := False;
    Memo.OnExit := FieldCommit;
    Control := Memo;
  end
  else if Field.Suggest <> gsNone then
  begin
    // texte libre avec les noms du swagger en liste (rempli par RefreshHints)
    Combo := TComboBox.Create(Self);
    Combo.Parent := Row;
    Combo.Style := csDropDown;
    Combo.TextHint := Field.Example;
    Combo.OnExit := FieldCommit;
    Combo.OnSelect := FieldCommit;
    Control := Combo;
  end
  else
  begin
    Edit := TEdit.Create(Self);
    Edit.Parent := Row;
    Edit.TextHint := Field.Example;
    Edit.OnExit := FieldCommit;
    Control := Edit;
  end;
  Control.Align := alClient;
  Control.AlignWithMargins := True;
  Control.Margins.SetBounds(190, 3, 8, 3);
  Control.Tag := Length(FBindings);
  if Field.Hint <> '' then
  begin
    Control.Hint := Field.Hint;
    Control.ShowHint := True;
  end;
  // boutons a droite d'une grille, ou « Add » (noms du swagger) d'une liste de noms
  if IsGrid(Field.Kind) or (IsMultiLine(Field.Kind) and (Field.Suggest <> gsNone)) then
  begin
    Side := TPanel.Create(Self);
    Side.Parent := Row;
    Side.Align := alRight;
    Side.Width := 96;
    Side.BevelOuter := bvNone;
    Side.ShowCaption := False;
    Button := TButton.Create(Self);
    Button.Parent := Side;
    Button.SetBounds(4, 2, 88, 25);
    Button.Caption := 'Add...';
    Button.Tag := Length(FBindings);
    Button.OnClick := AddRowClick;
    if IsGrid(Field.Kind) then
    begin
      Button := TButton.Create(Self);
      Button.Parent := Side;
      Button.SetBounds(4, 32, 88, 25);
      Button.Caption := 'Remove row';
      Button.Tag := Length(FBindings);
      Button.OnClick := RemoveRowClick;
    end;
    Control.Margins.Right := 2;
  end
  // fichiers de fragment de la cible : editeur visuel (fenetre OpenApiGui.FragmentForm)
  else if (Field.Scope = fsTarget) and (Length(Field.Path) = 1) and (Field.Path[0] = 'responseFragments') then
  begin
    Side := TPanel.Create(Self);
    Side.Parent := Row;
    Side.Align := alRight;
    Side.Width := 96;
    Side.BevelOuter := bvNone;
    Side.ShowCaption := False;
    Button := TButton.Create(Self);
    Button.Parent := Side;
    Button.SetBounds(4, 2, 88, 25);
    Button.Caption := 'Edit...';
    Button.Hint := 'Edit the fragment file on the line of the cursor (Ctrl+R)';
    Button.ShowHint := True;
    Button.Tag := Length(FBindings);
    Button.OnClick := EditFragmentClick;
    Control.Margins.Right := 2;
  end;

  Binding := Default(TFieldBinding);
  Binding.Section := SectionIndex;
  Binding.FieldIndex := FieldIndex;
  Binding.Row := Row;
  Binding.CaptionLabel := Caption;
  Binding.Control := Control;
  SetLength(FBindings, Length(FBindings) + 1);
  FBindings[High(FBindings)] := Binding;
end;

procedure TMainForm.BuildSection(Index: Integer; Parent: TWinControl);
var
  Section: TGuiSection;
  Panel: TPanel;
  Caption: TLabel;
  Combo: TComboBox;
  Button: TButton;
  Box: TScrollBox;
  Y, I: Integer;
begin
  Section := FSections[Index];
  if Section.Help <> '' then
  begin
    Caption := TLabel.Create(Self);
    Caption.Parent := Parent;
    Caption.Align := alTop;
    Caption.AlignWithMargins := True;
    Caption.Margins.SetBounds(8, 6, 8, 4);
    Caption.AutoSize := False;
    Caption.Height := 34;
    Caption.WordWrap := True;
    Caption.Font.Color := ColMuted;
    Caption.Caption := Section.Help;
  end;
  if Length(Section.DynamicPath) > 0 then
  begin
    Panel := TPanel.Create(Self);
    Panel.Parent := Parent;
    Panel.Align := alTop;
    Panel.Height := 36;
    Panel.BevelOuter := bvNone;
    Caption := TLabel.Create(Self);
    Caption.Parent := Panel;
    Caption.SetBounds(8, 11, 90, 15);
    Caption.Caption := Section.DynamicCaption + ':';
    Combo := TComboBox.Create(Self);
    Combo.Parent := Panel;
    Combo.SetBounds(104, 6, 240, 23);
    Combo.Style := csDropDownList;
    Combo.Tag := Index;
    Combo.OnChange := DynamicChange;
    FDynCombos[Index] := Combo;
    Button := TButton.Create(Self);
    Button.Parent := Panel;
    Button.SetBounds(354, 5, 80, 25);
    Button.Caption := 'Add...';
    Button.Tag := Index;
    Button.OnClick := DynamicAdd;
    Button := TButton.Create(Self);
    Button.Parent := Panel;
    Button.SetBounds(440, 5, 80, 25);
    Button.Caption := 'Remove';
    Button.Tag := Index;
    Button.OnClick := DynamicRemove;
  end;
  Box := TScrollBox.Create(Self);
  Box.Parent := Parent;
  Box.Align := alClient;
  Box.BorderStyle := bsNone;
  Y := 4;
  for I := 0 to High(Section.Fields) do
    AddFieldRow(Index, I, Box, Y);
end;

function TMainForm.SelectedKey: string;
begin
  if FList.Selected <> nil then
    Result := FList.Selected.Caption
  else
    Result := '';
end;

procedure TMainForm.ContextOf(SectionIndex: Integer; out Enabled: Boolean; out Key, Dyn: string);
begin
  Key := '';
  Dyn := '';
  Enabled := FSession.Loaded and (CurrentTarget >= 0);
  if not Enabled then
    Exit;
  if FSections[SectionIndex].ForEndpoint then
  begin
    Key := SelectedKey;
    Enabled := (Key <> '') and FSession.EndpointEditable(CurrentTarget, Key);
  end
  else if Length(FSections[SectionIndex].DynamicPath) > 0 then
  begin
    Dyn := FDynCombos[SectionIndex].Text;
    Enabled := Dyn <> '';
  end;
end;

procedure TMainForm.RefreshDynamics(const Select: string);
var
  I, Index: Integer;
  Keep: string;
  Name: string;
begin
  FUpdating := True;
  try
    for I := 0 to High(FSections) do
      if FDynCombos[I] <> nil then
      begin
        Keep := Select;
        if Keep = '' then
          Keep := FDynCombos[I].Text;
        FDynCombos[I].Items.BeginUpdate;
        try
          FDynCombos[I].Items.Clear;
          if FSession.Loaded and (CurrentTarget >= 0) then
            for Name in FSession.DynamicNames(FSections[I], CurrentTarget) do
              FDynCombos[I].Items.Add(Name);
        finally
          FDynCombos[I].Items.EndUpdate;
        end;
        Index := FDynCombos[I].Items.IndexOf(Keep);
        if (Index < 0) and (FDynCombos[I].Items.Count > 0) then
          Index := 0;
        FDynCombos[I].ItemIndex := Index;
      end;
  finally
    FUpdating := False;
  end;
end;

function HasFocusInside(Form: TForm; Control: TWinControl): Boolean;
var
  Active: TWinControl;
begin
  Active := Form.ActiveControl;
  while (Active <> nil) and (Active <> Control) do
    Active := Active.Parent;
  Result := Active = Control;
end;

procedure TMainForm.RefreshFields;
var
  I: Integer;
  Enabled: Boolean;
  Key, Dyn, Value: string;
  Key2: string;
  EditingEndpoint: Boolean;
begin
  FUpdating := True;
  try
    for I := 0 to High(FBindings) do
    begin
      ContextOf(FBindings[I].Section, Enabled, Key, Dyn);
      Value := '';
      if Enabled then
        try
          Value := FSession.GetField(FSections[FBindings[I].Section].Fields[FBindings[I].FieldIndex],
            CurrentTarget, Key, Dyn);
        except
          on EGeneratorError do
            Value := '';
        end;
      FBindings[I].Row.Enabled := Enabled;
      // un champ en cours de saisie n'est pas reecrit (le texte tape n'est peut-etre pas encore dans la session)
      if (ControlValue(FBindings[I].Control) <> Value) and not HasFocusInside(Self, FBindings[I].Control) then
        SetControlValue(FBindings[I].Control, Value);
      FBindings[I].Last := Value;
    end;
    RefreshHints;
    RefreshTabMarks;
    Key2 := SelectedKey;
    if (not FSession.Loaded) or (CurrentTarget < 0) then
      FEndpointHint.Caption := ''
    else if Key2 = '' then
      FEndpointHint.Caption := 'Select an endpoint in the list to edit its settings.'
    else if FSession.EndpointEditable(CurrentTarget, Key2) then
      FEndpointHint.Caption := 'Settings of ' + Key2
    else
      FEndpointHint.Caption := 'Tick the endpoint to edit its settings (an "all" target must first become an ' +
        'explicit list: untick one endpoint, then tick it back).';
    // titre du formulaire en gras et en couleur normale quand un endpoint est editable, indication grise sinon
    EditingEndpoint := FSession.Loaded and (CurrentTarget >= 0) and (Key2 <> '') and
      FSession.EndpointEditable(CurrentTarget, Key2);
    if EditingEndpoint then
    begin
      FEndpointHint.Font.Style := [fsBold];
      FEndpointHint.Font.Color := clWindowText;
    end
    else
    begin
      FEndpointHint.Font.Style := [];
      FEndpointHint.Font.Color := ColMuted;
    end;
  finally
    FUpdating := False;
  end;
end;

// Indications des champs qui dependent du swagger : noms proposes en liste, nom par defaut en grise
procedure TMainForm.RefreshHints;
var
  I: Integer;
  Enabled: Boolean;
  Key, Dyn, Hint, Keep: string;
  Field: TGuiField;
  Combo: TComboBox;
  Name: string;
  WasUpdating: Boolean;
begin
  WasUpdating := FUpdating;
  FUpdating := True;
  try
    for I := 0 to High(FBindings) do
    begin
      ContextOf(FBindings[I].Section, Enabled, Key, Dyn);
      Field := FSections[FBindings[I].Section].Fields[FBindings[I].FieldIndex];
      if (FBindings[I].Control is TComboBox) and (TComboBox(FBindings[I].Control).Style = csDropDown) then
      begin
        Combo := TComboBox(FBindings[I].Control);
        Keep := Combo.Text;
        Combo.Items.BeginUpdate;
        try
          Combo.Items.Clear;
          if Enabled then
            for Name in FSession.Suggestions(Field.Suggest, Key) do
              Combo.Items.Add(Name);
        finally
          Combo.Items.EndUpdate;
        end;
        Combo.Text := Keep;
      end
      else if (FBindings[I].Control is TEdit) and (Field.Scope = fsEndpoint) and (Length(Field.Path) = 1) and
        ((Field.Path[0] = 'service') or (Field.Path[0] = 'method')) then
      begin
        // champ de l'endpoint non rempli : le nom par defaut calcule est affiche en grise
        Hint := '';
        if Enabled then
          Hint := FSession.DefaultOf(CurrentTarget, Key, Field.Path[0]);
        if Hint = '' then
          Hint := Field.Example
        else
          Hint := Hint + '  (default)';
        TEdit(FBindings[I].Control).TextHint := Hint;
      end;
    end;
  finally
    FUpdating := WasUpdating;
  end;
end;

// Un onglet dont la section porte des valeurs est marque d'un point ; Advanced l'est si une de ses sections l'est
procedure TMainForm.RefreshTabMarks;
var
  I: Integer;
  Has, AnyAdvanced: Boolean;
begin
  AnyAdvanced := False;
  for I := 0 to High(FSections) do
    if FSectionTabs[I] <> nil then
    begin
      Has := FSession.Loaded and (CurrentTarget >= 0) and FSession.SectionHasValues(FSections[I], CurrentTarget);
      if Has then
        FSectionTabs[I].Caption := FSections[I].Caption + ' ' + Char($2022)
      else
        FSectionTabs[I].Caption := FSections[I].Caption;
      if I = FInvalidSection then
        FSectionTabs[I].Caption := FSectionTabs[I].Caption + ' !';
      if (Has or (I = FInvalidSection)) and FSections[I].Advanced then
        AnyAdvanced := True;
    end;
  if FAdvancedTab <> nil then
    if AnyAdvanced then
      FAdvancedTab.Caption := 'Advanced ' + Char($2022)
    else
      FAdvancedTab.Caption := 'Advanced';
end;

procedure TMainForm.GridResize(Sender: TObject);
var
  Grid: TStringGrid;
begin
  Grid := Sender as TStringGrid;
  Grid.ColWidths[0] := Grid.ClientWidth * 2 div 5;
  Grid.ColWidths[1] := Grid.ClientWidth - Grid.ColWidths[0] - 1;
end;

// Une cellule change : la valeur est enregistree apres une courte pause (ou a la sortie de la grille)
procedure TMainForm.GridEdited(Sender: TObject; ACol, ARow: Integer; const Value: string);
begin
  if FUpdating then
    Exit;
  FPendingBinding := (Sender as TWinControl).Tag;
  FGridTimer.Enabled := False;
  FGridTimer.Enabled := True;
end;

procedure TMainForm.GridTimerTick(Sender: TObject);
begin
  FGridTimer.Enabled := False;
  if (FPendingBinding >= 0) and (FPendingBinding <= High(FBindings)) then
    FieldCommit(FBindings[FPendingBinding].Control);
end;

procedure TMainForm.AddNamedRow(BindingIndex: Integer; const Name: string);
var
  Binding: TFieldBinding;
  Field: TGuiField;
  Grid: TStringGrid;
  Memo: TMemo;
  Row: TGridRow;
  R: Integer;
begin
  Binding := FBindings[BindingIndex];
  Field := FSections[Binding.Section].Fields[Binding.FieldIndex];
  if Binding.Control is TMemo then
  begin
    Memo := TMemo(Binding.Control);
    if Name <> '' then
    begin
      Memo.Lines.Add(Name);
      FieldCommit(Memo);
    end;
    Memo.SetFocus;
    Exit;
  end;
  Grid := Binding.Control as TStringGrid;
  R := Grid.RowCount - 1;
  if (Grid.Cells[0, R] <> '') or (Grid.Cells[1, R] <> '') then
  begin
    Grid.RowCount := Grid.RowCount + 1;
    R := Grid.RowCount - 1;
    Grid.Cells[0, R] := '';
    Grid.Cells[1, R] := '';
  end;
  Grid.Cells[0, R] := Name;
  // parametre d'un endpoint : le nom Delphi par defaut est propose comme valeur
  if (Name <> '') and (Field.Suggest = gsEndpointParam) then
    for Row in TextToRows(FSession.DefaultParams(CurrentTarget, SelectedKey)) do
      if Row.Name = Name then
        Grid.Cells[1, R] := Row.Value;
  Grid.Row := R;
  if Name = '' then
    Grid.Col := 0
  else
    Grid.Col := 1;
  Grid.SetFocus;
  Grid.EditorMode := True;
end;

procedure TMainForm.AddRowClick(Sender: TObject);
var
  Index: Integer;
  Binding: TFieldBinding;
  Field: TGuiField;
  Enabled: Boolean;
  Key, Dyn, Name: string;
  Names: TArray<string>;
  Rows: TArray<TGridRow>;
  Item: TMenuItem;
  Button: TButton;
  Point: TPoint;
  Count: Integer;
begin
  Index := (Sender as TButton).Tag;
  Binding := FBindings[Index];
  Field := FSections[Binding.Section].Fields[Binding.FieldIndex];
  ContextOf(Binding.Section, Enabled, Key, Dyn);
  if (not Enabled) or (CurrentTarget < 0) then
    Exit;
  if Field.Suggest = gsNone then
  begin
    AddNamedRow(Index, '');
    Exit;
  end;
  if Binding.Control is TStringGrid then
    Rows := GridRows(TStringGrid(Binding.Control))
  else
    Rows := TextToRows(TMemo(Binding.Control).Text);
  Names := RemainingNames(FSession.Suggestions(Field.Suggest, Key), Rows);
  if (Length(Names) = 0) and (Binding.Control is TMemo) then
  begin
    ShowMessageText('Every name found in the swagger is already in the list.');
    Exit;
  end;
  FGridMenu.Items.Clear;
  Count := 0;
  for Name in Names do
  begin
    Item := TMenuItem.Create(FGridMenu);
    Item.Caption := Name.Replace('&', '&&');
    Item.Hint := Name;
    Item.Tag := Index;
    Item.OnClick := SuggestClick;
    FGridMenu.Items.Add(Item);
    Inc(Count);
    if Count >= 60 then
      Break;
  end;
  if Binding.Control is TStringGrid then
  begin
    if Count > 0 then
    begin
      Item := TMenuItem.Create(FGridMenu);
      Item.Caption := '-';
      FGridMenu.Items.Add(Item);
    end;
    Item := TMenuItem.Create(FGridMenu);
    Item.Caption := 'Other name...';
    Item.Hint := '';
    Item.Tag := Index;
    Item.OnClick := SuggestClick;
    FGridMenu.Items.Add(Item);
  end;
  Button := Sender as TButton;
  Point := Button.ClientToScreen(System.Types.Point(0, Button.Height));
  FGridMenu.Popup(Point.X, Point.Y);
end;

procedure TMainForm.SuggestClick(Sender: TObject);
begin
  AddNamedRow((Sender as TMenuItem).Tag, (Sender as TMenuItem).Hint);
end;

procedure TMainForm.RemoveRowClick(Sender: TObject);
var
  Grid: TStringGrid;
  R: Integer;
begin
  Grid := FBindings[(Sender as TButton).Tag].Control as TStringGrid;
  R := Grid.Row;
  if R < 1 then
    Exit;
  while R < Grid.RowCount - 1 do
  begin
    Grid.Cells[0, R] := Grid.Cells[0, R + 1];
    Grid.Cells[1, R] := Grid.Cells[1, R + 1];
    Inc(R);
  end;
  if Grid.RowCount > 2 then
    Grid.RowCount := Grid.RowCount - 1
  else
  begin
    Grid.Cells[0, 1] := '';
    Grid.Cells[1, 1] := '';
  end;
  FieldCommit(Grid);
end;

procedure TMainForm.RefreshTargetNames;
var
  I: Integer;
begin
  FUpdating := True;
  try
    for I := 0 to FSession.TargetCount - 1 do
      if FTargets.Items[I] <> FSession.TargetName(I) then
        FTargets.Items[I] := FSession.TargetName(I);
  finally
    FUpdating := False;
  end;
end;

procedure TMainForm.FieldCommit(Sender: TObject);
var
  Binding: TFieldBinding;
  Field: TGuiField;
  Enabled: Boolean;
  Key, Dyn, Value, Msg: string;
begin
  if FUpdating or (not FSession.Loaded) or (CurrentTarget < 0) then
    Exit;
  Binding := FBindings[(Sender as TWinControl).Tag];
  Value := ControlValue(Binding.Control);
  if Value = Binding.Last then
    Exit;
  ContextOf(Binding.Section, Enabled, Key, Dyn);
  if not Enabled then
    Exit;
  Field := FSections[Binding.Section].Fields[Binding.FieldIndex];
  if not FSession.SetField(Field, CurrentTarget, Key, Dyn, Value, Msg) then
  begin
    ShowMessageText(Msg);
    Exit;
  end;
  FBindings[(Sender as TWinControl).Tag].Last := Value;
  FJson.Text := FSession.Text;
  RefreshTabMarks;
  if Field.Scope = fsRoot then
    RefreshList
  else
  begin
    RefreshState;
    ScheduleNames;
  end;
  if (Field.Scope = fsTarget) and (Length(Field.Path) = 1) and (Field.Path[0] = 'name') then
    RefreshTargetNames;
  ShowValidation;
end;

procedure TMainForm.FlushEdit;
var
  I: Integer;
begin
  FGridTimer.Enabled := False;
  for I := 0 to High(FBindings) do
    if HasFocusInside(Self, FBindings[I].Control) then
    begin
      FieldCommit(FBindings[I].Control);
      Break;
    end;
end;

procedure TMainForm.DynamicChange(Sender: TObject);
begin
  if not FUpdating then
    RefreshFields;
end;

procedure TMainForm.DynamicAdd(Sender: TObject);
var
  Section: TGuiSection;
  Name, Msg: string;
begin
  if (not FSession.Loaded) or (CurrentTarget < 0) then
    Exit;
  Section := FSections[(Sender as TButton).Tag];
  Name := '';
  if (not InputQuery('Add', Section.DynamicCaption + ' (e.g. ' + Section.DynamicExample + ')', Name)) or
    (Trim(Name) = '') then
    Exit;
  Name := Trim(Name);
  if not FSession.AddDynamic(Section, CurrentTarget, Name, Msg) then
  begin
    ShowMessageText(Msg);
    Exit;
  end;
  FJson.Text := FSession.Text;
  RefreshDynamics(Name);
  RefreshFields;
  RefreshState;
  ShowValidation;
end;

procedure TMainForm.DynamicRemove(Sender: TObject);
var
  Section: TGuiSection;
  Name: string;
begin
  if (not FSession.Loaded) or (CurrentTarget < 0) then
    Exit;
  Section := FSections[(Sender as TButton).Tag];
  Name := FDynCombos[(Sender as TButton).Tag].Text;
  if Name = '' then
    Exit;
  if MessageDlg(Format('Remove "%s" and all its values?', [Name]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  FSession.RemoveDynamic(Section, CurrentTarget, Name);
  FJson.Text := FSession.Text;
  RefreshDynamics('');
  RefreshFields;
  RefreshState;
  ShowValidation;
end;

procedure TMainForm.ListSelectItem(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if not FUpdating then
    RefreshFields;
end;

function TMainForm.CurrentTarget: Integer;
begin
  Result := FTargets.ItemIndex;
end;

procedure TMainForm.ShowMessageText(const Text: string);
begin
  FMessages.Text := Text;
  FMsgRefs := nil;
end;

// Une ligne par message ; Refs[i] (meme rang) permet d'aller au champ ou a l'endpoint en cliquant la ligne
procedure TMainForm.ShowMessageList(const Lines: TArray<string>; const Refs: TArray<TLogMessage>);
var
  Line: string;
begin
  FMessages.Lines.BeginUpdate;
  try
    FMessages.Lines.Clear;
    for Line in Lines do
      FMessages.Lines.Add(Line);
  finally
    FMessages.Lines.EndUpdate;
  end;
  FMsgRefs := Refs;
  FBottom.ActivePage := FTabMessages;
end;

procedure TMainForm.MessageClick(Sender: TObject);
var
  Line: Integer;
  Loc: TGuiLocation;
begin
  Line := FMessages.CaretPos.Y;
  if (Line < 0) or (Line > High(FMsgRefs)) then
    Exit;
  if FSession.Locate(FMsgRefs[Line], Loc) then
    Navigate(Loc);
end;

procedure TMainForm.ClearMark;
begin
  if (FInvalid >= 0) and (FInvalid <= High(FBindings)) then
  begin
    FBindings[FInvalid].CaptionLabel.Font.Color := clWindowText;
    FBindings[FInvalid].CaptionLabel.Font.Style := [];
  end;
  FInvalid := -1;
  FInvalidSection := -1;
  RefreshTabMarks;
end;

// Marque en rouge le champ (et son onglet) que le message designe
procedure TMainForm.MarkLocation(const Msg: TLogMessage);
var
  Loc: TGuiLocation;
  I: Integer;
begin
  if not FSession.Locate(Msg, Loc) then
    Exit;
  if (Loc.Target >= 0) and (Loc.Target <> CurrentTarget) then
    Exit;
  if Loc.Section < 0 then
    Exit;
  FInvalidSection := Loc.Section;
  if (not FSections[Loc.Section].ForEndpoint) or (Loc.EndpointKey = SelectedKey) then
    for I := 0 to High(FBindings) do
      if (FBindings[I].Section = Loc.Section) and (FBindings[I].FieldIndex = Loc.Field) then
      begin
        FInvalid := I;
        FBindings[I].CaptionLabel.Font.Color := ColError;
        FBindings[I].CaptionLabel.Font.Style := [fsBold];
        Break;
      end;
  RefreshTabMarks;
end;

// Va au champ ou a l'endpoint que le message designe : cible, onglet, service, ligne de la liste, champ
procedure TMainForm.Navigate(const Loc: TGuiLocation);
var
  I, Attempt: Integer;
  Found: Boolean;
begin
  if (Loc.Target >= 0) and (Loc.Target <> CurrentTarget) and (Loc.Target < FTargets.Items.Count) then
  begin
    FTargets.ItemIndex := Loc.Target;
    TargetChange(FTargets);
  end;
  if Loc.EndpointKey <> '' then
  begin
    FPages.ActivePage := FTabEndpoints;
    for Attempt := 1 to 2 do
    begin
      Found := False;
      for I := 0 to FList.Items.Count - 1 do
        if FList.Items[I].Caption = Loc.EndpointKey then
        begin
          FList.Items[I].Selected := True;
          FList.Items[I].Focused := True;
          FList.Items[I].MakeVisible(False);
          Found := True;
          Break;
        end;
      if Found or (FFilter.Text = '') then
        Break;
      FFilter.Text := '';
    end;
  end;
  if Loc.Section >= 0 then
  begin
    if FSections[Loc.Section].ForEndpoint then
      FPages.ActivePage := FTabEndpoints
    else if FSectionTabs[Loc.Section] <> nil then
    begin
      if FSections[Loc.Section].Advanced then
      begin
        FPages.ActivePage := FAdvancedTab;
        FAdvancedPages.ActivePage := FSectionTabs[Loc.Section];
      end
      else
        FPages.ActivePage := FSectionTabs[Loc.Section];
    end;
    if (Loc.Dynamic <> '') and (FDynCombos[Loc.Section] <> nil) then
    begin
      I := FDynCombos[Loc.Section].Items.IndexOf(Loc.Dynamic);
      if I >= 0 then
      begin
        FDynCombos[Loc.Section].ItemIndex := I;
        RefreshFields;
      end;
    end;
    for I := 0 to High(FBindings) do
      if (FBindings[I].Section = Loc.Section) and (FBindings[I].FieldIndex = Loc.Field) then
      begin
        if FBindings[I].Control.CanFocus then
          ActiveControl := FBindings[I].Control;
        Break;
      end;
  end
  else if Loc.Target >= 0 then
    FPages.ActivePageIndex := 1;
end;

procedure TMainForm.ShowFiles(const Outcome: TProjectResult);
var
  F: TFileReport;
  Item: TListItem;
  Counts: array[TFileStatus] of Integer;
  Status: TFileStatus;
  Summary: string;
begin
  for Status := Low(TFileStatus) to High(TFileStatus) do
    Counts[Status] := 0;
  FFiles.Items.BeginUpdate;
  try
    FFiles.Items.Clear;
    for F in Outcome.Files do
    begin
      Item := FFiles.Items.Add;
      Item.Caption := F.Target;
      Item.SubItems.Add(F.FileName);
      Item.SubItems.Add(FileStatusText(F.Status));
      Item.SubItems.Add(F.Dir);
      Item.Data := Pointer(Ord(F.Status));
      Inc(Counts[F.Status]);
    end;
  finally
    FFiles.Items.EndUpdate;
  end;
  Summary := '';
  for Status := Low(TFileStatus) to High(TFileStatus) do
    if Counts[Status] > 0 then
      Summary := Summary + IfThen(Summary <> '', ', ', '') + Format('%d %s', [Counts[Status], FileStatusText(Status)]);
  if Summary = '' then
    Summary := 'no file';
  FFilesSummary.Caption := Format('%d file(s): %s', [Length(Outcome.Files), Summary]);
  FOpenFolder.Enabled := FFiles.Items.Count > 0;
  if FFiles.Items.Count > 0 then
    FFiles.Items[0].Selected := True;
end;

procedure TMainForm.FilesCustomDraw(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  case TFileStatus(Integer(Item.Data)) of
    fsMissing, fsDiffers: Sender.Canvas.Font.Color := ColError;
    fsEolOnly: Sender.Canvas.Font.Color := ColWarn;
    fsWritten: Sender.Canvas.Font.Color := ColOk;
    fsIdentical, fsUnchanged: Sender.Canvas.Font.Color := ColMuted;
  end;
end;

procedure TMainForm.OpenFolderClick(Sender: TObject);
var
  Dir: string;
begin
  if FFiles.Selected = nil then
    Exit;
  Dir := FFiles.Selected.SubItems[2];
  if (Dir <> '') and TDirectory.Exists(Dir) then
    ShellExecute(Handle, 'open', PChar(Dir), nil, nil, SW_SHOWNORMAL)
  else
    ShowMessageText('The folder does not exist yet: ' + Dir);
end;

procedure TMainForm.ShowValidation;
var
  Msg: TLogMessage;
begin
  ClearMark;
  if FSession.Validate(Msg) then
    ShowMessageText('The settings are valid.')
  else
  begin
    ShowMessageList([FSession.MessageLine(Msg)], [Msg]);
    MarkLocation(Msg);
  end;
end;

procedure TMainForm.RefreshState;
var
  Title: string;
  Missing: Integer;
begin
  Title := AppTitle;
  if FSession.Loaded then
  begin
    Title := Title + ' - ' + FSession.FileName;
    if FSession.Dirty then
      Title := Title + ' *';
  end;
  Caption := Title;
  FSave.Enabled := FSession.Loaded and FSession.Dirty;
  FCheck.Enabled := FSession.Loaded;
  FGenerate.Enabled := FSession.Loaded;
  FApplyJson.Enabled := FSession.Loaded;
  FFragmentsItem.Enabled := FSession.Loaded and (CurrentTarget >= 0);

  if (not FSession.Loaded) or (CurrentTarget < 0) then
  begin
    FSummary.Caption := 'Click New to start from a swagger, or Open a settings file (a file can also be dropped on the window).';
    FSummary.Font.Color := ColMuted;
    Exit;
  end;
  Missing := Length(FSession.MissingKeys(CurrentTarget));
  if not FSession.SwaggerLoaded then
  begin
    FSummary.Caption := 'The swagger could not be read: ' + FSession.SwaggerFile;
    FSummary.Font.Color := ColError;
  end
  else if Missing > 0 then
  begin
    FSummary.Caption := Format('%d endpoint(s) ticked, %d of them not found in the swagger (in red).',
      [FSession.CheckedCount(CurrentTarget), Missing]);
    FSummary.Font.Color := ColError;
  end
  else
  begin
    FSummary.Caption := Format('%d endpoint(s) ticked.', [FSession.CheckedCount(CurrentTarget)]);
    FSummary.Font.Color := clWindowText;
  end;
end;

const
  FlagMissing = 1;
  FlagExplicit = 2;

procedure TMainForm.RefreshList;
var
  Row: TGuiEndpoint;
  Item: TListItem;
  Filter, Note, Previous: string;
  Flags, I: Integer;
  Tags, Others: TArray<string>;
  Group: TListGroup;
  Explicit: Boolean;
begin
  Previous := SelectedKey;
  FUpdating := True;
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    FList.Groups.Clear;
    FTagOfKey.Clear;
    FList.GroupView := FGroupBy.Checked;
    if FSession.Loaded and (CurrentTarget >= 0) then
    begin
      if FGroupBy.Checked then
      begin
        Tags := FSession.Tags;
        for I := 0 to High(Tags) do
        begin
          Group := FList.Groups.Add;
          Group.GroupID := I + 1;
          Group.State := [lgsNormal, lgsCollapsible];
          if Tags[I] = '' then
            Group.Header := '(no tag)'
          else
            Group.Header := Tags[I];
        end;
        // les cles cochees mais absentes du swagger n'ont pas de tag connu
        Group := FList.Groups.Add;
        Group.GroupID := Length(Tags) + 1;
        Group.State := [lgsNormal, lgsCollapsible];
        Group.Header := '(not in the swagger)';
      end;
      Filter := LowerCase(Trim(FFilter.Text));
      for Row in FSession.Rows(CurrentTarget) do
      begin
        if FOnlyTicked.Checked and not FSession.IsChecked(CurrentTarget, Row.Key) then
          Continue;
        if (Filter <> '') and (Pos(Filter, LowerCase(Row.Key + ' ' + Row.OperationId + ' ' + Row.Summary + ' ' +
          FSession.DelphiName(CurrentTarget, Row.Key, Explicit))) = 0) then
          Continue;
        Item := FList.Items.Add;
        Item.Caption := Row.Key;
        Item.SubItems.Add('');
        Item.SubItems.Add(Row.OperationId);
        Note := '';
        Flags := 0;
        if Row.Missing then
        begin
          Note := 'not found in the swagger';
          Flags := FlagMissing;
        end
        else
        begin
          Others := FSession.OtherTargets(CurrentTarget, Row.Key);
          if Length(Others) > 0 then
            Note := 'also in ' + string.Join(', ', Others);
        end;
        Item.Data := Pointer(Flags);
        Item.SubItems.Add(Note);
        FTagOfKey.AddOrSetValue(Row.Key, Row.Tag);
        if FGroupBy.Checked then
        begin
          Item.GroupID := Length(Tags) + 1;
          if not Row.Missing then
            for I := 0 to High(Tags) do
              if Tags[I] = Row.Tag then
                Item.GroupID := I + 1;
        end;
        Item.Checked := FSession.IsChecked(CurrentTarget, Row.Key);
      end;
    end;
  finally
    FList.Items.EndUpdate;
    FUpdating := False;
  end;
  if Previous <> '' then
    for I := 0 to FList.Items.Count - 1 do
      if FList.Items[I].Caption = Previous then
      begin
        FList.Items[I].Selected := True;
        Break;
      end;
  RefreshNameColumn;
  RefreshGroupHeaders;
  RefreshState;
  RefreshFields;
  ScheduleNames;
end;

// Noms Delphi finals connus de la session : gris = valeur par defaut (pas encore ecrite dans le parametrage)
procedure TMainForm.RefreshNameColumn;
var
  I, Flags: Integer;
  Item: TListItem;
  Explicit: Boolean;
  Name: string;
begin
  if (not FSession.Loaded) or (CurrentTarget < 0) then
    Exit;
  FList.Items.BeginUpdate;
  try
    for I := 0 to FList.Items.Count - 1 do
    begin
      Item := FList.Items[I];
      Flags := Integer(Item.Data) and (not FlagExplicit);
      Name := '';
      if (Flags and FlagMissing) = 0 then
      begin
        Name := FSession.DelphiName(CurrentTarget, Item.Caption, Explicit);
        if Explicit then
          Flags := Flags or FlagExplicit;
      end;
      Item.Data := Pointer(Flags);
      if Item.SubItems.Count > 0 then
        Item.SubItems[0] := Name;
    end;
  finally
    FList.Items.EndUpdate;
  end;
end;

procedure TMainForm.RefreshGroupHeaders;
var
  I, J, Ticked, Total: Integer;
  Name: string;
  Tags: TArray<string>;
begin
  if (not FGroupBy.Checked) or (not FSession.Loaded) then
    Exit;
  Tags := FSession.Tags;
  for I := 0 to FList.Groups.Count - 1 do
  begin
    Ticked := 0;
    Total := 0;
    for J := 0 to FList.Items.Count - 1 do
      if FList.Items[J].GroupID = FList.Groups[I].GroupID then
      begin
        Inc(Total);
        if FList.Items[J].Checked then
          Inc(Ticked);
      end;
    if I > High(Tags) then
      Name := '(not in the swagger)'
    else if Tags[I] = '' then
      Name := '(no tag)'
    else
      Name := Tags[I];
    FList.Groups[I].Header := Format('%s - %d of %d ticked', [Name, Ticked, Total]);
  end;
end;

procedure TMainForm.ListSubItemDraw(Sender: TCustomListView; Item: TListItem; SubItem: Integer; State: TCustomDrawState;
  var DefaultDraw: Boolean);
var
  Flags: Integer;
begin
  Flags := Integer(Item.Data);
  if (Flags and FlagMissing) <> 0 then
    Sender.Canvas.Font.Color := ColError
  else if (SubItem = 1) and ((Flags and FlagExplicit) = 0) and not (cdsSelected in State) then
    Sender.Canvas.Font.Color := ColMuted;
end;

procedure TMainForm.ScheduleNames;
begin
  FNameTimer.Enabled := False;
  if FSession.Loaded and (CurrentTarget >= 0) and FSession.SwaggerLoaded then
    FNameTimer.Enabled := True;
end;

procedure TMainForm.NameTimerTick(Sender: TObject);
begin
  FNameTimer.Enabled := False;
  RefreshNamesNow;
end;

procedure TMainForm.RefreshNamesNow;
begin
  FNameTimer.Enabled := False;
  if (not FSession.Loaded) or (CurrentTarget < 0) or (not FSession.SwaggerLoaded) then
    Exit;
  if not FSession.NamesFresh(CurrentTarget) then
    FSession.RefreshNames(CurrentTarget);
  RefreshNameColumn;
  RefreshHints;
end;

function TMainForm.SelectedTag: string;
var
  Key: string;
begin
  Result := '';
  Key := SelectedKey;
  if Key <> '' then
    FTagOfKey.TryGetValue(Key, Result);
end;

// Confirme la perte des sous-objets (response, urlSplit...) des entrees qui vont etre decochees
function TMainForm.ConfirmLoss(const Keys: TArray<string>): Boolean;
begin
  Result := True;
  if Length(Keys) = 0 then
    Exit;
  Result := MessageDlg(Format('%d ticked endpoint(s) carry additional settings (method, response, urlSplit...) that ' +
    'will be deleted if unticked. Continue?', [Length(Keys)]), mtWarning, [mbYes, mbNo], 0) = mrYes;
end;

// Mode : 0 cocher les lignes affichees, 1 les decocher, 2 inverser
procedure TMainForm.TickVisible(Mode: Integer);
var
  ToTick, ToUntick: TList<string>;
  I: Integer;
  Item: TListItem;
  Done: Integer;
begin
  if (not FSession.Loaded) or (CurrentTarget < 0) then
    Exit;
  ToTick := TList<string>.Create;
  ToUntick := TList<string>.Create;
  try
    for I := 0 to FList.Items.Count - 1 do
    begin
      Item := FList.Items[I];
      if (Integer(Item.Data) and FlagMissing) <> 0 then
      begin
        if (Mode <> 0) and Item.Checked then
          ToUntick.Add(Item.Caption);
        Continue;
      end;
      if Item.Checked then
      begin
        if Mode <> 0 then
          ToUntick.Add(Item.Caption);
      end
      else if Mode <> 1 then
        ToTick.Add(Item.Caption);
    end;
    if not ConfirmLoss(FSession.KeysLosingData(CurrentTarget, ToUntick.ToArray)) then
      Exit;
    Done := FSession.SetCheckedMany(CurrentTarget, ToUntick.ToArray, False);
    Done := Done + FSession.SetCheckedMany(CurrentTarget, ToTick.ToArray, True);
  finally
    ToUntick.Free;
    ToTick.Free;
  end;
  FJson.Text := FSession.Text;
  RefreshList;
  ShowMessageText(Format('%d endpoint(s) changed.', [Done]));
end;

procedure TMainForm.TickAllClick(Sender: TObject);
begin
  TickVisible(0);
end;

procedure TMainForm.UntickAllClick(Sender: TObject);
begin
  TickVisible(1);
end;

procedure TMainForm.InvertClick(Sender: TObject);
begin
  TickVisible(2);
end;

procedure TMainForm.GroupByClick(Sender: TObject);
begin
  RefreshList;
end;

procedure TMainForm.SetTagChecked(const Tag: string; Checked: Boolean);
var
  Keys: TList<string>;
  Pair: TPair<string, string>;
  Done: Integer;
begin
  if (not FSession.Loaded) or (CurrentTarget < 0) then
    Exit;
  Keys := TList<string>.Create;
  try
    // seulement les lignes affichees (le filtre s'applique), pas celles absentes du swagger
    for Pair in FTagOfKey do
      if Pair.Value = Tag then
        Keys.Add(Pair.Key);
    if (not Checked) and (not ConfirmLoss(FSession.KeysLosingData(CurrentTarget, Keys.ToArray))) then
      Exit;
    Done := FSession.SetCheckedMany(CurrentTarget, Keys.ToArray, Checked);
  finally
    Keys.Free;
  end;
  FJson.Text := FSession.Text;
  RefreshList;
  ShowMessageText(Format('%d endpoint(s) changed.', [Done]));
end;

procedure TMainForm.TickTagClick(Sender: TObject);
begin
  SetTagChecked(SelectedTag, True);
end;

procedure TMainForm.UntickTagClick(Sender: TObject);
begin
  SetTagChecked(SelectedTag, False);
end;

procedure TMainForm.ListMenuPopup(Sender: TObject);
var
  Key, Tag, Shown: string;
begin
  Key := SelectedKey;
  Tag := SelectedTag;
  if Tag = '' then
    Shown := '(no tag)'
  else
    Shown := Tag;
  FMenuTickTag.Caption := 'Tick all the endpoints of ' + Shown;
  FMenuUntickTag.Caption := 'Untick all the endpoints of ' + Shown;
  FMenuTickTag.Enabled := Key <> '';
  FMenuUntickTag.Enabled := Key <> '';
  FMenuRename.Enabled := (Key <> '') and FSession.EndpointEditable(CurrentTarget, Key);
  FMenuComplete.Enabled := FMenuRename.Enabled;
end;

// Renomme la methode Delphi de l'endpoint : ecrit le champ method de l'entree
procedure TMainForm.RenameClick(Sender: TObject);
var
  Key, Current, Value, Msg: string;
  Field: TGuiField;
  I, J: Integer;
  Explicit: Boolean;
begin
  Key := SelectedKey;
  if (Key = '') or (not FSession.EndpointEditable(CurrentTarget, Key)) then
  begin
    if Key <> '' then
      ShowMessageText('Tick the endpoint first: only a ticked endpoint can be renamed.');
    Exit;
  end;
  FlushEdit;
  Current := FSession.DefaultOf(CurrentTarget, Key, 'method');
  FSession.DelphiName(CurrentTarget, Key, Explicit);
  Value := Current;
  for I := 0 to High(FSections) do
    if FSections[I].ForEndpoint then
      for J := 0 to High(FSections[I].Fields) do
        if (Length(FSections[I].Fields[J].Path) = 1) and (FSections[I].Fields[J].Path[0] = 'method') then
        begin
          Field := FSections[I].Fields[J];
          Value := FSession.GetField(Field, CurrentTarget, Key, '');
          if Value = '' then
            Value := Current;
          if not InputQuery('Rename the method', 'Delphi method name for ' + Key, Value) then
            Exit;
          Value := Trim(Value);
          if Value = Current then
            Value := '';
          if not FSession.SetField(Field, CurrentTarget, Key, '', Value, Msg) then
          begin
            ShowMessageText(Msg);
            Exit;
          end;
          FJson.Text := FSession.Text;
          RefreshList;
          ShowValidation;
          Exit;
        end;
end;

procedure TMainForm.ListDblClick(Sender: TObject);
var
  Point: TPoint;
  Hit: TListItem;
begin
  GetCursorPos(Point);
  Point := FList.ScreenToClient(Point);
  Hit := FList.GetItemAt(Point.X, Point.Y);
  // double-clic sur la colonne du nom Delphi : renommer ; ailleurs, le comportement habituel de la liste
  if (Hit <> nil) and (Point.X > FList.Columns[0].Width) and (Point.X < FList.Columns[0].Width + FList.Columns[1].Width) then
    RenameClick(Sender);
end;

procedure TMainForm.ListKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_F2) and (Shift = []) then
  begin
    Key := 0;
    RenameClick(Sender);
  end;
end;

procedure TMainForm.CompleteEndpointClick(Sender: TObject);
var
  Key: string;
  Added: Integer;
begin
  Key := SelectedKey;
  if Key = '' then
    Exit;
  Added := FSession.CompleteNames(CurrentTarget, Key);
  FJson.Text := FSession.Text;
  RefreshList;
  ShowMessageText(Format('%d name(s) written for %s.', [Added, Key]));
end;

procedure TMainForm.CompleteAllClick(Sender: TObject);
var
  Added: Integer;
begin
  if (not FSession.Loaded) or (CurrentTarget < 0) then
    Exit;
  FlushEdit;
  Added := FSession.CompleteNames(CurrentTarget);
  if Added = 0 then
  begin
    ShowMessageText('Nothing to write: either every name is already in the settings, or the target takes every ' +
      'endpoint ("all", untick one to make the list explicit), or the settings do not generate yet (see Verify).');
    Exit;
  end;
  FJson.Text := FSession.Text;
  RefreshList;
  ShowMessageText(Format('%d name(s) written in the settings (the generated code does not change).', [Added]));
end;

procedure TMainForm.RefreshAll;
var
  I, Previous: Integer;
begin
  Previous := FTargets.ItemIndex;
  FTargets.Items.BeginUpdate;
  try
    FTargets.Items.Clear;
    for I := 0 to FSession.TargetCount - 1 do
      FTargets.Items.Add(FSession.TargetName(I));
  finally
    FTargets.Items.EndUpdate;
  end;
  if FTargets.Items.Count > 0 then
  begin
    if (Previous < 0) or (Previous >= FTargets.Items.Count) then
      Previous := 0;
    FTargets.ItemIndex := Previous;
  end;
  FJson.Text := FSession.Text;
  RefreshDynamics('');
  RefreshList;
end;

procedure TMainForm.LoadFile(const FileName: string);
var
  Msg: TLogMessage;
  Text: string;
begin
  try
    FSession.Open(FileName);
  except
    on E: EGeneratorError do
    begin
      ShowMessageText(Format('error %s: %s', [E.Code, E.Message]));
      Exit;
    end;
  end;
  FTargets.ItemIndex := -1;
  RememberRecent(FSession.FileName);
  RefreshAll;
  if FSession.SwaggerLoaded then
    ShowValidation
  else
  begin
    Text := '';
    for Msg in FSession.SwaggerMessages do
      Text := Text + FSession.MessageLine(Msg) + sLineBreak;
    ShowMessageText(Text);
  end;
end;

procedure TMainForm.CreateWnd;
begin
  inherited;
  DragAcceptFiles(Handle, True);
end;

procedure TMainForm.DestroyWnd;
begin
  DragAcceptFiles(Handle, False);
  inherited;
end;

procedure TMainForm.WMDropFiles(var Msg: TWMDropFiles);
var
  Name: array[0..MAX_PATH] of Char;
begin
  try
    if DragQueryFile(Msg.Drop, 0, Name, MAX_PATH) > 0 then
      if Confirmed then
        OpenAny(Name);
  finally
    DragFinish(Msg.Drop);
  end;
  Msg.Result := 0;
end;

procedure TMainForm.BuildMenu;
var
  FileMenu, Item: TMenuItem;

  function AddItem(Parent: TMenuItem; const Caption: string; Shortcut: TShortCut; Handler: TNotifyEvent): TMenuItem;
  begin
    Result := TMenuItem.Create(Self);
    Result.Caption := Caption;
    Result.ShortCut := Shortcut;
    Result.OnClick := Handler;
    Parent.Add(Result);
  end;

begin
  FMenu := TMainMenu.Create(Self);
  FileMenu := TMenuItem.Create(Self);
  FileMenu.Caption := '&File';
  FMenu.Items.Add(FileMenu);
  AddItem(FileMenu, '&New from a swagger...', ShortCut(Ord('N'), [ssCtrl]), NewClick);
  AddItem(FileMenu, '&Open...', ShortCut(Ord('O'), [ssCtrl]), OpenClick);
  FRecentMenu := TMenuItem.Create(Self);
  FRecentMenu.Caption := '&Recent files';
  FileMenu.Add(FRecentMenu);
  AddItem(FileMenu, '&Save', ShortCut(Ord('S'), [ssCtrl]), SaveClick);
  Item := TMenuItem.Create(Self);
  Item.Caption := '-';
  FileMenu.Add(Item);
  AddItem(FileMenu, 'E&xit', ShortCut(VK_F4, [ssAlt]), ExitClick);
  FileMenu := TMenuItem.Create(Self);
  FileMenu.Caption := '&Edit';
  FMenu.Items.Add(FileMenu);
  AddItem(FileMenu, '&Filter the endpoints', ShortCut(Ord('F'), [ssCtrl]), FocusFilterClick);
  AddItem(FileMenu, '&Write the default names', ShortCut(Ord('N'), [ssCtrl, ssShift]), CompleteAllClick);
  FileMenu := TMenuItem.Create(Self);
  FileMenu.Caption := '&Generate';
  FMenu.Items.Add(FileMenu);
  AddItem(FileMenu, '&Verify (nothing is written)', ShortCut(VK_F6, []), CheckClick);
  AddItem(FileMenu, '&Generate the files', ShortCut(VK_F5, []), GenerateClick);
  FileMenu := TMenuItem.Create(Self);
  FileMenu.Caption := '&Tools';
  FMenu.Items.Add(FileMenu);
  FFragmentsItem := AddItem(FileMenu, '&Response fragments...', ShortCut(Ord('R'), [ssCtrl]), FragmentsClick);
  FFragmentsItem.Enabled := False;
  Menu := FMenu;
  UpdateRecentMenu;
end;

procedure TMainForm.UpdateRecentMenu;
var
  Files: TArray<string>;
  Name: string;
  Item: TMenuItem;
begin
  FRecentMenu.Clear;
  Files := TGuiPrefs.RecentFiles;
  for Name in Files do
  begin
    Item := TMenuItem.Create(Self);
    Item.Caption := Name.Replace('&', '&&');
    Item.Hint := Name;
    Item.OnClick := RecentClick;
    FRecentMenu.Add(Item);
  end;
  FRecentMenu.Enabled := Length(Files) > 0;
end;

procedure TMainForm.RememberRecent(const FileName: string);
begin
  TGuiPrefs.SetRecentFiles(PushRecent(TGuiPrefs.RecentFiles, FileName));
  UpdateRecentMenu;
end;

procedure TMainForm.RecentClick(Sender: TObject);
var
  Name: string;
begin
  Name := TMenuItem(Sender).Hint;
  if not Confirmed then
    Exit;
  if not TFile.Exists(Name) then
  begin
    TGuiPrefs.SetRecentFiles(RemoveRecent(TGuiPrefs.RecentFiles, Name));
    UpdateRecentMenu;
    ShowMessageText(Format('error E-PARAM-ILLISIBLE: "%s" no longer exists', [Name]));
    Exit;
  end;
  LoadFile(Name);
end;

procedure TMainForm.ExitClick(Sender: TObject);
begin
  Close;
end;

procedure TMainForm.FragmentsClick(Sender: TObject);
begin
  OpenFragments('');
end;

// « Edit... » de responseFragments : ouvre le fichier de la ligne du curseur
procedure TMainForm.EditFragmentClick(Sender: TObject);
var
  Control: TWinControl;
  Memo: TMemo;
  Line: string;
  Index: Integer;
begin
  Control := FBindings[TComponent(Sender).Tag].Control;
  Line := '';
  if Control is TMemo then
  begin
    Memo := TMemo(Control);
    Index := Memo.CaretPos.Y;
    if (Index >= 0) and (Index < Memo.Lines.Count) then
      Line := Trim(Memo.Lines[Index]);
    if (Line = '') and (Memo.Lines.Count > 0) then
      Line := Trim(Memo.Lines[0]);
  end;
  if Line <> '' then
    OpenFragments(FSession.ResolveFile(Line))
  else
    OpenFragments('');
end;

// Fenetre des fragments de la cible courante ; le parametrage peut en revenir modifie (non enregistre)
procedure TMainForm.OpenFragments(const InitialFile: string);
begin
  FlushEdit;
  if (not FSession.Loaded) or (CurrentTarget < 0) then
    Exit;
  TFragmentForm.Execute(Self, FSession, CurrentTarget, InitialFile);
  RefreshAll;
  ShowValidation;
end;

procedure TMainForm.NewClick(Sender: TObject);begin
  if Confirmed then
    NewFromSwagger('');
end;

// Assistant « Nouveau » : cree le parametrage puis l'ouvre
procedure TMainForm.NewFromSwagger(const Swagger: string);
var
  Request: TInitRequest;
  Outcome: TInitResult;
  Text: string;
  Msg: TLogMessage;
begin
  if not TNewProjectForm.Execute(Self, FSession, Swagger, Request) then
    Exit;
  Screen.Cursor := crHourGlass;
  try
    Outcome := FSession.CreateNew(Request);
  finally
    Screen.Cursor := crDefault;
  end;
  if Outcome.ExitCode <> 0 then
  begin
    Text := '';
    for Msg in Outcome.Messages do
      Text := Text + FSession.MessageLine(Msg) + sLineBreak;
    ShowMessageText(Text);
    Exit;
  end;
  FTargets.ItemIndex := -1;
  RememberRecent(FSession.FileName);
  RefreshAll;
  ShowMessageText(Outcome.Report + 'Tick or untick endpoints, then Generate (F5).');
end;

// Un swagger passe a Open ou depose sur la fenetre ouvre l'assistant ; un parametrage s'ouvre
procedure TMainForm.OpenAny(const FileName: string);
begin
  if IsOpenApiDocument(FileName) then
    NewFromSwagger(FileName)
  else
    LoadFile(FileName);
end;

procedure TMainForm.OpenFile(const FileName: string);
begin
  OpenAny(FileName);
end;

{$IFDEF DEBUG}
procedure TMainForm.DebugShotNew(const Swagger, FileName: string);
begin
  TNewProjectForm.DebugShot(Self, FSession, Swagger, FileName);
end;

procedure TMainForm.DebugShotFragments(const NodePath, FileName: string);
begin
  TFragmentForm.DebugShot(Self, FSession, CurrentTarget, NodePath, FileName);
end;

procedure TMainForm.DebugShot(const FileName: string; Page, Row: Integer; const Action: string);
var
  Bitmap: TBitmap;
  Png: TPngImage;
begin
  WindowState := wsNormal;
  SetBounds(100, 50, Round(1000 * PixelsPerInch / 96), Round(900 * PixelsPerInch / 96));
  Show;
  RefreshNamesNow;
  if (Page >= 0) and (Page < FPages.PageCount) then
    FPages.ActivePageIndex := Page;
  if (Row >= 0) and (Row < FList.Items.Count) then
  begin
    FList.Items[Row].Selected := True;
    FList.Items[Row].Focused := True;
  end;
  // Action : "check" lance Verify ; "msg<N>" clique la ligne N des messages
  if Action = 'check' then
    CheckClick(nil)
  else if Copy(Action, 1, 3) = 'msg' then
  begin
    FMessages.CaretPos := System.Types.Point(0, StrToIntDef(Copy(Action, 4, MaxInt), 0));
    MessageClick(nil);
  end;
  Application.ProcessMessages;
  Bitmap := GetFormImage;
  Png := TPngImage.Create;
  try
    Png.Assign(Bitmap);
    Png.SaveToFile(FileName);
  finally
    Png.Free;
    Bitmap.Free;
  end;
end;
{$ENDIF}

function TMainForm.Confirmed: Boolean;
begin
  Result := (not FSession.Dirty) or
    (MessageDlg('Discard the unsaved changes?', mtConfirmation, [mbYes, mbNo], 0) = mrYes);
end;

function TMainForm.SaveSettings: Boolean;
begin
  Result := False;
  try
    FSession.Save;
    Result := True;
  except
    on E: Exception do
      ShowMessageText('error E-ECRITURE: cannot write the settings file: ' + E.Message);
  end;
  RefreshState;
end;

function TMainForm.EnsureSaved: Boolean;
begin
  if not FSession.Dirty then
    Exit(True);
  case MessageDlg('The settings have unsaved changes. Save them first?', mtConfirmation, [mbYes, mbCancel], 0) of
    mrYes: Result := SaveSettings;
  else
    Result := False;
  end;
end;

procedure TMainForm.OpenClick(Sender: TObject);
begin
  if not Confirmed then
    Exit;
  if FOpenDialog.Execute then
    OpenAny(FOpenDialog.FileName);
end;

procedure TMainForm.SaveClick(Sender: TObject);
begin
  FlushEdit;
  if SaveSettings then
    ShowValidation;
end;

procedure TMainForm.RunProject(Mode: TProjectMode);
var
  Outcome: TProjectResult;
  Key: string;
  Lines: TList<string>;
  Refs: TList<TLogMessage>;
  Ref, Msg: TLogMessage;
begin
  FlushEdit;
  if not EnsureSaved then
    Exit;
  ClearMark;
  Lines := TList<string>.Create;
  Refs := TList<TLogMessage>.Create;
  try
    if CurrentTarget >= 0 then
      for Key in FSession.MissingKeys(CurrentTarget) do
      begin
        Lines.Add('warning: ticked but not in the swagger: ' + Key);
        Ref := Default(TLogMessage);
        Ref.Target := FSession.TargetName(CurrentTarget);
        Ref.EndpointKey := Key;
        Refs.Add(Ref);
      end;
    Screen.Cursor := crHourGlass;
    try
      Outcome := FSession.Run(Mode);
    finally
      Screen.Cursor := crDefault;
    end;
    ShowFiles(Outcome);
    for Msg in Outcome.Messages do
    begin
      Lines.Add(FSession.MessageLine(Msg));
      Refs.Add(Msg);
    end;
    Lines.Add(Format('exit code %d', [Outcome.ExitCode]));
    Refs.Add(Default(TLogMessage));
    ShowMessageList(Lines.ToArray, Refs.ToArray);
    for Msg in Outcome.Messages do
      if Msg.Level = llError then
      begin
        MarkLocation(Msg);
        Break;
      end;
    if Length(Outcome.Files) > 0 then
      FBottom.ActivePage := FTabFiles;
  finally
    Refs.Free;
    Lines.Free;
  end;
end;

procedure TMainForm.CheckClick(Sender: TObject);
begin
  RunProject(pmCheck);
end;

procedure TMainForm.GenerateClick(Sender: TObject);
begin
  RunProject(pmGenerate);
end;

procedure TMainForm.ApplyJsonClick(Sender: TObject);
begin
  try
    FSession.ApplyText(FJson.Text);
  except
    on E: EGeneratorError do
    begin
      ShowMessageText(Format('error %s: %s', [E.Code, E.Message]));
      Exit;
    end;
  end;
  RefreshAll;
  ShowValidation;
end;

procedure TMainForm.TargetChange(Sender: TObject);
begin
  RefreshDynamics('');
  RefreshList;
end;

procedure TMainForm.FilterChange(Sender: TObject);
begin
  RefreshList;
end;

procedure TMainForm.ItemChecked(Sender: TObject; Item: TListItem);
var
  Key: string;
  Wanted, Done: Boolean;
begin
  if FUpdating or (CurrentTarget < 0) then
    Exit;
  Key := Item.Caption;
  Wanted := Item.Checked;
  Done := True;
  if (not Wanted) and FSession.UncheckLosesData(CurrentTarget, Key) then
    Done := MessageDlg('This entry carries additional settings (response, urlSplit...) that will be deleted ' +
      'if it is unticked. Continue?', mtWarning, [mbYes, mbNo], 0) = mrYes;
  if Done then
    Done := FSession.SetChecked(CurrentTarget, Key, Wanted);
  if not Done then
  begin
    FUpdating := True;
    try
      Item.Checked := not Wanted;
    finally
      FUpdating := False;
    end;
    if Wanted then
      ShowMessageText(Format('"%s" cannot be ticked: open the swagger of this target first.', [Key]));
  end
  else
  begin
    FJson.Text := FSession.Text;
    RefreshGroupHeaders;
    ScheduleNames;
  end;
  RefreshState;
  RefreshFields;
end;

procedure TMainForm.ListCustomDraw(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  if (Integer(Item.Data) and FlagMissing) <> 0 then
    Sender.Canvas.Font.Color := ColError;
end;

// Taille et position de la derniere session (registre), ramenees dans l'ecran qui existe encore
procedure TMainForm.RestoreWindow;
var
  Saved, Fit: TRect;
begin
  if TGuiPrefs.ReadInt('WinWidth', 0) <= 0 then
    Exit;
  Saved := Rect(TGuiPrefs.ReadInt('WinLeft', 0), TGuiPrefs.ReadInt('WinTop', 0), 0, 0);
  Saved.Right := Saved.Left + TGuiPrefs.ReadInt('WinWidth', Width);
  Saved.Bottom := Saved.Top + TGuiPrefs.ReadInt('WinHeight', Height);
  Fit := FitWindow(Saved, Screen.MonitorFromRect(Saved, mdNearest).WorkareaRect);
  Position := poDesigned;
  SetBounds(Fit.Left, Fit.Top, Fit.Width, Fit.Height);
  if TGuiPrefs.ReadInt('WinMax', 0) <> 0 then
    WindowState := wsMaximized;
end;

procedure TMainForm.FormClose(Sender: TObject; var Action: TCloseAction);
var
  Placement: TWindowPlacement;
begin
  Placement := Default(TWindowPlacement);
  Placement.length := SizeOf(Placement);
  if GetWindowPlacement(Handle, Placement) then
  begin
    TGuiPrefs.WriteInt('WinLeft', Placement.rcNormalPosition.Left);
    TGuiPrefs.WriteInt('WinTop', Placement.rcNormalPosition.Top);
    TGuiPrefs.WriteInt('WinWidth', Placement.rcNormalPosition.Right - Placement.rcNormalPosition.Left);
    TGuiPrefs.WriteInt('WinHeight', Placement.rcNormalPosition.Bottom - Placement.rcNormalPosition.Top);
    TGuiPrefs.WriteInt('WinMax', Ord(Placement.showCmd = SW_SHOWMAXIMIZED));
  end;
end;

procedure TMainForm.FocusFilterClick(Sender: TObject);
begin
  FPages.ActivePage := FTabEndpoints;
  FFilter.SetFocus;
  FFilter.SelectAll;
end;

// Echap dans le filtre : le vider
procedure TMainForm.FilterKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_ESCAPE) and (FFilter.Text <> '') then
  begin
    Key := 0;
    FFilter.Text := '';
  end;
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  FlushEdit;
  if not FSession.Dirty then
    Exit;
  case MessageDlg('Save the changes to the settings file?', mtConfirmation, [mbYes, mbNo, mbCancel], 0) of
    mrYes: CanClose := SaveSettings;
    mrNo: CanClose := True;
  else
    CanClose := False;
  end;
end;

end.
