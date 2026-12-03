unit OpenApiGui.MainForm;

(* Fenetre de OpenApiDelphiGenGui (decision D35, premiere version) : charger un parametrage et son swagger,
  cocher les endpoints, signaler ceux qui sont coches mais absents du swagger, enregistrer, verifier,
  generer. Un onglet JSON permet d'editer le reste du fichier en texte brut (valide a l'application).

  La fiche est construite en code (pas de .dfm) et ne contient aucune logique : tout l'etat est dans
  OpenApiGui.Session. Textes de l'interface en anglais, comme les messages du generateur (D36). *)

interface

uses
  System.SysUtils, System.Classes, System.UITypes,
  Vcl.Graphics, Vcl.Forms, Vcl.Controls, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Dialogs,
  OpenApiGen.Project,
  OpenApiGui.Session;

type
  TMainForm = class(TForm)
  strict private
    FSession: TGuiSession;
    FUpdating: Boolean;
    FPanelTop: TPanel;
    FOpen, FSave, FCheck, FGenerate: TButton;
    FTargetLabel: TLabel;
    FTargets: TComboBox;
    FMessages: TMemo;
    FSplitter: TSplitter;
    FPages: TPageControl;
    FTabEndpoints, FTabJson: TTabSheet;
    FFilterPanel: TPanel;
    FFilterLabel: TLabel;
    FFilter: TEdit;
    FSummary: TLabel;
    FList: TListView;
    FJson: TMemo;
    FJsonPanel: TPanel;
    FApplyJson: TButton;
    FOpenDialog: TOpenDialog;
    function AddButton(const Caption: string; Left: Integer; Handler: TNotifyEvent): TButton;
    procedure BuildControls;
    procedure OpenClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure CheckClick(Sender: TObject);
    procedure GenerateClick(Sender: TObject);
    procedure ApplyJsonClick(Sender: TObject);
    procedure TargetChange(Sender: TObject);
    procedure FilterChange(Sender: TObject);
    procedure ItemChecked(Sender: TObject; Item: TListItem);
    procedure ListCustomDraw(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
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
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure OpenFile(const FileName: string);
  end;

var
  MainForm: TMainForm;

implementation

uses
  OpenApiGen.Logging;

const
  AppTitle = 'OpenApiDelphiGenGui';

{ TMainForm }

constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  FSession := TGuiSession.Create;
  Caption := AppTitle;
  Position := poScreenCenter;
  Width := 1000;
  Height := 720;
  OnCloseQuery := FormCloseQuery;
  BuildControls;
  RefreshAll;
end;

destructor TMainForm.Destroy;
begin
  FSession.Free;
  inherited;
end;

function TMainForm.AddButton(const Caption: string; Left: Integer; Handler: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := FPanelTop;
  Result.SetBounds(Left, 8, 90, 25);
  Result.Caption := Caption;
  Result.OnClick := Handler;
end;

procedure TMainForm.BuildControls;
var
  Column: TListColumn;
begin
  FOpenDialog := TOpenDialog.Create(Self);
  FOpenDialog.Filter := 'Settings (*.json)|*.json|All files (*.*)|*.*';
  FOpenDialog.Title := 'Open a settings file';

  FPanelTop := TPanel.Create(Self);
  FPanelTop.Parent := Self;
  FPanelTop.Align := alTop;
  FPanelTop.Height := 41;
  FPanelTop.BevelOuter := bvNone;
  FPanelTop.ParentBackground := False;

  FOpen := AddButton('Open...', 8, OpenClick);
  FSave := AddButton('Save', 104, SaveClick);
  FCheck := AddButton('Verify', 218, CheckClick);
  FGenerate := AddButton('Generate', 314, GenerateClick);
  FTargetLabel := TLabel.Create(Self);
  FTargetLabel.Parent := FPanelTop;
  FTargetLabel.SetBounds(440, 13, 40, 15);
  FTargetLabel.Caption := 'Target:';
  FTargets := TComboBox.Create(Self);
  FTargets.Parent := FPanelTop;
  FTargets.SetBounds(486, 9, 240, 23);
  FTargets.Style := csDropDownList;
  FTargets.OnChange := TargetChange;

  FMessages := TMemo.Create(Self);
  FMessages.Parent := Self;
  FMessages.Align := alBottom;
  FMessages.Height := 170;
  FMessages.ReadOnly := True;
  FMessages.ScrollBars := ssBoth;
  FMessages.WordWrap := False;

  FSplitter := TSplitter.Create(Self);
  FSplitter.Parent := Self;
  FSplitter.Align := alBottom;
  FSplitter.Top := FMessages.Top - 1;
  FSplitter.Height := 5;

  FPages := TPageControl.Create(Self);
  FPages.Parent := Self;
  FPages.Align := alClient;

  FTabEndpoints := TTabSheet.Create(Self);
  FTabEndpoints.PageControl := FPages;
  FTabEndpoints.Caption := 'Endpoints';
  FTabJson := TTabSheet.Create(Self);
  FTabJson.PageControl := FPages;
  FTabJson.Caption := 'JSON';

  FFilterPanel := TPanel.Create(Self);
  FFilterPanel.Parent := FTabEndpoints;
  FFilterPanel.Align := alTop;
  FFilterPanel.Height := 34;
  FFilterPanel.BevelOuter := bvNone;
  FFilterPanel.ParentBackground := False;
  FFilterLabel := TLabel.Create(Self);
  FFilterLabel.Parent := FFilterPanel;
  FFilterLabel.SetBounds(8, 10, 40, 15);
  FFilterLabel.Caption := 'Filter:';
  FFilter := TEdit.Create(Self);
  FFilter.Parent := FFilterPanel;
  FFilter.SetBounds(54, 6, 300, 23);
  FFilter.OnChange := FilterChange;

  FSummary := TLabel.Create(Self);
  FSummary.Parent := FTabEndpoints;
  FSummary.Align := alBottom;
  FSummary.AlignWithMargins := True;
  FSummary.Caption := '';

  FList := TListView.Create(Self);
  FList.Parent := FTabEndpoints;
  FList.Align := alClient;
  FList.ViewStyle := vsReport;
  FList.Checkboxes := True;
  FList.ReadOnly := True;
  FList.RowSelect := True;
  FList.HideSelection := False;
  Column := FList.Columns.Add;
  Column.Caption := 'Endpoint';
  Column.Width := 360;
  Column := FList.Columns.Add;
  Column.Caption := 'operationId';
  Column.Width := 240;
  Column := FList.Columns.Add;
  Column.Caption := 'Note';
  Column.Width := 280;
  FList.OnItemChecked := ItemChecked;
  FList.OnCustomDrawItem := ListCustomDraw;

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

function TMainForm.CurrentTarget: Integer;
begin
  Result := FTargets.ItemIndex;
end;

procedure TMainForm.ShowMessageText(const Text: string);
begin
  FMessages.Text := Text;
end;

procedure TMainForm.ShowValidation;
var
  Msg: TLogMessage;
begin
  if FSession.Validate(Msg) then
    ShowMessageText('The settings are valid.')
  else
    ShowMessageText(MessageText(Msg));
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

  if (not FSession.Loaded) or (CurrentTarget < 0) then
  begin
    FSummary.Caption := 'Open a settings file to start.';
    FSummary.Font.Color := clWindowText;
    Exit;
  end;
  Missing := Length(FSession.MissingKeys(CurrentTarget));
  if not FSession.SwaggerLoaded then
  begin
    FSummary.Caption := 'The swagger could not be read: ' + FSession.SwaggerFile;
    FSummary.Font.Color := clRed;
  end
  else if Missing > 0 then
  begin
    FSummary.Caption := Format('%d endpoint(s) ticked, %d of them not found in the swagger (in red).',
      [FSession.CheckedCount(CurrentTarget), Missing]);
    FSummary.Font.Color := clRed;
  end
  else
  begin
    FSummary.Caption := Format('%d endpoint(s) ticked.', [FSession.CheckedCount(CurrentTarget)]);
    FSummary.Font.Color := clWindowText;
  end;
end;

procedure TMainForm.RefreshList;
var
  Row: TGuiEndpoint;
  Item: TListItem;
  Filter, Note: string;
  Owner: Integer;
begin
  FUpdating := True;
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    if FSession.Loaded and (CurrentTarget >= 0) then
    begin
      Filter := LowerCase(Trim(FFilter.Text));
      for Row in FSession.Rows(CurrentTarget) do
      begin
        if (Filter <> '') and (Pos(Filter, LowerCase(Row.Key + ' ' + Row.OperationId + ' ' + Row.Summary)) = 0) then
          Continue;
        Item := FList.Items.Add;
        Item.Caption := Row.Key;
        Item.SubItems.Add(Row.OperationId);
        Note := '';
        if Row.Missing then
        begin
          Note := 'not found in the swagger';
          Item.Data := Pointer(1);
        end
        else
        begin
          Owner := FSession.OwnerOf(Row.Key);
          if (Owner >= 0) and (Owner <> CurrentTarget) then
            Note := 'in target ' + FSession.TargetName(Owner);
        end;
        Item.SubItems.Add(Note);
        Item.Checked := FSession.IsChecked(CurrentTarget, Row.Key);
      end;
    end;
  finally
    FList.Items.EndUpdate;
    FUpdating := False;
  end;
  RefreshState;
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
  RefreshAll;
  if FSession.SwaggerLoaded then
    ShowValidation
  else
  begin
    Text := '';
    for Msg in FSession.SwaggerMessages do
      Text := Text + MessageText(Msg) + sLineBreak;
    ShowMessageText(Text);
  end;
end;

procedure TMainForm.OpenFile(const FileName: string);
begin
  LoadFile(FileName);
end;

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
    LoadFile(FOpenDialog.FileName);
end;

procedure TMainForm.SaveClick(Sender: TObject);
begin
  if SaveSettings then
    ShowValidation;
end;

procedure TMainForm.RunProject(Mode: TProjectMode);
var
  Outcome: TProjectResult;
  Missing: TArray<string>;
  Prefix: string;
  Key: string;
begin
  if not EnsureSaved then
    Exit;
  Prefix := '';
  if CurrentTarget >= 0 then
  begin
    Missing := FSession.MissingKeys(CurrentTarget);
    for Key in Missing do
      Prefix := Prefix + 'warning: ticked but not in the swagger: ' + Key + sLineBreak;
  end;
  Screen.Cursor := crHourGlass;
  try
    Outcome := FSession.Run(Mode);
  finally
    Screen.Cursor := crDefault;
  end;
  ShowMessageText(Prefix + ReportText(Outcome));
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
      ShowMessageText(Format('"%s" already belongs to another target (an endpoint belongs to one target only).', [Key]));
  end
  else
    FJson.Text := FSession.Text;
  RefreshState;
end;

procedure TMainForm.ListCustomDraw(Sender: TCustomListView; Item: TListItem; State: TCustomDrawState;
  var DefaultDraw: Boolean);
begin
  if Item.Data <> nil then
    Sender.Canvas.Font.Color := clRed;
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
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
