unit OpenApiGen.Bootstrap;

(* Amorcage des noms et du fragment de reponses (decision D29, jalon M6c), operation unique avant la bascule.

  Entrees : le swagger fusionne (celui de la cible) et un swagger edite a la main (OpenAPI 3.x tous deux). Les
  endpoints sont apparies par leur cle logique (methode + chemin sans /api/vN, {x} -> {}, D13). Pour chaque
  paire, descente parallele : service (premier tag), methode (operationId), parametres (meme position), puis les
  schemas du corps et de la reponse.

  - Un nom edite qui donne un autre nom Delphi final que celui du fusionne est propose : names.schema pour un
    schema, service, method et params par endpoint. Un schema fusionne apparie a deux noms edites differents
    arrete l'amorcage (E-BOOTSTRAP-AMBIGU).
  - Une reponse dont l'ensemble (nom, type) des proprietes a plat differe de celui du fusionne est routee vers le
    fragment : response { schema, replace } et copie du schema edite et de ses dependances dans le fragment. La
    descente s'arrete a la racine d'une reponse routee. Un schema du fragment qui porte le nom d'un schema du
    fusionne de structure differente est propose dans schemaReplacements.
  - Le calcul est sans effet de bord : il rend une proposition ; l'application (rien d'ecrit qui existe deja,
    D29) est dans OpenApiGen.Project. Limites : les noms des proprietes ne sont pas renommes (aucune table pour
    cela), les types inline des parametres ne sont pas compares (schemaReplacements se complete a la main),
    seuls les endpoints presents dans les deux documents sont traites. *)

interface

uses
  System.SysUtils, System.StrUtils, System.JSON,
  OpenApiGen.Options,
  OpenApiGen.Settings;

type
  TBootstrapEndpoint = record
    /// <summary>Cle d'endpoint du fusionne (normalisee).</summary>
    Key: string;
    Service: string;
    Method: string;
    Params: TArray<TNamePair>;
    /// <summary>Schema du fragment qui remplace la reponse ('' : pas de routage).</summary>
    ResponseSchema: string;
  end;

  TBootstrapProposal = class
  strict private
    FFragment: TJSONObject;
  public
    /// <summary>names.schema : nom du fusionne -> nom Delphi final.</summary>
    Schemas: TArray<TNamePair>;
    Endpoints: TArray<TBootstrapEndpoint>;
    SchemaReplacements: TArray<string>;
    /// <summary>Cles du fusionne sans equivalent dans le swagger edite.</summary>
    Unmatched: TArray<string>;
    constructor Create;
    destructor Destroy; override;
    /// <summary>Schemas du fragment propose : nom -> schema (JSON, copie du swagger edite).</summary>
    property Fragment: TJSONObject read FFragment;
  end;

/// <summary>Nom Delphi final d'un nom du swagger selon les regles de nommage (sans les tables de noms).</summary>
function FinalName(const Name: string; Naming: TNamingOptions): string;

/// <summary>Calcule la proposition pour les endpoints Keys (cles normalisees du fusionne). Leve EGeneratorError
/// (E-BOOTSTRAP-AMBIGU, E-REPONSE-INTROUVABLE, E-PARAM-ILLISIBLE si un document n'est pas OpenAPI 3.x).</summary>
function ComputeBootstrap(Merged, Edited: TJSONObject; Options: TBuilderOptions; const Keys: TArray<string>): TBootstrapProposal;

implementation

uses
  System.Character, System.Generics.Collections,
  OpenApiGen.Logging,
  OpenApiGen.EndpointKeys,
  OpenApiGen.CustomAnalyzer,
  OpenApiGen.DelphiWriter,
  OpenApiGen.Responses;

const
  ParamsRefPrefix = '#/components/parameters/';

constructor TBootstrapProposal.Create;
begin
  inherited Create;
  FFragment := TJSONObject.Create;
end;

destructor TBootstrapProposal.Destroy;
begin
  FFragment.Free;
  inherited;
end;

function FinalName(const Name: string; Naming: TNamingOptions): string;
var
  I: Integer;
begin
  Result := Name;
  for I := 1 to Length(Result) do
    if not (Result[I].IsDigit or Result[I].IsLetter or (Result[I] = '_')) then
      Result[I] := '_';
  if (Result <> '') and Result[1].IsDigit then
    Result := '_' + Result;
  if Naming.PascalCase then
    Result := ToPascalCase(Result);
  if Naming.FormatString <> '' then
    Result := Format(Naming.FormatString, [Result]);
  if TDelphiCodeGenerator.IsReservedWord(Result) then
    Result := '&' + Result;
