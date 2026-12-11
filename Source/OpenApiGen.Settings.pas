unit OpenApiGen.Settings;

(* Fichier de parametrage (decisions D2, D3, D7, D13, D15, D17) : un fichier JSON a cote du swagger, entierement
  declaratif. Le chargeur est strict : cle inconnue, null ou type inattendu sont des erreurs typees qui
  portent le chemin JSON de la faute (targets[0].units.client).

  Format (version 1) :
  { "version": 1, "swagger": "x.json", "options": { ...options du generateur... },
    "targets": [ { "name": "V3", "outputDir": "out",
                   "units": { "client": "A.Client", "model": "A.Modele", "json": "A.Json" },
                   "interfaceGuids": { "IStoreService": "{GUID}" },
                   "names": { "service": {}, "method": {}, "param": {}, "schema": {} },
                   "keyTypes": { "Schema.property": "Integer" }, "externalTypes": [ "stringArray" ],
                   "clientConfig": { "class": "TMyConfig", "unit": "My.Config", "isValide": true,
                                     "constructorParams": [ { "name": "pURL", "type": "String" } ],
                                     "args": [ { "param": "pURL" }, { "literal": "text" } ] },
                   "checkError": { "Service": { "exception": "EMyError", "unit": "My.Types",
                                                "statuses": { "502": "text" }, "default": "text" } },
                   "maxUrlLength": 2000,
                   "responseFragments": [ "fragment.json" ], "schemaReplacements": [ "Name" ],
                   "endpoints": "all" | [ { "key": "GET /pets/{id}", "service": "S", "method": "M", "params": { "rest_name": "Nom" },
                                              "response": { "schema": "Name", "mode": "replace|enrich" },
                                              "urlSplit": { "param": "rest_name", "merge": "list|dictionary", "property": "Message",
                                                            "ignoreStatus": [ 404 ] } } ] } ] }
  Les chemins sont relatifs au dossier du fichier de parametrage. *)

interface

uses
  System.SysUtils, System.Generics.Collections,
  OpenApiGen.Options, OpenApiGen.Responses;

const
  SettingsVersion = 1;

type
  TNamePair = record
    Name: string;
    Value: string;
  end;

  TStatusText = record
    Code: Integer;
    Text: string;
  end;

  /// <summary>CheckError d'un service (M8b) : exception, unite, texte par statut, texte par defaut.</summary>
  TCheckErrorSetting = record
    Service: string;
    ExceptionClass: string;
    UnitName: string;
    DefaultText: string;
    Statuses: TArray<TStatusText>;
  end;

  /// <summary>Noms imposes a un endpoint (M6b) : service, methode, parametres (nom REST -> nom Delphi).</summary>
  TEndpointNameSettings = record
    Key: string;
    Service: string;
    Method: string;
    Params: TArray<TNamePair>;
  end;

  /// <summary>Decoupage d'URL d'un endpoint (M8c, D31).</summary>
  TUrlSplitSetting = record
    Key: string;
    Param: string;
    Merge: string;
    PropName: string;
    Statuses: TArray<Integer>;
  end;

  TTargetSettings = class
  strict private
    FInterfaceGuids: TStringMapping;
  public
    Name: string;
    OutputDir: string;
    ClientUnit: string;
    ModelUnit: string;
    JsonUnit: string;
    SelectAll: Boolean;
    /// <summary>Sortie (M5) : encodage ("utf-8", "utf-8-bom") ; vide = celui des options.</summary>
    Encoding: string;
    /// <summary>Sortie (M5) : noForwardDecls donne ; NoForwardDecls en est la valeur.</summary>
    HasNoForwardDecls: Boolean;
    NoForwardDecls: Boolean;
    /// <summary>Unites ajoutees a la clause uses de chaque unite generee (M5).</summary>
    UsesClient: TArray<string>;
    UsesModel: TArray<string>;
    UsesJson: TArray<string>;
    /// <summary>Cles d'endpoint normalisees (D13), dans l'ordre du fichier.</summary>
    Keys: TArray<string>;
    /// <summary>Fragments de reponses (chemins relatifs au fichier de parametrage), schemas du document
    /// remplaces pour toute la cible, adaptations de reponse par endpoint (M6a).</summary>
    ResponseFragments: TArray<string>;
    SchemaReplacements: TArray<string>;
    Responses: TArray<TResponseAdaptation>;
    /// <summary>Tables de noms de la cible (M6b) : nom du swagger -> nom Delphi final.</summary>
    NamesService: TArray<TNamePair>;
    NamesMethod: TArray<TNamePair>;
    NamesParam: TArray<TNamePair>;
    NamesSchema: TArray<TNamePair>;
    /// <summary>Type des cles des dictionnaires (M7, D32) : "Schema.propriete" ou nom du dictionnaire -> String ou Integer.</summary>
    KeyTypes: TArray<TNamePair>;
    /// <summary>Types tableau declares a la main (M9, D45) : leur alias n'est pas ecrit dans l'unite du modele.</summary>
    ExternalTypes: TArray<string>;
    /// <summary>Classe de configuration du client ecrite a la main (M8a) ; HasClientConfig faux : rien de declare.</summary>
    HasClientConfig: Boolean;
    ClientConfigClass: string;
    ClientConfigUnit: string;
    ClientConfigIsValide: Boolean;
    ClientConfigParams: TArray<TClientConfigParam>;
    ClientConfigArgs: TArray<TClientConfigArg>;
    /// <summary>Noms des classes de base generees et ancetre ecrit a la main des services (cle classes) ; vide :
    /// valeur par defaut des options.</summary>
    ClassRestService: string;
    ClassRestServiceBase: string;
    ClassRestServiceUnit: string;
    ClassJsonConverter: string;
    /// <summary>CheckError par service (M8b).</summary>
    CheckErrors: TArray<TCheckErrorSetting>;
    EndpointNames: TArray<TEndpointNameSettings>;
    /// <summary>Mini projet de test (M10) ; TestDir vide : aucun projet.</summary>
    TestDir: string;
    TestName: string;
    TestBaseUrl: string;
    TestSearchPath: TArray<string>;
    TestConstructorArgs: TArray<string>;
    /// <summary>Longueur maximale d'URL des requetes decoupees (M8c) ; 0 = valeur par defaut des options.</summary>
    MaxUrlLength: Integer;
    UrlSplits: TArray<TUrlSplitSetting>;
    constructor Create;
    destructor Destroy; override;
    property InterfaceGuids: TStringMapping read FInterfaceGuids;
  end;

  TSettings = class
  strict private
    FTargets: TObjectList<TTargetSettings>;
  public
    Version: Integer;
    BaseDir: string;
    SwaggerFile: string;
    /// <summary>Sous-objet "options" tel qu'ecrit (JSON), applique a chaque cible.</summary>
    OptionsJson: string;
    constructor Create;
    destructor Destroy; override;
    function ResolvePath(const Path: string): string;
    /// <summary>Options du generateur pour une cible : options communes, noms d'unites, GUID d'interface.</summary>
    function BuildOptions(Target: TTargetSettings): TBuilderOptions;
    property Targets: TObjectList<TTargetSettings> read FTargets;
  end;

