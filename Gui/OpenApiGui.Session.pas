unit OpenApiGui.Session;

(* Logique de l'interface OpenApiDelphiGenGui, sans VCL (decision D35) : charger un parametrage et son
  swagger, cocher des endpoints, signaler ceux qui sont coches mais absents du swagger, enregistrer,
  verifier et generer. La fiche (OpenApiGui.MainForm) ne fait qu'afficher cet etat.

  Seule la valeur targets[i].endpoints est modifiee (OpenApiGen.SettingsEditor) ; le reste du fichier
  est ecrit tel quel. Un endpoint appartient a une seule cible (D17). *)

interface

uses
  System.SysUtils, System.Generics.Collections, System.RegularExpressions,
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
    HttpMethod: string;
    Path: string;
    /// <summary>Premier tag de l'operation (vide si elle n'en a pas).</summary>
    Tag: string;
    /// <summary>Noms des parametres dans le swagger ("Body" pour le corps).</summary>
    Params: TArray<string>;
  end;

  /// <summary>Ou un message du generateur se rapporte dans l'interface (-1 / vide = inconnu).</summary>
  TGuiLocation = record
    Target: Integer;
    /// <summary>Section et champ de OpenApiGui.Sections.GuiSections.</summary>
    Section, Field: Integer;
    /// <summary>Endpoint concerne (formulaire de l'endpoint) ; vide si la faute n'est pas celle d'un endpoint.</summary>
    EndpointKey: string;
    /// <summary>Nom choisi dans la section (un service de checkError).</summary>
    Dynamic: string;
  end;

  TGuiSession = class
  strict private
    FEditor: TSettingsEditor;
    FFileName: string;
    FSavedText: string;
    FSwaggerEndpoints: TArray<TEndpointInfo>;
    FSwaggerLoaded: Boolean;
    FSwaggerMessages: TArray<TLogMessage>;
    FSchemas: TArray<string>;
    FNames: TDictionary<string, TDefaultNames>;
    FNamesTarget: Integer;
    FNamesTagMode: Boolean;
    FNamesValid: Boolean;
    function ReadableMatch(const M: TMatch): string;
    procedure InvalidateNames;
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
    /// <summary>Coche ou decoche plusieurs endpoints d'un coup (ceux d'une autre cible sont ignores a la coche).
    /// Rend le nombre d'endpoints dont l'etat a change.</summary>
    function SetCheckedMany(Target: Integer; const Keys: TArray<string>; Checked: Boolean): Integer;
    /// <summary>Parmi Keys, ceux dont le decochage supprimerait des donnees annexes.</summary>
    function KeysLosingData(Target: Integer; const Keys: TArray<string>): TArray<string>;
    /// <summary>Tags des endpoints du swagger, dans l'ordre ; le premier element est "" s'il y a des operations sans tag.</summary>
    function Tags: TArray<string>;
    /// <summary>Noms des schemas du swagger.</summary>
    function SchemaNames: TArray<string>;
    /// <summary>Calcule les noms Delphi finals des endpoints de la cible (generation en memoire du texte courant).
    /// Faux si la generation est impossible (le parametrage est incomplet ou invalide) : les noms restent inconnus.</summary>
    function RefreshNames(Target: Integer): Boolean;
    /// <summary>Les noms de Target sont calcules et a jour (aucune modification depuis RefreshNames).</summary>
    function NamesFresh(Target: Integer): Boolean;
    /// <summary>Service.Methode (ou Methode seule hors mode a tags) tel qu'il sera genere ; vide si inconnu. Explicit est vrai
    /// quand la methode est ecrite dans le parametrage (sinon c'est le nom par defaut, pas encore fige).</summary>
    function DelphiName(Target: Integer; const Key: string; out Explicit: Boolean): string;
    /// <summary>Nom par defaut du service (Field = "service") ou de la methode ("method") d'un endpoint ; vide si inconnu.</summary>
    function DefaultOf(Target: Integer; const Key, Field: string): string;
    /// <summary>Noms par defaut des parametres de l'endpoint, une ligne "nom_rest=NomDelphi" par parametre.</summary>
    function DefaultParams(Target: Integer; const Key: string): string;
    /// <summary>Ecrit dans le parametrage les noms par defaut absents (service en mode a tags, methode, parametres) de
    /// l'endpoint Key, ou de tous ceux de la cible si Key est vide. Les valeurs existantes ne changent jamais.
    /// Rend le nombre de cles ajoutees ; les noms sont recalcules d'abord.</summary>
    function CompleteNames(Target: Integer; const Key: string = ''): Integer;
    /// <summary>Noms du swagger proposes pour un champ (tags, operationId, schemas, parametres). Key = l'endpoint pour
    /// gsEndpointParam (le corps s'y nomme Body) ; gsRestParam rend les noms de parametres de tous les endpoints.</summary>
    function Suggestions(Kind: TGuiSuggest; const Key: string = ''): TArray<string>;
    /// <summary>La section d'une cible (hors endpoint) porte au moins une valeur : sert a marquer son onglet.</summary>
    function SectionHasValues(const Section: TGuiSection; Target: Integer): Boolean;
    /// <summary>Retrouve la cible, le champ et l'endpoint d'un message (chemin JSON, cible et cle d'endpoint) ;
    /// faux si rien ne peut etre designe.</summary>
    function Locate(const Msg: TLogMessage; out Loc: TGuiLocation): Boolean;
    /// <summary>Le texte avec les chemins « targets[N].endpoints[M] » remplaces par le nom de la cible et la cle de
    /// l'endpoint (« V3 > PUT /x > response.schema »).</summary>
    function ReadableText(const Text: string): string;
    /// <summary>Une ligne de message lisible : niveau, code, texte (chemins lisibles), et seulement ce que le texte
    /// ne dit pas deja (cible, endpoint, chemin).</summary>
    function MessageLine(const Msg: TLogMessage): string;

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
  FNames := TDictionary<string, TDefaultNames>.Create;
  FNamesTarget := -1;