end;

type
  TParamInfo = record
    Location: string;
    Name: string;
    Schema: TJSONValue;
  end;

  TBuilder = class
  strict private
    FMerged, FEdited: TJSONObject;
    FOptions: TBuilderOptions;
    FProposal: TBootstrapProposal;
    FPaired: TDictionary<string, string>;
    FVisited: TDictionary<string, Boolean>;
    FSchemas: TList<TNamePair>;
    FEndpoints: TList<TBootstrapEndpoint>;
    FReplacements: TList<string>;
    FUnmatched: TList<string>;
    function ComponentSchemas(Root: TJSONObject): TJSONObject;
    function Resolve(Root: TJSONObject; Value: TJSONValue): TJSONObject;
    function FindOperation(Root: TJSONObject; const Key: string; Logical: Boolean; out Item: TJSONObject): TJSONObject;
    function CollectParams(Root: TJSONObject; Item, Operation: TJSONObject): TArray<TParamInfo>;
    function BodySchema(Operation: TJSONObject): TJSONValue;
    function FirstTag(Operation: TJSONObject): string;
    function OperationId(Operation: TJSONObject): string;
    function SimpleType(Root: TJSONObject; Node: TJSONValue): string;
    procedure CollectPaths(Root: TJSONObject; Node: TJSONValue; const Prefix: string; Depth: Integer;
      Paths: TDictionary<string, string>; Stack: TList<string>);
    function DeepDiffers(MergedSchema, EditedSchema: TJSONValue): Boolean;
    procedure PairSchemas(MergedSchema, EditedSchema: TJSONValue);
    procedure AddSchemaName(const MergedName, EditedName: string);
    procedure CopyToFragment(const Name: string);
    procedure CopyRefs(Node: TJSONValue);
    procedure RouteResponse(var Endpoint: TBootstrapEndpoint; EditedSchema: TJSONValue; const OperationId: string);
    procedure ProcessEndpoint(const Key: string);
    procedure ComputeReplacements;
  public
    constructor Create(AMerged, AEdited: TJSONObject; AOptions: TBuilderOptions);
    destructor Destroy; override;
    function Run(const Keys: TArray<string>): TBootstrapProposal;
  end;

function StrOf(Obj: TJSONObject; const Name: string): string;
var
  Value: TJSONValue;
begin
  Result := '';
  if Obj = nil then
    Exit;
  Value := Obj.GetValue(Name);
  if (Value is TJSONString) and not (Value is TJSONNumber) then
    Result := TJSONString(Value).Value;
end;

procedure Ambiguous(const Text: string; const Key: string = '');
begin
  raise EGeneratorError.Create('E-BOOTSTRAP-AMBIGU', Text, Key);
end;

{ TBuilder }

constructor TBuilder.Create(AMerged, AEdited: TJSONObject; AOptions: TBuilderOptions);
begin
  inherited Create;
  FMerged := AMerged;
  FEdited := AEdited;
  FOptions := AOptions;
  FPaired := TDictionary<string, string>.Create;
  FVisited := TDictionary<string, Boolean>.Create;
  FSchemas := TList<TNamePair>.Create;
  FEndpoints := TList<TBootstrapEndpoint>.Create;
  FReplacements := TList<string>.Create;
  FUnmatched := TList<string>.Create;
end;

destructor TBuilder.Destroy;
begin
  FUnmatched.Free;
  FReplacements.Free;
  FEndpoints.Free;
  FSchemas.Free;
  FVisited.Free;
  FPaired.Free;
  inherited;
end;

function TBuilder.ComponentSchemas(Root: TJSONObject): TJSONObject;
var
  Components: TJSONValue;
begin
  Result := nil;
  Components := Root.GetValue('components');
  if Components is TJSONObject then
    if TJSONObject(Components).GetValue('schemas') is TJSONObject then
      Result := TJSONObject(TJSONObject(Components).GetValue('schemas'));
end;

// Suit les $ref de schemas (au plus quelques niveaux)
function TBuilder.Resolve(Root: TJSONObject; Value: TJSONValue): TJSONObject;
var
  Guard: Integer;
  Name: string;
  Schemas: TJSONObject;
