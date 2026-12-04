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
  end;

  TGuiSection = record
    Caption: string;
    /// <summary>Section d'un endpoint (formulaire sous la liste) et non d'une cible.</summary>
    ForEndpoint: Boolean;
    /// <summary>Chemin (portee cible) de l'objet dont les enfants sont les "*" des champs ; vide = aucun.</summary>
    DynamicPath: TArray<string>;
    DynamicCaption: string;
    DynamicExample: string;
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
    Field('External array types', fsTarget, ['externalTypes'], fkList, 'stringArray', [], []),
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
      ['param', 'literal'])]);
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
