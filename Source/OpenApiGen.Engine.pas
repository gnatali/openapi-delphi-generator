unit OpenApiGen.Engine;

{ Moteur du generateur : document OpenAPI -> fichiers Delphi en memoire.

  Aucune entree/sortie console ni ecriture de fichier ici : la lecture du document passe par
  IDocumentReader (injectable), les messages par ILogger, le resultat est rendu en memoire.
  L'appelant (ligne de commande, interface graphique, tests) decide de ce qu'il en fait.

  Limite : le moteur ne lance pas deux generations en parallele (le logger courant et la table
  des mots reserves de DelphiWriter sont des etats globaux non proteges). }

interface

uses
  System.SysUtils,
  OpenApiGen.Options,
  OpenApiGen.Logging,
  OpenApiGen.Output;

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

  TGenRequest = record
    /// <summary>Document a lire (chemin ou URL), transmis tel quel au lecteur.</summary>
    InputDocument: string;
    /// <summary>Options deja chargees (non possedees par le moteur).</summary>
    Options: TBuilderOptions;
    /// <summary>Lecteur du document ; nil : TDefaultDocumentReader.</summary>
    Reader: IDocumentReader;
    /// <summary>Recoit aussi chaque message au fil de l'eau (optionnel). Le resultat les contient toujours.</summary>
    Logger: ILogger;
  end;

  TGenResult = record
    Success: Boolean;
    /// <summary>0 si Success, sinon 1.</summary>
    ExitCode: Integer;
    Files: TArray<TGeneratedFile>;
    Messages: TArray<TLogMessage>;
  end;

/// <summary>Genere les fichiers. Les erreurs (document illisible, version non geree, erreur de schema)
/// ne sont pas levees : elles deviennent un message d'erreur et Success = False.</summary>
function Run(const Request: TGenRequest): TGenResult;

implementation

uses
  System.Classes, System.StrUtils, System.IOUtils, System.JSON, System.Generics.Collections,
  System.Net.HttpClient,
  OpenApiGen.V2.Importer,
  OpenApiGen.V3.Importer;

type
  TOpenApiVersion = (Swagger20, OpenApi30);

  /// <summary>Collecte les messages et les relaie a un logger optionnel.</summary>
  TCollectingLogger = class(TLogger)
  private
    FMessages: TList<TLogMessage>;
    FForward: ILogger;
  public
    constructor Create(const Forward: ILogger);
    destructor Destroy; override;
    procedure Log(const Msg: TLogMessage); override;
    function ToArray: TArray<TLogMessage>;
  end;

{ TCollectingLogger }

constructor TCollectingLogger.Create(const Forward: ILogger);
begin
  inherited Create;
  FMessages := TList<TLogMessage>.Create;
  FForward := Forward;
end;

destructor TCollectingLogger.Destroy;
begin
  FMessages.Free;
  inherited;
end;

procedure TCollectingLogger.Log(const Msg: TLogMessage);
begin
  FMessages.Add(Msg);
  if FForward <> nil then
    FForward.Log(Msg);
end;

function TCollectingLogger.ToArray: TArray<TLogMessage>;
begin
  Result := FMessages.ToArray;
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

function ParseDocument(const Content: string): TJSONObject;
var
  Value: TJSONValue;
begin
  try
    // Un eventuel BOM en tete du contenu ne fait pas partie du JSON
    Value := TJSONObject.ParseJSONValue(Content.TrimLeft([#$FEFF]), True, True);
  except
    on E: Exception do
      raise Exception.CreateFmt('Cannot read the OpenApi document - %s (%s)', [E.Message, E.ClassName]);
  end;
  if not (Value is TJSONObject) then
  begin
    Value.Free;
    raise Exception.Create('Cannot read the OpenApi document - the root of the document must be a JSON object');
  end;
  Result := TJSONObject(Value);
end;

function GetOpenApiVersion(Root: TJSONObject): TOpenApiVersion;
var
  Value: TJSONValue;
  Version: string;
begin
  Value := Root.GetValue('swagger');
  if Value is TJSONString then
  begin
    Version := TJSONString(Value).Value;
    if StartsStr('2.0', Version) then
      Exit(Swagger20);
    raise Exception.CreateFmt('Cannot retrieve OpenApi version - unsupported Swagger version "%s"', [Version]);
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
      GetLogger.Warning('OpenAPI 3.1 is only partially supported, the document is processed as OpenAPI 3.0');
      Exit(OpenApi30);
    end;
    raise Exception.CreateFmt('Cannot retrieve OpenApi version - unsupported OpenApi version "%s"', [Version]);
  end;

  raise Exception.Create('Cannot retrieve OpenApi version - Version property not found');
end;

function GenerateFiles(const Request: TGenRequest): TArray<TGeneratedFile>;
var
  Reader: IDocumentReader;
  Content, BaseUrl: string;
  Root: TJSONObject;
begin
  Reader := Request.Reader;
  if Reader = nil then
    Reader := TDefaultDocumentReader.Create;

  Content := Reader.Read(Request.InputDocument, BaseUrl);
  if (BaseUrl <> '') and (Request.Options.DocumentUrl = '') then
    Request.Options.DocumentUrl := BaseUrl;

  Root := ParseDocument(Content);
  try
    case GetOpenApiVersion(Root) of
      Swagger20: Result := GenerateSourceV2(Root, Request.Options);
      OpenApi30: Result := GenerateSourceV3(Root, Request.Options);
    else
      raise Exception.Create('Unsupported OpenAPI version');
    end;
  finally
    Root.Free;
  end;
end;

function Run(const Request: TGenRequest): TGenResult;
var
  Collector: TCollectingLogger;
  Logger, Previous: ILogger;
begin
  Result := Default(TGenResult);
  Collector := TCollectingLogger.Create(Request.Logger);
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
        Logger.Error(E.ClassName + ': ' + E.Message);
      end;
    end;
  finally
    SetLogger(Previous);
  end;
  Result.Messages := Collector.ToArray;
  if not Result.Success then
    Result.ExitCode := 1;
end;

end.
