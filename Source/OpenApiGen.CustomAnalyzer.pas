unit OpenApiGen.CustomAnalyzer;

interface

uses
  Generics.Collections, SysUtils, Classes, Character, StrUtils,
  OpenApiGen.Logging,
  OpenApiGen.EndpointKeys,
  OpenApiGen.Schema,
  OpenApiGen.Options,
  OpenApiGen.Metadata;

type
  TListType = (ltAuto, ltArray, ltList);

  TGetIdentifierProc = reference to procedure(var Name: string; const Original: string);

  TOpenApiCustomAnalyzer = class
  strict private
    FLogger: ILogger;
    FMetaClient: TMetaClient;
    FOptions: TBuilderOptions;
    FOwnsOptions: Boolean;
    FObjectTypes: TDictionary<string, IMetaType>;
    FObjectSources: TDictionary<string, string>;
    FStrict: Boolean;
    FCurrentNames: TEndpointNames;
    function SchemaFingerprint(Schema: TObjectSchema): string;
  strict private
    FOnGetMethodName: TGetIdentifierProc;
    FOnGetTypeName: TGetIdentifierProc;
    FOnGetServiceName: TGetIdentifierProc;
    FOnGetPropName: TGetIdentifierProc;
    FOnGetFieldName: TGetIdentifierProc;
    FOnGetInterfaceName: TGetIdentifierProc;
    FOnGetServiceClassName: TGetIdentifierProc;
  strict protected
    function ToId(const S: string): string; virtual;
    function BuildOperationName(const Path, HttpMethod: string): string;

    function ProcessNaming(const S: string; Options: TNamingOptions): string;
    /// <summary>Annonce l'endpoint analyse : les noms imposes par le parametrage (M6b) lui sont appliques.</summary>
    procedure BeginEndpoint(const HttpMethod, Path: string);
    /// <summary>Remplace service et methode par ceux que le parametrage impose a l'endpoint courant.</summary>
    procedure ApplyEndpointNames(var ServiceName, MethodName: string);
    /// <summary>Nom Delphi d'un parametre : nom impose pour l'endpoint courant, sinon table et regles de nommage.</summary>
    function ParamCodeName(const RestName: string): string;
    procedure DoGetPropName(var PropName: string; const Original: string);
    procedure DoGetFieldName(var FieldName: string; const Original: string);
    procedure DoGetMethodName(var MethodName: string; const Original: string);
    procedure DoGetTypeName(var TypeName: string; const Original: string);
    procedure DoGetServiceName(var ServiceName: string; const Original: string);
    procedure DoGetInterfaceName(var InterfaceName: string; const Original: string);
    procedure DoGetServiceClassName(var ServiceClassName: string; const Original: string);

    function MustExcludeSchema(const Name: string): Boolean;
    function MustExcludeProp(const TypeName, PropName: string): Boolean;
    function MustExcludeMethod(const ServiceName, MethodName: string): Boolean;

    function MetaTypeFromSchema(Schema: TJsonSchema; const DefaultTypeName: string; ListType: TListType): IMetaType;
    function MetaTypeFromString(const Format: string): IMetaType;
    function MetaTypeFromInteger(const Format: string): IMetaType;
    function MetaTypeFromArray(Schema: TArraySchema; const DefaultItemTypeName: string; ListType: TListType): IMetaType;
    function MetaTypeFromReference(RefSchema: TReferenceSchema; const DefaultTypeName: string; ListType: TListType): IMetaType; virtual;
    function MetaTypeFromObject(const Name: string; Schema: TObjectSchema): IMetaType;

    /// <summary>Mode parametrage : refuse un nom de methode deja pris dans le service (E-COLLISION).</summary>
    procedure CheckMethodCollision(Service: TMetaService; Method: TMetaMethod);
    /// <summary>Convertit une erreur d'analyse d'un schema en erreur typee (mode parametrage).</summary>
    procedure FailSchema(const SchemaPath, Msg: string);

    property Logger: ILogger read FLogger;
  public
    constructor Create(Options: TBuilderOptions; AOwnsOptions: Boolean = False); reintroduce;
    destructor Destroy; override;

    /// <summary>Mode parametrage (D19, D27, D12) : un endpoint ou un schema que le generateur ne peut pas produire,
    /// et toute collision de noms, sont des erreurs typees au lieu d'un avertissement.</summary>
    property Strict: Boolean read FStrict write FStrict;
    property Options: TBuilderOptions read FOptions;
    property MetaClient: TMetaClient read FMetaClient;
  public
    property OnGetMethodName: TGetIdentifierProc read FOnGetMethodName write FOnGetMethodName;
    property OnGetTypeName: TGetIdentifierProc read FOnGetTypeName write FOnGetTypeName;
    property OnGetServiceName: TGetIdentifierProc read FOnGetServiceName write FOnGetServiceName;
    property OnGetPropName: TGetIdentifierProc read FOnGetPropName write FOnGetPropName;
    property OnGetFieldName: TGetIdentifierProc read FOnGetFieldName write FOnGetFieldName;
    property OnGetInterfaceName: TGetIdentifierProc read FOnGetInterfaceName write FOnGetInterfaceName;
    property OnGetServiceClassName: TGetIdentifierProc read FOnGetServiceClassName write FOnGetServiceClassName;
  end;

  EOpenApiAnalyzerException = class(Exception)
  end;

