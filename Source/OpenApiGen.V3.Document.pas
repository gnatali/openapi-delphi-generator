unit OpenApiGen.V3.Document;

{ Modele minimal d'un document OpenAPI 3.0 et lecture depuis System.JSON
  (remplace OpenApi.V3.Document de TMS BIZ). Seules les informations utiles
  a la generation de code sont lues. }

interface

uses
  System.SysUtils, System.Generics.Collections, System.JSON,
  OpenApiGen.Collections, OpenApiGen.Schema;

type
  TParamIn = (piQuery, piHeader, piPath, piCookie, piUnknown);

  TParamStyle = (stMatrix, stLabel, stForm, stSimple, stSpaceDelimited, stPipeDelimited, stDeepObject);

  TParameter = class
  private
    FName: string;
    FIn: TParamIn;
    FInName: string;
    FDescription: string;
    FSchema: TJsonSchema;
    FHasContent: Boolean;
    FHasStyle: Boolean;
    FStyle: TParamStyle;
    FHasExplode: Boolean;
    FExplode: Boolean;
  public
    destructor Destroy; override;
    property Name: string read FName write FName;
    property &In: TParamIn read FIn write FIn;
    /// <summary>Valeur brute de "in", pour les messages d'erreur.</summary>
    property InName: string read FInName write FInName;
    property Description: string read FDescription write FDescription;
    property Schema: TJsonSchema read FSchema write FSchema;
    property HasContent: Boolean read FHasContent write FHasContent;
    property HasStyle: Boolean read FHasStyle write FHasStyle;
    property Style: TParamStyle read FStyle write FStyle;
    property HasExplode: Boolean read FHasExplode write FHasExplode;
    property Explode: Boolean read FExplode write FExplode;
  end;

  TReferenceParameter = class(TParameter)
  private
    FReferenceName: string;
  public
    property ReferenceName: string read FReferenceName write FReferenceName;
  end;

  TMediaType = class
  private
    FSchema: TJsonSchema;
  public
    destructor Destroy; override;
    property Schema: TJsonSchema read FSchema write FSchema;
  end;

  TRequestBody = class
  private
    FDescription: string;
    FContent: TOrderedObjectMap<TMediaType>;
  public
    constructor Create;
    destructor Destroy; override;
    property Description: string read FDescription write FDescription;
    property Content: TOrderedObjectMap<TMediaType> read FContent;
  end;

  TResponse = class
  private
    FDescription: string;
    FContent: TOrderedObjectMap<TMediaType>;
  public
    constructor Create;
    destructor Destroy; override;
    property Description: string read FDescription write FDescription;
    /// <summary>nil lorsque la reponse n'a pas de contenu.</summary>
    property Content: TOrderedObjectMap<TMediaType> read FContent;
  end;

  TOperation = class
  private
    FTags: TList<string>;
    FSummary: string;
    FDescription: string;
    FOperationId: string;
    FParameters: TObjectList<TParameter>;
    FRequestBody: TRequestBody;
    FResponses: TOrderedObjectMap<TResponse>;
  public
    constructor Create;
    destructor Destroy; override;
    property Tags: TList<string> read FTags;
    property Summary: string read FSummary write FSummary;
    property Description: string read FDescription write FDescription;
    property OperationId: string read FOperationId write FOperationId;
    property Parameters: TObjectList<TParameter> read FParameters;
    property RequestBody: TRequestBody read FRequestBody write FRequestBody;
    property Responses: TOrderedObjectMap<TResponse> read FResponses;
  end;

  TPathItem = class
  private
    FSummary: string;
    FDescription: string;
    FGet, FPut, FPost, FDelete, FPatch, FOptions, FHead, FTrace: TOperation;
  public
    destructor Destroy; override;
    property Summary: string read FSummary write FSummary;
    property Description: string read FDescription write FDescription;
    property Get: TOperation read FGet write FGet;
    property Put: TOperation read FPut write FPut;
    property Post: TOperation read FPost write FPost;
    property Delete: TOperation read FDelete write FDelete;
    property Patch: TOperation read FPatch write FPatch;
    property Options: TOperation read FOptions write FOptions;
    property Head: TOperation read FHead write FHead;
    property Trace: TOperation read FTrace write FTrace;
  end;

  TTag = class
  private
    FName: string;
    FDescription: string;
  public
    property Name: string read FName write FName;
    property Description: string read FDescription write FDescription;
  end;

  TTagList = class(TObjectList<TTag>)
  public
    function Find(const Name: string): TTag;
  end;

  TServer = class
  private
    FUrl: string;
  public
    property Url: string read FUrl write FUrl;
  end;

  TComponents = class
  private
    FSchemas: TOrderedObjectMap<TJsonSchema>;
    FParameters: TOrderedObjectMap<TParameter>;
  public
    constructor Create;
    destructor Destroy; override;
    property Schemas: TOrderedObjectMap<TJsonSchema> read FSchemas;
    property Parameters: TOrderedObjectMap<TParameter> read FParameters;
  end;

  TOpenApiDocument = class
  private
    FServers: TObjectList<TServer>;
    FTags: TTagList;
    FPaths: TOrderedObjectMap<TPathItem>;
    FComponents: TComponents;
  public
    constructor Create;
    destructor Destroy; override;
    property Servers: TObjectList<TServer> read FServers;
    property Tags: TTagList read FTags;
    property Paths: TOrderedObjectMap<TPathItem> read FPaths;
    property Components: TComponents read FComponents;
  end;

  TOpenApiDeserializer = class
  public
    /// <summary>Construit le document a partir de l'objet JSON racine.</summary>
    class function JsonToDocument(Root: TJSONObject): TOpenApiDocument; static;
  end;