/// <summary>Lit un parametrage depuis son texte JSON. Leve EGeneratorError (E-PARAM-ILLISIBLE, E-VERSION,
/// E-CLE-INCONNUE, E-ENDPOINT-DOUBLON, E-VERSION-MELANGEE).</summary>
function ParseSettings(const Json, BaseDir: string): TSettings;

/// <summary>Lit le fichier de parametrage (UTF-8). Un fichier absent ou illisible donne E-PARAM-ILLISIBLE.</summary>
function LoadSettings(const FileName: string): TSettings;

implementation

uses
  System.Classes, System.IOUtils, System.JSON,
  OpenApiGen.Logging,
  OpenApiGen.Config,
  OpenApiGen.EndpointKeys;

{ TTargetSettings }

constructor TTargetSettings.Create;
begin
  inherited Create;
  FInterfaceGuids := TStringMapping.Create;
end;

destructor TTargetSettings.Destroy;
begin
  FInterfaceGuids.Free;
  inherited;
end;

{ TSettings }

constructor TSettings.Create;
begin
  inherited Create;
  FTargets := TObjectList<TTargetSettings>.Create(True);
end;

destructor TSettings.Destroy;
begin
  FTargets.Free;
  inherited;
end;

function TSettings.ResolvePath(const Path: string): string;
begin
  if TPath.IsPathRooted(Path) then
    Result := Path
  else
    Result := TPath.GetFullPath(TPath.Combine(BaseDir, Path.Replace('/', PathDelim)));
end;

function TSettings.BuildOptions(Target: TTargetSettings): TBuilderOptions;
var
  Pair: TPair<string, string>;
  Item: TNamePair;
  EndpointItem: TEndpointNameSettings;
  Names: TEndpointNames;
  CheckSetting: TCheckErrorSetting;
  CheckEntry: TCheckErrorEntry;
  StatusItem: TStatusText;
  SplitItem: TUrlSplitSetting;
  ExternalName: string;
begin
  Result := TBuilderOptions.Create;
  try
    if OptionsJson <> '' then
      LoadOptionsFromJson(OptionsJson, Result);
    if Target.ClientUnit <> '' then
      Result.UnitNames.ClientUnit := Target.ClientUnit;
    if Target.ModelUnit <> '' then
      Result.UnitNames.ModelUnit := Target.ModelUnit;
    if Target.JsonUnit <> '' then
      Result.UnitNames.JsonUnit := Target.JsonUnit;
    if Target.Encoding <> '' then
      Result.Output.Encoding := Target.Encoding;
    if Target.HasNoForwardDecls then
      Result.Output.NoForwardDecls := Target.NoForwardDecls;
    if Length(Target.UsesClient) > 0 then
      Result.UsedUnits.Client := Target.UsesClient;
    if Length(Target.UsesModel) > 0 then
      Result.UsedUnits.Model := Target.UsesModel;
    if Length(Target.UsesJson) > 0 then
      Result.UsedUnits.Json := Target.UsesJson;
    for Pair in Target.InterfaceGuids do
      Result.ServiceOptions.InterfaceGuids.AddOrSetValue(Pair.Key, Pair.Value);
    for Item in Target.NamesService do
      Result.ServiceOptions.ServiceNaming.Require(Item.Name, Item.Value);
    for Item in Target.NamesMethod do
      Result.ServiceOptions.MethodNaming.Require(Item.Name, Item.Value);
    for Item in Target.NamesParam do
      Result.ServiceOptions.ParamNaming.Require(Item.Name, Item.Value);
    for Item in Target.NamesSchema do
      Result.DtoOptions.ClassNaming.Require(Item.Name, Item.Value);
    for Item in Target.KeyTypes do
      Result.DtoOptions.KeyTypes.Require(Item.Name, Item.Value);
    for ExternalName in Target.ExternalTypes do
      Result.DtoOptions.ExternalTypes.Require(ExternalName, '');
    if Target.HasClientConfig then
    begin
      Result.ClientConfig.ConfigClass := Target.ClientConfigClass;
      Result.ClientConfig.ConfigUnit := Target.ClientConfigUnit;
      Result.ClientConfig.IsValide := Target.ClientConfigIsValide;
      Result.ClientConfig.Params := Target.ClientConfigParams;
      Result.ClientConfig.Args := Target.ClientConfigArgs;
    end;
    if Target.ClassRestService <> '' then
      Result.ClassNames.RestService := Target.ClassRestService;
    if Target.ClassRestServiceBase <> '' then
      Result.ClassNames.RestServiceBase := Target.ClassRestServiceBase;
    if Target.ClassRestServiceUnit <> '' then
      Result.ClassNames.RestServiceUnit := Target.ClassRestServiceUnit;
    if Target.ClassJsonConverter <> '' then
      Result.ClassNames.JsonConverter := Target.ClassJsonConverter;
    for CheckSetting in Target.CheckErrors do
    begin
      CheckEntry := TCheckErrorEntry.Create;
      Result.CheckErrors.Add(CheckSetting.Service, CheckEntry);
      CheckEntry.ExceptionClass := CheckSetting.ExceptionClass;
      CheckEntry.ExceptionUnit := CheckSetting.UnitName;
      CheckEntry.DefaultText := CheckSetting.DefaultText;
      for StatusItem in CheckSetting.Statuses do
        CheckEntry.Statuses.AddOrSetValue(StatusItem.Code, StatusItem.Text);
    end;
    for EndpointItem in Target.EndpointNames do
    begin
      Names := TEndpointNames.Create;
      Result.ServiceOptions.EndpointNames.Add(EndpointItem.Key, Names);
      Names.Service := EndpointItem.Service;
      Names.Method := EndpointItem.Method;
      for Item in EndpointItem.Params do
        Names.Params.AddOrSetValue(Item.Name, Item.Value);
    end;
    if Target.TestDir <> '' then
    begin
      Result.TestProject.Dir := Target.TestDir;
      Result.TestProject.Name := Target.TestName;
      Result.TestProject.BaseUrl := Target.TestBaseUrl;
      Result.TestProject.SearchPath := Target.TestSearchPath;
      Result.TestProject.ConstructorArgs := Target.TestConstructorArgs;
      // chemin de recherche des unites generees, relatif au dossier du projet (D34)
      Result.TestProject.UnitsDir := ExcludeTrailingPathDelimiter(
        ExtractRelativePath(IncludeTrailingPathDelimiter(ResolvePath(Target.TestDir)), ResolvePath(Target.OutputDir)));
    end;
    if Target.MaxUrlLength > 0 then
      Result.ServiceOptions.MaxUrlLength := Target.MaxUrlLength;
    for SplitItem in Target.UrlSplits do
    begin
      if not Result.ServiceOptions.EndpointNames.TryGetValue(SplitItem.Key, Names) then
      begin
        Names := TEndpointNames.Create;
        Result.ServiceOptions.EndpointNames.Add(SplitItem.Key, Names);
      end;
      Names.SplitParam := SplitItem.Param;
      Names.SplitMerge := SplitItem.Merge;
      Names.SplitProperty := SplitItem.PropName;
      Names.SplitStatuses := SplitItem.Statuses;
    end;
  except
    Result.Free;
    raise;
  end;