function ToPascalCase(const S: string): string;

implementation

uses
  OpenApiGen.DelphiWriter;

// Comparaison avec un masque ('*' = suite de caracteres quelconque, '?' = un caractere), sensible a la casse
function GlobMatch(const Text, Pattern: string): Boolean;
var
  T, P, StarP, StarT: Integer;
begin
  T := 1;
  P := 1;
  StarP := 0;
  StarT := 0;
  while T <= Length(Text) do
  begin
    if (P <= Length(Pattern)) and ((Pattern[P] = '?') or (Pattern[P] = Text[T])) then
    begin
      Inc(P);
      Inc(T);
    end
    else
    if (P <= Length(Pattern)) and (Pattern[P] = '*') then
    begin
      StarP := P;
      StarT := T;
      Inc(P);
    end
    else
    if StarP > 0 then
    begin
      // Retour arriere: le dernier '*' absorbe un caractere de plus
      P := StarP + 1;
      Inc(StarT);
      T := StarT;
    end
    else
      Exit(False);
  end;
  while (P <= Length(Pattern)) and (Pattern[P] = '*') do
    Inc(P);
  Result := P > Length(Pattern);
end;

function ToPascalCase(const S: string): string;
var
  I: Integer;
  Convert: Boolean;
begin
  I := 1;
  Result := '';
  Convert := True;
  while I <= Length(S) do
  begin
    if S[I].IsLetter then
    begin
      if Convert then
      begin
        Result := Result + UpCase(S[I]);
        Convert := False;
      end
      else
        Result := Result + S[I];
    end
    else
    if S[I] = '_' then
      Convert := True
    else
      Result := Result + S[I];
    Inc(I);
  end;
end;

{ TOpenApiCustomAnalyzer }

function TOpenApiCustomAnalyzer.BuildOperationName(const Path, HttpMethod: string): string;
var
  TempName: string;
  Parts: TArray<string>;
  Part: string;
begin
  TempName := Path;
  TempName := StringReplace(TempName, '{', '', [rfReplaceAll]);
  TempName := StringReplace(TempName, '}', '', [rfReplaceAll]);
  Parts := SplitString(TempName + '/' + LowerCase(HttpMethod), '/');
  if TempName = '/' then
    Result := 'Root'
  else
    Result := '';
  for Part in Parts do
    if Part <> '' then
      Result := Result + ToPascalCase(Part);
  Result := ToId(Result);
end;

constructor TOpenApiCustomAnalyzer.Create(Options: TBuilderOptions; AOwnsOptions: Boolean);
begin
  inherited Create;
  FOptions := Options;
  FOwnsOptions := AOwnsOptions;
  FLogger := GetLogger;
  FMetaClient := TMetaClient.Create;
  FObjectTypes := TDictionary<string, IMetaType>.Create;
  FObjectSources := TDictionary<string, string>.Create;