begin
  Result := nil;
  Schemas := ComponentSchemas(Root);
  Guard := 0;
  while (Value is TJSONObject) and (Guard < 16) do
  begin
    Name := SchemaRefName(Value);
    if Name = '' then
      Exit(TJSONObject(Value));
    if (Schemas = nil) or not (Schemas.GetValue(Name) is TJSONObject) then
      Exit(nil);
    Value := Schemas.GetValue(Name);
    Inc(Guard);
  end;
end;

// Operation de Root pour une cle (exacte, ou logique si Logical) ; Item est son objet de chemin
function TBuilder.FindOperation(Root: TJSONObject; const Key: string; Logical: Boolean; out Item: TJSONObject): TJSONObject;
var
  Paths: TJSONValue;
  I, J: Integer;
  Found: string;
begin
  Result := nil;
  Item := nil;
  Paths := Root.GetValue('paths');
  if not (Paths is TJSONObject) then
    Exit;
  for I := 0 to TJSONObject(Paths).Count - 1 do
    if TJSONObject(Paths).Pairs[I].JsonValue is TJSONObject then
    begin
      Item := TJSONObject(TJSONObject(Paths).Pairs[I].JsonValue);
      for J := 0 to Item.Count - 1 do
        if Item.Pairs[J].JsonValue is TJSONObject then
        begin
          if not MatchText(Item.Pairs[J].JsonString.Value, ['get', 'put', 'post', 'delete', 'options', 'head', 'patch', 'trace']) then
            Continue;
          Found := EndpointKey(Item.Pairs[J].JsonString.Value, TJSONObject(Paths).Pairs[I].JsonString.Value);
          if Logical then
            Found := LogicalKey(Found);
          if Found = Key then
            Exit(TJSONObject(Item.Pairs[J].JsonValue));
        end;
    end;
  Item := nil;
end;

function TBuilder.CollectParams(Root: TJSONObject; Item, Operation: TJSONObject): TArray<TParamInfo>;
var
  List: TList<TParamInfo>;

  procedure AddFrom(Owner: TJSONObject);
  var
    Params: TJSONValue;
    I, J: Integer;
    Param: TJSONValue;
    Info: TParamInfo;
    Ref: string;
    Components, Table: TJSONValue;
  begin
    if Owner = nil then
      Exit;
    Params := Owner.GetValue('parameters');
    if not (Params is TJSONArray) then
      Exit;
    for I := 0 to TJSONArray(Params).Count - 1 do
    begin
      Param := TJSONArray(Params).Items[I];
      Ref := StrOf(TJSONObject(Param), '$ref');
      if Ref.StartsWith(ParamsRefPrefix) then
      begin
        Components := Root.GetValue('components');
        Table := nil;
        if Components is TJSONObject then
          Table := TJSONObject(Components).GetValue('parameters');
        if Table is TJSONObject then
          Param := TJSONObject(Table).GetValue(Ref.Substring(Length(ParamsRefPrefix)));
      end;
      if not (Param is TJSONObject) then
        Continue;
      Info.Location := StrOf(TJSONObject(Param), 'in');
      Info.Name := StrOf(TJSONObject(Param), 'name');
      Info.Schema := TJSONObject(Param).GetValue('schema');
      // l'operation prime sur le chemin pour le meme (emplacement, nom)
      for J := List.Count - 1 downto 0 do
        if (List[J].Location = Info.Location) and (List[J].Name = Info.Name) then
          List.Delete(J);
      List.Add(Info);
    end;
  end;

begin
  List := TList<TParamInfo>.Create;
  try
    AddFrom(Item);
    AddFrom(Operation);
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function TBuilder.BodySchema(Operation: TJSONObject): TJSONValue;
var
  Body, Content, Media: TJSONValue;
  I: Integer;
begin
  Result := nil;
  Body := Operation.GetValue('requestBody');
  if not (Body is TJSONObject) then
    Exit;
  Content := TJSONObject(Body).GetValue('content');
  if not (Content is TJSONObject) then
    Exit;
  for I := 0 to TJSONObject(Content).Count - 1 do
    if Pos('json', LowerCase(TJSONObject(Content).Pairs[I].JsonString.Value)) > 0 then
    begin
      Media := TJSONObject(Content).Pairs[I].JsonValue;
      if Media is TJSONObject then
        Exit(TJSONObject(Media).GetValue('schema'));
    end;
end;