end;

{ Lecture }

procedure Fail(const Code, Msg, JsonPath: string);
begin
  raise EGeneratorError.Create(Code, Msg, '', JsonPath);
end;

function Join(const Path, Name: string): string;
begin
  if Path = '' then
    Result := Name
  else
    Result := Path + '.' + Name;
end;

function AsObject(Value: TJSONValue; const Path: string): TJSONObject;
begin
  if not (Value is TJSONObject) then
    Fail('E-PARAM-ILLISIBLE', Format('"%s" must be a JSON object', [Path]), Path);
  Result := TJSONObject(Value);
end;

procedure CheckKeys(Obj: TJSONObject; const Path: string; const Allowed: array of string);
var
  I, J: Integer;
  Name: string;
  Known: Boolean;
begin
  for I := 0 to Obj.Count - 1 do
  begin
    Name := Obj.Pairs[I].JsonString.Value;
    Known := False;
    for J := Low(Allowed) to High(Allowed) do
      if Allowed[J] = Name then
        Known := True;
    if not Known then
      Fail('E-CLE-INCONNUE', Format('Unknown key "%s"', [Join(Path, Name)]), Join(Path, Name));
    if Obj.Pairs[I].JsonValue is TJSONNull then
      Fail('E-PARAM-ILLISIBLE', Format('"%s" cannot be null', [Join(Path, Name)]), Join(Path, Name));
  end;
end;

function GetString(Obj: TJSONObject; const Path, Name: string; Required: Boolean): string;
var
  Value: TJSONValue;
begin
  Result := '';
  Value := Obj.GetValue(Name);
  if Value = nil then
  begin
    if Required then
      Fail('E-PARAM-ILLISIBLE', Format('Missing key "%s": this value is required', [Join(Path, Name)]), Join(Path, Name));
    Exit;
  end;
  if (not (Value is TJSONString)) or (Value is TJSONNumber) then
    Fail('E-PARAM-ILLISIBLE', Format('"%s" must be a string', [Join(Path, Name)]), Join(Path, Name));
  Result := TJSONString(Value).Value;
  if Required and (Result = '') then
    Fail('E-PARAM-ILLISIBLE', Format('"%s" cannot be empty', [Join(Path, Name)]), Join(Path, Name));
end;

function GetStringList(Obj: TJSONObject; const Path, Name: string): TArray<string>;
var
  Value: TJSONValue;
  I: Integer;
  ItemPath: string;
begin
  Result := nil;
  Value := Obj.GetValue(Name);
  if Value = nil then
    Exit;
  if not (Value is TJSONArray) then
    Fail('E-PARAM-ILLISIBLE', Format('"%s" must be an array of strings', [Join(Path, Name)]), Join(Path, Name));
  SetLength(Result, TJSONArray(Value).Count);
  for I := 0 to TJSONArray(Value).Count - 1 do
  begin
    ItemPath := Format('%s[%d]', [Join(Path, Name), I]);
    if (not (TJSONArray(Value).Items[I] is TJSONString)) or (TJSONArray(Value).Items[I] is TJSONNumber) or
      (Trim(TJSONString(TJSONArray(Value).Items[I]).Value) = '') then
      Fail('E-PARAM-ILLISIBLE', Format('"%s" must be a non-empty string', [ItemPath]), ItemPath);
    Result[I] := Trim(TJSONString(TJSONArray(Value).Items[I]).Value);
  end;
end;

// Table "nom du swagger" -> "nom Delphi final" : valeurs chaine non vides
function GetNameTable(Obj: TJSONObject; const Path, Name: string): TArray<TNamePair>;
var
  Table: TJSONObject;
  I: Integer;
  ItemPath: string;
  Value: TJSONValue;