end;

destructor TOpenApiCustomAnalyzer.Destroy;
begin
  FObjectSources.Free;
  FObjectTypes.Free;
  FMetaClient.Free;
  if FOwnsOptions then
    FOptions.Free;
  inherited;
end;

procedure TOpenApiCustomAnalyzer.DoGetFieldName(var FieldName: string; const Original: string);
begin
  FieldName := ProcessNaming(Original, Options.DTOOptions.FieldNaming);
  if Assigned(FOnGetFieldName) then
    FOnGetFieldName(FieldName, Original);
end;

procedure TOpenApiCustomAnalyzer.DoGetInterfaceName(var InterfaceName: string; const Original: string);
begin
  InterfaceName := ProcessNaming(Original, Options.ServiceOptions.InterfaceNaming);
  if Assigned(FOnGetInterfaceName) then
    FOnGetInterfaceName(InterfaceName, Original);
end;

procedure TOpenApiCustomAnalyzer.DoGetMethodName(var MethodName: string; const Original: string);
begin
  MethodName := ProcessNaming(Original, Options.ServiceOptions.MethodNaming);
  if Assigned(FOnGetMethodName) then
    FOnGetMethodName(MethodName, Original);
end;

procedure TOpenApiCustomAnalyzer.DoGetPropName(var PropName: string; const Original: string);
begin
  PropName := ProcessNaming(Original, Options.DTOOptions.PropNaming);
  if Assigned(FOnGetPropName) then
    FOnGetPropName(PropName, Original);
end;

procedure TOpenApiCustomAnalyzer.DoGetServiceClassName(var ServiceClassName: string; const Original: string);
begin
  ServiceClassName := ProcessNaming(Original, Options.ServiceOptions.ClassNaming);
  if Assigned(FOnGetServiceClassName) then
    FOnGetServiceClassName(ServiceClassName, Original);
end;

procedure TOpenApiCustomAnalyzer.DoGetServiceName(var ServiceName: string; const Original: string);
begin
  ServiceName := ProcessNaming(Original, Options.ServiceOptions.ServiceNaming);
  if Assigned(FOnGetServiceName) then
    FOnGetServiceName(ServiceName, Original);
end;

procedure TOpenApiCustomAnalyzer.DoGetTypeName(var TypeName: string; const Original: string);
begin
  TypeName := ProcessNaming(Original, Options.DTOOptions.ClassNaming);
  if Assigned(FOnGetTypeName) then
    FOnGetTypeName(TypeName, Original);
end;

function TOpenApiCustomAnalyzer.MetaTypeFromArray(Schema: TArraySchema; const DefaultItemTypeName: string;
  ListType: TListType): IMetaType;
var
  ItemType: IMetaType;
begin
  if Schema.ValidateItemByPosition then
    raise EOpenApiAnalyzerException.CreateFmt('Array schema validated by position not supported (%s)', [DefaultItemTypeName]);
  if Schema.ItemSchemas.Count <> 1 then
    raise EOpenApiAnalyzerException.CreateFmt('Expecting only one item schema in array (%s)', [DefaultItemTypeName]);

  ItemType := MetaTypeFromSchema(Schema.ItemSchemas[0], DefaultItemTypeName, ListType);
  if ListType = TListType.ltAuto then
  begin
    if ItemType.IsManaged then
      ListType := TListType.ltList
    else
      ListType := TListType.ltArray;
  end;

  if ListType = TListType.ltArray then
    Result := TArrayMetaType.Create(ItemType)
  else
  if ItemType.IsManaged then
    Result := TObjectListMetaType.Create(ItemType)
  else
    Result := TListMetaType.Create(ItemType);
end;

function TOpenApiCustomAnalyzer.MetaTypeFromInteger(const Format: string): IMetaType;
begin
  if (Format = 'int64') or Options.ForceInt64 then
    Result := TInt64MetaType.Create
  else
    Result := TIntegerMetaType.Create;
