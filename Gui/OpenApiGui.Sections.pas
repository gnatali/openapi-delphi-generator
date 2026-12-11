unit OpenApiGui.Sections;

(* Description des formulaires par section de OpenApiDelphiGenGui (decision D35), sans VCL : quelles valeurs du
  parametrage chaque onglet edite, leur forme, leur portee (racine, cible, entree d'endpoint) et un exemple.
  La fiche construit ses controles depuis cette liste ; les tests y verifient que chaque champ ecrit un
  parametrage que le chargeur strict accepte.

  Un chemin peut contenir "*" : il designe un objet dont le nom est choisi dans la section (un service de
  checkError). *)

interface

uses
  OpenApiGen.SettingsEditor;

type
  /// <summary>D'ou viennent les valeurs proposees pour un champ (noms lus dans le swagger).</summary>
  TGuiSuggest = (gsNone, gsTag, gsOperationId, gsSchema, gsRestParam, gsEndpointParam);

  TGuiField = record
    Caption: string;
    Scope: TFieldScope;
    Path: TArray<string>;
    Kind: TFieldKind;
    /// <summary>Noms des membres (fkPairArray) ou cles permises (fkKeyedArray).</summary>
    Aux: TArray<string>;
    /// <summary>Valeurs permises (liste deroulante) ; vide = saisie libre.</summary>
    Choices: TArray<string>;
    /// <summary>Exemple : indice affiche dans le champ vide, et valeur d'essai des tests.</summary>
    Example: string;
    /// <summary>Explication courte, en info-bulle du champ.</summary>
    Hint: string;
    /// <summary>Titres des deux colonnes de la grille (tables et tableaux de paires).</summary>
    Col1, Col2: string;
    /// <summary>Noms du swagger proposes pour ce champ.</summary>
    Suggest: TGuiSuggest;
  end;

  TGuiSection = record
    Caption: string;
    /// <summary>Section d'un endpoint (formulaire sous la liste) et non d'une cible.</summary>
    ForEndpoint: Boolean;
    /// <summary>Chemin (portee cible) de l'objet dont les enfants sont les "*" des champs ; vide = aucun.</summary>
    DynamicPath: TArray<string>;
    DynamicCaption: string;
    DynamicExample: string;
    /// <summary>Phrase d'explication affichee en haut de l'onglet.</summary>
    Help: string;
    /// <summary>Section rarement utile : regroupee sous l'onglet Advanced.</summary>
    Advanced: Boolean;
    Fields: TArray<TGuiField>;
  end;

/// <summary>Les sections, dans l'ordre des onglets (la section de l'endpoint est la derniere).</summary>
function GuiSections: TArray<TGuiSection>;

/// <summary>Le chemin du champ avec "*" remplace par Dynamic.</summary>
function FieldPath(const Field: TGuiField; const Dynamic: string): TArray<string>;

implementation

function Strs(const Items: array of string): TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Length(Items));
  for I := 0 to High(Items) do
    Result[I] := Items[I];
end;

function Field(const Caption: string; Scope: TFieldScope; const Path: array of string; Kind: TFieldKind;
  const Example: string; const Choices: array of string; const Aux: array of string): TGuiField;
begin
  Result := Default(TGuiField);
  Result.Caption := Caption;
  Result.Scope := Scope;
  Result.Path := Strs(Path);
  Result.Kind := Kind;
  Result.Example := Example;
  Result.Choices := Strs(Choices);
  Result.Aux := Strs(Aux);
end;

function Fields(const Items: array of TGuiField): TArray<TGuiField>;
var
  I: Integer;
begin
  SetLength(Result, Length(Items));
  for I := 0 to High(Items) do
    Result[I] := Items[I];
end;

function PathKey(const Field: TGuiField): string;
var
  Part: string;
begin
  Result := '';
  for Part in Field.Path do
    if Result = '' then
      Result := Part
    else
      Result := Result + '.' + Part;
end;

procedure Describe(var Field: TGuiField; const Hint, Col1, Col2: string; Suggest: TGuiSuggest);
begin
  Field.Hint := Hint;
  Field.Col1 := Col1;
  Field.Col2 := Col2;
  Field.Suggest := Suggest;
end;

// Textes d'aide et propositions du swagger, par chemin de champ (la structure des champs reste dans GuiSections)
procedure Annotate(var List: TArray<TGuiSection>);
var
  S, F: Integer;
  Key: string;
