unit OpenApiGen.Engine;

{ Moteur du generateur : document OpenAPI -> fichiers Delphi en memoire.

  Aucune entree/sortie console ni ecriture de fichier ici : la lecture du document passe par
  IDocumentReader (injectable), les messages par ILogger, le resultat est rendu en memoire.
  L'appelant (ligne de commande, interface graphique, tests) decide de ce qu'il en fait.

  Deux modes :
  - historique (Selection.Enabled = False) : tout le document, avertissement pour un endpoint illisible ;
  - parametrage (Selection.Enabled = True) : endpoints coches seulement, elagage des schemas (D19),
    erreurs typees (D27, D12, E-GUID), codes du catalogue sur les messages.

  Limite : le moteur ne lance pas deux generations en parallele (le logger courant et la table
  des mots reserves de DelphiWriter sont des etats globaux non proteges). }

interface

uses
  System.SysUtils,
  OpenApiGen.Options,
  OpenApiGen.Logging,
  OpenApiGen.Output,
  OpenApiGen.Responses,
  OpenApiGen.Selection;

type
  /// <summary>Lecture du document source (fichier, URL, memoire pour les tests).</summary>
  IDocumentReader = interface
    ['{7D2B6C54-1E39-4F0A-8C47-3A9E5B1D6F82}']
    /// <summary>Retourne le contenu de Source. BaseUrl recoit "schema://autorite" quand Source est
    /// une URL (sinon vide) ; il sert d'URL par defaut du document si les options n'en donnent pas.</summary>
    function Read(const Source: string; out BaseUrl: string): string;
  end;

  /// <summary>Lecteur par defaut : http/https par THTTPClient, sinon fichier UTF-8.</summary>
  TDefaultDocumentReader = class(TInterfacedObject, IDocumentReader)
  public
    function Read(const Source: string; out BaseUrl: string): string;
  end;

  /// <summary>Mode parametrage : quels endpoints generer.</summary>
  TGenSelection = record
    Enabled: Boolean;
    /// <summary>Tous les endpoints du document (Keys est alors ignore).</summary>
    All: Boolean;
    /// <summary>Cles d'endpoint normalisees (D13).</summary>
    Keys: TArray<string>;
    /// <summary>Nom de la cible, reporte sur les messages.</summary>
    TargetName: string;
  end;

  TGenRequest = record
    /// <summary>Document a lire (chemin ou URL), transmis tel quel au lecteur.</summary>
    InputDocument: string;
    /// <summary>Options deja chargees (non possedees par le moteur).</summary>
    Options: TBuilderOptions;
    /// <summary>Lecteur du document ; nil : TDefaultDocumentReader.</summary>
    Reader: IDocumentReader;
    /// <summary>Recoit aussi chaque message au fil de l'eau (optionnel). Le resultat les contient toujours.</summary>
    Logger: ILogger;
    Selection: TGenSelection;
    /// <summary>Mode parametrage : fragments de reponses et adaptations (M6a), appliques avant la selection.</summary>
    Adaptation: TAdaptation;
  end;

  TGenResult = record
    Success: Boolean;
    /// <summary>0 si Success, sinon 1 en mode historique, 2 en mode parametrage.</summary>
    ExitCode: Integer;
    Files: TArray<TGeneratedFile>;
    Messages: TArray<TLogMessage>;
  end;

  TListResult = record
    Success: Boolean;
    Endpoints: TArray<TEndpointInfo>;
    /// <summary>Noms des schemas du document.</summary>
    Schemas: TArray<string>;
    Messages: TArray<TLogMessage>;
  end;

/// <summary>Genere les fichiers. Les erreurs (document illisible, version non geree, erreur de schema)
/// ne sont pas levees : elles deviennent un message d'erreur et Success = False.</summary>
function Run(const Request: TGenRequest): TGenResult;

/// <summary>Liste les endpoints du document sans analyser aucun schema (Options et Selection ignores).</summary>
function ListEndpointsOf(const Request: TGenRequest): TListResult;

implementation

uses
  System.Classes, System.StrUtils, System.IOUtils, System.JSON, System.Generics.Collections,
  System.Net.HttpClient,
  OpenApiGen.V2.Importer,
  OpenApiGen.V3.Importer;

