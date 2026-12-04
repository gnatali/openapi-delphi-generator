unit OpenApiGui.Session;

(* Logique de l'interface OpenApiDelphiGenGui, sans VCL (decision D35) : charger un parametrage et son
  swagger, cocher des endpoints, signaler ceux qui sont coches mais absents du swagger, enregistrer,
  verifier et generer. La fiche (OpenApiGui.MainForm) ne fait qu'afficher cet etat.

  Seule la valeur targets[i].endpoints est modifiee (OpenApiGen.SettingsEditor) ; le reste du fichier
  est ecrit tel quel. Un endpoint appartient a une seule cible (D17). *)

interface

uses
  System.SysUtils, System.Generics.Collections,
  OpenApiGen.Logging,
  OpenApiGen.Selection,
  OpenApiGen.SettingsEditor,
  OpenApiGen.Project,
  OpenApiGen.Init,
  OpenApiGui.Sections;

type
  /// <summary>Une ligne de la liste : un endpoint du swagger, ou une cle cochee mais absente du swagger.</summary>
  TGuiEndpoint = record
    Key: string;
    OperationId: string;
    Summary: string;
    /// <summary>Cle cochee dans le parametrage mais absente du swagger (D10).</summary>
    Missing: Boolean;
  end;

  TGuiSession = class
  strict private
    FEditor: TSettingsEditor;
    FFileName: string;
    FSavedText: string;
    FSwaggerEndpoints: TArray<TEndpointInfo>;
    FSwaggerLoaded: Boolean;
    FSwaggerMessages: TArray<TLogMessage>;
    function BaseDir: string;
    function SwaggerPath: string;
    function CheckedKeys(Target: Integer): TArray<string>;
    function IsAllTarget(Target: Integer): Boolean;
    function ApplyChoice(Target: Integer; const Keys: TArray<string>): Boolean;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Charge un parametrage puis son swagger. Leve EGeneratorError si le parametrage est refuse
    /// (illisible, version plus recente...) ; l'etat precedent est alors conserve. Un swagger illisible
    /// n'est pas une erreur ici : SwaggerLoaded est False et SwaggerMessages l'explique.</summary>
    procedure Open(const FileName: string);
    /// <summary>Apercu de l'assistant « Nouveau » : ce que -init creerait (aucun fichier n'est ecrit).</summary>
    function PrepareNew(const Request: TInitRequest): TInitBuild;
    /// <summary>Cree le parametrage depuis le swagger (RunInit) puis l'ouvre. Si la creation echoue, l'etat precedent est conserve.</summary>
    function CreateNew(const Request: TInitRequest): TInitResult;
    /// <summary>Relit le swagger (apres une modification du fichier ou du chemin).</summary>
    procedure ReloadSwagger;
    /// <summary>Remplace le texte du parametrage (onglet JSON). Leve EGeneratorError si le texte est
    /// illisible ou de version plus recente ; verifie ensuite avec Validate.</summary>
    procedure ApplyText(const NewText: string);
    function Validate(out Msg: TLogMessage): Boolean;

    function Loaded: Boolean;
    function FileName: string;
    function SwaggerFile: string;
    function SwaggerLoaded: Boolean;
    function SwaggerMessages: TArray<TLogMessage>;
    function Text: string;
    function Dirty: Boolean;
    procedure Save;

    function TargetCount: Integer;
    function TargetName(Target: Integer): string;
    /// <summary>Endpoints du swagger puis cles absentes du swagger, pour la cible.</summary>
    function Rows(Target: Integer): TArray<TGuiEndpoint>;
    function IsChecked(Target: Integer; const Key: string): Boolean;
    /// <summary>Cible qui possede deja cette cle, ou -1.</summary>
    function OwnerOf(const Key: string): Integer;
    /// <summary>Cle cochee dans la cible mais absente du swagger.</summary>
    function MissingKeys(Target: Integer): TArray<string>;
    /// <summary>Le decochage de cette cle supprimerait des donnees annexes (response, urlSplit...) ?</summary>
    function UncheckLosesData(Target: Integer; const Key: string): Boolean;
    /// <summary>Coche ou decoche. Refuse (False) si un autre cible possede deja l'endpoint.</summary>
    function SetChecked(Target: Integer; const Key: string; Checked: Boolean): Boolean;
    function CheckedCount(Target: Integer): Integer;

    /// <summary>Genere (pmGenerate) ou verifie (pmCheck) les cibles du fichier ENREGISTRE.</summary>
    function Run(Mode: TProjectMode): TProjectResult;

    /// <summary>Formulaires par section : valeur d'un champ (texte ; vide si absente). EntryKey ne sert que pour
    /// un champ d'endpoint, Dynamic que pour un chemin a "*" (nom choisi dans la section).</summary>
    function GetField(const Field: TGuiField; Target: Integer; const EntryKey, Dynamic: string): string;
    /// <summary>Ecrit la valeur (vide : supprime). False et Msg renseigne si le texte n'a pas la forme du champ ;
    /// rien n'est change alors. Changer le fichier swagger le relit.</summary>
    function SetField(const Field: TGuiField; Target: Integer; const EntryKey, Dynamic, Value: string;
      out Msg: string): Boolean;
    /// <summary>Noms des objets de la section a choix dynamique (services de checkError), dans l'ordre du fichier.</summary>
    function DynamicNames(const Section: TGuiSection; Target: Integer): TArray<string>;
    function AddDynamic(const Section: TGuiSection; Target: Integer; const Name: string; out Msg: string): Boolean;
    procedure RemoveDynamic(const Section: TGuiSection; Target: Integer; const Name: string);
    /// <summary>Le formulaire de l'endpoint est modifiable : la cible liste ses endpoints et la cle y est cochee
    /// (une cible "all" n'a pas d'entrees ; coche l'endpoint pour lui en donner une).</summary>
    function EndpointEditable(Target: Integer; const Key: string): Boolean;
  end;