begin
  for S := 0 to High(List) do
  begin
    if List[S].Caption = 'Client' then
      List[S].Advanced := True
    else if List[S].Caption = 'CheckError' then
      List[S].Advanced := True
    else if List[S].Caption = 'Test project' then
      List[S].Advanced := True;
    if List[S].Caption = 'General' then
      List[S].Help := 'Where the swagger is, where the files are written and how the generated units are named. ' +
        'Paths are relative to the settings file.'
    else if List[S].Caption = 'Units and types' then
      List[S].Help := 'Units added to the uses clauses of the generated units, and the types you declare yourself.'
    else if List[S].Caption = 'Names' then
      List[S].Help := 'Force a Delphi name for a swagger name (the left column), for the whole target. A name chosen for ' +
        'one endpoint only is set in the Endpoints tab. Use Add to pick a name found in the swagger.'
    else if List[S].Caption = 'Responses' then
      List[S].Help := 'Adapt the responses of the swagger with fragment files (OpenAPI 3 only) and replace schemas ' +
        'by hand-written ones.'
    else if List[S].Caption = 'Client' then
      List[S].Help := 'A configuration class of your own for the client: its constructor parameters and how the ' +
        'class is built. Leave empty to get the generated configuration class.'
    else if List[S].Caption = 'CheckError' then
      List[S].Help := 'Per service, the exception raised on an HTTP error and the messages by status code.'
    else if List[S].Caption = 'Test project' then
      List[S].Help := 'A small VCL project that calls every endpoint with values you type. Only the call table is ' +
        'regenerated; the project files are never overwritten.'
    else if List[S].Caption = 'Endpoint' then
      List[S].Help := '';
    for F := 0 to High(List[S].Fields) do
    begin
      Key := PathKey(List[S].Fields[F]);
      if List[S].ForEndpoint then
        Key := 'endpoint.' + Key;
      if Key = 'swagger' then
        Describe(List[S].Fields[F], 'Swagger or OpenAPI file, relative to the settings file', '', '', gsNone)
      else if Key = 'maxUrlLength' then
        Describe(List[S].Fields[F], 'Longest URL before a split request is cut into batches (256 to 65535)', '', '', gsNone)
      else if Key = 'keyTypes' then
        Describe(List[S].Fields[F], 'Key type of a dictionary: String or Integer', 'Schema.property', 'Type', gsNone)
      else if Key = 'names.service' then
        Describe(List[S].Fields[F], 'Swagger tag and the service name it becomes', 'Swagger tag', 'Delphi name', gsTag)
      else if Key = 'names.method' then
        Describe(List[S].Fields[F], 'operationId and the method name it becomes', 'operationId', 'Delphi name', gsOperationId)
      else if Key = 'names.param' then
        Describe(List[S].Fields[F], 'REST parameter name and the Delphi name it becomes', 'REST name', 'Delphi name', gsRestParam)
      else if Key = 'names.schema' then
        Describe(List[S].Fields[F], 'Swagger schema and the complete Delphi class name (TAnimal)', 'Schema', 'Delphi name', gsSchema)
      else if Key = 'interfaceGuids' then
        Describe(List[S].Fields[F], 'GUID of each generated interface, by interface name', 'Interface', 'GUID', gsNone)
      else if Key = 'schemaReplacements' then
        Describe(List[S].Fields[F], 'Schemas that you declare yourself instead of generating them', '', '', gsSchema)
      else if Key = 'clientConfig.constructorParams' then
        Describe(List[S].Fields[F], 'Parameters of the client constructor', 'Name', 'Type', gsNone)
      else if Key = 'classes.restService' then
        Describe(List[S].Fields[F], 'Class every service derives from. Empty = TRestService', '', '', gsNone)
      else if Key = 'classes.restServiceBase' then
        Describe(List[S].Fields[F], 'Ancestor of that class, written by hand (overrides CheckError for every service). ' +
          'Empty = TCustomRestService', '', '', gsNone)
      else if Key = 'classes.restServiceUnit' then
        Describe(List[S].Fields[F], 'Unit of the hand-written ancestor, added to the client unit uses', '', '', gsNone)
      else if Key = 'classes.jsonConverter' then
        Describe(List[S].Fields[F], 'Name of the generated JSON converter. Empty = TJsonConverter', '', '', gsNone)
      else if Key = 'externalTypes' then
        Describe(List[S].Fields[F], 'Array types (stringArray) or list classes (stringList) declared by hand in a model ' +
          'unit uses: not generated, their JSON converters are', '', '', gsNone)
      else if Key = 'clientConfig.args' then
        Describe(List[S].Fields[F], 'Arguments given to the configuration constructor: a parameter or a Pascal literal',
          'param or literal', 'Value', gsNone)
      else if Key = 'checkError.*.statuses' then
        Describe(List[S].Fields[F], 'Message by HTTP status code', 'Status', 'Message', gsNone)
      else if Key = 'endpoint.service' then
        Describe(List[S].Fields[F], 'Service of this endpoint (tag modes only). Empty = the default shown in grey', '', '', gsNone)
      else if Key = 'endpoint.method' then
        Describe(List[S].Fields[F], 'Delphi method name. Empty = the default shown in grey', '', '', gsNone)
      else if Key = 'endpoint.params' then
        Describe(List[S].Fields[F], 'Delphi name of each parameter of this endpoint (the body is Body)', 'REST name', 'Delphi name', gsEndpointParam)
      else if Key = 'endpoint.response.schema' then
        Describe(List[S].Fields[F], 'Schema of the response, taken from a response fragment', '', '', gsSchema)
      else if Key = 'endpoint.urlSplit.param' then
        Describe(List[S].Fields[F], 'The array query parameter to split into several requests', '', '', gsEndpointParam);
    end;
  end;