function ParamInName(Value: TParamIn; const RawName: string): string;

implementation

function ParamInName(Value: TParamIn; const RawName: string): string;
begin
  case Value of
    piQuery: Result := 'Query';
    piHeader: Result := 'Header';
    piPath: Result := 'Path';
    piCookie: Result := 'Cookie';
  else
    Result := RawName;
  end;
end;

{ TParameter }

destructor TParameter.Destroy;
begin
  FSchema.Free;
  inherited;
end;

{ TMediaType }

destructor TMediaType.Destroy;
begin
  FSchema.Free;
  inherited;
end;

{ TRequestBody }

constructor TRequestBody.Create;
begin
  inherited Create;
  FContent := TOrderedObjectMap<TMediaType>.Create;
end;

destructor TRequestBody.Destroy;
begin
  FContent.Free;
  inherited;
end;

{ TResponse }

constructor TResponse.Create;
begin
  inherited Create;
  FContent := nil;
end;

destructor TResponse.Destroy;
begin
  FContent.Free;
  inherited;
end;

{ TOperation }

constructor TOperation.Create;
begin
  inherited Create;
  FTags := TList<string>.Create;
  FParameters := TObjectList<TParameter>.Create(True);
  FResponses := TOrderedObjectMap<TResponse>.Create;
end;

destructor TOperation.Destroy;
begin
  FRequestBody.Free;
  FResponses.Free;
  FParameters.Free;
  FTags.Free;
  inherited;
end;

{ TPathItem }

destructor TPathItem.Destroy;
begin
  FGet.Free;
  FPut.Free;
  FPost.Free;
  FDelete.Free;
  FPatch.Free;
  FOptions.Free;
  FHead.Free;
  FTrace.Free;
  inherited;
end;

{ TTagList }

function TTagList.Find(const Name: string): TTag;
var
  Tag: TTag;
begin
  for Tag in Self do
    if Tag.Name = Name then
      Exit(Tag);
  Result := nil;
end;

{ TComponents }

constructor TComponents.Create;
begin
  inherited Create;
  FSchemas := TOrderedObjectMap<TJsonSchema>.Create;
  FParameters := TOrderedObjectMap<TParameter>.Create;
end;

destructor TComponents.Destroy;
begin
  FParameters.Free;
  FSchemas.Free;
  inherited;
end;

{ TOpenApiDocument }

constructor TOpenApiDocument.Create;
begin
  inherited Create;
  FServers := TObjectList<TServer>.Create(True);
  FTags := TTagList.Create(True);
  FPaths := TOrderedObjectMap<TPathItem>.Create;
end;

destructor TOpenApiDocument.Destroy;
begin
  FComponents.Free;
  FPaths.Free;
  FTags.Free;
  FServers.Free;
  inherited;