end;

destructor TGuiSession.Destroy;
begin
  FNames.Free;
  FEditor.Free;
  inherited;
end;

procedure TGuiSession.InvalidateNames;
begin
  FNamesValid := False;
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
  InvalidateNames;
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
  InvalidateNames;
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
  FSchemas := nil;
  FSwaggerLoaded := False;
  InvalidateNames;
  if (not FEditor.Loaded) or (FEditor.SwaggerFile = '') then
    Exit;
  Request := Default(TGenRequest);
  Request.InputDocument := SwaggerPath;
  Listing := ListEndpointsOf(Request);
  FSwaggerLoaded := Listing.Success;
  FSwaggerEndpoints := Listing.Endpoints;
  FSchemas := Listing.Schemas;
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
      Row.HttpMethod := Info.HttpMethod;
      Row.Path := Info.Path;
      Row.Tag := Info.Tag;
      Row.Params := Info.Params;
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
  InvalidateNames;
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
  InvalidateNames;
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
    InvalidateNames;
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
  InvalidateNames;
  FEditor.RemoveChild(fsTarget, Target, '', Section.DynamicPath, Name);
end;

function TGuiSession.SetCheckedMany(Target: Integer; const Keys: TArray<string>; Checked: Boolean): Integer;
var
  Current, Next: TList<string>;
  Wanted: TDictionary<string, Boolean>;
  Key, Item: string;
  Owner: Integer;
begin
  Result := 0;
  if (Target < 0) or (Target >= TargetCount) then
    Exit;
  if IsAllTarget(Target) and (not FSwaggerLoaded) then
    Exit;
  Current := TList<string>.Create;
  Next := TList<string>.Create;
  Wanted := TDictionary<string, Boolean>.Create;
  try
    Current.AddRange(CheckedKeys(Target));
    for Key in Keys do
      Wanted.AddOrSetValue(Key, True);
    for Item in Current do
      if Checked or (not Wanted.ContainsKey(Item)) then
        Next.Add(Item)
      else
        Inc(Result);
    if Checked then
      for Key in Keys do
        if not Next.Contains(Key) then
        begin
          Owner := OwnerOf(Key);
          if (Owner >= 0) and (Owner <> Target) then
            Continue;
          Next.Add(Key);
          Inc(Result);
        end;
    if Result > 0 then
      ApplyChoice(Target, Next.ToArray);
  finally
    Wanted.Free;
    Next.Free;
    Current.Free;
  end;