function TBuilder.FirstTag(Operation: TJSONObject): string;
var
  Tags: TJSONValue;
begin
  Result := '';
  Tags := Operation.GetValue('tags');
  if (Tags is TJSONArray) and (TJSONArray(Tags).Count > 0) and (TJSONArray(Tags).Items[0] is TJSONString) then
    Result := TJSONString(TJSONArray(Tags).Items[0]).Value;
end;

function TBuilder.OperationId(Operation: TJSONObject): string;
begin
  Result := StrOf(Operation, 'operationId');
end;

// Type simple d'un schema ('' si le schema n'en declare pas : il vaut alors pour n'importe quel type)
function TBuilder.SimpleType(Root: TJSONObject; Node: TJSONValue): string;
var
  S: TJSONObject;
  Key: string;
  Branches: TJSONValue;
  I: Integer;
begin
  Result := '';
  S := Resolve(Root, Node);
  if S = nil then
    Exit;
  Result := StrOf(S, 'type');
  if Result <> '' then
    Exit;
  if S.GetValue('properties') is TJSONObject then
    Exit('object');
  if S.GetValue('items') <> nil then
    Exit('array');
  for Key in ['anyOf', 'oneOf', 'allOf'] do
  begin
    Branches := S.GetValue(Key);
    if Branches is TJSONArray then
      for I := 0 to TJSONArray(Branches).Count - 1 do
      begin
        Result := SimpleType(Root, TJSONArray(Branches).Items[I]);
        if (Result <> '') and (Result <> 'null') then
          Exit;
      end;
  end;
  Result := '';
end;

// Liste a plat des chemins de proprietes (tableaux marques []), $ref et compositions suivis dans toutes leurs
// branches, profondeur 40 (releve M1) ; additionalProperties n'est pas compte
procedure TBuilder.CollectPaths(Root: TJSONObject; Node: TJSONValue; const Prefix: string; Depth: Integer;
  Paths: TDictionary<string, string>; Stack: TList<string>);
var
  RefN, Key, Path, Kind: string;
  S: TJSONObject;
  Props, Branches: TJSONValue;
  I: Integer;
begin
  if Depth > 40 then
    Exit;
  RefN := SchemaRefName(Node);
  if RefN <> '' then
  begin
    if Stack.Contains(RefN) then
      Exit;
    Stack.Add(RefN);
  end;
  try
    S := Resolve(Root, Node);
    if S = nil then
      Exit;
    for Key in ['allOf', 'anyOf', 'oneOf'] do
    begin
      Branches := S.GetValue(Key);
      if Branches is TJSONArray then
        for I := 0 to TJSONArray(Branches).Count - 1 do
          CollectPaths(Root, TJSONArray(Branches).Items[I], Prefix, Depth + 1, Paths, Stack);
    end;
    Props := S.GetValue('properties');
    if Props is TJSONObject then
      for I := 0 to TJSONObject(Props).Count - 1 do
      begin
        Path := Prefix;
        if Path <> '' then
          Path := Path + '.';
        Path := Path + TJSONObject(Props).Pairs[I].JsonString.Value;
        Kind := SimpleType(Root, TJSONObject(Props).Pairs[I].JsonValue);
        if (not Paths.ContainsKey(Path)) or (Paths[Path] = '') then
          Paths.AddOrSetValue(Path, Kind);
        CollectPaths(Root, TJSONObject(Props).Pairs[I].JsonValue, Path, Depth + 1, Paths, Stack);
      end;
    if S.GetValue('items') is TJSONObject then
    begin
      Path := Prefix + '[]';
      Kind := SimpleType(Root, S.GetValue('items'));
      if (not Paths.ContainsKey(Path)) or (Paths[Path] = '') then
        Paths.AddOrSetValue(Path, Kind);
      CollectPaths(Root, S.GetValue('items'), Path, Depth + 1, Paths, Stack);
    end;
  finally
    if RefN <> '' then
      Stack.Remove(RefN);
  end;
end;

// Les deux reponses ont-elles des chemins de proprietes differents, ou un type simple different des deux cotes ?
function TBuilder.DeepDiffers(MergedSchema, EditedSchema: TJSONValue): Boolean;
var
  A, B: TDictionary<string, string>;
  Stack: TList<string>;
  Pair: TPair<string, string>;
  Other: string;