end;

{ Lecture }

type
  TDocumentReader = class
  private
    FRoot: TJSONObject;
    function ResolveRef(const Ref: string; const Section: string): TJSONObject;
    function ParseParameter(Obj: TJSONObject; const Path: string): TParameter;
    function ParseMediaTypes(Content: TJSONObject; const Path: string): TOrderedObjectMap<TMediaType>;
    function ParseRequestBody(Obj: TJSONObject; const Path: string): TRequestBody;
    function ParseResponse(Obj: TJSONObject; const Path: string): TResponse;
    function ParseOperation(Obj: TJSONObject; PathParams: TJSONArray; const Path: string): TOperation;
    function ParsePathItem(Obj: TJSONObject; const Path: string): TPathItem;
  public
    function Read(ARoot: TJSONObject): TOpenApiDocument;
  end;

// Retrouve l'objet cible d'un "$ref" local du type "#/components/<section>/<nom>"
function TDocumentReader.ResolveRef(const Ref: string; const Section: string): TJSONObject;
var
  Components, Sect: TJSONObject;
begin
  Result := nil;
  Components := JsonObject(FRoot, 'components');
  Sect := JsonObject(Components, Section);
  if Sect <> nil then
    Result := JsonObject(Sect, LastRefSegment(Ref));
end;

function TDocumentReader.ParseParameter(Obj: TJSONObject; const Path: string): TParameter;
var
  RefParam: TReferenceParameter;
  Param: TParameter;
  S: string;
  Flag: Boolean;
begin
  if Obj.GetValue('$ref') <> nil then
  begin
    RefParam := TReferenceParameter.Create;
    RefParam.ReferenceName := LastRefSegment(JsonString(Obj, '$ref'));
    Exit(RefParam);
  end;

  Param := TParameter.Create;
  try
    Param.Name := JsonString(Obj, 'name');
    Param.Description := JsonString(Obj, 'description');
    Param.InName := JsonString(Obj, 'in');
    S := LowerCase(Param.InName);
    if S = 'query' then
      Param.&In := piQuery
    else
    if S = 'header' then
      Param.&In := piHeader
    else
    if S = 'path' then
      Param.&In := piPath
    else
    if S = 'cookie' then
      Param.&In := piCookie
    else
      Param.&In := piUnknown;

    if Obj.GetValue('schema') <> nil then
      Param.Schema := ParseSchema(Obj.GetValue('schema'), Path + '.schema');
    Param.HasContent := Obj.GetValue('content') <> nil;

    S := JsonString(Obj, 'style');
    if S <> '' then
    begin
      Param.HasStyle := True;
      if S = 'matrix' then Param.Style := stMatrix
      else if S = 'label' then Param.Style := stLabel
      else if S = 'form' then Param.Style := stForm
      else if S = 'simple' then Param.Style := stSimple
      else if S = 'spaceDelimited' then Param.Style := stSpaceDelimited
      else if S = 'pipeDelimited' then Param.Style := stPipeDelimited
      else if S = 'deepObject' then Param.Style := stDeepObject
      else
        raise EJSchemaReaderException.CreateFmt('Invalid parameter style %s at %s', [S, Path]);
    end;
    Param.Explode := JsonBool(Obj, 'explode', False, Flag);
    Param.HasExplode := Flag;
  except
    Param.Free;
    raise;
  end;
  Result := Param;
end;

function TDocumentReader.ParseMediaTypes(Content: TJSONObject; const Path: string): TOrderedObjectMap<TMediaType>;
var
  I: Integer;
  Media: TMediaType;
  MediaObj: TJSONObject;
begin
  Result := TOrderedObjectMap<TMediaType>.Create;
  try
    for I := 0 to Content.Count - 1 do
    begin
      Media := TMediaType.Create;
      Result.Add(Content.Pairs[I].JsonString.Value, Media);
      if Content.Pairs[I].JsonValue is TJSONObject then
      begin
        MediaObj := TJSONObject(Content.Pairs[I].JsonValue);
        if MediaObj.GetValue('schema') <> nil then
          Media.Schema := ParseSchema(MediaObj.GetValue('schema'),
            Path + '.' + Content.Pairs[I].JsonString.Value + '.schema');
      end;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TDocumentReader.ParseRequestBody(Obj: TJSONObject; const Path: string): TRequestBody;