end;

function GuiSections: TArray<TGuiSection>;
var
  S: TGuiSection;
  List: TArray<TGuiSection>;

  procedure Add;
  begin
    SetLength(List, Length(List) + 1);
    List[High(List)] := S;
    S := Default(TGuiSection);
  end;

begin
  List := nil;
  S := Default(TGuiSection);

  S.Caption := 'General';
  S.Fields := Fields([
    Field('Swagger file', fsRoot, ['swagger'], fkString, '..\swagger.json', [], []),
    Field('Target name', fsTarget, ['name'], fkString, 'V3', [], []),
    Field('Output folder', fsTarget, ['outputDir'], fkString, '..\src', [], []),
    Field('Client unit', fsTarget, ['units', 'client'], fkString, 'My.Api.Client', [], []),
    Field('Model unit', fsTarget, ['units', 'model'], fkString, 'My.Api.Modele', [], []),
    Field('JSON unit', fsTarget, ['units', 'json'], fkString, 'My.Api.Json', [], []),
    Field('Encoding', fsTarget, ['output', 'encoding'], fkString, 'utf-8-bom', ['utf-8', 'utf-8-bom'], []),
    Field('No forward declarations', fsTarget, ['output', 'noForwardDecls'], fkBool, 'true', ['true', 'false'], []),
    Field('Maximum URL length', fsTarget, ['maxUrlLength'], fkInt, '2000', [], [])]);
  Add;

  S.Caption := 'Units and types';
  S.Fields := Fields([
    Field('Client unit uses', fsTarget, ['uses', 'client'], fkList, 'API.Types', [], []),
    Field('Model unit uses', fsTarget, ['uses', 'model'], fkList, 'API.Types', [], []),
    Field('JSON unit uses', fsTarget, ['uses', 'json'], fkList, 'API.Types', [], []),
    Field('External array and list types', fsTarget, ['externalTypes'], fkList, 'stringArray', [], []),
    Field('Dictionary key types', fsTarget, ['keyTypes'], fkTable, 'Schema.property=Integer', [], [])]);
  Add;

  S.Caption := 'Names';
  S.Fields := Fields([
    Field('Services', fsTarget, ['names', 'service'], fkTable, 'swagger_tag=Final', [], []),
    Field('Methods', fsTarget, ['names', 'method'], fkTable, 'operationId=FinalName', [], []),
    Field('Parameters', fsTarget, ['names', 'param'], fkTable, 'rest_name=FinalName', [], []),
    Field('Schemas', fsTarget, ['names', 'schema'], fkTable, 'SchemaName=TFinalName', [], []),
    Field('Interface GUIDs', fsTarget, ['interfaceGuids'], fkTable,
      'IItemsService={5B0F1A10-0901-4C2A-9D11-A1B2C3D4E5FF}', [], [])]);
  Add;

  S.Caption := 'Responses';
  S.Fields := Fields([
    Field('Response fragment files', fsTarget, ['responseFragments'], fkList, 'fragment.json', [], []),
    Field('Replaced schemas', fsTarget, ['schemaReplacements'], fkList, 'StairAngle', [], [])]);
  Add;

  S.Caption := 'Client';
  S.Fields := Fields([
    Field('Config class', fsTarget, ['clientConfig', 'class'], fkString, 'TMyConfig', [], []),
    Field('Config unit', fsTarget, ['clientConfig', 'unit'], fkString, 'My.Config', [], []),
    Field('Add IsValide', fsTarget, ['clientConfig', 'isValide'], fkBool, 'true', ['true', 'false'], []),
    Field('Constructor parameters', fsTarget, ['clientConfig', 'constructorParams'], fkPairArray, 'pURL=String', [],
      ['name', 'type']),
    Field('Config constructor arguments', fsTarget, ['clientConfig', 'args'], fkKeyedArray, 'param=pURL', [],
      ['param', 'literal']),
    Field('Service base class', fsTarget, ['classes', 'restService'], fkString, 'TMyRestService', [], []),
    Field('Its hand-written ancestor', fsTarget, ['classes', 'restServiceBase'], fkString, 'TMyRestBase', [], []),
    Field('Ancestor unit', fsTarget, ['classes', 'restServiceUnit'], fkString, 'My.Rest', [], []),
    Field('JSON converter class', fsTarget, ['classes', 'jsonConverter'], fkString, 'TMyJsonConverter', [], [])]);
  Add;

  S.Caption := 'CheckError';
  S.DynamicPath := Strs(['checkError']);
  S.DynamicCaption := 'Service';
  S.DynamicExample := 'Items';
  S.Fields := Fields([
    Field('Exception class', fsTarget, ['checkError', '*', 'exception'], fkString, 'EMyError', [], []),
    Field('Exception unit', fsTarget, ['checkError', '*', 'unit'], fkString, 'My.Types', [], []),
    Field('Status messages', fsTarget, ['checkError', '*', 'statuses'], fkTable, '502=Service unavailable', [], []),
    Field('Default message', fsTarget, ['checkError', '*', 'default'], fkString, 'Request failed', [], [])]);
  Add;

  S.Caption := 'Test project';
  S.Fields := Fields([
    Field('Project folder', fsTarget, ['testProject', 'dir'], fkString, '..\test', [], []),
    Field('Project name', fsTarget, ['testProject', 'name'], fkString, 'MyApiTest', [], []),
    Field('Default base URL', fsTarget, ['testProject', 'baseUrl'], fkString, 'https://api.example.com', [], []),
    Field('Unit search path', fsTarget, ['testProject', 'searchPath'], fkList, '..\Dist', [], []),
    Field('Client constructor arguments', fsTarget, ['testProject', 'constructorArgs'], fkList, '''my-key''', [], [])]);
  Add;

  S.Caption := 'Endpoint';
  S.ForEndpoint := True;
  S.Fields := Fields([
    Field('Service', fsEndpoint, ['service'], fkString, 'Items', [], []),
    Field('Method', fsEndpoint, ['method'], fkString, 'ListItems', [], []),
    Field('Parameters', fsEndpoint, ['params'], fkTable, 'rest_name=FinalName', [], []),
    Field('Response schema', fsEndpoint, ['response', 'schema'], fkString, 'ItemList', [], []),
    Field('Response mode', fsEndpoint, ['response', 'mode'], fkString, 'replace', ['replace', 'enrich'], []),
    Field('Split parameter', fsEndpoint, ['urlSplit', 'param'], fkString, 'codes', [], []),
    Field('Split merge', fsEndpoint, ['urlSplit', 'merge'], fkString, 'list', ['list', 'dictionary'], []),
    Field('Split property', fsEndpoint, ['urlSplit', 'property'], fkString, 'Message', [], []),
    Field('Split ignored statuses', fsEndpoint, ['urlSplit', 'ignoreStatus'], fkIntList, '404', [], [])]);
  Add;

  Annotate(List);
  Result := List;
end;

function FieldPath(const Field: TGuiField; const Dynamic: string): TArray<string>;
var
  I: Integer;
begin
  Result := Copy(Field.Path);
  for I := 0 to High(Result) do
    if Result[I] = '*' then
      Result[I] := Dynamic;
end;

end.