begin
  Result := nil;
  if Obj.GetValue(Name) = nil then
    Exit;
  Table := AsObject(Obj.GetValue(Name), Join(Path, Name));
  SetLength(Result, Table.Count);
  for I := 0 to Table.Count - 1 do
  begin
    ItemPath := Join(Join(Path, Name), Table.Pairs[I].JsonString.Value);
    Value := Table.Pairs[I].JsonValue;
    if (not (Value is TJSONString)) or (Value is TJSONNumber) or (Trim(TJSONString(Value).Value) = '') then
      Fail('E-PARAM-ILLISIBLE', Format('"%s" must be a non-empty string', [ItemPath]), ItemPath);
    Result[I].Name := Table.Pairs[I].JsonString.Value;
    Result[I].Value := Trim(TJSONString(Value).Value);
  end;
end;

function IsDottedIdent(const Text: string): Boolean;
var
  Part: string;
begin
  Result := Text <> '';
  for Part in Text.Split(['.']) do
    if not IsValidIdent(Part) then
      Exit(False);
end;

// clientConfig (M8a) : { class, unit, constructorParams: [{name, type}], args: [{param}|{literal}], isValide }
procedure ReadClientConfig(Target: TTargetSettings; Value: TJSONValue; const Path: string);
var
  Obj, Item: TJSONObject;
  Arr: TJSONArray;
  I, J: Integer;
  ItemPath, Name: string;
  Params: TList<TClientConfigParam>;
  Args: TList<TClientConfigArg>;
  Param: TClientConfigParam;
  Arg: TClientConfigArg;
  Declared: Boolean;
begin
  Obj := AsObject(Value, Path);
  CheckKeys(Obj, Path, ['class', 'unit', 'constructorParams', 'args', 'isValide']);
  Target.ClientConfigClass := GetString(Obj, Path, 'class', True);
  if not IsDottedIdent(Target.ClientConfigClass) then
    Fail('E-PARAM-ILLISIBLE', Format('"%s" is not a class name', [Join(Path, 'class')]), Join(Path, 'class'));
  Target.ClientConfigUnit := GetString(Obj, Path, 'unit', False);
  if (Target.ClientConfigUnit <> '') and not IsDottedIdent(Target.ClientConfigUnit) then
    Fail('E-PARAM-ILLISIBLE', Format('"%s" is not a unit name', [Join(Path, 'unit')]), Join(Path, 'unit'));
  Target.ClientConfigIsValide := False;
  if Obj.GetValue('isValide') <> nil then
  begin
    if not (Obj.GetValue('isValide') is TJSONBool) then
      Fail('E-PARAM-ILLISIBLE', Format('"%s" must be true or false', [Join(Path, 'isValide')]), Join(Path, 'isValide'));
    Target.ClientConfigIsValide := TJSONBool(Obj.GetValue('isValide')).AsBoolean;
  end;

  Params := TList<TClientConfigParam>.Create;
  Args := TList<TClientConfigArg>.Create;
  try
    if Obj.GetValue('constructorParams') <> nil then
    begin
      if not (Obj.GetValue('constructorParams') is TJSONArray) then
        Fail('E-PARAM-ILLISIBLE', Format('"%s" must be an array', [Join(Path, 'constructorParams')]), Join(Path, 'constructorParams'));
      Arr := TJSONArray(Obj.GetValue('constructorParams'));
      for I := 0 to Arr.Count - 1 do
      begin
        ItemPath := Format('%s[%d]', [Join(Path, 'constructorParams'), I]);
        Item := AsObject(Arr.Items[I], ItemPath);
        CheckKeys(Item, ItemPath, ['name', 'type']);
        Param.Name := GetString(Item, ItemPath, 'name', True);
        Param.TypeName := GetString(Item, ItemPath, 'type', True);
        if not IsValidIdent(Param.Name) then
          Fail('E-PARAM-ILLISIBLE', Format('"%s": "%s" is not an identifier', [Join(ItemPath, 'name'), Param.Name]), Join(ItemPath, 'name'));
        for J := 0 to Params.Count - 1 do
          if SameText(Params[J].Name, Param.Name) then
            Fail('E-PARAM-ILLISIBLE', Format('"%s": the parameter "%s" is declared twice', [Join(ItemPath, 'name'), Param.Name]), Join(ItemPath, 'name'));
        Params.Add(Param);
      end;
    end;
    if Obj.GetValue('args') <> nil then
    begin
      if not (Obj.GetValue('args') is TJSONArray) then
        Fail('E-PARAM-ILLISIBLE', Format('"%s" must be an array', [Join(Path, 'args')]), Join(Path, 'args'));
      Arr := TJSONArray(Obj.GetValue('args'));
      for I := 0 to Arr.Count - 1 do
      begin
        ItemPath := Format('%s[%d]', [Join(Path, 'args'), I]);
        Item := AsObject(Arr.Items[I], ItemPath);
        CheckKeys(Item, ItemPath, ['param', 'literal']);
        if (Item.GetValue('param') <> nil) = (Item.GetValue('literal') <> nil) then
          Fail('E-PARAM-ILLISIBLE', Format('"%s" must have exactly one of "param" and "literal"', [ItemPath]), ItemPath);
        if Item.GetValue('param') <> nil then
        begin
          Name := GetString(Item, ItemPath, 'param', True);
          Declared := False;
          for J := 0 to Params.Count - 1 do
            if SameText(Params[J].Name, Name) then
              Declared := True;
          if not Declared then
            Fail('E-PARAM-ILLISIBLE', Format('"%s": "%s" is not a declared constructor parameter', [Join(ItemPath, 'param'), Name]), Join(ItemPath, 'param'));
          Arg.IsParam := True;
        end
        else
        begin
          Name := GetString(Item, ItemPath, 'literal', False);
          Arg.IsParam := False;
        end;
        Arg.Value := Name;
        Args.Add(Arg);
      end;
    end;
    Target.ClientConfigParams := Params.ToArray;
    Target.ClientConfigArgs := Args.ToArray;
    Target.HasClientConfig := True;
  finally
    Args.Free;
    Params.Free;
  end;
end;