end;

// Empreinte de structure d'un objet : noms et classes des schemas de ses proprietes, triees
function TOpenApiCustomAnalyzer.SchemaFingerprint(Schema: TObjectSchema): string;
var
  SchemaProp: TPair<string, TJsonSchema>;
  Items: TStringList;
begin
  Result := '';
  if Schema = nil then
    Exit;
  Items := TStringList.Create;
  try
    for SchemaProp in Schema.Properties do
      Items.Add(SchemaProp.Key + ':' + SchemaProp.Value.ClassName);
    Items.Sort;
    Items.Delimiter := ';';
    Items.StrictDelimiter := True;
    Result := Items.DelimitedText;
  finally
    Items.Free;
  end;
end;

procedure TOpenApiCustomAnalyzer.CheckMethodCollision(Service: TMetaService; Method: TMetaMethod);
var
  Other: TMetaMethod;
begin
  if not FStrict or Method.Ignore then
    Exit;
  for Other in Service.Methods do
    if (Other <> Method) and not Other.Ignore and SameText(Other.CodeName, Method.CodeName) then
      raise EGeneratorError.Create('E-COLLISION',
        Format('Service "%s": method name %s is given by %s %s and by %s %s',
          [Service.ServiceName, Method.CodeName, Other.HttpMethod, Other.UrlPath, Method.HttpMethod, Method.UrlPath]),
        EndpointKey(Method.HttpMethod, Method.UrlPath));
end;

procedure TOpenApiCustomAnalyzer.FailSchema(const SchemaPath, Msg: string);
begin
  raise EGeneratorError.Create('E-ENDPOINT-NON-GENERE', Msg, '', SchemaPath);
end;

function TOpenApiCustomAnalyzer.MetaTypeFromObject(const Name: string; Schema: TObjectSchema): IMetaType;
var
  TypeName: string;
  SchemaProp: TPair<string, TJsonSchema>;
  PropName: string;
  FieldName: string;
  ObjType: TObjectMetaType;
  MetaProp: TMetaProperty;
begin
  DoGetTypeName(TypeName, Name);
  if FObjectTypes.TryGetValue(TypeName, Result) then
  begin
    // Meme nom Delphi : en mode parametrage, deux schemas de structure differente sont une collision (D12)
    if FStrict and (SchemaFingerprint(Schema) <> FObjectSources[TypeName]) then
      raise EGeneratorError.Create('E-COLLISION',
        Format('Two schemas of different structure give the same type name %s (schema "%s")', [TypeName, Name]),
        '', 'components.schemas.' + Name);
    Exit;
  end;

  ObjType := TObjectMetaType.Create(TypeName);
  Result := ObjType;
  FObjectTypes.Add(TypeName, Result);
  if FStrict then
    FObjectSources.Add(TypeName, SchemaFingerprint(Schema));

  if Schema = nil then
    Exit;

  ObjType.SetDescription(Schema.Description);

  for SchemaProp in Schema.Properties do
  begin
    if MustExcludeProp(Name, SchemaProp.Key) then
      Continue;

    MetaProp := TMetaProperty.Create;
    ObjType.Props.Add(MetaProp);

    DoGetPropName(PropName, SchemaProp.Key);
    DoGetFieldName(FieldName, SchemaProp.Key);

    MetaProp.RestName := SchemaProp.Key;
    MetaProp.PropName := PropName;
    MetaProp.FieldName := FieldName;
    MetaProp.Description := SchemaProp.Value.Description;
    MetaProp.Required := Schema.Required.IndexOf(SchemaProp.Key) >= 0;
    MetaProp.PropType := MetaTypeFromSchema(SchemaProp.Value, Name + PropName, TListType.ltList);
    if MetaProp.PropType = nil then
      raise Exception.Create('Error Message');
    if Options.XDataService and not MetaProp.Required and not MetaProp.PropType.IsManaged then
      MetaProp.PropType := TNullableMetaType.Create(MetaProp.PropType);

    // PropType is unsafe to avoid circular references so add it to MetaClient for reference counting.
    MetaClient.AddReference(MetaProp.PropType);
  end;
