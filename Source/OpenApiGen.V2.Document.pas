unit OpenApiGen.V2.Document;

{ Modele minimal d'un document Swagger 2.0 et lecture depuis System.JSON
  (remplace OpenApi.Document de TMS BIZ). Seules les informations utiles
  a la generation de code sont lues. }

interface

uses
  System.SysUtils, System.Generics.Collections, System.JSON,
  OpenApiGen.Collections, OpenApiGen.Schema;

type
  TProtocol = (Http, Https, Ws, Wss);
  TProtocols = set of TProtocol;

  TParamIn = (piBody, piQuery, piPath, piFormData, piHeader, piUnknown);

  TParameter = class
  private
    FName: string;
    FIn: TParamIn;
    FInName: string;
    FDescription: string;
    FSchema: TJsonSchema;
    function GetInBody: Boolean;
  public
    destructor Destroy; override;
    property Name: string read FName write FName;
    property &In: TParamIn read FIn write FIn;
    /// <summary>Valeur brute de "in", pour les messages d'erreur.</summary>
    property InName: string read FInName write FInName;
    property Description: string read FDescription write FDescription;
    property InBody: Boolean read GetInBody;
    /// <summary>Schema du corps (parametre "body") ou schema deduit de type/format/items.</summary>
    property Schema: TJsonSchema read FSchema write FSchema;
  end;

  TResponse = class
  private
    FDescription: string;
    FSchema: TJsonSchema;
  public
    destructor Destroy; override;
    property Description: string read FDescription write FDescription;
    property Schema: TJsonSchema read FSchema write FSchema;
  end;

  TOperation = class
  private
    FTags: TList<string>;
    FConsumes: TList<string>;
    FProduces: TList<string>;
    FSummary: string;
    FDescription: string;
    FOperationId: string;
    FParameters: TObjectList<TParameter>;
    FResponses: TOrderedObjectMap<TResponse>;
  public
    constructor Create;
    destructor Destroy; override;
    property Tags: TList<string> read FTags;
    property Consumes: TList<string> read FConsumes;
    property Produces: TList<string> read FProduces;
    property Summary: string read FSummary write FSummary;
    property Description: string read FDescription write FDescription;
    property OperationId: string read FOperationId write FOperationId;
    property Parameters: TObjectList<TParameter> read FParameters;
    property Responses: TOrderedObjectMap<TResponse> read FResponses;
  end;

  TPathItem = class
  private
    FGet, FPut, FPost, FDelete, FPatch, FOptions, FHead: TOperation;
  public
    destructor Destroy; override;
    property Get: TOperation read FGet write FGet;
    property Put: TOperation read FPut write FPut;
    property Post: TOperation read FPost write FPost;
    property Delete: TOperation read FDelete write FDelete;
    property Patch: TOperation read FPatch write FPatch;
    property Options: TOperation read FOptions write FOptions;
    property Head: TOperation read FHead write FHead;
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

  TOpenApiDocument = class
  private
    FHost: string;
    FBasePath: string;
    FSchemes: TProtocols;
    FConsumes: TList<string>;
    FProduces: TList<string>;
    FDefinitions: TOrderedObjectMap<TJsonSchema>;
    FPaths: TOrderedObjectMap<TPathItem>;
    FTags: TTagList;
  public
    constructor Create;
    destructor Destroy; override;
    property Host: string read FHost write FHost;
    property BasePath: string read FBasePath write FBasePath;
    property Schemes: TProtocols read FSchemes write FSchemes;
    property Consumes: TList<string> read FConsumes;
    property Produces: TList<string> read FProduces;
    property Definitions: TOrderedObjectMap<TJsonSchema> read FDefinitions;
    property Paths: TOrderedObjectMap<TPathItem> read FPaths;
    property Tags: TTagList read FTags;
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
    piBody: Result := 'Body';
    piQuery: Result := 'Query';
    piPath: Result := 'Path';
    piFormData: Result := 'FormData';
    piHeader: Result := 'Header';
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