// classes : noms du convertisseur JSON et de la classe des services, ancetre ecrit a la main de cette classe
procedure ReadClasses(Target: TTargetSettings; Value: TJSONValue; const Path: string);
var
  Obj: TJSONObject;

  function ReadIdent(const Key: string; Dotted: Boolean): string;
  begin
    Result := GetString(Obj, Path, Key, False);
    if Result = '' then
      Exit;
    if Dotted and not IsDottedIdent(Result) then
      Fail('E-PARAM-ILLISIBLE', Format('"%s" is not a unit name', [Join(Path, Key)]), Join(Path, Key));
    if not Dotted and not IsValidIdent(Result) then
      Fail('E-PARAM-ILLISIBLE', Format('"%s" is not a class name', [Join(Path, Key)]), Join(Path, Key));
  end;

begin
  Obj := AsObject(Value, Path);
  CheckKeys(Obj, Path, ['restService', 'restServiceBase', 'restServiceUnit', 'jsonConverter']);
  Target.ClassRestService := ReadIdent('restService', False);
  Target.ClassRestServiceBase := ReadIdent('restServiceBase', False);
  Target.ClassRestServiceUnit := ReadIdent('restServiceUnit', True);
  Target.ClassJsonConverter := ReadIdent('jsonConverter', False);
  if (Target.ClassRestService <> '') and SameText(Target.ClassRestService, Target.ClassRestServiceBase) then
    Fail('E-PARAM-ILLISIBLE', Format('"%s" and "restServiceBase" must differ', [Join(Path, 'restService')]),
      Join(Path, 'restService'));
end;

// checkError (M8b) : { "Service": { exception, unit, statuses: {"502": "texte"}, default } }
procedure ReadCheckError(Target: TTargetSettings; Value: TJSONValue; const Path: string);
var
  Table, Entry, Statuses: TJSONObject;
  I, J, Code: Integer;
  ItemPath, StatusPath: string;
  List: TList<TCheckErrorSetting>;
  Setting: TCheckErrorSetting;
  Codes: TList<TStatusText>;
  Status: TStatusText;
begin
  Table := AsObject(Value, Path);
  List := TList<TCheckErrorSetting>.Create;
  Codes := TList<TStatusText>.Create;
  try
    for I := 0 to Table.Count - 1 do
    begin
      ItemPath := Join(Path, Table.Pairs[I].JsonString.Value);
      Entry := AsObject(Table.Pairs[I].JsonValue, ItemPath);
      CheckKeys(Entry, ItemPath, ['exception', 'unit', 'statuses', 'default']);
      Setting := Default(TCheckErrorSetting);
      Setting.Service := Table.Pairs[I].JsonString.Value;
      Setting.ExceptionClass := GetString(Entry, ItemPath, 'exception', True);
      if not IsDottedIdent(Setting.ExceptionClass) then
        Fail('E-PARAM-ILLISIBLE', Format('"%s" is not a class name', [Join(ItemPath, 'exception')]), Join(ItemPath, 'exception'));
      Setting.UnitName := GetString(Entry, ItemPath, 'unit', False);
      if (Setting.UnitName <> '') and not IsDottedIdent(Setting.UnitName) then
        Fail('E-PARAM-ILLISIBLE', Format('"%s" is not a unit name', [Join(ItemPath, 'unit')]), Join(ItemPath, 'unit'));
      Setting.DefaultText := GetString(Entry, ItemPath, 'default', False);
      Codes.Clear;
      if Entry.GetValue('statuses') <> nil then
      begin
        Statuses := AsObject(Entry.GetValue('statuses'), Join(ItemPath, 'statuses'));
        for J := 0 to Statuses.Count - 1 do
        begin
          StatusPath := Join(Join(ItemPath, 'statuses'), Statuses.Pairs[J].JsonString.Value);
          if (not TryStrToInt(Statuses.Pairs[J].JsonString.Value, Code)) or (Code < 100) or (Code > 599) then
            Fail('E-PARAM-ILLISIBLE', Format('"%s" is not an HTTP status code', [StatusPath]), StatusPath);
          if (not (Statuses.Pairs[J].JsonValue is TJSONString)) or (Statuses.Pairs[J].JsonValue is TJSONNumber) then
            Fail('E-PARAM-ILLISIBLE', Format('"%s" must be a string', [StatusPath]), StatusPath);
          Status.Code := Code;
          Status.Text := TJSONString(Statuses.Pairs[J].JsonValue).Value;
          Codes.Add(Status);
        end;
      end;
      Setting.Statuses := Codes.ToArray;
      List.Add(Setting);
    end;
    Target.CheckErrors := List.ToArray;
  finally
    Codes.Free;
    List.Free;
  end;
end;

procedure ReadResponse(Value: TJSONValue; const Path: string; out Adaptation: TResponseAdaptation);
var
  Obj: TJSONObject;
  Mode: string;
begin
  Adaptation := Default(TResponseAdaptation);
  Obj := AsObject(Value, Path);
  CheckKeys(Obj, Path, ['schema', 'mode']);
  if Obj.GetValue('schema') = nil then
    Fail('E-PARAM-ILLISIBLE', Format('"%s": a response adaptation needs the name of the schema to use; give it, or clear the response mode too',
      [Join(Path, 'schema')]), Join(Path, 'schema'));
  Adaptation.Schema := GetString(Obj, Path, 'schema', True);
  Mode := GetString(Obj, Path, 'mode', False);
  if (Mode = '') or (Mode = 'replace') then
    Adaptation.Mode := rmReplace
  else if Mode = 'enrich' then
    Adaptation.Mode := rmEnrich
  else
    Fail('E-CLE-INCONNUE', Format('Unknown mode "%s" (expected "replace" or "enrich")', [Mode]), Join(Path, 'mode'));
end;

// urlSplit (M8c, D31) : { "param": "skusCode", "merge": "list"|"dictionary", "property": "Message", "ignoreStatus": [404, 500] }
procedure ReadUrlSplit(Value: TJSONValue; const Path: string; const Key: string; out Split: TUrlSplitSetting);
var
  Obj: TJSONObject;
  Codes: TList<Integer>;
  Item: TJSONValue;
  I, Code: Integer;
  ItemPath: string;