begin
  A := TDictionary<string, string>.Create;
  B := TDictionary<string, string>.Create;
  Stack := TList<string>.Create;
  try
    CollectPaths(FMerged, MergedSchema, '', 0, A, Stack);
    Stack.Clear;
    CollectPaths(FEdited, EditedSchema, '', 0, B, Stack);
    Result := A.Count <> B.Count;
    if not Result then
      for Pair in A do
        if not B.TryGetValue(Pair.Key, Other) then
          Exit(True)
        else if (Pair.Value <> '') and (Other <> '') and (Pair.Value <> Other) then
          Exit(True);
  finally
    Stack.Free;
    B.Free;
    A.Free;
  end;
end;

procedure TBuilder.AddSchemaName(const MergedName, EditedName: string);
var
  Previous: string;
  Pair: TNamePair;
  Naming: TNamingOptions;
  Final: string;
begin
  Naming := FOptions.DtoOptions.ClassNaming;
  Final := FinalName(EditedName, Naming);
  if FPaired.TryGetValue(MergedName, Previous) then
  begin
    if FinalName(Previous, Naming) <> Final then
      Ambiguous(Format('The schema "%s" of the merged document is paired with "%s" and with "%s" in the edited document',
        [MergedName, Previous, EditedName]));
    Exit;
  end;
  FPaired.Add(MergedName, EditedName);
  if Final <> FinalName(MergedName, Naming) then
  begin
    Pair.Name := MergedName;
    Pair.Value := Final;
    FSchemas.Add(Pair);
  end;
end;

// Descente parallele : memes proprietes (par nom), memes elements de tableau
procedure TBuilder.PairSchemas(MergedSchema, EditedSchema: TJSONValue);
var
  MergedName, EditedName, Visit: string;
  M, E: TJSONObject;
  I: Integer;
  Name: string;
  MergedProps, EditedProps: TJSONValue;
begin
  if not ((MergedSchema is TJSONObject) and (EditedSchema is TJSONObject)) then
    Exit;
  MergedName := SchemaRefName(MergedSchema);
  EditedName := SchemaRefName(EditedSchema);
  if (MergedName <> '') and (EditedName <> '') then
  begin
    Visit := MergedName + '|' + EditedName;
    if FVisited.ContainsKey(Visit) then
      Exit;
    FVisited.Add(Visit, True);
    AddSchemaName(MergedName, EditedName);
  end;
  M := Resolve(FMerged, MergedSchema);
  E := Resolve(FEdited, EditedSchema);
  if (M = nil) or (E = nil) then
    Exit;
  MergedProps := M.GetValue('properties');
  EditedProps := E.GetValue('properties');
  if (MergedProps is TJSONObject) and (EditedProps is TJSONObject) then
    for I := 0 to TJSONObject(EditedProps).Count - 1 do
    begin
      Name := TJSONObject(EditedProps).Pairs[I].JsonString.Value;
      PairSchemas(TJSONObject(MergedProps).GetValue(Name), TJSONObject(EditedProps).Pairs[I].JsonValue);
    end;
  PairSchemas(M.GetValue('items'), E.GetValue('items'));
  if (M.GetValue('additionalProperties') is TJSONObject) and (E.GetValue('additionalProperties') is TJSONObject) then
    PairSchemas(M.GetValue('additionalProperties'), E.GetValue('additionalProperties'));
end;

procedure TBuilder.CopyRefs(Node: TJSONValue);
var
  I: Integer;
begin
  if Node is TJSONObject then
  begin
    for I := 0 to TJSONObject(Node).Count - 1 do
      if TJSONObject(Node).Pairs[I].JsonString.Value = '$ref' then
      begin
        if SchemaRefName(Node) <> '' then
          CopyToFragment(SchemaRefName(Node));
      end
      else
        CopyRefs(TJSONObject(Node).Pairs[I].JsonValue);
  end
  else if Node is TJSONArray then
    for I := 0 to TJSONArray(Node).Count - 1 do
      CopyRefs(TJSONArray(Node).Items[I]);
end;

// Copie le schema Name du swagger edite et ses dependances dans le fragment propose
procedure TBuilder.CopyToFragment(const Name: string);
var
  Schemas: TJSONObject;
  Source: TJSONValue;
  Copy: TJSONValue;