function TParameter.GetInBody: Boolean;
begin
  Result := FIn = piBody;
end;

{ TResponse }

destructor TResponse.Destroy;
begin
  FSchema.Free;
  inherited;
end;

{ TOperation }

constructor TOperation.Create;
begin
  inherited Create;
  FTags := TList<string>.Create;
  FConsumes := TList<string>.Create;
  FProduces := TList<string>.Create;
  FParameters := TObjectList<TParameter>.Create(True);
  FResponses := TOrderedObjectMap<TResponse>.Create;
end;

destructor TOperation.Destroy;
begin
  FResponses.Free;
  FParameters.Free;
  FProduces.Free;
  FConsumes.Free;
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

{ TOpenApiDocument }

constructor TOpenApiDocument.Create;
begin
  inherited Create;
  FConsumes := TList<string>.Create;
  FProduces := TList<string>.Create;
  FDefinitions := TOrderedObjectMap<TJsonSchema>.Create;
  FPaths := TOrderedObjectMap<TPathItem>.Create;
  FTags := TTagList.Create(True);
end;

destructor TOpenApiDocument.Destroy;
begin
  FTags.Free;
  FPaths.Free;
  FDefinitions.Free;
  FProduces.Free;
  FConsumes.Free;
  inherited;
end;

{ Lecture }

type
  TDocumentReader = class
  private
    FRoot: TJSONObject;
    procedure FillStrings(Target: TList<string>; Arr: TJSONArray);
    function ParseParameter(Obj: TJSONObject; const Path: string): TParameter;
    function ParseResponse(Obj: TJSONObject; const Path: string): TResponse;
    function ParseOperation(Obj: TJSONObject; PathParams: TJSONArray; const Path: string): TOperation;
    function ParsePathItem(Obj: TJSONObject; const Path: string): TPathItem;
  public
    function Read(ARoot: TJSONObject): TOpenApiDocument;
  end;

procedure TDocumentReader.FillStrings(Target: TList<string>; Arr: TJSONArray);
var
  S: string;
begin
  for S in StringList(Arr) do
    Target.Add(S);
end;

function TDocumentReader.ParseParameter(Obj: TJSONObject; const Path: string): TParameter;
var
  Target: TJSONObject;
  Globals: TJSONObject;
  S: string;
begin
  Target := Obj;
  // Reference vers #/parameters/<nom>
  if Obj.GetValue('$ref') <> nil then
  begin
    Globals := JsonObject(FRoot, 'parameters');
    Target := JsonObject(Globals, LastRefSegment(JsonString(Obj, '$ref')));
    if Target = nil then
      raise EJSchemaReaderException.CreateFmt('Could not solve parameter reference "%s" at %s',
        [JsonString(Obj, '$ref'), Path]);
  end;

  Result := TParameter.Create;
  try
    Result.Name := JsonString(Target, 'name');
    Result.Description := JsonString(Target, 'description');
    Result.InName := JsonString(Target, 'in');
    S := LowerCase(Result.InName);
    if S = 'body' then
      Result.&In := piBody
    else
    if S = 'query' then
      Result.&In := piQuery
    else
    if S = 'path' then
      Result.&In := piPath
    else
    if S = 'formdata' then
      Result.&In := piFormData
    else
    if S = 'header' then
      Result.&In := piHeader
    else
      Result.&In := piUnknown;

    if Result.&In = piBody then
    begin
      if Target.GetValue('schema') <> nil then
        Result.Schema := ParseSchema(Target.GetValue('schema'), Path + '.schema');
    end
    else
    begin
      // Les parametres hors "body" decrivent leur type directement (type, format, items):
      // le parametre lui-meme sert de schema.
      if Target.GetValue('type') = nil then
        Result.Schema := TStringSchema.Create
      else
        Result.Schema := ParseSchema(Target, Path);
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TDocumentReader.ParseResponse(Obj: TJSONObject; const Path: string): TResponse;
var
  Target: TJSONObject;
  Globals: TJSONObject;
