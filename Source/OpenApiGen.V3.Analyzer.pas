unit OpenApiGen.V3.Analyzer;

interface

uses
  Generics.Collections, SysUtils, Classes, TypInfo, StrUtils,

  OpenApiGen.Collections,
  OpenApiGen.Schema,
  OpenApiGen.V3.Document,

  OpenApiGen.Options,
  OpenApiGen.Logging,
  OpenApiGen.EndpointKeys,
  OpenApiGen.CustomAnalyzer,
  OpenApiGen.Metadata;

type
  TOpenApiAnalyzer = class(TOpenApiCustomAnalyzer)
  strict private
    FDocument: TOpenApiDocument;
    function GetBaseUrl: string;
    function BuildMetaMethod(Method: TMetaMethod; const Path: string; Operation: TOperation; const HttpMethod: string): Boolean;
    procedure ProcessPathItem(const Path: string; PathItem: TPathItem);
    procedure ProcessOperation(const Path: string; PathItem: TPathItem; Operation: TOperation; const HttpMethod: string);
    procedure BuildMetaParam(MetaParam: TMetaParam; Param: TParameter; const MethodName: string);
    procedure DoSolveServiceOperation(var ServiceName, ServiceDescription, OperationName: string;
      const Path: string; PathItem: TPathItem; Operation: TOperation);
  strict protected
    function MetaTypeFromReference(RefSchema: TReferenceSchema; const DefaultTypeName: string; ListType: TListType): IMetaType; override;
    function ParameterFromReference(RefParam: TReferenceParameter): TParameter;
  public
    procedure Analyze(ADocument: TOpenApiDocument);
    property Document: TOpenApiDocument read FDocument;
  end;

const
  MimeTypeJson = 'application/json';

implementation

// Indique si le code de reponse HTTP correspond a un succes (1xx/2xx) ou a la reponse par defaut
function IsSuccessResponse(const Code: string): Boolean;
var
  Value: Integer;
begin
  if Code = 'default' then
    Exit(True);
  if TryStrToInt(Code, Value) then
    Exit(Value < 300);
  // Codes generiques du type 2XX
  Result := (Length(Code) = 3) and CharInSet(Code[1], ['1', '2']);
end;

function ChooseStr(const S1, S2: string): string;
begin
  if S1 <> '' then
    Result := S1
  else
    Result := S2;
end;

{ TOpenApiAnalyzer }

procedure TOpenApiAnalyzer.Analyze(ADocument: TOpenApiDocument);
var
  Path: TPair<string, TPathItem>;
  Schema: TPair<string, TJsonSchema>;
  Schemas: TOrderedObjectMap<TJsonSchema>;
  I: Integer;
begin
  FDocument := ADocument;

  // Build meta information
  MetaClient.Clear;

  if Document.Components <> nil then
  begin
    Schemas := Document.Components.Schemas;
    for I := Schemas.Count - 1 downto 0 do
    begin
      if MustExcludeSchema(Schemas.Keys[I]) then
        Schemas.Delete(I);
    end;

    for Schema in Schemas do
      if Strict then
      begin
        try
          MetaTypeFromSchema(Schema.Value, Schema.Key, TListType.ltAuto);
        except
          on E: EGeneratorError do
            raise;
          on E: Exception do
            FailSchema('components.schemas.' + Schema.Key, Format('Schema "%s" cannot be read: %s', [Schema.Key, E.Message]));
        end;
      end
      else
        MetaTypeFromSchema(Schema.Value, Schema.Key, TListType.ltAuto);
  end;
  for Path in Document.Paths do
    ProcessPathItem(Path.Key, Path.Value);

  MetaClient.InterfaceName := Format('I%sClient', [Options.ClientName]);
  MetaClient.ClientClass := Format('T%sClient', [Options.ClientName]);
  MetaClient.ConfigClass := Format('T%sConfig', [Options.ClientName]);
  // Classe de configuration ecrite a la main (M8a, D28) : aucune URL n'est ni ecrite ni exigee
  if not Options.ClientConfig.Active then
    MetaClient.BaseUrl := GetBaseUrl;
end;

function TOpenApiAnalyzer.BuildMetaMethod(Method: TMetaMethod; const Path: string; Operation: TOperation;
  const HttpMethod: string): Boolean;
var
  Param: TParameter;
  ResponseType: IMetaType;
  ResponseItem: TPair<string, TResponse>;
  TargetResponseType: IMetaType;
  MetaParam: TMetaParam;
  ErrorMsg: string;
  ListType: TListType;
  ConsumesJson: Boolean;
  ProducesJson: Boolean;
  ContentPair: TPair<string, TMediaType>;
  BodyParamName: string;
  SourceParam: TParameter;