end;

function TGuiSession.KeysLosingData(Target: Integer; const Keys: TArray<string>): TArray<string>;
var
  List: TList<string>;
  Key: string;
begin
  List := TList<string>.Create;
  try
    for Key in Keys do
      if IsChecked(Target, Key) and UncheckLosesData(Target, Key) then
        List.Add(Key);
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function TGuiSession.Tags: TArray<string>;
var
  List: TList<string>;
  Info: TEndpointInfo;
begin
  List := TList<string>.Create;
  try
    for Info in FSwaggerEndpoints do
      if not List.Contains(Info.Tag) then
        List.Add(Info.Tag);
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function TGuiSession.SchemaNames: TArray<string>;
begin
  Result := FSchemas;
end;

function TGuiSession.RefreshNames(Target: Integer): Boolean;
var
  Computed: TDefaultNamesResult;
  Item: TDefaultNames;
begin
  FNames.Clear;
  FNamesValid := False;
  FNamesTarget := -1;
  Result := False;
  if (not FEditor.Loaded) or (Target < 0) or (Target >= TargetCount) or (not FSwaggerLoaded) then
    Exit;
  Computed := ComputeDefaultNames(FEditor.Text, BaseDir, Target);
  if not Computed.Success then
    Exit;
  for Item in Computed.Names do
    FNames.AddOrSetValue(Item.Key, Item);
  FNamesTagMode := Computed.TagMode;
  FNamesTarget := Target;
  FNamesValid := True;
  Result := True;
end;

function TGuiSession.NamesFresh(Target: Integer): Boolean;
begin
  Result := FNamesValid and (FNamesTarget = Target);
end;

function TGuiSession.DelphiName(Target: Integer; const Key: string; out Explicit: Boolean): string;
var
  Names: TDefaultNames;
  Known: Boolean;
  Service, Method: string;
begin
  Explicit := False;
  Result := '';
  if (not FEditor.Loaded) or (Target < 0) or (Target >= TargetCount) then
    Exit;
  Known := (FNamesTarget = Target) and FNames.TryGetValue(Key, Names);
  // seule une entree de la liste explicite de la cible porte des champs : ailleurs la lecture leve une exception
  Method := '';
  Service := '';
  if EndpointEditable(Target, Key) then
    try
      Method := FEditor.ReadField(fsEndpoint, Target, Key, ['method'], fkString);
      Service := FEditor.ReadField(fsEndpoint, Target, Key, ['service'], fkString);
    except
      on EGeneratorError do
      begin
        Method := '';
        Service := '';
      end;
    end;
  Explicit := Method <> '';
  if Method = '' then
    if Known then
      Method := Names.Method
    else
      Exit;
  if Service = '' then
    if Known then
      Service := Names.Service;
  if FNamesTagMode and Known and (Service <> '') then
    Result := Service + '.' + Method
  else
    Result := Method;
end;

function TGuiSession.DefaultOf(Target: Integer; const Key, Field: string): string;
var
  Names: TDefaultNames;
begin
  Result := '';
  if (FNamesTarget <> Target) or not FNames.TryGetValue(Key, Names) then
    Exit;
  if Field = 'service' then
  begin
    if FNamesTagMode then
      Result := Names.Service;
  end
  else
    Result := Names.Method;
end;

function TGuiSession.DefaultParams(Target: Integer; const Key: string): string;
var
  Names: TDefaultNames;
  I: Integer;
begin
  Result := '';
  if (FNamesTarget <> Target) or not FNames.TryGetValue(Key, Names) then
    Exit;
  for I := 0 to High(Names.ParamRest) do
  begin
    if Result <> '' then
      Result := Result + sLineBreak;
    Result := Result + Names.ParamRest[I] + '=' + Names.ParamCode[I];
  end;
end;

function TGuiSession.CompleteNames(Target: Integer; const Key: string): Integer;
var
  Names: TDefaultNames;
  Keys: TArray<string>;
  K: string;
  I: Integer;