end;

function TOpenApiCustomAnalyzer.MetaTypeFromReference(RefSchema: TReferenceSchema; const DefaultTypeName: string;
  ListType: TListType): IMetaType;
begin
  Result := nil;
end;

function TOpenApiCustomAnalyzer.MetaTypeFromSchema(Schema: TJsonSchema; const DefaultTypeName: string;
  ListType: TListType): IMetaType;
var
  ObjectType: TObjectMetaType;
  Prop: TMetaProperty;
  ExistingProp: TMetaProperty;
  Schemas: TList<TJsonSchema>;
  SubObjectType: TObjectMetaType;
  SubSchema: TJsonSchema;
  SubType: IMetaType;
  I: Integer;
begin
  if Schema = nil then
    raise EOpenApiAnalyzerException.Create('Schema not defined');

  if Schema is TStringSchema then
    Result := MetaTypeFromString(Schema.Format)
  else
  if Schema is TNumberSchema then
    Result := TDoubleMetaType.Create
  else
  if Schema is TIntegerSchema then
    Result := MetaTypeFromInteger(Schema.Format)
  else
  if Schema is TBooleanSchema then
    Result := TBooleanMetaType.Create
  else
  if Schema is TFileSchema then
    Result := TBinaryMetaType.Create
  else
  if Schema is TReferenceSchema then
    Result := MetaTypeFromReference(TReferenceSchema(Schema), DefaultTypeName, ListType)
  else
  if Schema is TObjectSchema then
    Result := MetaTypeFromObject(DefaultTypeName, TObjectSchema(Schema))
  else
  if Schema is TArraySchema then
    Result := MetaTypeFromArray(TArraySchema(Schema), DefaultTypeName + 'Item', ListType)
  else
  if Schema is TOneOfSchema then
  begin
    Schemas := TOneOfSchema(Schema).Schemas;
    if Schemas.Count = 0 then
      raise EOpenApiAnalyzerException.Create('OneOf schema does not have sub schemas')
    else
    begin
      if Schemas.Count > 1 then
        Logger.Warning(Format('OneOf for type %s has multiple schemas, picking the first schema in list', [DefaultTypeName]));
      Result := MetaTypeFromSchema(Schemas[0], DefaultTypeName + 'OneOf', ListType);
    end;
  end
  else
  if Schema is TAllOfSchema then
  begin
    Schemas := TAllOfSchema(Schema).Schemas;
    if Schemas.Count = 0 then
      raise EOpenApiAnalyzerException.Create('AllOf schema does not have sub schemas');

    Result := MetaTypeFromObject(DefaultTypeName, nil);
    ObjectType := TObjectMetaType(Result);
    ObjectType.OwnedProps := False;

    I := 0;
    for SubSchema in Schemas do
    begin
      SubType := MetaTypeFromSchema(SubSchema, DefaultTypeName + 'AllOf' + IntToStr(I), ListType);
      if SubType is TObjectMetaType then
      begin
        SubObjectType := TObjectMetaType(SubType);
        for Prop in SubObjectType.Props do
        begin
          ExistingProp := ObjectType.Props.FindByPropName(Prop.PropName);
          if ExistingProp = nil then
            ObjectType.Props.Add(Prop)
          else
          if ExistingProp.PropType.TypeName <> Prop.PropType.TypeName then
            raise Exception.CreateFmt('AllOf type %s has two properties named %s of different types (%s and %s',
              [DefaultTypeName, Prop.PropName, Prop.PropType.TypeName, ExistingProp.PropType.TypeName]);
        end;


      end
      else if Schemas.Count > 1 then
        raise EOpenApiAnalyzerException.Create('Only one non-object property allowed in AllOf schema')
      else
        Exit(SubType);
      Inc(I);
    end;
  end
  else
    raise EOpenApiAnalyzerException.CreateFmt('Unsupported schema type: %s', [Schema.ClassName]);

  if Result is TObjectMetaType and (MetaClient.FindMetaType(Result.TypeName) = nil) then
    MetaClient.MetaTypes.Add(Result);
  if Result is TArrayMetaType and (MetaClient.FindMetaType(Result.TypeName) = nil) then
    MetaClient.MetaTypes.Add(Result);
  if Result is TListMetaType and (MetaClient.FindMetaType(Result.TypeName) = nil) then
    MetaClient.MetaTypes.Add(Result);