begin
//  if (Operation.Servers <> nil) and (Operation.Servers.Count > 1) then
//    raise Exception.Create('Multiple servers are not yet supported');

  Result := False;
  try
    Method.HttpMethod := HttpMethod;
    Method.UrlPath := Path;

    if Operation.Parameters <> nil then
      for Param in Operation.Parameters do
      begin
        SourceParam := Param;
        if Param is TReferenceParameter then
          SourceParam := ParameterFromReference(Param as TReferenceParameter);

        // Avoid duplicated parameters
        if Method.FindParamRest(SourceParam.Name) <> nil then
          Continue;

        MetaParam := TMetaParam.Create;
        Method.Params.Add(MetaParam);

        MetaParam.Description := SourceParam.Description;
        BuildMetaParam(MetaParam, SourceParam, Method.CodeName);
      end;

    if Operation.RequestBody <> nil then
    begin
      ConsumesJson := False;
      if Operation.RequestBody.Content <> nil then
        for ContentPair in Operation.RequestBody.Content do
          if SameText(MimeTypeJson, ContentPair.Key) then
          begin
            ConsumesJson := True;

            // Add JSON body param
            MetaParam := TMetaParam.Create;
            Method.Params.Add(MetaParam);
            MetaParam.Description := Operation.RequestBody.Description;

            BodyParamName := 'Body';
            MetaParam.RestName := BodyParamName;
            MetaParam.CodeName := ParamCodeName(MetaParam.RestName);
            MetaParam.ParamType := MetaTypeFromSchema(ContentPair.Value.Schema, Method.CodeName + 'Input', TListType.ltAuto);
            MetaParam.Location := TParamLocation.plBody;
          end;
      if ConsumesJson then
        Method.Consumes := MimeTypeJson
      else
        raise EOpenApiAnalyzerException.CreateFmt('Request body is present in method "%s" but does not consume JSON', [Method.UrlPath]);
    end;

    ProducesJson := False;
    ResponseType := nil;
    for ResponseItem in Operation.Responses do
      if IsSuccessResponse(ResponseItem.Key) and Assigned(ResponseItem.Value.Content) then
      begin
        for ContentPair in ResponseItem.Value.Content do
          if SameText(MimeTypeJson, ContentPair.Key) then
            begin
              ProducesJson := True;

              if Options.XDataService then
                ListType := TListType.ltArray
              else
                ListType := TListType.ltAuto;

              TargetResponseType := MetaTypeFromSchema(ContentPair.Value.Schema, Method.CodeName + 'Output', ListType);
              if ResponseType = nil then
                ResponseType := TargetResponseType
              else
              if ResponseType.TypeName <> TargetResponseType.TypeName then
                Logger.Warning(string.Format('Ambiguous response types for %s: %s and %s', [Operation.OperationId, ResponseType.TypeName, TargetResponseType.TypeName]))
            end;
      end;
    Method.ReturnType := ResponseType;
    if (ResponseType <> nil) and not ResponseType.IsBinary then
      if ProducesJson then
        Method.Produces := MimeTypeJson
      else
        raise EOpenApiAnalyzerException.CreateFmt('Response body is present in method "%s" but does not produce JSON', [Method.UrlPath]);
    Result := True;
  except
    on E: EGeneratorError do
      raise;
    on E: Exception do
    begin
      // Mode parametrage : un endpoint coche que le generateur ne peut pas produire est une erreur (D27)
      if Strict then
        raise EGeneratorError.Create('E-ENDPOINT-NON-GENERE', E.Message, EndpointKey(HttpMethod, Path));
      if E is EOpenApiAnalyzerException then
      begin
        Method.Ignore := True;
        ForgetEndpoint(HttpMethod, Path);
        ErrorMsg := Format('Import of %s %s failed: %s', [HttpMethod, Path, E.Message]);
        Logger.Warning(ErrorMsg);
      end
      else
        raise;
    end;
  end;
end;

procedure TOpenApiAnalyzer.BuildMetaParam(MetaParam: TMetaParam; Param: TParameter; const MethodName: string);

  procedure DefineStyleAndExplode(DefaultStyle: TParamStyle; out Style: TParamStyle; out Explode: Boolean);
  begin
    if Param.HasStyle then
      Style := Param.Style
    else
      Style := DefaultStyle;
    if Param.HasExplode then
      Explode := Param.Explode
    else
      Explode := Style = TParamStyle.stForm;
  end;