begin
  Result := 0;
  if (not FEditor.Loaded) or (Target < 0) or (Target >= TargetCount) or IsAllTarget(Target) then
    Exit;
  if not RefreshNames(Target) then
    Exit;
  if Key <> '' then
    Keys := [Key]
  else
    Keys := CheckedKeys(Target);
  for K in Keys do
  begin
    if not FNames.TryGetValue(K, Names) then
      Continue;
    if FNamesTagMode and (Names.Service <> '') and FEditor.SetEndpointValueIfAbsent(Target, K, ['service'], Names.Service) then
      Inc(Result);
    if (Names.Method <> '') and FEditor.SetEndpointValueIfAbsent(Target, K, ['method'], Names.Method) then
      Inc(Result);
    for I := 0 to High(Names.ParamRest) do
      if FEditor.SetEndpointValueIfAbsent(Target, K, ['params', Names.ParamRest[I]], Names.ParamCode[I]) then
        Inc(Result);
  end;
  InvalidateNames;
end;

function TGuiSession.SectionHasValues(const Section: TGuiSection; Target: Integer): Boolean;
var
  Field: TGuiField;
  Name: string;
begin
  Result := False;
  if (not FEditor.Loaded) or Section.ForEndpoint or (Target < 0) or (Target >= TargetCount) then
    Exit;
  if Length(Section.DynamicPath) > 0 then
    Exit(Length(DynamicNames(Section, Target)) > 0);
  for Field in Section.Fields do
  begin
    Name := GetField(Field, Target, '', '');
    if Name <> '' then
      Exit(True);
  end;
end;

function TGuiSession.ReadableMatch(const M: TMatch): string;
var
  T, E: Integer;
  Choice: TEndpointChoice;
begin
  Result := M.Value;
  T := StrToIntDef(M.Groups[1].Value, -1);
  if (T < 0) or (T >= TargetCount) then
    Exit;
  Result := TargetName(T);
  if M.Groups[3].Value <> '' then
  begin
    E := StrToIntDef(M.Groups[3].Value, -1);
    Choice := FEditor.GetEndpoints(T);
    if (not Choice.All) and (E >= 0) and (E < Length(Choice.Keys)) then
      Result := Result + ' > ' + Choice.Keys[E]
    else
      Exit(M.Value);
  end;
  if M.Groups[4].Value <> '' then
    Result := Result + ' > ';
end;

function TGuiSession.ReadableText(const Text: string): string;
begin
  Result := TRegEx.Replace(Text, 'targets\[(\d+)\](\.endpoints\[(\d+)\])?(\.)?', ReadableMatch);
end;

function TGuiSession.MessageLine(const Msg: TLogMessage): string;
var
  Where, Part: string;
begin
  case Msg.Level of
    llError: Result := 'error';
    llWarning: Result := 'warning';
  else
    Result := 'info';
  end;
  if Msg.Code <> '' then
    Result := Result + ' ' + Msg.Code;
  Result := Result + ': ' + ReadableText(Msg.Text);
  Where := '';
  for Part in [Msg.Target, Msg.EndpointKey, ReadableText(Msg.JsonPath)] do
    if (Part <> '') and (Pos(Part, Result) = 0) then
      Where := Join(Where, Part);
  if Where <> '' then
    Result := Result + ' [' + Where + ']';
end;

function TGuiSession.Locate(const Msg: TLogMessage; out Loc: TGuiLocation): Boolean;
var
  Segments, Names, FieldPath: TArray<string>;
  Indexes: TArray<Integer>;
  Path, Part: string;
  Sections: TArray<TGuiSection>;
  Choice: TEndpointChoice;
  First, I, J, K, P, Q, Number: Integer;
  Matches: Boolean;
  Dynamic: string;