begin
  if FProposal.Fragment.GetValue(Name) <> nil then
    Exit;
  Schemas := ComponentSchemas(FEdited);
  if Schemas <> nil then
    Source := Schemas.GetValue(Name)
  else
    Source := nil;
  if not (Source is TJSONObject) then
    raise EGeneratorError.Create('E-REPONSE-INTROUVABLE',
      Format('The schema "%s" is referenced by the edited document but not defined in it', [Name]), '', 'components.schemas.' + Name);
  Copy := TJSONValue(Source.Clone);
  FProposal.Fragment.AddPair(Name, Copy);
  CopyRefs(Copy);
end;

procedure TBuilder.RouteResponse(var Endpoint: TBootstrapEndpoint; EditedSchema: TJSONValue; const OperationId: string);
var
  Name: string;
begin
  Name := SchemaRefName(EditedSchema);
  if Name <> '' then
    CopyToFragment(Name)
  else
  begin
    // reponse ecrite en ligne dans le swagger edite : un schema nomme d'apres l'operation
    Name := ToPascalCase(OperationId) + 'Response';
    if FProposal.Fragment.GetValue(Name) = nil then
    begin
      FProposal.Fragment.AddPair(Name, TJSONValue(EditedSchema.Clone));
      CopyRefs(FProposal.Fragment.GetValue(Name));
    end;
  end;
  Endpoint.ResponseSchema := Name;
end;

procedure TBuilder.ProcessEndpoint(const Key: string);
var
  MergedOp, EditedOp, MergedItem, EditedItem: TJSONObject;
  Endpoint: TBootstrapEndpoint;
  MergedParams, EditedParams: TArray<TParamInfo>;
  Used: array of Boolean;
  Match: array of Integer;
  LeftE, LeftM: TList<Integer>;
  Location, Base: string;
  I, J: Integer;
  Pair: TNamePair;
  Params: TList<TNamePair>;
  MergedSchema, EditedSchema: TJSONValue;
  TagM, TagE, IdM, IdE: string;
  Naming: TNamingOptions;