var
  Style: TParamStyle;
  Explode: Boolean;
begin
  if Param.Schema = nil then
    raise EOpenApiAnalyzerException.CreateFmt('%s.%s: missing schema', [MethodName, Param.Name]);
  if Param.HasContent then
    raise EOpenApiAnalyzerException.CreateFmt('%s.%s: content property not supported', [MethodName, Param.Name]);

  MetaParam.RestName := Param.Name;
  MetaParam.CodeName := ParamCodeName(Param.Name);
  case Param.&In of
    piQuery:
      begin
        DefineStyleAndExplode(TParamStyle.stForm, Style, Explode);
        if Style <> TParamStyle.stForm then
          raise EOpenApiAnalyzerException.CreateFmt('%s.%s: style not supported', [MethodName, Param.Name]);

        MetaParam.ParamType := MetaTypeFromSchema(Param.Schema, MethodName + Param.Name, TListType.ltAuto);
        MetaParam.Location := TParamLocation.plQuery;
      end;
    piPath:
      begin
        DefineStyleAndExplode(TParamStyle.stSimple, Style, Explode);
        if Style <> TParamStyle.stSimple then
          raise EOpenApiAnalyzerException.CreateFmt('%s.%s: style not supported', [MethodName, Param.Name]);

        MetaParam.ParamType := MetaTypeFromSchema(Param.Schema, MethodName + Param.Name, TListType.ltAuto);
        MetaParam.Location := TParamLocation.plUrl;
      end;
    piHeader:
      begin
        DefineStyleAndExplode(TParamStyle.stSimple, Style, Explode);
        if Style <> TParamStyle.stSimple then
          raise EOpenApiAnalyzerException.CreateFmt('%s.%s: style not supported', [MethodName, Param.Name]);

        MetaParam.ParamType := MetaTypeFromSchema(Param.Schema, MethodName + Param.Name, TListType.ltAuto);
        MetaParam.Location := TParamLocation.plHeader;
      end;
//    Cookie:
//      begin
//        DefineStyleAndExplode(TStyle.Form, Style, Explode);
//        MetaParam.ParamType := MetaTypeFromSchema(Param.Schema, MethodName + Param.Name, TListType.ltAuto);
//        MetaParam.Location := TParamLocation.plCookie;
//      end;
  else
    raise EOpenApiAnalyzerException.CreateFmt('Unsupported parameter type: %s', [ParamInName(Param.&In, Param.InName)]);
  end;
end;

procedure TOpenApiAnalyzer.DoSolveServiceOperation(var ServiceName, ServiceDescription, OperationName: string; const Path: string;
  PathItem: TPathItem; Operation: TOperation);
var
  Tag: TTag;
  P: Integer;
begin
  ServiceDescription := '';
  case Options.ServiceOptions.SolvingMode of
    TServiceSolvingMode.MultipleClientsFromFirstTagAndOperationId:
      begin
        if (Operation.Tags <> nil) and (Operation.Tags.Count > 0) then
        begin
          ServiceName := Operation.Tags[0];
          if FDocument.Tags <> nil then
          begin
            Tag := FDocument.Tags.Find(ServiceName);
            if Tag <> nil then
              ServiceDescription := Tag.Description;
          end;
        end
        else
          ServiceName := '';
        OperationName := Operation.OperationId;
      end;
    TServiceSolvingMode.MultipleClientsFromXDataOperationId:
      begin
        P := Pos('.', Operation.OperationId);
        ServiceName := Copy(Operation.OperationId, 1, P - 1);
        OperationName := Copy(Operation.OperationId, P + 1);
        if StartsText('I', ServiceName) and EndsText('Service', ServiceName) then
          ServiceName := Copy(ServiceName, 2, Length(ServiceName) - 8);
      end;
  else
    // TServiceSolvingMode.SingleClientFromOperationId
    ServiceName := '';
    OperationName := Operation.OperationId;
  end;
end;

function TOpenApiAnalyzer.GetBaseUrl: string;
var
  Server: TServer;
begin
  Result := '/';
  if Document.Servers.Count > 0 then
  begin
//    if Document.Servers.Count > 1 then
//      raise Exception.Create('Multiple servers are not yet supported');

    Server := Document.Servers[0];
    Result := Server.Url;
  end;

  if not StartsStr('/', Result) then
    Result := Result + '/';

  // Check if it's relative Url
  if Pos('://', Result) = 0 then
  begin
    if Options.DocumentUrl = '' then
      raise Exception.Create('Cannot determine the URL of the API spec, please provide it using DocumentUrl param');
    Result := Options.DocumentUrl + Result;
  end;