var
  Content: TJSONObject;
  Target: TJSONObject;
begin
  Target := Obj;
  // Reference vers #/components/requestBodies/<nom>
  if Obj.GetValue('$ref') <> nil then
  begin
    Target := ResolveRef(JsonString(Obj, '$ref'), 'requestBodies');
    if Target = nil then
      raise EJSchemaReaderException.CreateFmt('Could not solve request body reference "%s" at %s',
        [JsonString(Obj, '$ref'), Path]);
  end;

  Result := TRequestBody.Create;
  try
    Result.Description := JsonString(Target, 'description');
    Content := JsonObject(Target, 'content');
    if Content <> nil then
    begin
      Result.FContent.Free;
      Result.FContent := ParseMediaTypes(Content, Path + '.content');
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TDocumentReader.ParseResponse(Obj: TJSONObject; const Path: string): TResponse;
var
  Content: TJSONObject;
  Target: TJSONObject;
begin
  Target := Obj;
  // Reference vers #/components/responses/<nom>
  if Obj.GetValue('$ref') <> nil then
  begin
    Target := ResolveRef(JsonString(Obj, '$ref'), 'responses');
    if Target = nil then
      raise EJSchemaReaderException.CreateFmt('Could not solve response reference "%s" at %s',
        [JsonString(Obj, '$ref'), Path]);
  end;

  Result := TResponse.Create;
  try
    Result.Description := JsonString(Target, 'description');
    Content := JsonObject(Target, 'content');
    if Content <> nil then
      Result.FContent := ParseMediaTypes(Content, Path + '.content');
  except
    Result.Free;
    raise;
  end;
end;

function TDocumentReader.ParseOperation(Obj: TJSONObject; PathParams: TJSONArray; const Path: string): TOperation;
var
  Arr: TJSONArray;
  I, J: Integer;
  Param: TParameter;
  Existing: TParameter;
  Tag: string;
  Responses: TJSONObject;
  Skip: Boolean;
  InsertAt: Integer;
begin
  InsertAt := 0;
  Result := TOperation.Create;
  try
    Result.Summary := JsonString(Obj, 'summary');
    Result.Description := JsonString(Obj, 'description');
    Result.OperationId := JsonString(Obj, 'operationId');

    for Tag in StringList(JsonArray(Obj, 'tags')) do
      Result.Tags.Add(Tag);

    // Parametres de l'operation
    Arr := JsonArray(Obj, 'parameters');
    if Arr <> nil then
      for I := 0 to Arr.Count - 1 do
        if Arr.Items[I] is TJSONObject then
          Result.Parameters.Add(ParseParameter(TJSONObject(Arr.Items[I]), Format('%s.parameters[%d]', [Path, I])));

    // Parametres declares au niveau du chemin: ils s'appliquent a toutes les operations,
    // sauf s'ils sont redefinis par l'operation (meme nom et meme emplacement).
    if PathParams <> nil then
      for I := 0 to PathParams.Count - 1 do
        if PathParams.Items[I] is TJSONObject then
        begin
          Param := ParseParameter(TJSONObject(PathParams.Items[I]), Format('%s.parameters[%d]', [Path, I]));
          Skip := False;
          if not (Param is TReferenceParameter) then
            for J := 0 to Result.Parameters.Count - 1 do
            begin
              Existing := Result.Parameters[J];
              if not (Existing is TReferenceParameter) and (Existing.Name = Param.Name) and (Existing.&In = Param.&In) then
                Skip := True;
            end;
          if Skip then
            Param.Free
          else
          begin
            Result.Parameters.Insert(InsertAt, Param);
            Inc(InsertAt);
          end;
        end;

    if Obj.GetValue('requestBody') is TJSONObject then
      Result.RequestBody := ParseRequestBody(JsonObject(Obj, 'requestBody'), Path + '.requestBody');

    Responses := JsonObject(Obj, 'responses');
    if Responses <> nil then
      for I := 0 to Responses.Count - 1 do
        if Responses.Pairs[I].JsonValue is TJSONObject then
          Result.Responses.Add(Responses.Pairs[I].JsonString.Value,
            ParseResponse(TJSONObject(Responses.Pairs[I].JsonValue),
              Path + '.responses.' + Responses.Pairs[I].JsonString.Value));
  except
    Result.Free;
    raise;
  end;