type
  TOpenApiVersion = (Swagger20, OpenApi30);

  /// <summary>Erreur deja consignee dans le journal : sert seulement a interrompre la generation.</summary>
  EReportedError = class(Exception)
  end;

{ TDefaultDocumentReader }

function LoadHttpContent(const Source: string): string;
var
  HttpClient: THttpClient;
  HttpResponse: IHttpResponse;
begin
  HttpClient := THTTPClient.Create;
  try
    HttpResponse := HttpClient.Get(Source);
    if HttpResponse.StatusCode <> 200 then
      raise Exception.CreateFmt('Could not load content from URL %s', [Source]);
    Result := HttpResponse.ContentAsString();
  finally
    HttpClient.Free;
  end;
end;

/// <summary>Retourne "schema://autorite" d'une URL (ex.: https://host:8443), sans chemin ni parametres.</summary>
function UrlRoot(const Url: string): string;
var
  SchemeEnd, AuthorityEnd: Integer;
begin
  SchemeEnd := Pos('://', Url);
  if SchemeEnd = 0 then
    Exit(Url);
  AuthorityEnd := SchemeEnd + 3;
  while (AuthorityEnd <= Length(Url)) and not CharInSet(Url[AuthorityEnd], ['/', '?', '#']) do
    Inc(AuthorityEnd);
  Result := Copy(Url, 1, AuthorityEnd - 1);
end;

function TDefaultDocumentReader.Read(const Source: string; out BaseUrl: string): string;
begin
  BaseUrl := '';
  if StartsText('http://', Source) or StartsText('https://', Source) then
  begin
    Result := LoadHttpContent(Source);
    BaseUrl := UrlRoot(Source);
  end
  else
    Result := TFile.ReadAllText(Source, TEncoding.UTF8);
end;

{ Lecture du document }

// Mode parametrage : erreur typee ; mode historique : exception simple (le texte affiche reste inchange)
procedure Fail(Coded: Boolean; const Code, Msg: string);
begin
  if Coded then
    raise EGeneratorError.Create(Code, Msg)
  else
    raise Exception.Create(Msg);
end;

function ParseDocument(const Content: string; Coded: Boolean): TJSONObject;
var
  Value: TJSONValue;