begin
  Split := Default(TUrlSplitSetting);
  Obj := AsObject(Value, Path);
  CheckKeys(Obj, Path, ['param', 'merge', 'property', 'ignoreStatus']);
  Split.Key := Key;
  Split.Param := GetString(Obj, Path, 'param', True);
  Split.Merge := GetString(Obj, Path, 'merge', True);
  if (Split.Merge <> 'list') and (Split.Merge <> 'dictionary') then
    Fail('E-PARAM-ILLISIBLE', Format('"%s" must be "list" or "dictionary"', [Join(Path, 'merge')]), Join(Path, 'merge'));
  Split.PropName := GetString(Obj, Path, 'property', False);
  if (Split.PropName <> '') and not IsDottedIdent(Split.PropName) then
    Fail('E-PARAM-ILLISIBLE', Format('"%s" is not a property name', [Join(Path, 'property')]), Join(Path, 'property'));
  if Obj.GetValue('ignoreStatus') <> nil then
  begin
    if not (Obj.GetValue('ignoreStatus') is TJSONArray) then
      Fail('E-PARAM-ILLISIBLE', Format('"%s" must be an array of HTTP status codes', [Join(Path, 'ignoreStatus')]), Join(Path, 'ignoreStatus'));
    Codes := TList<Integer>.Create;
    try
      for I := 0 to TJSONArray(Obj.GetValue('ignoreStatus')).Count - 1 do
      begin
        Item := TJSONArray(Obj.GetValue('ignoreStatus')).Items[I];
        ItemPath := Format('%s[%d]', [Join(Path, 'ignoreStatus'), I]);
        if (not (Item is TJSONNumber)) or (TJSONNumber(Item).AsInt < 100) or (TJSONNumber(Item).AsInt > 599) then
          Fail('E-PARAM-ILLISIBLE', Format('"%s" is not an HTTP status code', [ItemPath]), ItemPath);
        Code := TJSONNumber(Item).AsInt;
        if not Codes.Contains(Code) then
          Codes.Add(Code);
      end;
      Split.Statuses := Codes.ToArray;
    finally
      Codes.Free;
    end;
  end;
end;

procedure ReadEndpoints(Target: TTargetSettings; Value: TJSONValue; const Path: string);
var
  Arr: TJSONArray;
  I: Integer;
  ItemPath, Key, Normalized: string;
  Entry: TJSONObject;
  Keys: TList<string>;
  Adaptations: TList<TResponseAdaptation>;
  Seen: TDictionary<string, string>;
  Logical: TDictionary<string, string>;
  Other: string;
  Adaptation: TResponseAdaptation;
  NameSettings: TEndpointNameSettings;
  NameList: TList<TEndpointNameSettings>;
  SplitList: TList<TUrlSplitSetting>;
  Split: TUrlSplitSetting;
begin
  Target.SelectAll := False;
  if Value = nil then
    Fail('E-PARAM-ILLISIBLE', Format('Missing key "%s"', [Path]), Path);
  if (Value is TJSONString) then
  begin
    if TJSONString(Value).Value <> 'all' then
      Fail('E-PARAM-ILLISIBLE', Format('"%s" must be "all" or an array of endpoints', [Path]), Path);
    Target.SelectAll := True;
    Exit;
  end;
  if not (Value is TJSONArray) then
    Fail('E-PARAM-ILLISIBLE', Format('"%s" must be "all" or an array of endpoints', [Path]), Path);

  Arr := TJSONArray(Value);
  Keys := TList<string>.Create;
  Adaptations := TList<TResponseAdaptation>.Create;
  NameList := TList<TEndpointNameSettings>.Create;
  SplitList := TList<TUrlSplitSetting>.Create;
  Seen := TDictionary<string, string>.Create;
  Logical := TDictionary<string, string>.Create;
  try
    for I := 0 to Arr.Count - 1 do
    begin
      ItemPath := Format('%s[%d]', [Path, I]);
      Entry := AsObject(Arr.Items[I], ItemPath);
      CheckKeys(Entry, ItemPath, ['key', 'response', 'service', 'method', 'params', 'urlSplit']);
      Key := GetString(Entry, ItemPath, 'key', True);
      if not TryNormalizeKey(Key, Normalized) then
        Fail('E-PARAM-ILLISIBLE', Format('"%s": "%s" is not of the form "METHOD /path"', [Join(ItemPath, 'key'), Key]), Join(ItemPath, 'key'));

      if Seen.ContainsKey(Normalized) then
        raise EGeneratorError.Create('E-ENDPOINT-DOUBLON', Format('Endpoint listed twice in target "%s"', [Target.Name]), Normalized, Join(ItemPath, 'key'));
      // meme cle logique : melange de versions seulement si les versions different ; a version egale, les chemins
      // ne different que par le nom d'un parametre ({id}, {numero}) et sont deux endpoints distincts de l'API
      if Logical.TryGetValue(LogicalKey(Normalized), Other) and (KeyVersion(Other) <> KeyVersion(Normalized)) then
        raise EGeneratorError.Create('E-VERSION-MELANGEE',
          Format('Endpoints "%s" and "%s" have the same logical key in target "%s"', [Other, Normalized, Target.Name]),
          Normalized, Join(ItemPath, 'key'));
      Seen.Add(Normalized, '');
      Logical.AddOrSetValue(LogicalKey(Normalized), Normalized);
      Keys.Add(Normalized);
      NameSettings := Default(TEndpointNameSettings);
      NameSettings.Key := Normalized;
      NameSettings.Service := GetString(Entry, ItemPath, 'service', False);
      NameSettings.Method := GetString(Entry, ItemPath, 'method', False);
      NameSettings.Params := GetNameTable(Entry, ItemPath, 'params');
      if (NameSettings.Service <> '') or (NameSettings.Method <> '') or (Length(NameSettings.Params) > 0) then
        NameList.Add(NameSettings);
      if Entry.GetValue('urlSplit') <> nil then
      begin
        ReadUrlSplit(Entry.GetValue('urlSplit'), Join(ItemPath, 'urlSplit'), Normalized, Split);
        SplitList.Add(Split);
      end;
      if Entry.GetValue('response') <> nil then
      begin
        ReadResponse(Entry.GetValue('response'), Join(ItemPath, 'response'), Adaptation);
        Adaptation.Key := Normalized;
        Adaptations.Add(Adaptation);
      end;
    end;
    Target.Keys := Keys.ToArray;
    Target.Responses := Adaptations.ToArray;
    Target.EndpointNames := NameList.ToArray;
    Target.UrlSplits := SplitList.ToArray;
  finally
    SplitList.Free;
    NameList.Free;
    Adaptations.Free;
    Logical.Free;
    Seen.Free;
    Keys.Free;
  end;