/// <summary>Rapport lisible d'un resultat : une ligne par fichier (cible: fichier: statut), puis les messages.</summary>
function ReportText(const Outcome: TProjectResult): string;

function MessageText(const Msg: TLogMessage): string;

implementation

uses
  System.IOUtils,
  OpenApiGen.Engine;

function Join(const A, B: string): string;
begin
  if A = '' then
    Result := B
  else if B = '' then
    Result := A
  else
    Result := A + ', ' + B;
end;

function MessageText(const Msg: TLogMessage): string;
var
  Where: string;
begin
  case Msg.Level of
    llError: Result := 'error';
    llWarning: Result := 'warning';
  else
    Result := 'info';
  end;
  if Msg.Code <> '' then
    Result := Result + ' ' + Msg.Code;
  Result := Result + ': ' + Msg.Text;
  Where := Join(Join(Msg.Target, Msg.EndpointKey), Msg.JsonPath);
  if Where <> '' then
    Result := Result + ' [' + Where + ']';
end;

function ReportText(const Outcome: TProjectResult): string;
var
  Builder: TStringBuilder;
  F: TFileReport;
  Msg: TLogMessage;
begin
  Builder := TStringBuilder.Create;
  try
    for F in Outcome.Files do
      Builder.AppendLine(Format('%s: %s: %s', [F.Target, F.FileName, FileStatusText(F.Status)]));
    for Msg in Outcome.Messages do
      Builder.AppendLine(MessageText(Msg));
    Builder.AppendLine(Format('exit code %d', [Outcome.ExitCode]));
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

{ TGuiSession }

constructor TGuiSession.Create;
begin
  inherited Create;
  FEditor := TSettingsEditor.Create;
end;

destructor TGuiSession.Destroy;
begin
  FEditor.Free;
  inherited;
end;

function TGuiSession.Loaded: Boolean;
begin
  Result := FEditor.Loaded;
end;

function TGuiSession.FileName: string;
begin
  Result := FFileName;
end;

function TGuiSession.SwaggerFile: string;
begin
  Result := FEditor.SwaggerFile;
end;

function TGuiSession.SwaggerLoaded: Boolean;
begin
  Result := FSwaggerLoaded;
end;

function TGuiSession.SwaggerMessages: TArray<TLogMessage>;
begin
  Result := FSwaggerMessages;
end;

function TGuiSession.Text: string;
begin
  Result := FEditor.Text;
end;

function TGuiSession.Dirty: Boolean;
begin
  Result := FEditor.Loaded and (FEditor.Text <> FSavedText);
end;

function TGuiSession.BaseDir: string;
begin
  Result := TPath.GetDirectoryName(TPath.GetFullPath(FFileName));
end;

function TGuiSession.SwaggerPath: string;
var
  Path: string;
begin
  Path := FEditor.SwaggerFile;
  if (Path.StartsWith('http://', True)) or (Path.StartsWith('https://', True)) or TPath.IsPathRooted(Path) then
    Result := Path
  else
    Result := TPath.GetFullPath(TPath.Combine(BaseDir, Path.Replace('/', PathDelim)));
end;

procedure TGuiSession.Open(const FileName: string);
var
  Next: TSettingsEditor;
begin
  Next := TSettingsEditor.Create;
  try
    Next.LoadFromFile(FileName);
  except
    Next.Free;
    raise;
  end;
  FEditor.Free;
  FEditor := Next;
  FFileName := TPath.GetFullPath(FileName);
  FSavedText := FEditor.Text;
  ReloadSwagger;