end;

function TOpenApiCustomAnalyzer.MetaTypeFromString(const Format: string): IMetaType;
begin
  if Format = 'date' then
    Result := TDateMetaType.Create
  else
  if Format = 'date-time' then
    Result := TDateTimeMetaType.Create
  else
  if Format = 'byte' then
    Result := TBytesMetaType.Create
  else
    Result := TStringMetaType.Create;
end;

function TOpenApiCustomAnalyzer.MustExcludeMethod(const ServiceName,
  MethodName: string): Boolean;
var
  Exclude: string;
  QualifiedName: string;
begin
  QualifiedName := ServiceName + '.' + MethodName;
  for Exclude in Options.ExcludeMethods do
    if (QualifiedName = Exclude) or GlobMatch(QualifiedName, Exclude) then
      Exit(True);
  Result := False;
end;

function TOpenApiCustomAnalyzer.MustExcludeProp(const TypeName, PropName: string): Boolean;
var
  Exclude: string;
  QualifiedName: string;
begin
  QualifiedName := TypeName + '.' + PropName;
  for Exclude in Options.ExcludeProps do
    if (QualifiedName = Exclude) or GlobMatch(QualifiedName, Exclude) then
      Exit(True);
  Result := False;
end;

function TOpenApiCustomAnalyzer.MustExcludeSchema(const Name: string): Boolean;
var
  Exclude: string;
begin
  for Exclude in Options.ExcludeSchemas do
    if (Name = Exclude) or GlobMatch(Name, Exclude) then
      Exit(True);
  Result := False;
end;

function TOpenApiCustomAnalyzer.ProcessNaming(const S: string; Options: TNamingOptions): string;
var
  Mapped: string;
begin
  if Options.TryMap(S, Result) then
    Exit;

  Result := ToId(S);
  if Options.PascalCase then
    Result := ToPascalCase(Result);
  if Options.FormatString <> '' then
    Result := Format(Options.FormatString, [Result]);
  if TDelphiCodeGenerator.IsReservedWord(Result) then
    Result := '&' + Result;

  if Options.TryMap(Result, Mapped) then
    Result := Mapped;
end;

procedure TOpenApiCustomAnalyzer.BeginEndpoint(const HttpMethod, Path: string);
begin
  if not FOptions.ServiceOptions.EndpointNames.TryGetValue(EndpointKey(HttpMethod, Path), FCurrentNames) then
    FCurrentNames := nil;
end;

procedure TOpenApiCustomAnalyzer.ApplyEndpointNames(var ServiceName, MethodName: string);
begin
  if FCurrentNames = nil then
    Exit;
  if FCurrentNames.Service <> '' then
    ServiceName := FCurrentNames.Service;
  if FCurrentNames.Method <> '' then
    MethodName := FCurrentNames.Method;
end;

function TOpenApiCustomAnalyzer.ParamCodeName(const RestName: string): string;
begin
  if (FCurrentNames = nil) or not FCurrentNames.TryParam(RestName, Result) then
    Result := ProcessNaming(RestName, Options.ServiceOptions.ParamNaming);
end;

function TOpenApiCustomAnalyzer.ToId(const S: string): string;
var
  I: Integer;
begin
  Result := S;
  for I := 1 to Length(S) do
    if not (S[I].IsDigit or S[I].IsLetter or (S[I] = '_')) then
      Result[I] := '_';
  if (Result <> '') and Result[1].IsDigit then
    Result := '_' + Result;
end;

end.