begin
  Loc.Target := -1;
  Loc.Section := -1;
  Loc.Field := -1;
  Loc.EndpointKey := '';
  Loc.Dynamic := '';
  Result := False;
  if not FEditor.Loaded then
    Exit;
  Path := Msg.JsonPath;
  // « targets[N].reste » : la cible vient du chemin ; sinon du nom de cible du message
  if Path.StartsWith('targets[') then
  begin
    P := Pos(']', Path);
    if (P > 0) and TryStrToInt(Copy(Path, 9, P - 9), Number) and (Number >= 0) and (Number < TargetCount) then
      Loc.Target := Number;
    Path := Copy(Path, P + 1, MaxInt);
    if Path.StartsWith('.') then
      Path := Copy(Path, 2, MaxInt);
  end;
  if Loc.Target < 0 then
  begin
    for I := 0 to TargetCount - 1 do
      if (Msg.Target <> '') and (TargetName(I) = Msg.Target) then
        Loc.Target := I;
    if (Loc.Target < 0) and (TargetCount = 1) and (Msg.Target = '') and (Path <> '') and (Path <> 'swagger') then
      Loc.Target := 0;
  end;

  // segments "nom" ou "nom[N]"
  Segments := Path.Split(['.']);
  SetLength(Names, Length(Segments));
  SetLength(Indexes, Length(Segments));
  for I := 0 to High(Segments) do
  begin
    Part := Segments[I];
    Indexes[I] := -1;
    P := Pos('[', Part);
    Q := Pos(']', Part);
    if (P > 0) and (Q > P) and TryStrToInt(Copy(Part, P + 1, Q - P - 1), Number) then
    begin
      Indexes[I] := Number;
      Part := Copy(Part, 1, P - 1);
    end;
    Names[I] := Part;
  end;

  First := 0;
  if (Loc.Target >= 0) and (Length(Names) > 0) and (Names[0] = 'endpoints') then
  begin
    if Indexes[0] >= 0 then
    begin
      Choice := FEditor.GetEndpoints(Loc.Target);
      if (not Choice.All) and (Indexes[0] < Length(Choice.Keys)) then
        Loc.EndpointKey := Choice.Keys[Indexes[0]];
    end;
    First := 1;
  end;
  if Loc.EndpointKey = '' then
    Loc.EndpointKey := Msg.EndpointKey;

  // le champ dont le chemin est un debut du chemin restant (un "*" prend le nom de la section)
  if Path <> '' then
  begin
    Sections := GuiSections;
    for I := 0 to High(Sections) do
    begin
      if Sections[I].ForEndpoint <> (First = 1) then
        Continue;
      for J := 0 to High(Sections[I].Fields) do
      begin
        FieldPath := Sections[I].Fields[J].Path;
        if Length(FieldPath) > Length(Names) - First then
          Continue;
        Matches := True;
        Dynamic := '';
        for K := 0 to High(FieldPath) do
          if FieldPath[K] = '*' then
            Dynamic := Names[First + K]
          else if FieldPath[K] <> Names[First + K] then
            Matches := False;
        if Matches then
        begin
          Loc.Section := I;
          Loc.Field := J;
          Loc.Dynamic := Dynamic;
          Break;
        end;
      end;
      if Loc.Field >= 0 then
        Break;
    end;
  end;
  Result := (Loc.Target >= 0) or (Loc.Section >= 0) or (Loc.EndpointKey <> '');
end;

function TGuiSession.Suggestions(Kind: TGuiSuggest; const Key: string): TArray<string>;
var
  List: TList<string>;
  Info: TEndpointInfo;
  Name: string;
begin
  List := TList<string>.Create;
  try
    case Kind of
      gsTag:
        for Name in Tags do
          if Name <> '' then
            List.Add(Name);
      gsOperationId:
        for Info in FSwaggerEndpoints do
          if (Info.OperationId <> '') and not List.Contains(Info.OperationId) then
            List.Add(Info.OperationId);
      gsSchema:
        List.AddRange(FSchemas);
      gsRestParam:
        for Info in FSwaggerEndpoints do
          for Name in Info.Params do
            if (Name <> 'Body') and not List.Contains(Name) then
              List.Add(Name);
      gsEndpointParam:
        for Info in FSwaggerEndpoints do
          if Info.Key = Key then
            List.AddRange(Info.Params);
    end;
    Result := List.ToArray;
  finally
    List.Free;
  end;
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