end;

function TOpenApiAnalyzer.MetaTypeFromReference(RefSchema: TReferenceSchema; const DefaultTypeName: string;
  ListType: TListType): IMetaType;
var
  ReferencedSchema: TJsonSchema;
begin
  if (Document.Components = nil) or not Document.Components.Schemas.TryGetValue(RefSchema.SchemaName, ReferencedSchema) then
    raise Exception.CreateFmt('Could not solve reference "%s"', [RefSchema.Ref]);

  // if it's object, then just reference the type. Otherwise, use the referenced type inline
  if ReferencedSchema is TObjectSchema then
    Result := MetaTypeFromObject(RefSchema.SchemaName, TObjectSchema(ReferencedSchema))
  else
    Result := MetaTypeFromSchema(ReferencedSchema, DefaultTypeName, ListType);
end;

function TOpenApiAnalyzer.ParameterFromReference(RefParam: TReferenceParameter): TParameter;
var
  ReferencedParameter: TParameter;
begin
  if (Document.Components = nil) or not Document.Components.Parameters.TryGetValue(RefParam.ReferenceName, ReferencedParameter) then
    raise Exception.CreateFmt('Could not solve parameter reference "%s"', [RefParam.ReferenceName]);

  Result := ReferencedParameter;
end;

procedure TOpenApiAnalyzer.ProcessOperation(const Path: string; PathItem: TPathItem; Operation: TOperation;
  const HttpMethod: string);
var
  OperationName: string;
  MethodName: string;
  ServiceName: string;
  MetaMethod: TMetaMethod;
  Service: TMetaService;
  InterfaceName: string;
  ServiceClassName: string;
  ServiceDescription: string;
begin
  if Operation = nil then Exit;

  // Service Mode
  DoSolveServiceOperation(ServiceName, ServiceDescription, OperationName, Path, PathItem, Operation);

  // Auto-generate operation name
  if OperationName = '' then
    OperationName := BuildOperationName(Path, HttpMethod);

  // Solve names
  DoGetServiceName(ServiceName, ServiceName);
  DoGetMethodName(MethodName, OperationName);
  BeginEndpoint(HttpMethod, Path);
  ApplyEndpointNames(ServiceName, MethodName);

  if MustExcludeMethod(ServiceName, MethodName) then
    Exit;

  // Find or create the service
  Service := MetaClient.FindService(ServiceName);
  if Service = nil then
  begin
    Service := TMetaService.Create;
    MetaClient.Services.Add(Service);
    Service.ServiceName := ServiceName;
    Service.Description := ServiceDescription;
    DoGetInterfaceName(InterfaceName, ServiceName);
    Service.InterfaceName := InterfaceName;
    DoGetServiceClassName(ServiceClassName, ServiceName);
    Service.ServiceClass := ServiceClassName;
  end;

  // Method name
  MetaMethod := TMetaMethod.Create;
  Service.Methods.Add(MetaMethod);
  MetaMethod.CodeName := MethodName;
  if MetaMethod.CodeName = '' then
    MetaMethod.Ignore := True;
  BuildMetaMethod(MetaMethod, Path, Operation, HttpMethod);
  ApplyUrlSplit(MetaMethod, HttpMethod, Path);
  CheckMethodCollision(Service, MetaMethod);

  MetaMethod.Summary := ChooseStr(Operation.Summary, PathItem.Summary);
  MetaMethod.Remarks := ChooseStr(Operation.Description, PathItem.Description);
end;


procedure TOpenApiAnalyzer.ProcessPathItem(const Path: string; PathItem: TPathItem);
begin
//  if (Document.Servers <> nil) and (Document.Servers.Count > 1) then
//    raise Exception.Create('Multiple servers are not yet supported');

  ProcessOperation(Path, PathItem, PathItem.Get, 'GET');
  ProcessOperation(Path, PathItem, PathItem.Put, 'PUT');
  ProcessOperation(Path, PathItem, PathItem.Post, 'POST');
  ProcessOperation(Path, PathItem, PathItem.Delete, 'DELETE');
  ProcessOperation(Path, PathItem, PathItem.Patch, 'PATCH');
  ProcessOperation(Path, PathItem, PathItem.Options, 'OPTIONS');
  ProcessOperation(Path, PathItem, PathItem.Head, 'HEAD');
  ProcessOperation(Path, PathItem, PathItem.Trace, 'TRACE');
end;

end.