end;

function TGuiSession.PrepareNew(const Request: TInitRequest): TInitBuild;
begin
  Result := BuildInitialSettings(Request);
end;

function TGuiSession.CreateNew(const Request: TInitRequest): TInitResult;
begin
  Result := RunInit(Request);
  if Result.ExitCode = 0 then
    Open(Request.SettingsFile);
end;

procedure TGuiSession.ApplyText(const NewText: string);
begin
  FEditor.LoadFromText(NewText);
  ReloadSwagger;
end;

function TGuiSession.Validate(out Msg: TLogMessage): Boolean;
begin
  Result := FEditor.Validate(BaseDir, Msg);
end;

procedure TGuiSession.ReloadSwagger;
var
  Request: TGenRequest;
  Listing: TListResult;
begin
  FSwaggerEndpoints := nil;
  FSwaggerMessages := nil;
  FSwaggerLoaded := False;
  if (not FEditor.Loaded) or (FEditor.SwaggerFile = '') then
    Exit;
  Request := Default(TGenRequest);
  Request.InputDocument := SwaggerPath;
  Listing := ListEndpointsOf(Request);
  FSwaggerLoaded := Listing.Success;
  FSwaggerEndpoints := Listing.Endpoints;
  FSwaggerMessages := Listing.Messages;
end;

procedure TGuiSession.Save;
begin
  if not FEditor.Loaded then
    Exit;
  FEditor.SaveToFile(FFileName);
  FSavedText := FEditor.Text;
end;

function TGuiSession.TargetCount: Integer;
begin
  Result := FEditor.TargetCount;
end;

function TGuiSession.TargetName(Target: Integer): string;
begin
  Result := FEditor.TargetName(Target);
end;

function TGuiSession.IsAllTarget(Target: Integer): Boolean;
begin
  Result := FEditor.GetEndpoints(Target).All;
end;

function TGuiSession.CheckedKeys(Target: Integer): TArray<string>;
var
  Choice: TEndpointChoice;
  I: Integer;
begin
  Choice := FEditor.GetEndpoints(Target);
  if not Choice.All then
    Exit(Choice.Keys);
  // "all" : tous les endpoints du swagger
  SetLength(Result, Length(FSwaggerEndpoints));
  for I := 0 to High(FSwaggerEndpoints) do
    Result[I] := FSwaggerEndpoints[I].Key;
end;

function TGuiSession.Rows(Target: Integer): TArray<TGuiEndpoint>;
var
  List: TList<TGuiEndpoint>;
  InSwagger: TDictionary<string, Boolean>;
  Info: TEndpointInfo;
  Row: TGuiEndpoint;
  Key: string;
begin
  List := TList<TGuiEndpoint>.Create;
  InSwagger := TDictionary<string, Boolean>.Create;
  try
    for Info in FSwaggerEndpoints do
    begin
      Row := Default(TGuiEndpoint);
      Row.Key := Info.Key;
      Row.OperationId := Info.OperationId;
      Row.Summary := Info.Summary;
      List.Add(Row);
      InSwagger.AddOrSetValue(Info.Key, True);
    end;
    // cles cochees mais absentes du swagger (seulement si le swagger a ete lu)
    if FSwaggerLoaded then
      for Key in CheckedKeys(Target) do
        if not InSwagger.ContainsKey(Key) then
        begin
          Row := Default(TGuiEndpoint);
          Row.Key := Key;
          Row.Missing := True;
          List.Add(Row);
        end;
    Result := List.ToArray;
  finally
    InSwagger.Free;
    List.Free;
  end;
end;

function TGuiSession.IsChecked(Target: Integer; const Key: string): Boolean;
var
  Item: string;
begin
  for Item in CheckedKeys(Target) do
    if Item = Key then
      Exit(True);
  Result := False;
end;

function TGuiSession.OwnerOf(const Key: string): Integer;
var
  T: Integer;
begin
  for T := 0 to TargetCount - 1 do
    if IsChecked(T, Key) then
      Exit(T);
  Result := -1;
end;

function TGuiSession.MissingKeys(Target: Integer): TArray<string>;
var
  Row: TGuiEndpoint;
  List: TList<string>;
begin
  List := TList<string>.Create;
  try
    for Row in Rows(Target) do
      if Row.Missing then
        List.Add(Row.Key);
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function TGuiSession.UncheckLosesData(Target: Integer; const Key: string): Boolean;
begin
  Result := (not IsAllTarget(Target)) and FEditor.EntryHasExtraData(Target, Key);
end;

function TGuiSession.ApplyChoice(Target: Integer; const Keys: TArray<string>): Boolean;
var
  Choice: TEndpointChoice;