end;

// testProject (M10) : { dir, name, baseUrl, searchPath[], constructorArgs[] }
procedure ReadTestProject(Target: TTargetSettings; Value: TJSONValue; const Path: string);
var
  Obj: TJSONObject;
begin
  Obj := AsObject(Value, Path);
  CheckKeys(Obj, Path, ['dir', 'name', 'baseUrl', 'searchPath', 'constructorArgs']);
  Target.TestDir := GetString(Obj, Path, 'dir', True);
  Target.TestName := GetString(Obj, Path, 'name', False);
  if (Target.TestName <> '') and not IsValidIdent(Target.TestName) then
    Fail('E-PARAM-ILLISIBLE', Format('"%s" must be a Delphi identifier', [Join(Path, 'name')]), Join(Path, 'name'));
  Target.TestBaseUrl := GetString(Obj, Path, 'baseUrl', False);
  Target.TestSearchPath := GetStringList(Obj, Path, 'searchPath');
  Target.TestConstructorArgs := GetStringList(Obj, Path, 'constructorArgs');
end;

procedure ReadTarget(Target: TTargetSettings; Obj: TJSONObject; const Path: string);
var
  Units, Guids, Output, UsesObj, Names: TJSONObject;
  I: Integer;
  GuidPath: string;
begin
  CheckKeys(Obj, Path, ['name', 'outputDir', 'units', 'output', 'uses', 'interfaceGuids', 'responseFragments', 'schemaReplacements', 'names', 'keyTypes', 'externalTypes', 'clientConfig', 'classes', 'checkError', 'maxUrlLength', 'testProject', 'endpoints']);
  Target.Name := GetString(Obj, Path, 'name', True);
  Target.OutputDir := GetString(Obj, Path, 'outputDir', True);

  if Obj.GetValue('units') <> nil then
  begin
    Units := AsObject(Obj.GetValue('units'), Join(Path, 'units'));
    CheckKeys(Units, Join(Path, 'units'), ['client', 'model', 'json']);
    Target.ClientUnit := GetString(Units, Join(Path, 'units'), 'client', False);
    Target.ModelUnit := GetString(Units, Join(Path, 'units'), 'model', False);
    Target.JsonUnit := GetString(Units, Join(Path, 'units'), 'json', False);
  end;

  if Obj.GetValue('output') <> nil then
  begin
    Output := AsObject(Obj.GetValue('output'), Join(Path, 'output'));
    CheckKeys(Output, Join(Path, 'output'), ['encoding', 'noForwardDecls']);
    Target.Encoding := GetString(Output, Join(Path, 'output'), 'encoding', False);
    if (Target.Encoding <> '') and (Target.Encoding <> 'utf-8') and (Target.Encoding <> 'utf-8-bom') then
      Fail('E-PARAM-ILLISIBLE', Format('"%s" must be "utf-8" or "utf-8-bom"', [Join(Join(Path, 'output'), 'encoding')]),
        Join(Join(Path, 'output'), 'encoding'));
    if Output.GetValue('noForwardDecls') <> nil then
    begin
      if not (Output.GetValue('noForwardDecls') is TJSONBool) then
        Fail('E-PARAM-ILLISIBLE', Format('"%s" must be true or false', [Join(Join(Path, 'output'), 'noForwardDecls')]),
          Join(Join(Path, 'output'), 'noForwardDecls'));
      Target.HasNoForwardDecls := True;
      Target.NoForwardDecls := TJSONBool(Output.GetValue('noForwardDecls')).AsBoolean;
    end;
  end;

  if Obj.GetValue('uses') <> nil then
  begin
    UsesObj := AsObject(Obj.GetValue('uses'), Join(Path, 'uses'));
    CheckKeys(UsesObj, Join(Path, 'uses'), ['client', 'model', 'json']);
    Target.UsesClient := GetStringList(UsesObj, Join(Path, 'uses'), 'client');
    Target.UsesModel := GetStringList(UsesObj, Join(Path, 'uses'), 'model');
    Target.UsesJson := GetStringList(UsesObj, Join(Path, 'uses'), 'json');
  end;

  if Obj.GetValue('interfaceGuids') <> nil then
  begin
    Guids := AsObject(Obj.GetValue('interfaceGuids'), Join(Path, 'interfaceGuids'));
    for I := 0 to Guids.Count - 1 do
    begin
      GuidPath := Join(Join(Path, 'interfaceGuids'), Guids.Pairs[I].JsonString.Value);
      if not (Guids.Pairs[I].JsonValue is TJSONString) then
        Fail('E-PARAM-ILLISIBLE', Format('"%s" must be a string', [GuidPath]), GuidPath);
      Target.InterfaceGuids.AddOrSetValue(Guids.Pairs[I].JsonString.Value, TJSONString(Guids.Pairs[I].JsonValue).Value);
    end;
  end;

  if Obj.GetValue('names') <> nil then
  begin
    Names := AsObject(Obj.GetValue('names'), Join(Path, 'names'));
    CheckKeys(Names, Join(Path, 'names'), ['service', 'method', 'param', 'schema']);
    Target.NamesService := GetNameTable(Names, Join(Path, 'names'), 'service');
    Target.NamesMethod := GetNameTable(Names, Join(Path, 'names'), 'method');
    Target.NamesParam := GetNameTable(Names, Join(Path, 'names'), 'param');
    Target.NamesSchema := GetNameTable(Names, Join(Path, 'names'), 'schema');
  end;

  Target.KeyTypes := GetNameTable(Obj, Path, 'keyTypes');
  Target.ExternalTypes := GetStringList(Obj, Path, 'externalTypes');
  if Obj.GetValue('maxUrlLength') <> nil then
  begin
    if (not (Obj.GetValue('maxUrlLength') is TJSONNumber)) or (TJSONNumber(Obj.GetValue('maxUrlLength')).AsInt < 256) or
      (TJSONNumber(Obj.GetValue('maxUrlLength')).AsInt > 65535) then
      Fail('E-PARAM-ILLISIBLE', Format('"%s" must be an integer between 256 and 65535', [Join(Path, 'maxUrlLength')]), Join(Path, 'maxUrlLength'));
    Target.MaxUrlLength := TJSONNumber(Obj.GetValue('maxUrlLength')).AsInt;
  end;
  if Obj.GetValue('clientConfig') <> nil then
    ReadClientConfig(Target, Obj.GetValue('clientConfig'), Join(Path, 'clientConfig'));
  if Obj.GetValue('classes') <> nil then
    ReadClasses(Target, Obj.GetValue('classes'), Join(Path, 'classes'));
  if Obj.GetValue('checkError') <> nil then
    ReadCheckError(Target, Obj.GetValue('checkError'), Join(Path, 'checkError'));
  if Obj.GetValue('testProject') <> nil then
    ReadTestProject(Target, Obj.GetValue('testProject'), Join(Path, 'testProject'));
  Target.ResponseFragments := GetStringList(Obj, Path, 'responseFragments');
  Target.SchemaReplacements := GetStringList(Obj, Path, 'schemaReplacements');

  ReadEndpoints(Target, Obj.GetValue('endpoints'), Join(Path, 'endpoints'));

  if (Length(Target.ResponseFragments) = 0) and
    ((Length(Target.SchemaReplacements) > 0) or (Length(Target.Responses) > 0)) then
    Fail('E-PARAM-ILLISIBLE', '"response" and "schemaReplacements" need "responseFragments" in the same target',
      Join(Path, 'responseFragments'));