begin
  MergedOp := FindOperation(FMerged, Key, False, MergedItem);
  if MergedOp = nil then
    Exit; // E-ENDPOINT-DISPARU sera signale par la selection
  // la cle exacte d'abord : deux chemins qui ne different que par le nom d'un parametre ({id}, {numero}) ont la
  // meme cle logique et ne doivent pas etre apparies au meme endpoint edite
  EditedOp := FindOperation(FEdited, Key, False, EditedItem);
  if EditedOp = nil then
    EditedOp := FindOperation(FEdited, LogicalKey(Key), True, EditedItem);
  if EditedOp = nil then
  begin
    FUnmatched.Add(Key);
    Exit;
  end;

  Endpoint := Default(TBootstrapEndpoint);
  Endpoint.Key := Key;

  // service (modes a tags) et methode
  if FOptions.ServiceOptions.SolvingMode = TServiceSolvingMode.MultipleClientsFromFirstTagAndOperationId then
  begin
    Naming := FOptions.ServiceOptions.ServiceNaming;
    TagM := FirstTag(MergedOp);
    TagE := FirstTag(EditedOp);
    if (TagM <> '') and (TagE <> '') and (FinalName(TagM, Naming) <> FinalName(TagE, Naming)) then
      Endpoint.Service := FinalName(TagE, Naming);
  end;
  Naming := FOptions.ServiceOptions.MethodNaming;
  IdM := OperationId(MergedOp);
  IdE := OperationId(EditedOp);
  if (IdM <> '') and (IdE <> '') and (FinalName(IdM, Naming) <> FinalName(IdE, Naming)) then
    Endpoint.Method := FinalName(IdE, Naming);

  // parametres : meme emplacement et meme nom d'abord ; ce qui reste est apparie dans l'ordre, par emplacement,
  // seulement s'il en reste autant de chaque cote (sinon un parametre ajoute ou retire fausserait l'appariement)
  MergedParams := CollectParams(FMerged, MergedItem, MergedOp);
  EditedParams := CollectParams(FEdited, EditedItem, EditedOp);
  SetLength(Used, Length(MergedParams));
  SetLength(Match, Length(EditedParams));
  for I := 0 to High(EditedParams) do
  begin
    Match[I] := -1;
    for J := 0 to High(MergedParams) do
      if (not Used[J]) and (MergedParams[J].Location = EditedParams[I].Location) and (MergedParams[J].Name = EditedParams[I].Name) then
      begin
        Match[I] := J;
        Used[J] := True;
        Break;
      end;
  end;
  for Location in ['path', 'query', 'header', 'cookie'] do
  begin
    LeftE := TList<Integer>.Create;
    LeftM := TList<Integer>.Create;
    try
      for I := 0 to High(EditedParams) do
        if (Match[I] < 0) and (EditedParams[I].Location = Location) then
          LeftE.Add(I);
      for J := 0 to High(MergedParams) do
        if (not Used[J]) and (MergedParams[J].Location = Location) then
          LeftM.Add(J);
      if (LeftE.Count = LeftM.Count) then
        for I := 0 to LeftE.Count - 1 do
        begin
          Match[LeftE[I]] := LeftM[I];
          Used[LeftM[I]] := True;
        end;
    finally
      LeftM.Free;
      LeftE.Free;
    end;
  end;
  Params := TList<TNamePair>.Create;
  try
    for I := 0 to High(EditedParams) do
      if Match[I] >= 0 then
      begin
        J := Match[I];
        PairSchemas(MergedParams[J].Schema, EditedParams[I].Schema);
        if FinalName(EditedParams[I].Name, FOptions.ServiceOptions.ParamNaming) <>
          FinalName(MergedParams[J].Name, FOptions.ServiceOptions.ParamNaming) then
        begin
          Pair.Name := MergedParams[J].Name;
          Pair.Value := FinalName(EditedParams[I].Name, FOptions.ServiceOptions.ParamNaming);
          Params.Add(Pair);
        end;
      end;
    Endpoint.Params := Params.ToArray;
  finally
    Params.Free;
  end;

  // corps de requete
  MergedSchema := BodySchema(MergedOp);
  EditedSchema := BodySchema(EditedOp);
  if (MergedSchema <> nil) and (EditedSchema <> nil) then
    PairSchemas(MergedSchema, EditedSchema);

  // reponse
  Base := IdE;
  if Base = '' then
    Base := IdM;
  if Base = '' then
    Base := 'Endpoint';
  MergedSchema := ResponseSchemaOf(FMerged, MergedOp);
  EditedSchema := ResponseSchemaOf(FEdited, EditedOp);
  if EditedSchema <> nil then
  begin
    if (MergedSchema = nil) or DeepDiffers(MergedSchema, EditedSchema) then
      RouteResponse(Endpoint, EditedSchema, Base)
    else
      PairSchemas(MergedSchema, EditedSchema);
  end;

  if (Endpoint.Service <> '') or (Endpoint.Method <> '') or (Length(Endpoint.Params) > 0) or (Endpoint.ResponseSchema <> '') then
    FEndpoints.Add(Endpoint);
end;

procedure TBuilder.ComputeReplacements;
var
  I: Integer;
  Name: string;
  MergedSchemas: TJSONObject;
begin
  MergedSchemas := ComponentSchemas(FMerged);
  if MergedSchemas = nil then
    Exit;
  for I := 0 to FProposal.Fragment.Count - 1 do
  begin
    Name := FProposal.Fragment.Pairs[I].JsonString.Value;
    if MergedSchemas.GetValue(Name) is TJSONObject then
      if DeepDiffers(MergedSchemas.GetValue(Name), FProposal.Fragment.Pairs[I].JsonValue) then
        FReplacements.Add(Name);
  end;
end;

function TBuilder.Run(const Keys: TArray<string>): TBootstrapProposal;
var
  Key: string;
begin
  FProposal := TBootstrapProposal.Create;
  try
    for Key in Keys do
      ProcessEndpoint(Key);
    ComputeReplacements;
    FProposal.Schemas := FSchemas.ToArray;
    FProposal.Endpoints := FEndpoints.ToArray;
    FProposal.SchemaReplacements := FReplacements.ToArray;
    FProposal.Unmatched := FUnmatched.ToArray;
  except
    FProposal.Free;
    raise;
  end;
  Result := FProposal;
end;

function ComputeBootstrap(Merged, Edited: TJSONObject; Options: TBuilderOptions; const Keys: TArray<string>): TBootstrapProposal;
var
  Builder: TBuilder;
begin
  if (Merged.GetValue('openapi') = nil) or (Edited.GetValue('openapi') = nil) then
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE', 'The bootstrap reads OpenAPI 3.x documents only (merged and edited)');
  Builder := TBuilder.Create(Merged, Edited, Options);
  try
    Result := Builder.Run(Keys);
  finally
    Builder.Free;
  end;
end;

end.