begin
  Choice := Default(TEndpointChoice);
  Choice.Keys := Keys;
  FEditor.SetEndpoints(Target, Choice);
  Result := True;
end;

function TGuiSession.SetChecked(Target: Integer; const Key: string; Checked: Boolean): Boolean;
var
  Current, Next: TList<string>;
  Item: string;
  Owner: Integer;
begin
  Result := False;
  if (Target < 0) or (Target >= TargetCount) then
    Exit;
  if IsAllTarget(Target) and (not FSwaggerLoaded) then
    Exit; // sans le swagger, on ne sait pas convertir "all" en liste
  if Checked and (not IsChecked(Target, Key)) then
  begin
    Owner := OwnerOf(Key);
    if (Owner >= 0) and (Owner <> Target) then
      Exit; // D17 : une cible a la fois
  end;
  Current := TList<string>.Create;
  Next := TList<string>.Create;
  try
    Current.AddRange(CheckedKeys(Target));
    for Item in Current do
      if (Item <> Key) or Checked then
        Next.Add(Item);
    if Checked and (not Current.Contains(Key)) then
      Next.Add(Key);
    Result := ApplyChoice(Target, Next.ToArray);
  finally
    Next.Free;
    Current.Free;
  end;
end;

function TGuiSession.CheckedCount(Target: Integer): Integer;
begin
  Result := Length(CheckedKeys(Target));
end;

function TGuiSession.Run(Mode: TProjectMode): TProjectResult;
var
  Request: TProjectRequest;
begin
  Request := Default(TProjectRequest);
  Request.SettingsFile := FFileName;
  Request.Mode := Mode;
  Result := RunProject(Request);
end;

function TGuiSession.GetField(const Field: TGuiField; Target: Integer; const EntryKey, Dynamic: string): string;
begin
  Result := '';
  if not FEditor.Loaded then
    Exit;
  try
    Result := FEditor.ReadField(Field.Scope, Target, EntryKey, FieldPath(Field, Dynamic), Field.Kind);
  except
    on EGeneratorError do
      Result := '';
  end;
end;

function TGuiSession.SetField(const Field: TGuiField; Target: Integer; const EntryKey, Dynamic, Value: string;
  out Msg: string): Boolean;
begin
  Msg := '';
  Result := False;
  if not FEditor.Loaded then
    Exit;
  try
    FEditor.WriteField(Field.Scope, Target, EntryKey, FieldPath(Field, Dynamic), Field.Kind, Field.Aux, Value);
    Result := True;
  except
    on E: EGeneratorError do
      Msg := Format('error %s: %s', [E.Code, E.Message]);
  end;
  if Result and (Field.Scope = fsRoot) and (Length(Field.Path) = 1) and (Field.Path[0] = 'swagger') then
    ReloadSwagger;
end;

function TGuiSession.DynamicNames(const Section: TGuiSection; Target: Integer): TArray<string>;
begin
  Result := nil;
  if (not FEditor.Loaded) or (Length(Section.DynamicPath) = 0) or (Target < 0) or (Target >= TargetCount) then
    Exit;
  try
    Result := FEditor.ChildNames(fsTarget, Target, '', Section.DynamicPath);
  except
    on EGeneratorError do
      Result := nil;
  end;
end;

function TGuiSession.AddDynamic(const Section: TGuiSection; Target: Integer; const Name: string;
  out Msg: string): Boolean;
begin
  Msg := '';
  Result := False;
  if (Trim(Name) = '') or (Length(Section.DynamicPath) = 0) or (Target < 0) or (Target >= TargetCount) then
    Exit;
  try
    Result := FEditor.AddChildObject(fsTarget, Target, '', Section.DynamicPath, Trim(Name));
    if not Result then
      Msg := Format('error E-PARAM-ILLISIBLE: "%s" already exists', [Trim(Name)]);
  except
    on E: EGeneratorError do
      Msg := Format('error %s: %s', [E.Code, E.Message]);
  end;
end;

procedure TGuiSession.RemoveDynamic(const Section: TGuiSection; Target: Integer; const Name: string);
begin
  if (Length(Section.DynamicPath) = 0) or (Target < 0) or (Target >= TargetCount) then
    Exit;
  FEditor.RemoveChild(fsTarget, Target, '', Section.DynamicPath, Name);
end;

function TGuiSession.EndpointEditable(Target: Integer; const Key: string): Boolean;
var
  Choice: TEndpointChoice;
  Item: string;
begin
  Result := False;
  if (not FEditor.Loaded) or (Target < 0) or (Target >= TargetCount) then
    Exit;
  Choice := FEditor.GetEndpoints(Target);
  if Choice.All then
    Exit;
  for Item in Choice.Keys do
    if Item = Key then
      Exit(True);
end;

end.