begin
  Target := Obj;
  // Reference vers #/responses/<nom>
  if Obj.GetValue('$ref') <> nil then
  begin
    Globals := JsonObject(FRoot, 'responses');
    Target := JsonObject(Globals, LastRefSegment(JsonString(Obj, '$ref')));
    if Target = nil then
      raise EJSchemaReaderException.CreateFmt('Could not solve response reference "%s" at %s',
        [JsonString(Obj, '$ref'), Path]);
  end;

  Result := TResponse.Create;
  try
    Result.Description := JsonString(Target, 'description');
    if Target.GetValue('schema') <> nil then
      Result.Schema := ParseSchema(Target.GetValue('schema'), Path + '.schema');
  except
    Result.Free;
    raise;
  end;
end;

function TDocumentReader.ParseOperation(Obj: TJSONObject; PathParams: TJSONArray; const Path: string): TOperation;
var
  Arr: TJSONArray;
  I, J: Integer;
  Param, Existing: TParameter;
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
    FillStrings(Result.Tags, JsonArray(Obj, 'tags'));
    FillStrings(Result.Consumes, JsonArray(Obj, 'consumes'));
    FillStrings(Result.Produces, JsonArray(Obj, 'produces'));

    Arr := JsonArray(Obj, 'parameters');
    if Arr <> nil then
      for I := 0 to Arr.Count - 1 do
        if Arr.Items[I] is TJSONObject then
          Result.Parameters.Add(ParseParameter(TJSONObject(Arr.Items[I]), Format('%s.parameters[%d]', [Path, I])));

    // Parametres declares au niveau du chemin (sauf redefinition dans l'operation)
    if PathParams <> nil then
      for I := 0 to PathParams.Count - 1 do
        if PathParams.Items[I] is TJSONObject then
        begin
          Param := ParseParameter(TJSONObject(PathParams.Items[I]), Format('%s.parameters[%d]', [Path, I]));
          Skip := False;
          for J := 0 to Result.Parameters.Count - 1 do
          begin
            Existing := Result.Parameters[J];
            if (Existing.Name = Param.Name) and (Existing.&In = Param.&In) then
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
    Result.Get := Op('get');
    Result.Put := Op('put');
    Result.Post := Op('post');
    Result.Delete := Op('delete');
    Result.Patch := Op('patch');
    Result.Options := Op('options');
    Result.Head := Op('head');
  except
    Result.Free;
    raise;
  end;
end;

function TDocumentReader.Read(ARoot: TJSONObject): TOpenApiDocument;
var
  Obj: TJSONObject;
  Arr: TJSONArray;
  I: Integer;
  S: string;
  Tag: TTag;
begin
  FRoot := ARoot;
  Result := TOpenApiDocument.Create;
  try
    Result.Host := JsonString(ARoot, 'host');
    Result.BasePath := JsonString(ARoot, 'basePath');
    for S in StringList(JsonArray(ARoot, 'schemes')) do
      if SameText(S, 'http') then
        Include(Result.FSchemes, Http)
      else
      if SameText(S, 'https') then
        Include(Result.FSchemes, Https)
      else
      if SameText(S, 'ws') then
        Include(Result.FSchemes, Ws)
      else
      if SameText(S, 'wss') then
        Include(Result.FSchemes, Wss);
    FillStrings(Result.Consumes, JsonArray(ARoot, 'consumes'));
    FillStrings(Result.Produces, JsonArray(ARoot, 'produces'));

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

    Obj := JsonObject(ARoot, 'definitions');
    if Obj <> nil then
      for I := 0 to Obj.Count - 1 do
        Result.Definitions.Add(Obj.Pairs[I].JsonString.Value,
          ParseSchema(Obj.Pairs[I].JsonValue, '$.definitions.' + Obj.Pairs[I].JsonString.Value));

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
