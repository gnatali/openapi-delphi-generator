unit OpenApiGui.NewForm;

(* Assistant « Nouveau » de OpenApiDelphiGenGui : creer un parametrage depuis un swagger (commande -init). On
  choisit le swagger (fichier ou URL), l'assistant analyse le document et propose le nom du client, la cible, le
  mode, le dossier de sortie et l'emplacement du parametrage ; un resume dit ce qui sera cree (endpoints, services)
  ou pourquoi ce n'est pas possible. Aucune logique ici : l'analyse est celle de OpenApiGui.Session.PrepareNew. *)

interface

uses
  System.SysUtils, System.Classes, System.UITypes,
  Vcl.Graphics, Vcl.Forms, Vcl.Controls, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.Dialogs,
  OpenApiGen.Init,
  OpenApiGui.Session;

type
  TNewProjectForm = class(TForm)
  strict private
    FSession: TGuiSession;
    FSwagger, FClient, FTarget, FSettings, FOutput, FUrl: TEdit;
    FMode: TComboBox;
    FSummary: TMemo;
    FCreate: TButton;
    FOpenDialog: TOpenDialog;
    FSaveDialog: TSaveDialog;
    FTimer: TTimer;
    FSettingsEdited: Boolean;
    FUpdating: Boolean;
    FBuild: TInitBuild;
    function AddRow(const LabelText, Hint: string; var Y: Integer; out Edit: TEdit; Browse: TNotifyEvent): TPanel;
    function CurrentRequest: TInitRequest;
    procedure Analyze;
    procedure Changed(Sender: TObject);
    procedure SettingsChanged(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure BrowseSwagger(Sender: TObject);
    procedure BrowseSettings(Sender: TObject);
    procedure CreateClick(Sender: TObject);
  public
    constructor CreateNew(AOwner: TComponent; Session: TGuiSession; const InitialSwagger: string); reintroduce;
    /// <summary>Affiche l'assistant. Vrai si l'utilisateur valide et que la requete est complete.</summary>
    class function Execute(Owner: TComponent; Session: TGuiSession; const InitialSwagger: string;
      out Request: TInitRequest): Boolean;
    property Build: TInitBuild read FBuild;
{$IFDEF DEBUG}
    /// <summary>Verification visuelle (Debug seulement) : image PNG de l'assistant.</summary>
    class procedure DebugShot(Owner: TComponent; Session: TGuiSession; const Swagger, FileName: string);
{$ENDIF}
  end;

implementation

uses
  System.IOUtils, System.TypInfo,
{$IFDEF DEBUG}
  Vcl.Imaging.pngimage,
{$ENDIF}
  OpenApiGen.Logging,
  OpenApiGen.Options,
  OpenApiGui.Prefs;

function IsUrlText(const Text: string): Boolean;
begin
  Result := Text.StartsWith('http://', True) or Text.StartsWith('https://', True);
end;

constructor TNewProjectForm.CreateNew(AOwner: TComponent; Session: TGuiSession; const InitialSwagger: string);
var
  Y: Integer;
  Panel, Buttons: TPanel;
  Cancel: TButton;
  Hint: TLabel;
begin
  inherited CreateNew(AOwner);
  FSession := Session;
  Caption := 'New settings from a swagger';
  BorderStyle := bsDialog;
  Position := poOwnerFormCenter;
  ClientWidth := 680;
  ClientHeight := 520;
  Font.Name := 'Segoe UI';
  Font.Size := 9;

  FOpenDialog := TOpenDialog.Create(Self);
  FOpenDialog.Filter := 'Swagger / OpenAPI (*.json)|*.json|All files (*.*)|*.*';
  FOpenDialog.Title := 'Choose the swagger';
  FSaveDialog := TSaveDialog.Create(Self);
  FSaveDialog.Filter := 'Settings (*.json)|*.json';
  FSaveDialog.Title := 'Where to create the settings file';
  FSaveDialog.DefaultExt := 'json';
  FSaveDialog.Options := FSaveDialog.Options + [ofOverwritePrompt];

  Hint := TLabel.Create(Self);
  Hint.Parent := Self;
  Hint.SetBounds(16, 12, ClientWidth - 32, 36);
  Hint.AutoSize := False;
  Hint.WordWrap := True;
  Hint.Font.Color := clGrayText;
  Hint.Caption := 'Choose a swagger (a file or a URL). The tool reads it and proposes a complete settings file: every ' +
    'importable endpoint is listed, the interface GUIDs are generated. You can change everything afterwards.';

  Y := 60;
  AddRow('Swagger', 'File or URL of the OpenAPI / Swagger document', Y, FSwagger, BrowseSwagger);
  AddRow('Client name', 'Left empty: deduced from the document title', Y, FClient, nil);
  AddRow('Target name', 'Left empty: the client name', Y, FTarget, nil);
  AddRow('Settings file', 'Where the settings file is created', Y, FSettings, BrowseSettings);
  AddRow('Output folder', 'Relative to the settings file (default: src)', Y, FOutput, nil);
  AddRow('API URL', 'Only when the swagger gives no server URL', Y, FUrl, nil);

  Panel := TPanel.Create(Self);
  Panel.Parent := Self;
  Panel.BevelOuter := bvNone;
  Panel.SetBounds(16, Y, ClientWidth - 32, 30);
  with TLabel.Create(Self) do
  begin
    Parent := Panel;
    SetBounds(0, 6, 120, 15);
    Caption := 'Services';
  end;
  FMode := TComboBox.Create(Self);
  FMode.Parent := Panel;
  FMode.Style := csDropDownList;
  FMode.SetBounds(128, 2, 320, 23);
  FMode.Items.Add('Automatic (one per tag when every operation has a tag)');
  FMode.Items.Add('One service per tag');
  FMode.Items.Add('A single client');
  FMode.ItemIndex := 0;
  FMode.OnChange := Changed;
  Inc(Y, 40);

  with TLabel.Create(Self) do
  begin
    Parent := Self;
    SetBounds(16, Y, 200, 15);
    Caption := 'What will be created';
  end;
  FSummary := TMemo.Create(Self);
  FSummary.Parent := Self;
  FSummary.SetBounds(16, Y + 20, ClientWidth - 32, 180);
  FSummary.ReadOnly := True;
  FSummary.ScrollBars := ssVertical;
  FSummary.Color := clBtnFace;

  Buttons := TPanel.Create(Self);
  Buttons.Parent := Self;
  Buttons.Align := alBottom;
  Buttons.Height := 48;
  Buttons.BevelOuter := bvNone;
  FCreate := TButton.Create(Self);
  FCreate.Parent := Buttons;
  FCreate.SetBounds(ClientWidth - 220, 10, 100, 28);
  FCreate.Caption := 'Create';
  FCreate.Default := True;
  FCreate.OnClick := CreateClick;
  FCreate.Enabled := False;
  Cancel := TButton.Create(Self);
  Cancel.Parent := Buttons;
  Cancel.SetBounds(ClientWidth - 112, 10, 96, 28);
  Cancel.Caption := 'Cancel';
  Cancel.Cancel := True;
  Cancel.ModalResult := mrCancel;

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 600;
  FTimer.OnTimer := TimerTick;

  FSwagger.Text := InitialSwagger;
  FSwagger.OnChange := Changed;
  FClient.OnChange := Changed;
  FTarget.OnChange := Changed;
  FOutput.OnChange := Changed;
  FUrl.OnChange := Changed;
  FSettings.OnChange := SettingsChanged;
  if InitialSwagger <> '' then
    Analyze
  else
    FSummary.Text := 'Choose a swagger to start.';
end;

function TNewProjectForm.AddRow(const LabelText, Hint: string; var Y: Integer; out Edit: TEdit; Browse: TNotifyEvent): TPanel;
var
  Button: TButton;
begin
  Result := TPanel.Create(Self);
  Result.Parent := Self;
  Result.BevelOuter := bvNone;
  Result.SetBounds(16, Y, ClientWidth - 32, 30);
  Inc(Y, 34);
  with TLabel.Create(Self) do
  begin
    Parent := Result;
    SetBounds(0, 6, 120, 15);
    Caption := LabelText;
  end;
  Edit := TEdit.Create(Self);
  Edit.Parent := Result;
  Edit.TextHint := Hint;
  if Assigned(Browse) then
  begin
    Edit.SetBounds(128, 2, Result.Width - 128 - 92, 23);
    Button := TButton.Create(Self);
    Button.Parent := Result;
    Button.SetBounds(Result.Width - 84, 1, 84, 25);
    Button.Caption := 'Browse...';
    Button.OnClick := Browse;
  end
  else
    Edit.SetBounds(128, 2, Result.Width - 128, 23);
end;

function TNewProjectForm.CurrentRequest: TInitRequest;
begin
  Result := Default(TInitRequest);
  Result.Swagger := Trim(FSwagger.Text);
  Result.SettingsFile := Trim(FSettings.Text);
  Result.ClientName := Trim(FClient.Text);
  Result.TargetName := Trim(FTarget.Text);
  Result.OutputDir := Trim(FOutput.Text);
  Result.DocumentUrl := Trim(FUrl.Text);
  case FMode.ItemIndex of
    1:
      begin
        Result.ModeGiven := True;
        Result.Mode := TServiceSolvingMode.MultipleClientsFromFirstTagAndOperationId;
      end;
    2:
      begin
        Result.ModeGiven := True;
        Result.Mode := TServiceSolvingMode.SingleClientFromOperationId;
      end;
  end;
end;

procedure TNewProjectForm.Analyze;
var
  Request: TInitRequest;
  Text: string;
  Msg: TLogMessage;
  Name: string;
begin
  FTimer.Enabled := False;
  FCreate.Enabled := False;
  Request := CurrentRequest;
  if Request.Swagger = '' then
  begin
    FSummary.Text := 'Choose a swagger to start.';
    Exit;
  end;
  Screen.Cursor := crHourGlass;
  try
    if Request.SettingsFile = '' then
      Request.SettingsFile := TPath.Combine(GetCurrentDir, 'settings.json');
    FBuild := FSession.PrepareNew(Request);
  finally
    Screen.Cursor := crDefault;
  end;
  if not FBuild.Success then
  begin
    Text := 'The swagger cannot be used yet:' + sLineBreak;
    for Msg in FBuild.Messages do
      if Msg.Level = llError then
        Text := Text + '  ' + Msg.Text + sLineBreak;
    FSummary.Text := Text;
    Exit;
  end;
  FUpdating := True;
  try
    FClient.TextHint := FBuild.ClientName;
    FTarget.TextHint := FBuild.TargetName;
    if (not FSettingsEdited) and (not IsUrlText(Request.Swagger)) then
      FSettings.Text := TPath.Combine(TPath.GetDirectoryName(TPath.GetFullPath(Request.Swagger)),
        FBuild.ClientName + '.settings.json')
    else
    if (not FSettingsEdited) then
      FSettings.Text := TPath.Combine(GetCurrentDir, FBuild.ClientName + '.settings.json');
  finally
    FUpdating := False;
  end;
  Text := Format('Client %s, target %s.', [FBuild.ClientName, FBuild.TargetName]) + sLineBreak;
  if FBuild.Mode = TServiceSolvingMode.MultipleClientsFromFirstTagAndOperationId then
    Text := Text + Format('%d endpoint(s) in %d service(s)', [FBuild.EndpointCount, Length(FBuild.Interfaces)])
  else
    Text := Text + Format('%d endpoint(s) in a single client', [FBuild.EndpointCount]);
  if FBuild.SkippedCount > 0 then
    Text := Text + Format(', %d skipped (not importable)', [FBuild.SkippedCount]);
  Text := Text + '.' + sLineBreak;
  if Length(FBuild.Interfaces) > 0 then
  begin
    Text := Text + 'Interfaces (a GUID is generated for each):';
    for Name in FBuild.Interfaces do
      Text := Text + ' ' + Name;
    Text := Text + sLineBreak;
  end;
  for Msg in FBuild.Messages do
    if Msg.Level = llWarning then
      Text := Text + 'warning: ' + Msg.Text + sLineBreak;
  FSummary.Text := Text;
  FCreate.Enabled := Trim(FSettings.Text) <> '';
end;

procedure TNewProjectForm.Changed(Sender: TObject);
begin
  if FUpdating then
    Exit;
  FCreate.Enabled := False;
  FTimer.Enabled := False;
  FTimer.Enabled := True;
end;

procedure TNewProjectForm.SettingsChanged(Sender: TObject);
begin
  if FUpdating then
    Exit;
  FSettingsEdited := True;
  FCreate.Enabled := FBuild.Success and (Trim(FSettings.Text) <> '');
end;

procedure TNewProjectForm.TimerTick(Sender: TObject);
begin
  Analyze;
end;

procedure TNewProjectForm.BrowseSwagger(Sender: TObject);
begin
  if FOpenDialog.Execute then
    FSwagger.Text := FOpenDialog.FileName;
end;

procedure TNewProjectForm.BrowseSettings(Sender: TObject);
begin
  if FSettings.Text <> '' then
  begin
    FSaveDialog.InitialDir := TPath.GetDirectoryName(FSettings.Text);
    FSaveDialog.FileName := TPath.GetFileName(FSettings.Text);
  end;
  if FSaveDialog.Execute then
    FSettings.Text := FSaveDialog.FileName;
end;

procedure TNewProjectForm.CreateClick(Sender: TObject);
begin
  FTimer.Enabled := False;
  if TFile.Exists(Trim(FSettings.Text)) then
    if MessageDlg(Format('"%s" already exists and is never overwritten. Choose another name.', [Trim(FSettings.Text)]),
      mtWarning, [mbOK], 0) = mrOk then
      Exit;
  ModalResult := mrOk;
end;

{$IFDEF DEBUG}
class procedure TNewProjectForm.DebugShot(Owner: TComponent; Session: TGuiSession; const Swagger, FileName: string);
var
  Form: TNewProjectForm;
  Bitmap: TBitmap;
  Png: TPngImage;
begin
  Form := TNewProjectForm.CreateNew(Owner, Session, Swagger);
  try
    Form.Show;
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
  finally
    Form.Free;
  end;
end;
{$ENDIF}

class function TNewProjectForm.Execute(Owner: TComponent; Session: TGuiSession; const InitialSwagger: string;
  out Request: TInitRequest): Boolean;
var
  Form: TNewProjectForm;
begin
  Form := TNewProjectForm.CreateNew(Owner, Session, InitialSwagger);
  try
    Result := Form.ShowModal = mrOk;
    if Result then
      Request := Form.CurrentRequest;
  finally
    Form.Free;
  end;
end;

end.