end;

function TDocumentReader.ParsePathItem(Obj: TJSONObject; const Path: string): TPathItem;

  function Op(const Method: string): TOperation;
  begin
    if Obj.GetValue(Method) is TJSONObject then
      Result := ParseOperation(JsonObject(Obj, Method), JsonArray(Obj, 'parameters'), Path + '.' + Method)
    else
      Result := nil;
  end;

begin
  Result := TPathItem.Create;
  try
    Result.Summary := JsonString(Obj, 'summary');
    Result.Description := JsonString(Obj, 'description');
    Result.Get := Op('get');
    Result.Put := Op('put');
    Result.Post := Op('post');
    Result.Delete := Op('delete');
    Result.Patch := Op('patch');
    Result.Options := Op('options');
    Result.Head := Op('head');
    Result.Trace := Op('trace');
  except
    Result.Free;
    raise;
  end;
end;

function TDocumentReader.Read(ARoot: TJSONObject): TOpenApiDocument;
var
  Arr: TJSONArray;
  Obj, Sect: TJSONObject;
  I: Integer;
  Server: TServer;
  Tag: TTag;
  Param: TParameter;
begin
  FRoot := ARoot;
  Result := TOpenApiDocument.Create;
  try
    // Serveurs
    Arr := JsonArray(ARoot, 'servers');
    if Arr <> nil then
      for I := 0 to Arr.Count - 1 do
        if Arr.Items[I] is TJSONObject then
        begin
          Server := TServer.Create;
          Result.Servers.Add(Server);
          Server.Url := JsonString(TJSONObject(Arr.Items[I]), 'url');
        end;

    // Tags
    Arr := JsonArray(ARoot, 'tags');
    if Arr <> nil then
      for I := 0 to Arr.Count - 1 do
        if Arr.Items[I] is TJSONObject then
        begin
          Tag := TTag.Create;
          Result.Tags.Add(Tag);
          Tag.Name := JsonString(TJSONObject(Arr.Items[I]), 'name');
          Tag.Description := JsonString(TJSONObject(Arr.Items[I]), 'description');
        end;

    // Composants (schemas et parametres reutilisables)
    Obj := JsonObject(ARoot, 'components');
    if Obj <> nil then
    begin
      Result.FComponents := TComponents.Create;
      Sect := JsonObject(Obj, 'schemas');
      if Sect <> nil then
        for I := 0 to Sect.Count - 1 do
          Result.Components.Schemas.Add(Sect.Pairs[I].JsonString.Value,
            ParseSchema(Sect.Pairs[I].JsonValue, '$.components.schemas.' + Sect.Pairs[I].JsonString.Value));
      Sect := JsonObject(Obj, 'parameters');
      if Sect <> nil then
        for I := 0 to Sect.Count - 1 do
          if Sect.Pairs[I].JsonValue is TJSONObject then
          begin
            Param := ParseParameter(TJSONObject(Sect.Pairs[I].JsonValue),
              '$.components.parameters.' + Sect.Pairs[I].JsonString.Value);
            Result.Components.Parameters.Add(Sect.Pairs[I].JsonString.Value, Param);
          end;
    end;

    // Chemins
    Obj := JsonObject(ARoot, 'paths');
    if Obj <> nil then
      for I := 0 to Obj.Count - 1 do
        if Obj.Pairs[I].JsonValue is TJSONObject then
          Result.Paths.Add(Obj.Pairs[I].JsonString.Value,
            ParsePathItem(TJSONObject(Obj.Pairs[I].JsonValue), '$.paths.' + Obj.Pairs[I].JsonString.Value));
  except
    Result.Free;
    raise;
  end;
end;

{ TOpenApiDeserializer }

class function TOpenApiDeserializer.JsonToDocument(Root: TJSONObject): TOpenApiDocument;
var
  Reader: TDocumentReader;
begin
  Reader := TDocumentReader.Create;
  try
    Result := Reader.Read(Root);
  finally
    Reader.Free;
  end;
end;

end.