end;

function ParseSettings(const Json, BaseDir: string): TSettings;
var
  Root: TJSONValue;
  Obj, TargetObj: TJSONObject;
  Targets: TJSONArray;
  VersionValue: TJSONValue;
  Target: TTargetSettings;
  Names: TDictionary<string, Boolean>;
  Probe: TBuilderOptions;
  I: Integer;
  TargetPath: string;
begin
  Root := nil;
  Result := TSettings.Create;
  try
    Result.BaseDir := BaseDir;
    try
      Root := TJSONObject.ParseJSONValue(Json.TrimLeft([#$FEFF]), True, True);
    except
      on E: Exception do
        Fail('E-PARAM-ILLISIBLE', 'The settings file is not valid JSON: ' + E.Message, '');
    end;
    Obj := AsObject(Root, '$');
    CheckKeys(Obj, '', ['version', 'swagger', 'options', 'targets']);

    VersionValue := Obj.GetValue('version');
    if not (VersionValue is TJSONNumber) then
      Fail('E-VERSION', 'The settings file has no numeric "version"', 'version');
    Result.Version := TJSONNumber(VersionValue).AsInt;
    if (Result.Version < 1) or (Result.Version > SettingsVersion) then
      Fail('E-VERSION', Format('Settings version %d is not supported (this program reads version %d)', [Result.Version, SettingsVersion]), 'version');

    Result.SwaggerFile := GetString(Obj, '', 'swagger', True);

    if Obj.GetValue('options') <> nil then
    begin
      Result.OptionsJson := AsObject(Obj.GetValue('options'), 'options').ToJSON;
      // Verifie tout de suite les options (cle inconnue, mauvais type)
      Probe := TBuilderOptions.Create;
      try
        try
          LoadOptionsFromJson(Result.OptionsJson, Probe);
        except
          on E: EGeneratorError do
            raise;
          on E: Exception do
            if Pos('does not refer to a known property', E.Message) > 0 then
              Fail('E-CLE-INCONNUE', 'In "options": ' + E.Message, 'options')
            else
              Fail('E-PARAM-ILLISIBLE', 'In "options": ' + E.Message, 'options');
        end;
      finally
        Probe.Free;
      end;
    end;

    if not (Obj.GetValue('targets') is TJSONArray) then
      Fail('E-PARAM-ILLISIBLE', '"targets" must be an array', 'targets');
    Targets := TJSONArray(Obj.GetValue('targets'));
    if Targets.Count = 0 then
      Fail('E-PARAM-ILLISIBLE', '"targets" cannot be empty', 'targets');

    Names := TDictionary<string, Boolean>.Create;
    try
      for I := 0 to Targets.Count - 1 do
      begin
        TargetPath := Format('targets[%d]', [I]);
        TargetObj := AsObject(Targets.Items[I], TargetPath);
        Target := TTargetSettings.Create;
        Result.Targets.Add(Target);
        ReadTarget(Target, TargetObj, TargetPath);
        if Names.ContainsKey(Target.Name) then
          Fail('E-PARAM-ILLISIBLE', Format('Target name "%s" is used twice', [Target.Name]), Join(TargetPath, 'name'));
        Names.Add(Target.Name, True);
      end;
    finally
      Names.Free;
    end;
    // D17 revisee (2026-12-10) : un endpoint peut figurer dans plusieurs cibles (par exemple une cible
    // qui reprend les endpoints d'une autre) ; seule l'ecriture d'un meme fichier par deux cibles reste
    // interdite (E-COLLISION, OpenApiGen.Project).
  except
    Root.Free;
    Result.Free;
    raise;
  end;
  Root.Free;
end;

function LoadSettings(const FileName: string): TSettings;
var
  Text: string;
begin
  try
    Text := TFile.ReadAllText(FileName, TEncoding.UTF8);
  except
    on E: Exception do
      raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('Cannot read the settings file "%s": %s', [FileName, E.Message]));
  end;
  Result := ParseSettings(Text, TPath.GetDirectoryName(TPath.GetFullPath(FileName)));
end;

end.
