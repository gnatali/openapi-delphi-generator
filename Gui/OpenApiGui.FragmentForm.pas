unit OpenApiGui.FragmentForm;

(* Fenetre "Response fragments" de OpenApiDelphiGenGui : creer, voir et modifier les fichiers de fragment de
  reponses (responseFragments) d'une cible en editant les schemas visuellement, sans ecrire de JSON.

  Le .dfm ne porte que le minimum (titre, taille, position, police) ; les controles sont construits en code, a
  96 dpi puis mis a l'echelle de l'ecran. Aucune logique ici : le document est un TFragmentDoc
  (OpenApiGui.Fragments) et tout ce qui touche au parametrage ou aux fichiers passe par TGuiSession. Une valeur
  est appliquee quand son champ perd le focus (liste deroulante : quand elle change). Les cles que l'editeur ne
  presente pas sont conservees et modifiables par le JSON avance du noeud. *)

interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.UITypes, System.Generics.Collections, System.JSON,
  Vcl.Graphics, Vcl.Forms, Vcl.Controls, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Dialogs,
  OpenApiGen.Logging,
  OpenApiGui.Fragments,
  OpenApiGui.Session;

type
  TFragmentForm = class(TForm)
  strict private
    FSession: TGuiSession;
    FTarget: Integer;
    FDoc: TFragmentDoc;
    FFile: string;
    FUpdating: Boolean;
    FNodePaths: TStringList;
    FUnused: TList<string>;
    FFiles: TStringList;
    FCurrent: string;
    FPanelTop: TPanel;
    FFileCombo: TComboBox;
    FTargetLabel: TLabel;
    FNewFile, FOpenFile, FSaveFile, FCheckFile, FClose: TButton;
    FLeft: TPanel;
    FTree: TTreeView;
    FAddSchema, FImport, FDuplicate, FAddProperty, FDelete, FUp, FDown: TButton;
    FSplitter: TSplitter;
    FDetail: TScrollBox;
    FNameEdit: TEdit;
    FKindCombo: TComboBox;
    FFormatCombo: TComboBox;
    FRefCombo: TComboBox;
    FRequired: TCheckBox;
    FDescription: TMemo;
    FExtraLabel, FUsageLabel, FNodeTitle: TLabel;
    FAdvanced: TButton;
    FJsonPanel: TPanel;
    FNodeJson: TMemo;
    FApplyJson: TButton;
    FBottom: TPageControl;
    FMessages: TMemo;
    FWholeJson: TMemo;
    FOpenDialog: TOpenDialog;
    FSaveDialog: TSaveDialog;
    procedure BuildControls;
    function AddButton(Parent: TWinControl; const Caption: string; X, Y, W: Integer; Handler: TNotifyEvent): TButton;
    function AddCaption(Parent: TWinControl; const Caption: string; Y: Integer): TLabel;
    procedure LoadFileList(const Select: string);
    procedure OpenFragment(const FullPath: string);
    function ConfirmSave: Boolean;
    function SaveCurrent: Boolean;
    procedure RefreshTree(const Select: string);
    procedure AddNodes(Parent: TTreeNode; const Path: string);
    function NodeCaption(const Path: string): string;
    function PathOf(Node: TTreeNode): string;
    function FindNode(const Path: string): TTreeNode;
    procedure ShowNode;
    procedure RefreshAfterChange(const Select: string);
    procedure RefreshState;
    procedure ShowLines(const Lines: TArray<string>);
    procedure ShowResult(Ok: Boolean; const Msg: string);
    function RefTargets: TArray<string>;
    function ObjectFor(const Path: string): string;
    procedure FileComboChange(Sender: TObject);
    procedure NewFileClick(Sender: TObject);
    procedure OpenFileClick(Sender: TObject);
    procedure SaveFileClick(Sender: TObject);
    procedure CheckFileClick(Sender: TObject);
    procedure CloseClick(Sender: TObject);
    procedure TreeChange(Sender: TObject; Node: TTreeNode);
    procedure TreeKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure TreeCustomDrawItem(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure AddSchemaClick(Sender: TObject);
    procedure ImportClick(Sender: TObject);
    procedure DuplicateClick(Sender: TObject);
    procedure AddPropertyClick(Sender: TObject);
    procedure DeleteClick(Sender: TObject);
    procedure UpClick(Sender: TObject);
    procedure DownClick(Sender: TObject);
    procedure NameCommit(Sender: TObject);
    procedure NameKeyPress(Sender: TObject; var Key: Char);
    procedure KindChange(Sender: TObject);
    procedure FormatCommit(Sender: TObject);
    procedure RefCommit(Sender: TObject);
    procedure RequiredClick(Sender: TObject);
    procedure DescriptionCommit(Sender: TObject);
    procedure AdvancedClick(Sender: TObject);
    procedure ApplyJsonClick(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  public
    /// <summary>Fenetre sur les fragments de la cible Target ; InitialFile (chemin complet) : fichier a ouvrir,
    /// sinon le premier fragment de la cible.</summary>
    constructor CreateFor(AOwner: TComponent; Session: TGuiSession; Target: Integer; const InitialFile: string); reintroduce;
    destructor Destroy; override;
    /// <summary>Ouvre la fenetre (modale). Le parametrage de la session peut avoir change (fragment ajoute a la
    /// cible, renommage reporte) : l'appelant rafraichit son affichage.</summary>
    class procedure Execute(AOwner: TComponent; Session: TGuiSession; Target: Integer; const InitialFile: string);
{$IFDEF DEBUG}
    /// <summary>Verification visuelle (Debug seulement) : image PNG de la fenetre, noeud choisi.</summary>
    class procedure DebugShot(AOwner: TComponent; Session: TGuiSession; Target: Integer; const NodePath, FileName: string);
{$ENDIF}
  end;

implementation

uses
{$IFDEF DEBUG}
  Vcl.Imaging.pngimage,
{$ENDIF}
  System.IOUtils, System.StrUtils;

{$R *.dfm}


const
  Gap = 8;
  ButtonH = 27;
  LabelW = 104;
  ColMuted = TColor($00595959);
  ColError = TColor($000000C0);
  KindChoices: array[0..7] of TSchemaKind = (skString, skInteger, skNumber, skBoolean, skObject, skArray,
    skReference, skDictionary);

type
  /// <summary>Choix d'un schema du swagger a importer (liste filtrable).</summary>
  TSchemaPicker = class(TForm)
  strict private
    FNames: TArray<string>;
    FFilter: TEdit;
    FList: TListBox;
    procedure FilterChange(Sender: TObject);
    procedure ListDblClick(Sender: TObject);
  public
    constructor CreatePicker(AOwner: TComponent; const Names: TArray<string>);
    function Selected: string;
  end;

{ TSchemaPicker }

constructor TSchemaPicker.CreatePicker(AOwner: TComponent; const Names: TArray<string>);
var
  Ok, Cancel: TButton;
  Caption: TLabel;
begin
  inherited CreateNew(AOwner);
  Font.PixelsPerInch := 96;
  Font.Name := 'Segoe UI';
  Font.Size := 9;
  PixelsPerInch := 96;
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  Self.Caption := 'Import a schema from the swagger';
  ClientWidth := 380;
  ClientHeight := 460;
  FNames := Names;
  Caption := TLabel.Create(Self);
  Caption.Parent := Self;
  Caption.SetBounds(Gap, Gap, 364, 15);
  Caption.Caption := 'The copy keeps its references to the swagger schemas.';
  Caption.Font.Color := ColMuted;
  FFilter := TEdit.Create(Self);
  FFilter.Parent := Self;
  FFilter.SetBounds(Gap, 30, 364, 23);
  FFilter.TextHint := 'Filter';
  FFilter.OnChange := FilterChange;
  FList := TListBox.Create(Self);
  FList.Parent := Self;
  FList.SetBounds(Gap, 60, 364, 350);
  FList.OnDblClick := ListDblClick;
  Ok := TButton.Create(Self);
  Ok.Parent := Self;
  Ok.SetBounds(196, 420, 84, ButtonH);
  Ok.Caption := 'Import';
  Ok.Default := True;
  Ok.ModalResult := mrOk;
  Cancel := TButton.Create(Self);
  Cancel.Parent := Self;
  Cancel.SetBounds(288, 420, 84, ButtonH);
  Cancel.Caption := 'Cancel';
  Cancel.Cancel := True;
  Cancel.ModalResult := mrCancel;
  FilterChange(nil);
  ActiveControl := FFilter;
  if Screen.PixelsPerInch <> 96 then
    ScaleForPPI(Screen.PixelsPerInch);
end;

procedure TSchemaPicker.FilterChange(Sender: TObject);
var
  Name: string;
begin
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    for Name in FNames do
      if (FFilter.Text = '') or ContainsText(Name, FFilter.Text) then
        FList.Items.Add(Name);
  finally
    FList.Items.EndUpdate;
  end;
  if FList.Items.Count > 0 then
    FList.ItemIndex := 0;
end;

procedure TSchemaPicker.ListDblClick(Sender: TObject);
begin
  if FList.ItemIndex >= 0 then
    ModalResult := mrOk;
end;

function TSchemaPicker.Selected: string;
begin
  if FList.ItemIndex >= 0 then
    Result := FList.Items[FList.ItemIndex]
  else
    Result := '';
end;

{ TFragmentForm }

constructor TFragmentForm.CreateFor(AOwner: TComponent; Session: TGuiSession; Target: Integer; const InitialFile: string);
var
  Files: TArray<string>;
begin
  // le .dfm ne porte que le minimum ; la fenetre est construite a 96 dpi puis mise a l'echelle de l'ecran
  inherited Create(AOwner);
  Font.PixelsPerInch := 96;
  Font.Name := 'Segoe UI';
  Font.Size := 9;
  PixelsPerInch := 96;
  ClientWidth := 1000;
  ClientHeight := 680;
  Constraints.MinWidth := 820;
  Constraints.MinHeight := 520;
  KeyPreview := True;
  OnKeyDown := FormKeyDown;
  OnCloseQuery := FormCloseQuery;
  FSession := Session;
  FTarget := Target;
  FDoc := TFragmentDoc.Create;
  FNodePaths := TStringList.Create;
  FUnused := TList<string>.Create;
  FFiles := TStringList.Create;
  BuildControls;
  if Screen.PixelsPerInch <> 96 then
    ScaleForPPI(Screen.PixelsPerInch);
  if InitialFile <> '' then
    LoadFileList(TPath.GetFullPath(InitialFile))
  else
  begin
    Files := FSession.FragmentFiles(FTarget);
    if Length(Files) > 0 then
      LoadFileList(FSession.ResolveFile(Files[0]))
    else
      LoadFileList('');
  end;
end;

destructor TFragmentForm.Destroy;
begin
  FFiles.Free;
  FUnused.Free;
  FNodePaths.Free;
  FDoc.Free;
  inherited;
end;

class procedure TFragmentForm.Execute(AOwner: TComponent; Session: TGuiSession; Target: Integer; const InitialFile: string);
var
  Form: TFragmentForm;
begin
  Form := TFragmentForm.CreateFor(AOwner, Session, Target, InitialFile);
  try
    Form.ShowModal;
  finally
    Form.Free;
  end;
end;

{$IFDEF DEBUG}
class procedure TFragmentForm.DebugShot(AOwner: TComponent; Session: TGuiSession; Target: Integer;
  const NodePath, FileName: string);
var
  Form: TFragmentForm;
  Bitmap: TBitmap;
  Png: TPngImage;
  Node: TTreeNode;
begin
  Form := TFragmentForm.CreateFor(AOwner, Session, Target, '');
  try
    Form.Show;
    if NodePath <> '' then
    begin
      Node := Form.FindNode(NodePath);
      if Node <> nil then
        Form.FTree.Selected := Node;
    end;
    Form.CheckFileClick(nil);
    Application.ProcessMessages;
    // GetFormImage ne dessine pas le texte des listes deroulantes editables : valeurs ecrites dans les messages
    Form.FMessages.Lines.Add(Format('[debug] Type=%s Format=%s Reference=%s', [Form.FKindCombo.Text,
      Form.FFormatCombo.Text, Form.FRefCombo.Text]));
    Application.ProcessMessages;
    Bitmap := Form.GetFormImage;
    Png := TPngImage.Create;
    try
      Png.Assign(Bitmap);
      Png.SaveToFile(FileName);
    finally
      Png.Free;
      Bitmap.Free;
    end;
    Form.FDoc.MarkSaved; // aucune question a la fermeture
    Form.Close;
  finally
    Form.Free;
  end;
end;
{$ENDIF}

function TFragmentForm.AddButton(Parent: TWinControl; const Caption: string; X, Y, W: Integer;
  Handler: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := Parent;
  Result.SetBounds(X, Y, W, ButtonH);
  Result.Caption := Caption;
  Result.OnClick := Handler;
end;

function TFragmentForm.AddCaption(Parent: TWinControl; const Caption: string; Y: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Parent;
  Result.SetBounds(Gap, Y + 4, LabelW, 15);
  Result.Caption := Caption;
end;

procedure TFragmentForm.BuildControls;
var
  Tab: TTabSheet;
  Bar: TPanel;
  Lbl: TLabel;
  Y: Integer;
  Kind: TSchemaKind;
begin
  FOpenDialog := TOpenDialog.Create(Self);
  FOpenDialog.Filter := 'Response fragment (*.json)|*.json|All files (*.*)|*.*';
  FSaveDialog := TSaveDialog.Create(Self);
  FSaveDialog.Filter := FOpenDialog.Filter;
  FSaveDialog.DefaultExt := 'json';
  FSaveDialog.Options := FSaveDialog.Options + [ofOverwritePrompt];

  // haut : fichier, cible, commandes
  FPanelTop := TPanel.Create(Self);
  FPanelTop.Parent := Self;
  FPanelTop.Align := alTop;
  FPanelTop.Height := ButtonH + 2 * Gap;
  FPanelTop.BevelOuter := bvNone;
  FPanelTop.ShowCaption := False;
  Lbl := TLabel.Create(Self);
  Lbl.Parent := FPanelTop;
  Lbl.SetBounds(Gap, Gap + 5, 30, 15);
  Lbl.Caption := 'File:';
  FFileCombo := TComboBox.Create(Self);
  FFileCombo.Parent := FPanelTop;
  FFileCombo.Style := csDropDownList;
  FFileCombo.SetBounds(44, Gap + 2, 300, 23);
  FFileCombo.OnChange := FileComboChange;
  FNewFile := AddButton(FPanelTop, 'New...', 352, Gap, 76, NewFileClick);
  FOpenFile := AddButton(FPanelTop, 'Open...', 432, Gap, 76, OpenFileClick);
  FSaveFile := AddButton(FPanelTop, 'Save', 512, Gap, 76, SaveFileClick);
  FSaveFile.Hint := 'Save the fragment file (Ctrl+S)';
  FSaveFile.ShowHint := True;
  FCheckFile := AddButton(FPanelTop, 'Check', 592, Gap, 76, CheckFileClick);
  FCheckFile.Hint := 'References, names shared with another fragment, unused schemas (F6)';
  FCheckFile.ShowHint := True;
  FTargetLabel := TLabel.Create(Self);
  FTargetLabel.Parent := FPanelTop;
  FTargetLabel.SetBounds(680, Gap + 5, 220, 15);
  FTargetLabel.Font.Color := ColMuted;
  FClose := AddButton(FPanelTop, 'Close', 908, Gap, 84, CloseClick);
  FClose.Anchors := [akTop, akRight];
  FClose.Cancel := True;

  // bas : messages et JSON du fichier
  FBottom := TPageControl.Create(Self);
  FBottom.Parent := Self;
  FBottom.Align := alBottom;
  FBottom.Height := 150;
  Tab := TTabSheet.Create(Self);
  Tab.PageControl := FBottom;
  Tab.Caption := 'Messages';
  FMessages := TMemo.Create(Self);
  FMessages.Parent := Tab;
  FMessages.Align := alClient;
  FMessages.ReadOnly := True;
  FMessages.ScrollBars := ssVertical;
  Tab := TTabSheet.Create(Self);
  Tab.PageControl := FBottom;
  Tab.Caption := 'JSON (file)';
  FWholeJson := TMemo.Create(Self);
  FWholeJson.Parent := Tab;
  FWholeJson.Align := alClient;
  FWholeJson.ReadOnly := True;
  FWholeJson.ScrollBars := ssBoth;
  FWholeJson.WordWrap := False;
  FWholeJson.Font.Name := 'Consolas';

  // gauche : arbre des schemas et commandes
  FLeft := TPanel.Create(Self);
  FLeft.Parent := Self;
  FLeft.Align := alLeft;
  FLeft.Width := 400;
  FLeft.BevelOuter := bvNone;
  FLeft.ShowCaption := False;
  Bar := TPanel.Create(Self);
  Bar.Parent := FLeft;
  Bar.Align := alTop;
  Bar.Height := 2 * ButtonH + 3 * 4;
  Bar.BevelOuter := bvNone;
  Bar.ShowCaption := False;
  FAddSchema := AddButton(Bar, 'Add schema...', Gap, 4, 118, AddSchemaClick);
  FImport := AddButton(Bar, 'From swagger...', Gap + 122, 4, 118, ImportClick);
  FImport.Hint := 'Copy a schema of the swagger as a starting point';
  FImport.ShowHint := True;
  FDuplicate := AddButton(Bar, 'Duplicate...', Gap + 244, 4, 118, DuplicateClick);
  FAddProperty := AddButton(Bar, 'Add property...', Gap, 8 + ButtonH, 118, AddPropertyClick);
  FDelete := AddButton(Bar, 'Delete', Gap + 122, 8 + ButtonH, 76, DeleteClick);
  FUp := AddButton(Bar, 'Up', Gap + 202, 8 + ButtonH, 56, UpClick);
  FUp.Hint := 'Move the property up (Ctrl+Up)';
  FUp.ShowHint := True;
  FDown := AddButton(Bar, 'Down', Gap + 262, 8 + ButtonH, 56, DownClick);
  FDown.Hint := 'Move the property down (Ctrl+Down)';
  FDown.ShowHint := True;
  FTree := TTreeView.Create(Self);
  FTree.Parent := FLeft;
  FTree.Align := alClient;
  FTree.AlignWithMargins := True;
  FTree.Margins.SetBounds(Gap, 4, 0, Gap);
  FTree.ReadOnly := True;
  FTree.HideSelection := False;
  FTree.OnChange := TreeChange;
  FTree.OnKeyDown := TreeKeyDown;
  FTree.OnCustomDrawItem := TreeCustomDrawItem;

  FSplitter := TSplitter.Create(Self);
  FSplitter.Parent := Self;
  FSplitter.Align := alLeft;
  FSplitter.Left := FLeft.Width + 1;
  FSplitter.Width := 5;

  // droite : le noeud choisi
  FDetail := TScrollBox.Create(Self);
  FDetail.Parent := Self;
  FDetail.Align := alClient;
  FDetail.BorderStyle := bsNone;
  FNodeTitle := TLabel.Create(Self);
  FNodeTitle.Parent := FDetail;
  FNodeTitle.SetBounds(Gap, Gap, 460, 17);
  FNodeTitle.Font.Style := [fsBold];
  Y := 36;
  AddCaption(FDetail, 'Name', Y);
  FNameEdit := TEdit.Create(Self);
  FNameEdit.Parent := FDetail;
  FNameEdit.SetBounds(LabelW + 16, Y, 300, 23);
  FNameEdit.OnExit := NameCommit;
  FNameEdit.OnKeyPress := NameKeyPress;
  FNameEdit.Hint := 'Name of the schema or of the property (F2)';
  FNameEdit.ShowHint := True;
  Inc(Y, 32);
  AddCaption(FDetail, 'Type', Y);
  FKindCombo := TComboBox.Create(Self);
  FKindCombo.Parent := FDetail;
  FKindCombo.Style := csDropDownList;
  FKindCombo.SetBounds(LabelW + 16, Y, 200, 23);
  for Kind in KindChoices do
    FKindCombo.Items.Add(SchemaKindName(Kind));
  FKindCombo.OnChange := KindChange;
  FKindCombo.Hint := 'Changing the type removes the keys of the former type (properties, items, reference, format)';
  FKindCombo.ShowHint := True;
  Inc(Y, 32);
  AddCaption(FDetail, 'Format', Y);
  FFormatCombo := TComboBox.Create(Self);
  FFormatCombo.Parent := FDetail;
  FFormatCombo.Style := csDropDown;
  FFormatCombo.SetBounds(LabelW + 16, Y, 200, 23);
  FFormatCombo.OnExit := FormatCommit;
  FFormatCombo.OnSelect := FormatCommit;
  Inc(Y, 32);
  AddCaption(FDetail, 'Reference', Y);
  FRefCombo := TComboBox.Create(Self);
  FRefCombo.Parent := FDetail;
  FRefCombo.Style := csDropDown;
  FRefCombo.SetBounds(LabelW + 16, Y, 300, 23);
  FRefCombo.OnExit := RefCommit;
  FRefCombo.OnSelect := RefCommit;
  FRefCombo.Hint := 'Schema of this fragment, or of the swagger';
  FRefCombo.ShowHint := True;
  Inc(Y, 32);
  FRequired := TCheckBox.Create(Self);
  FRequired.Parent := FDetail;
  FRequired.SetBounds(LabelW + 16, Y, 200, 19);
  FRequired.Caption := 'Required';
  FRequired.OnClick := RequiredClick;
  Inc(Y, 30);
  AddCaption(FDetail, 'Description', Y);
  FDescription := TMemo.Create(Self);
  FDescription.Parent := FDetail;
  FDescription.SetBounds(LabelW + 16, Y, 420, 64);
  FDescription.ScrollBars := ssVertical;
  FDescription.OnExit := DescriptionCommit;
  Inc(Y, 72);
  AddCaption(FDetail, 'Other keys', Y);
  FExtraLabel := TLabel.Create(Self);
  FExtraLabel.Parent := FDetail;
  FExtraLabel.AutoSize := False;
  FExtraLabel.WordWrap := True;
  FExtraLabel.SetBounds(LabelW + 16, Y + 4, 420, 32);
  FExtraLabel.Font.Color := ColMuted;
  Inc(Y, 36);
  AddCaption(FDetail, 'Used by', Y);
  FUsageLabel := TLabel.Create(Self);
  FUsageLabel.Parent := FDetail;
  FUsageLabel.AutoSize := False;
  FUsageLabel.WordWrap := True;
  FUsageLabel.SetBounds(LabelW + 16, Y + 4, 420, 48);
  FUsageLabel.Font.Color := ColMuted;
  Inc(Y, 54);
  FAdvanced := AddButton(FDetail, 'Advanced JSON...', LabelW + 16, Y, 140, AdvancedClick);
  FAdvanced.Hint := 'Edit the JSON of this node (keys the form does not show: enum, allOf, minLength...)';
  FAdvanced.ShowHint := True;
  Inc(Y, ButtonH + Gap);
  FJsonPanel := TPanel.Create(Self);
  FJsonPanel.Parent := FDetail;
  FJsonPanel.SetBounds(LabelW + 16, Y, 420, 190);
  FJsonPanel.BevelOuter := bvNone;
  FJsonPanel.ShowCaption := False;
  FJsonPanel.Visible := False;
  FNodeJson := TMemo.Create(Self);
  FNodeJson.Parent := FJsonPanel;
  FNodeJson.SetBounds(0, 0, 420, 154);
  FNodeJson.ScrollBars := ssBoth;
  FNodeJson.WordWrap := False;
  FNodeJson.Font.Name := 'Consolas';
  FApplyJson := AddButton(FJsonPanel, 'Apply JSON', 0, 160, 110, ApplyJsonClick);
end;

{ Fichiers }

procedure TFragmentForm.LoadFileList(const Select: string);
var
  Entry, Full: string;
  Index: Integer;
begin
  FFiles.Clear;
  FFileCombo.Items.BeginUpdate;
  try
    FFileCombo.Items.Clear;
    for Entry in FSession.FragmentFiles(FTarget) do
    begin
      Full := FSession.ResolveFile(Entry);
      if FFiles.IndexOf(Full) >= 0 then
        Continue;
      FFiles.Add(Full);
      if TFile.Exists(Full) then
        FFileCombo.Items.Add(Entry)
      else
        FFileCombo.Items.Add(Entry + '  (missing)');
    end;
    // fichier ouvert hors de la cible : ajoute a la liste
    if (Select <> '') and (FFiles.IndexOf(Select) < 0) then
    begin
      FFiles.Add(Select);
      FFileCombo.Items.Add(FSession.RelativeFile(Select) + '  (not in this target)');
    end;
  finally
    FFileCombo.Items.EndUpdate;
  end;
  Index := FFiles.IndexOf(Select);
  FUpdating := True;
  try
    FFileCombo.ItemIndex := Index;
  finally
    FUpdating := False;
  end;
  if Index >= 0 then
    OpenFragment(Select)
  else
  begin
    FFile := '';
    FDoc.NewDocument;
    FDoc.MarkSaved;
    RefreshTree('');
    if FFileCombo.Items.Count = 0 then
      ShowLines(['This target has no response fragment file: click New... to create one, or Open... to edit an existing file.']);
  end;
end;

procedure TFragmentForm.OpenFragment(const FullPath: string);
begin
  FFile := FullPath;
  if not TFile.Exists(FullPath) then
  begin
    if MessageDlg(Format('"%s" does not exist. Create it now?', [FullPath]), mtConfirmation, [mbYes, mbNo], 0) = mrYes then
    begin
      FDoc.NewDocument(FSession.SwaggerOpenApiVersion);
      if not SaveCurrent then
        FFile := '';
      LoadFileList(FullPath);
      Exit;
    end;
    FFile := '';
    FDoc.NewDocument;
    FDoc.MarkSaved;
    RefreshTree('');
    ShowLines([Format('"%s" does not exist.', [FullPath])]);
    Exit;
  end;
  try
    FSession.LoadFragment(FullPath, FDoc);
  except
    on E: EGeneratorError do
    begin
      FFile := '';
      FDoc.NewDocument;
      FDoc.MarkSaved;
      RefreshTree('');
      ShowLines([Format('error %s: %s', [E.Code, E.Message])]);
      Exit;
    end;
  end;
  RefreshTree('');
  CheckFileClick(nil);
end;

function TFragmentForm.SaveCurrent: Boolean;
begin
  Result := False;
  if FFile = '' then
    Exit;
  try
    FSession.SaveFragment(FFile, FDoc);
    Result := True;
  except
    on E: EGeneratorError do
      ShowLines([Format('error %s: %s', [E.Code, E.Message])]);
  end;
  RefreshState;
end;

/// <summary>Propose d'enregistrer un document modifie ; False si l'utilisateur annule.</summary>
function TFragmentForm.ConfirmSave: Boolean;
begin
  Result := True;
  if (FFile = '') or not FDoc.Dirty then
    Exit;
  case MessageDlg(Format('Save the changes of "%s"?', [TPath.GetFileName(FFile)]), mtConfirmation,
    [mbYes, mbNo, mbCancel], 0) of
    mrYes: Result := SaveCurrent;
    mrNo: Result := True;
  else
    Result := False;
  end;
end;

procedure TFragmentForm.FileComboChange(Sender: TObject);
var
  Index: Integer;
begin
  if FUpdating then
    Exit;
  Index := FFileCombo.ItemIndex;
  if (Index < 0) or (Index >= FFiles.Count) or SameText(FFiles[Index], FFile) then
    Exit;
  if not ConfirmSave then
  begin
    FUpdating := True;
    try
      FFileCombo.ItemIndex := FFiles.IndexOf(FFile);
    finally
      FUpdating := False;
    end;
    Exit;
  end;
  OpenFragment(FFiles[Index]);
end;

procedure TFragmentForm.NewFileClick(Sender: TObject);
var
  Name: string;
begin
  if not ConfirmSave then
    Exit;
  FSaveDialog.InitialDir := TPath.GetDirectoryName(FSession.FileName);
  FSaveDialog.FileName := FSession.TargetName(FTarget) + '-responses.json';
  if not FSaveDialog.Execute(Handle) then
    Exit;
  Name := TPath.GetFullPath(FSaveDialog.FileName);
  FFile := Name;
  FDoc.NewDocument(FSession.SwaggerOpenApiVersion);
  if not SaveCurrent then
    Exit;
  if FSession.AddFragmentToTarget(FTarget, Name) then
    ShowLines([Format('"%s" created and added to responseFragments of %s (the settings are not saved yet).',
      [FSession.RelativeFile(Name), FSession.TargetName(FTarget)])]);
  LoadFileList(Name);
end;

procedure TFragmentForm.OpenFileClick(Sender: TObject);
begin
  if not ConfirmSave then
    Exit;
  FOpenDialog.InitialDir := TPath.GetDirectoryName(FSession.FileName);
  if FOpenDialog.Execute(Handle) then
    LoadFileList(TPath.GetFullPath(FOpenDialog.FileName));
end;

procedure TFragmentForm.SaveFileClick(Sender: TObject);
begin
  if SaveCurrent then
    ShowLines([Format('"%s" saved.', [TPath.GetFileName(FFile)])]);
end;

procedure TFragmentForm.CheckFileClick(Sender: TObject);
var
  Messages: TArray<TLogMessage>;
  Lines: TArray<string>;
  I: Integer;
begin
  if FFile = '' then
    Exit;
  Messages := FSession.CheckFragment(FFile, FDoc);
  SetLength(Lines, Length(Messages));
  for I := 0 to High(Messages) do
    Lines[I] := MessageText(Messages[I]);
  if Length(Lines) = 0 then
    Lines := ['No problem found.'];
  ShowLines(Lines);
end;

procedure TFragmentForm.CloseClick(Sender: TObject);
begin
  Close;
end;

procedure TFragmentForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  // applique le champ en cours (Echap ferme sans deplacer le focus)
  if (ActiveControl <> nil) and (ActiveControl <> FTree) and FTree.CanFocus then
    FTree.SetFocus;
  CanClose := ConfirmSave;
end;

procedure TFragmentForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = Ord('S')) and (Shift = [ssCtrl]) then
  begin
    if (ActiveControl <> FTree) and FTree.CanFocus then
      FTree.SetFocus; // applique le champ en cours
    SaveFileClick(nil);
    Key := 0;
  end
  else if (Key = VK_F6) and (Shift = []) then
  begin
    CheckFileClick(nil);
    Key := 0;
  end;
end;

{ Arbre }

function TFragmentForm.PathOf(Node: TTreeNode): string;
begin
  if (Node = nil) or (Integer(Node.Data) < 0) or (Integer(Node.Data) >= FNodePaths.Count) then
    Result := ''
  else
    Result := FNodePaths[Integer(Node.Data)];
end;

function TFragmentForm.FindNode(const Path: string): TTreeNode;
var
  I: Integer;
begin
  for I := 0 to FTree.Items.Count - 1 do
    if PathOf(FTree.Items[I]) = Path then
      Exit(FTree.Items[I]);
  Result := nil;
end;

function TFragmentForm.NodeCaption(const Path: string): string;
var
  Info: TFragmentNode;
begin
  Info := FDoc.NodeInfo(Path);
  case Info.Role of
    nrItems: Result := '[items]';
    nrValues: Result := '{values}';
  else
    Result := Info.Name;
  end;
  Result := Result + ' : ' + FDoc.KindText(Path);
  if Info.Required then
    Result := Result + '  (required)';
end;

procedure TFragmentForm.AddNodes(Parent: TTreeNode; const Path: string);
var
  Child: string;
  Node: TTreeNode;
begin
  for Child in FDoc.Children(Path) do
  begin
    Node := FTree.Items.AddChild(Parent, NodeCaption(Child));
    Node.Data := Pointer(FNodePaths.Add(Child));
    AddNodes(Node, Child);
  end;
end;

procedure TFragmentForm.RefreshTree(const Select: string);
var
  Expanded: TStringList;
  I: Integer;
  Node: TTreeNode;
  First: Boolean;
  Name, Path: string;
begin
  First := FTree.Items.Count = 0;
  Expanded := TStringList.Create;
  FUpdating := True;
  try
    for I := 0 to FTree.Items.Count - 1 do
      if FTree.Items[I].Expanded then
        Expanded.Add(PathOf(FTree.Items[I]));
    FUnused.Clear;
    if FFile <> '' then
      for Name in FDoc.SchemaNames do
        if (Length(FSession.SchemaUsage(FFile, Name)) = 0) and (Length(FDoc.RefsTo(Name)) = 0) then
          FUnused.Add(Name);
    FTree.Items.BeginUpdate;
    try
      FTree.Items.Clear;
      FNodePaths.Clear;
      AddNodes(nil, '');
      for I := 0 to FTree.Items.Count - 1 do
      begin
        Path := PathOf(FTree.Items[I]);
        if (First and (FTree.Items[I].Level = 0)) or (Expanded.IndexOf(Path) >= 0) then
          FTree.Items[I].Expanded := True;
      end;
    finally
      FTree.Items.EndUpdate;
    end;
    Path := Select;
    Node := nil;
    while (Node = nil) and (Path <> '') do
    begin
      Node := FindNode(Path);
      if Node = nil then
        Path := FDoc.ParentPath(Path);
    end;
    if (Node = nil) and (FTree.Items.Count > 0) and (Select = '') then
      Node := FTree.Items[0];
    if Node <> nil then
    begin
      Node.MakeVisible;
      FTree.Selected := Node;
    end;
  finally
    FUpdating := False;
    Expanded.Free;
  end;
  ShowNode;
  FWholeJson.Text := FDoc.Text.Replace(#10, sLineBreak);
  RefreshState;
end;

procedure TFragmentForm.TreeCustomDrawItem(Sender: TCustomTreeView; Node: TTreeNode; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  // schema inutilise (aucun endpoint, aucun schemaReplacements, aucun autre schema) : en gris
  if (Node.Level = 0) and not (cdsSelected in State) and FUnused.Contains(FDoc.NodeInfo(PathOf(Node)).Name) then
    Sender.Canvas.Font.Color := ColMuted;
  DefaultDraw := True;
end;

procedure TFragmentForm.TreeChange(Sender: TObject; Node: TTreeNode);
begin
  if not FUpdating then
    ShowNode;
end;

procedure TFragmentForm.TreeKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = VK_F2) and FNameEdit.Enabled then
  begin
    FNameEdit.SetFocus;
    FNameEdit.SelectAll;
    Key := 0;
  end
  else if (Key = VK_DELETE) and (Shift = []) then
  begin
    DeleteClick(nil);
    Key := 0;
  end
  else if (Key = VK_UP) and (Shift = [ssCtrl]) then
  begin
    UpClick(nil);
    Key := 0;
  end
  else if (Key = VK_DOWN) and (Shift = [ssCtrl]) then
  begin
    DownClick(nil);
    Key := 0;
  end;
end;

{ Panneau du noeud }

function TFragmentForm.RefTargets: TArray<string>;
var
  List: TList<string>;
  Name: string;
begin
  List := TList<string>.Create;
  try
    for Name in FDoc.SchemaNames do
      List.Add(Name);
    for Name in FSession.SchemaNames do
      if not List.Contains(Name) then
        List.Add(Name);
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

procedure TFragmentForm.ShowNode;
var
  Info: TFragmentNode;
  Usage: TArray<string>;
  Name: string;
  Has, Named: Boolean;
  I: Integer;
begin
  FUpdating := True;
  try
    FCurrent := PathOf(FTree.Selected);
    Has := (FCurrent <> '') and FDoc.Exists(FCurrent);
    if Has then
      Info := FDoc.NodeInfo(FCurrent)
    else
      Info := Default(TFragmentNode);
    Named := Has and (Info.Role in [nrSchema, nrProperty]);
    if Has then
      FNodeTitle.Caption := FDoc.DisplayPath(FCurrent)
    else if FFile = '' then
      FNodeTitle.Caption := 'No fragment file open'
    else
      FNodeTitle.Caption := 'Select a schema, or click Add schema';

    FNameEdit.Enabled := Named;
    if Named then
      FNameEdit.Text := Info.Name
    else
      FNameEdit.Text := '';

    FKindCombo.Enabled := Has;
    // un schema de genre "other" (composition, sans type) : choix supplementaire, en fin de liste
    while FKindCombo.Items.Count > Length(KindChoices) do
      FKindCombo.Items.Delete(FKindCombo.Items.Count - 1);
    FKindCombo.ItemIndex := -1;
    if Has then
    begin
      if Info.Kind = skOther then
      begin
        FKindCombo.Items.Add('other (' + FDoc.KindText(FCurrent) + ', advanced JSON)');
        FKindCombo.ItemIndex := FKindCombo.Items.Count - 1;
      end
      else
        for I := 0 to High(KindChoices) do
          if KindChoices[I] = Info.Kind then
            FKindCombo.ItemIndex := I;
    end;

    FFormatCombo.Items.Clear;
    for Name in FormatsFor(Info.Kind) do
      FFormatCombo.Items.Add(Name);
    FFormatCombo.Enabled := Has and (Length(FormatsFor(Info.Kind)) > 0);
    FFormatCombo.Text := Info.Format;

    FRefCombo.Items.Clear;
    if Has and (Info.Kind = skReference) then
      for Name in RefTargets do
        FRefCombo.Items.Add(Name);
    FRefCombo.Enabled := Has and (Info.Kind = skReference);
    FRefCombo.Text := Info.Ref;

    FRequired.Enabled := Has and (Info.Role = nrProperty);
    FRequired.Checked := Info.Required;
    FDescription.Enabled := Has;
    FDescription.Text := Info.Description.Replace(#13#10, #10).Replace(#10, sLineBreak);

    if Length(Info.ExtraKeys) > 0 then
      FExtraLabel.Caption := string.Join(', ', Info.ExtraKeys) + '  (kept as is; Advanced JSON to change them)'
    else
      FExtraLabel.Caption := '-';
    FUsageLabel.Font.Color := ColMuted;
    if Has and (Info.Role = nrSchema) and (FFile <> '') then
    begin
      Usage := FSession.SchemaUsage(FFile, Info.Name);
      for Name in FDoc.RefsTo(Info.Name) do
        Usage := Usage + ['schema ' + FDoc.DisplayPath(Name)];
      if Length(Usage) > 0 then
        FUsageLabel.Caption := string.Join(sLineBreak, Usage)
      else
      begin
        FUsageLabel.Caption := 'Nothing: name it in the Response schema of an endpoint, or in Replaced schemas.';
        FUsageLabel.Font.Color := ColError;
      end;
    end
    else
      FUsageLabel.Caption := '-';

    FAdvanced.Enabled := Has;
    if FJsonPanel.Visible then
      FNodeJson.Text := FDoc.NodeJson(FCurrent).Replace(#10, sLineBreak);

    FDuplicate.Enabled := Has and (Info.Role = nrSchema);
    FDelete.Enabled := Named;
    FUp.Enabled := Has and (Info.Role = nrProperty);
    FDown.Enabled := FUp.Enabled;
    FAddProperty.Enabled := Has and (ObjectFor(FCurrent) <> '');
    FAddSchema.Enabled := FFile <> '';
    FImport.Enabled := (FFile <> '') and (Length(FSession.SchemaNames) > 0);
  finally
    FUpdating := False;
  end;
end;

procedure TFragmentForm.RefreshState;
var
  Title: string;
begin
  Title := 'Response fragments';
  if FFile <> '' then
  begin
    Title := Title + ' - ' + FFile;
    if FDoc.Dirty then
      Title := Title + ' *';
  end;
  Caption := Title;
  FTargetLabel.Caption := 'Target: ' + FSession.TargetName(FTarget);
  FSaveFile.Enabled := (FFile <> '') and FDoc.Dirty;
  FCheckFile.Enabled := FFile <> '';
end;

procedure TFragmentForm.ShowLines(const Lines: TArray<string>);
begin
  FMessages.Text := string.Join(sLineBreak, Lines);
  FBottom.ActivePageIndex := 0;
end;

/// <summary>Apres une modification : message d'erreur, ou rafraichissement de l'arbre et du panneau.</summary>
procedure TFragmentForm.ShowResult(Ok: Boolean; const Msg: string);
begin
  if (not Ok) and (Msg <> '') then
    ShowLines([Msg]);
end;

procedure TFragmentForm.RefreshAfterChange(const Select: string);
begin
  RefreshTree(Select);
end;

/// <summary>L'objet qui recoit une nouvelle propriete : le noeud s'il est un objet, sinon son premier parent objet.</summary>
function TFragmentForm.ObjectFor(const Path: string): string;
begin
  Result := Path;
  while (Result <> '') and (FDoc.NodeInfo(Result).Kind <> skObject) do
    Result := FDoc.ParentPath(Result);
end;

{ Commandes de l'arbre }

procedure TFragmentForm.AddSchemaClick(Sender: TObject);
var
  Name, Path, Msg: string;
  Ok: Boolean;
begin
  Name := '';
  if (FFile = '') or not InputQuery('Add schema', 'Name of the new schema:', Name) then
    Exit;
  Ok := FDoc.AddSchema(Name, Path, Msg);
  ShowResult(Ok, Msg);
  if Ok then
    RefreshAfterChange(Path);
end;

procedure TFragmentForm.ImportClick(Sender: TObject);
var
  Picker: TSchemaPicker;
  Source: TJSONObject;
  Name, Target, Path, Msg: string;
  Ok: Boolean;
begin
  if FFile = '' then
    Exit;
  Picker := TSchemaPicker.CreatePicker(Self, FSession.SchemaNames);
  try
    if Picker.ShowModal <> mrOk then
      Exit;
    Name := Picker.Selected;
  finally
    Picker.Free;
  end;
  if Name = '' then
    Exit;
  Target := Name;
  if FDoc.Exists(JoinFragmentPath([Target])) and
    not InputQuery('Import from the swagger', Format('"%s" is already in the fragment. Name of the copy:', [Name]), Target) then
    Exit;
  Source := FSession.SwaggerSchemaJson(Name);
  if Source = nil then
  begin
    ShowLines([Format('error E-SWAGGER-ILLISIBLE: the schema "%s" cannot be read from the swagger', [Name])]);
    Exit;
  end;
  try
    Ok := FDoc.ImportSchema(Target, Source, Path, Msg);
  finally
    Source.Free;
  end;
  ShowResult(Ok, Msg);
  if Ok then
  begin
    RefreshAfterChange(Path);
    if Target = Name then
      ShowLines([Format('"%s" copied from the swagger. With the same name it can replace the swagger schema ' +
        '(Replaced schemas) or be named in the Response schema of an endpoint.', [Name])]);
  end;
end;

procedure TFragmentForm.DuplicateClick(Sender: TObject);
var
  Info: TFragmentNode;
  Name, Path, Msg: string;
  Ok: Boolean;
begin
  Info := FDoc.NodeInfo(FCurrent);
  if Info.Role <> nrSchema then
    Exit;
  Name := Info.Name + 'Copy';
  if not InputQuery('Duplicate', Format('Name of the copy of "%s":', [Info.Name]), Name) then
    Exit;
  Ok := FDoc.DuplicateSchema(Info.Name, Name, Path, Msg);
  ShowResult(Ok, Msg);
  if Ok then
    RefreshAfterChange(Path);
end;

procedure TFragmentForm.AddPropertyClick(Sender: TObject);
var
  Owner, Name, Path, Msg: string;
  Ok: Boolean;
begin
  Owner := ObjectFor(FCurrent);
  if Owner = '' then
  begin
    ShowLines(['Select an object schema (or one of its properties) to add a property.']);
    Exit;
  end;
  Name := '';
  if not InputQuery('Add property', Format('Name of the new property of "%s" (JSON name):', [FDoc.DisplayPath(Owner)]), Name) then
    Exit;
  Ok := FDoc.AddProperty(Owner, Name, Path, Msg);
  ShowResult(Ok, Msg);
  if Ok then
  begin
    RefreshAfterChange(Path);
    if FKindCombo.CanFocus then
      FKindCombo.SetFocus;
  end;
end;

procedure TFragmentForm.DeleteClick(Sender: TObject);
var
  Info: TFragmentNode;
  Msg: string;
  Ok: Boolean;
  Parent: string;
begin
  if (FCurrent = '') or not FDoc.Exists(FCurrent) then
    Exit;
  Info := FDoc.NodeInfo(FCurrent);
  if not (Info.Role in [nrSchema, nrProperty]) then
    Exit;
  if MessageDlg(Format('Delete "%s"?', [FDoc.DisplayPath(FCurrent)]), mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  Parent := FDoc.ParentPath(FCurrent);
  Ok := FDoc.DeleteNode(FCurrent, Msg);
  ShowResult(Ok, Msg);
  if Ok then
    RefreshAfterChange(Parent);
end;

procedure TFragmentForm.UpClick(Sender: TObject);
var
  Msg: string;
begin
  if FDoc.MoveProperty(FCurrent, -1, Msg) then
    RefreshAfterChange(FCurrent)
  else
    ShowResult(False, Msg);
end;

procedure TFragmentForm.DownClick(Sender: TObject);
var
  Msg: string;
begin
  if FDoc.MoveProperty(FCurrent, 1, Msg) then
    RefreshAfterChange(FCurrent)
  else
    ShowResult(False, Msg);
end;

{ Champs du noeud }

procedure TFragmentForm.NameCommit(Sender: TObject);
var
  Info: TFragmentNode;
  NewName, Path, Msg: string;
  Notes: TArray<string>;
  Count: Integer;
  Ok: Boolean;
begin
  if FUpdating or (FCurrent = '') or not FDoc.Exists(FCurrent) then
    Exit;
  Info := FDoc.NodeInfo(FCurrent);
  NewName := Trim(FNameEdit.Text);
  if (NewName = Info.Name) or not (Info.Role in [nrSchema, nrProperty]) then
    Exit;
  if (Info.Role = nrSchema) and FSession.IsReplacement(FFile, Info.Name) and
    (MessageDlg(Format('"%s" is in Replaced schemas: renamed, it no longer replaces the swagger schema "%s". Rename it?',
      [Info.Name, Info.Name]), mtWarning, [mbYes, mbNo], 0) <> mrYes) then
  begin
    FNameEdit.Text := Info.Name;
    Exit;
  end;
  Ok := FDoc.RenameNode(FCurrent, NewName, Path, Msg);
  if not Ok then
  begin
    ShowResult(False, Msg);
    FNameEdit.Text := Info.Name;
    Exit;
  end;
  if Info.Role = nrSchema then
  begin
    Count := FSession.RenameSchemaRefs(FFile, Info.Name, Trim(NewName), Notes);
    if Count > 0 then
      Notes := [Format('%d response schema(s) of the settings now name "%s" (the settings are not saved yet).',
        [Count, Trim(NewName)])] + Notes;
    if Length(Notes) > 0 then
      ShowLines(Notes);
  end;
  RefreshAfterChange(Path);
end;

procedure TFragmentForm.NameKeyPress(Sender: TObject; var Key: Char);
begin
  if Key = #13 then
  begin
    NameCommit(Sender);
    Key := #0;
  end;
end;

procedure TFragmentForm.KindChange(Sender: TObject);
var
  Kind: TSchemaKind;
  Ref, Msg: string;
  Targets: TArray<string>;
  Ok: Boolean;
begin
  if FUpdating or (FCurrent = '') or (FKindCombo.ItemIndex < 0) or (FKindCombo.ItemIndex > High(KindChoices)) then
    Exit;
  Kind := KindChoices[FKindCombo.ItemIndex];
  Ref := '';
  if Kind = skReference then
  begin
    Targets := RefTargets;
    if Length(Targets) = 0 then
    begin
      ShowLines(['There is no schema to reference: add one to the fragment first.']);
      ShowNode;
      Exit;
    end;
    Ref := Targets[0];
  end;
  Ok := FDoc.SetKind(FCurrent, Kind, Ref, Msg);
  ShowResult(Ok, Msg);
  RefreshAfterChange(FCurrent);
  if Ok and (Kind = skReference) and FRefCombo.CanFocus then
    FRefCombo.SetFocus;
end;

procedure TFragmentForm.FormatCommit(Sender: TObject);
var
  Msg: string;
  Ok: Boolean;
begin
  if FUpdating or (FCurrent = '') or (Trim(FFormatCombo.Text) = FDoc.NodeInfo(FCurrent).Format) then
    Exit;
  Ok := FDoc.SetFormat(FCurrent, FFormatCombo.Text, Msg);
  ShowResult(Ok, Msg);
  RefreshAfterChange(FCurrent);
end;

procedure TFragmentForm.RefCommit(Sender: TObject);
var
  Msg: string;
  Ok: Boolean;
begin
  if FUpdating or (FCurrent = '') or (Trim(FRefCombo.Text) = '') or (Trim(FRefCombo.Text) = FDoc.NodeInfo(FCurrent).Ref) then
    Exit;
  Ok := FDoc.SetRef(FCurrent, FRefCombo.Text, Msg);
  ShowResult(Ok, Msg);
  RefreshAfterChange(FCurrent);
end;

procedure TFragmentForm.RequiredClick(Sender: TObject);
var
  Msg: string;
  Ok: Boolean;
begin
  if FUpdating or (FCurrent = '') then
    Exit;
  Ok := FDoc.SetRequired(FCurrent, FRequired.Checked, Msg);
  ShowResult(Ok, Msg);
  RefreshAfterChange(FCurrent);
end;

procedure TFragmentForm.DescriptionCommit(Sender: TObject);
var
  Msg, Value: string;
  Ok: Boolean;
begin
  if FUpdating or (FCurrent = '') then
    Exit;
  Value := string(FDescription.Text).Replace(#13#10, #10);
  if Value = FDoc.NodeInfo(FCurrent).Description then
    Exit;
  Ok := FDoc.SetDescription(FCurrent, Value, Msg);
  ShowResult(Ok, Msg);
  RefreshAfterChange(FCurrent);
end;

procedure TFragmentForm.AdvancedClick(Sender: TObject);
begin
  FJsonPanel.Visible := not FJsonPanel.Visible;
  if FJsonPanel.Visible then
  begin
    FNodeJson.Text := FDoc.NodeJson(FCurrent).Replace(#10, sLineBreak);
    FAdvanced.Caption := 'Hide JSON';
  end
  else
    FAdvanced.Caption := 'Advanced JSON...';
end;

procedure TFragmentForm.ApplyJsonClick(Sender: TObject);
var
  Msg: string;
  Ok: Boolean;
begin
  if FCurrent = '' then
    Exit;
  Ok := FDoc.SetNodeJson(FCurrent, FNodeJson.Text, Msg);
  ShowResult(Ok, Msg);
  if Ok then
    RefreshAfterChange(FCurrent);
end;

end.