begin
  Value := nil;
  try
    // Un eventuel BOM en tete du contenu ne fait pas partie du JSON
    Value := TJSONObject.ParseJSONValue(Content.TrimLeft([#$FEFF]), True, True);
  except
    on E: Exception do
      Fail(Coded, 'E-SWAGGER-ILLISIBLE', Format('Cannot read the OpenApi document - %s (%s)', [E.Message, E.ClassName]));
  end;
  if not (Value is TJSONObject) then
  begin
    Value.Free;
    Fail(Coded, 'E-SWAGGER-ILLISIBLE', 'Cannot read the OpenApi document - the root of the document must be a JSON object');
  end;
  Result := TJSONObject(Value);
end;

function GetOpenApiVersion(Root: TJSONObject; Coded: Boolean): TOpenApiVersion;
var
  Value: TJSONValue;
  Version: string;
  Msg: TLogMessage;
begin
  Value := Root.GetValue('swagger');
  if Value is TJSONString then
  begin
    Version := TJSONString(Value).Value;
    if StartsStr('2.0', Version) then
      Exit(Swagger20);
    Fail(Coded, 'E-SWAGGER-ILLISIBLE', Format('Cannot retrieve OpenApi version - unsupported Swagger version "%s"', [Version]));
  end;

  Value := Root.GetValue('openapi');
  if Value is TJSONString then
  begin
    Version := TJSONString(Value).Value;
    if StartsStr('3.0', Version) then
      Exit(OpenApi30);
    if StartsStr('3.1', Version) then
    begin
      // Les documents 3.1 sont lus comme des documents 3.0: seules les constructions
      // reconnues (type, properties, items, $ref, allOf, oneOf/anyOf) sont prises en compte.
      Msg := MakeLogMessage(llWarning, 'OpenAPI 3.1 is only partially supported, the document is processed as OpenAPI 3.0');
      Msg.Code := 'W-3.1';
      GetLogger.Log(Msg);
      Exit(OpenApi30);
    end;
    Fail(Coded, 'E-SWAGGER-ILLISIBLE', Format('Cannot retrieve OpenApi version - unsupported OpenApi version "%s"', [Version]));
  end;

  Fail(Coded, 'E-SWAGGER-ILLISIBLE', 'Cannot retrieve OpenApi version - Version property not found');
  Result := Swagger20; // inatteignable : Fail leve toujours une exception
end;

function ReadRoot(const Request: TGenRequest; Coded: Boolean): TJSONObject;
var
  Reader: IDocumentReader;
  Content, BaseUrl: string;
begin
  Reader := Request.Reader;
  if Reader = nil then
    Reader := TDefaultDocumentReader.Create;

  try
    Content := Reader.Read(Request.InputDocument, BaseUrl);
  except
    on E: Exception do
    begin
      if Coded and not (E is EGeneratorError) then
        raise EGeneratorError.Create('E-SWAGGER-ILLISIBLE', E.Message);
      raise;
    end;
  end;
  if (BaseUrl <> '') and (Request.Options <> nil) and (Request.Options.DocumentUrl = '') then
    Request.Options.DocumentUrl := BaseUrl;

  Result := ParseDocument(Content, Coded);
end;

// Mode parametrage : verifie les endpoints coches, puis ne garde que eux et ce qu'ils atteignent
procedure ApplySelection(Root: TJSONObject; const Selection: TGenSelection; Reach: TDictionary<string, string>);
var
  Missing: TArray<string>;
  Key: string;
  Msg: TLogMessage;
begin
  if not Selection.All then
  begin
    Missing := MissingEndpoints(Root, Selection.Keys);
    if Length(Missing) > 0 then
    begin
      for Key in Missing do
      begin
        Msg := MakeLogMessage(llError, 'The selected endpoint is not in the document');
        Msg.Code := 'E-ENDPOINT-DISPARU';
        Msg.EndpointKey := Key;
        GetLogger.Log(Msg);
      end;
      raise EReportedError.Create('Selected endpoints not found');
    end;
  end;
  SelectAndPrune(Root, Selection.Keys, Selection.All, Reach);
end;

// Mode parametrage (M6b) : une entree des tables de noms ou des noms de parametres d'un endpoint que la
// generation n'a jamais utilisee est une erreur (E-MAPPING-INUTILE), une par entree.
procedure CheckUnusedMappings(Options: TBuilderOptions);
var
  Reported: Boolean;

  procedure Report(const Text, Key, JsonPath: string);
  var
    Msg: TLogMessage;
  begin
    Msg := MakeLogMessage(llError, Text);
    Msg.Code := 'E-MAPPING-INUTILE';
    Msg.EndpointKey := Key;
    Msg.JsonPath := JsonPath;
    GetLogger.Log(Msg);
    Reported := True;
  end;

  procedure CheckTable(Naming: TNamingOptions; const Table: string);
  var
    Name: string;
  begin
    for Name in Naming.UnusedRequired do
      Report(Format('names.%s: the entry "%s" is never used by the generated code', [Table, Name]), '', 'names.' + Table + '.' + Name);
  end;

var
  Pair: TPair<string, TEndpointNames>;
  Name: string;
begin
  Reported := False;
  CheckTable(Options.ServiceOptions.ServiceNaming, 'service');
  CheckTable(Options.ServiceOptions.MethodNaming, 'method');
  CheckTable(Options.ServiceOptions.ParamNaming, 'param');
  CheckTable(Options.DtoOptions.ClassNaming, 'schema');
  for Name in Options.CheckErrors.Unused do
    Report(Format('checkError: the service "%s" does not exist in the generated client', [Name]), '', 'checkError.' + Name);
  for Name in Options.DtoOptions.KeyTypes.UnusedRequired do
    Report(Format('keyTypes: the entry "%s" is never used by the generated code', [Name]), '', 'keyTypes.' + Name);
  for Name in Options.DtoOptions.ExternalTypes.UnusedRequired do
    Report(Format('externalTypes: "%s" is not an array or list type of the generated model', [Name]), '', 'externalTypes.' + Name);
  for Pair in Options.ServiceOptions.EndpointNames do
    for Name in Pair.Value.UnusedParams do
      Report(Format('The parameter "%s" is not a parameter of this endpoint', [Name]), Pair.Key, 'params.' + Name);
  if Reported then
    raise EReportedError.Create('Unused name table entries');
end;

function GenerateFiles(const Request: TGenRequest): TArray<TGeneratedFile>;
var
  Root: TJSONObject;
  Coded: Boolean;
  Reach: TDictionary<string, string>;
  Strict: Boolean;
  Version: TOpenApiVersion;
begin
  Coded := Request.Selection.Enabled;
  Strict := Coded;
  Root := ReadRoot(Request, Coded);
  try
    Reach := TDictionary<string, string>.Create;
    try
      try
        Version := GetOpenApiVersion(Root, Coded);
        if Coded then
          ApplyAdaptation(Root, Request.Adaptation);
        if Coded then
          ApplySelection(Root, Request.Selection, Reach);
        case Version of
          Swagger20: Result := GenerateSourceV2(Root, Request.Options, Strict);
          OpenApi30: Result := GenerateSourceV3(Root, Request.Options, Strict);
        else
          raise Exception.Create('Unsupported OpenAPI version');
        end;
        if Coded then
          CheckUnusedMappings(Request.Options);
      except
        on E: EGeneratorError do
        begin
          // Erreur de schema : on la rattache au premier endpoint qui atteint ce schema
          if (E.EndpointKey = '') and (E.JsonPath <> '') then
          begin
            if E.JsonPath.StartsWith('components.schemas.') then
              Reach.TryGetValue(E.JsonPath.Substring(Length('components.schemas.')), E.EndpointKey)
            else
            if E.JsonPath.StartsWith('definitions.') then
              Reach.TryGetValue(E.JsonPath.Substring(Length('definitions.')), E.EndpointKey);
          end;
          raise;
        end;
      end;
    finally
      Reach.Free;
    end;
  finally
    Root.Free;
  end;
end;

procedure LogException(Logger: ILogger; E: Exception; Coded: Boolean);
var
  Msg: TLogMessage;
begin
  if E is EReportedError then
    Exit; // deja consignee
  if E is EGeneratorError then
  begin
    // Mode historique : une erreur typee garde l'ancien format "Classe: message" (sans classe EGeneratorError)
    if Coded then
      Msg := MakeLogMessage(llError, E.Message)
    else
      Msg := MakeLogMessage(llError, 'Exception: ' + E.Message);
    Msg.Code := EGeneratorError(E).Code;
    Msg.EndpointKey := EGeneratorError(E).EndpointKey;
    Msg.JsonPath := EGeneratorError(E).JsonPath;
  end
  else
  begin
    Msg := MakeLogMessage(llError, E.ClassName + ': ' + E.Message);
    if Coded then
    begin
      Msg := MakeLogMessage(llError, E.Message);
      Msg.Code := 'E-GENERATION';
    end;
  end;
  Logger.Log(Msg);
end;

function Run(const Request: TGenRequest): TGenResult;
var
  Collector: TCollectingLogger;
  Logger, Previous: ILogger;
begin
  Result := Default(TGenResult);
  Collector := TCollectingLogger.Create(Request.Logger, Request.Selection.TargetName);
  Logger := Collector;
  // Le constructeur et les analyseurs prennent le logger courant a leur creation
  Previous := SetLogger(Logger);
  try
    try
      Result.Files := GenerateFiles(Request);
      Result.Success := True;
    except
      on E: Exception do
      begin
        Result.Files := nil;
        LogException(Logger, E, Request.Selection.Enabled);
      end;
    end;
  finally
    SetLogger(Previous);
  end;
  Result.Messages := Collector.ToArray;
  if not Result.Success then
    if Request.Selection.Enabled then
      Result.ExitCode := 2
    else
      Result.ExitCode := 1;
end;

function ListEndpointsOf(const Request: TGenRequest): TListResult;
var
  Collector: TCollectingLogger;
  Logger, Previous: ILogger;
  Root: TJSONObject;
begin
  Result := Default(TListResult);
  Collector := TCollectingLogger.Create(Request.Logger, Request.Selection.TargetName);
  Logger := Collector;
  Previous := SetLogger(Logger);
  try
    try
      Root := ReadRoot(Request, True);
      try
        GetOpenApiVersion(Root, True);
        Result.Endpoints := ListEndpoints(Root);
        Result.Schemas := ListSchemaNames(Root);
        Result.Success := True;
      finally
        Root.Free;
      end;
    except
      on E: Exception do
        LogException(Logger, E, True);
    end;
  finally
    SetLogger(Previous);
  end;
  Result.Messages := Collector.ToArray;
end;

end.
