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
    FRecording: TRecordedEndpoint;
    FKeyPath: string;
    function SchemaFingerprint(Schema: TObjectSchema): string;
    function UnwrapNullable(const AType: IMetaType): IMetaType;
    function KeyTypeFor(const KeyPath, Name: string): IMetaType;
    function MetaTypeFromTuple(Schema: TArraySchema; const ItemTypeName: string): IMetaType;
    function MetaTypeFromDictionary(const Name: string; Schema: TObjectSchema): IMetaType;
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
    /// <summary>L'endpoint est ignore (non importable hors mode strict) : il n'est plus consigne par RecordNames.</summary>
    procedure ForgetEndpoint(const HttpMethod, Path: string);
    /// <summary>Remplace service et methode par ceux que le parametrage impose a l'endpoint courant.</summary>
    procedure ApplyEndpointNames(var ServiceName, MethodName: string);
    /// <summary>Decoupage d'URL declare pour l'endpoint courant (M8c, D31) : verifie le parametre et la propriete de fusion
    /// de la reponse, renseigne Method.UrlSplit. A appeler apres la construction de la methode.</summary>
    procedure ApplyUrlSplit(Method: TMetaMethod; const HttpMethod, Path: string);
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
    // Tuple (prefixItems, D32) : liste dont l'element est l'union des champs de tous les elements du tuple
    ItemType := MetaTypeFromTuple(Schema, DefaultItemTypeName)
  else
  begin
    if Schema.ItemSchemas.Count <> 1 then
      raise EOpenApiAnalyzerException.CreateFmt('Expecting only one item schema in array (%s)', [DefaultItemTypeName]);
    ItemType := MetaTypeFromSchema(Schema.ItemSchemas[0], DefaultItemTypeName, ListType);
  end;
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

function TOpenApiCustomAnalyzer.UnwrapNullable(const AType: IMetaType): IMetaType;
begin
  if AType is TNullableMetaType then
    Result := TNullableMetaType(AType).WrappedType
  else
    Result := AType;
end;

function TOpenApiCustomAnalyzer.KeyTypeFor(const KeyPath, Name: string): IMetaType;
var
  Value: string;
begin
  Value := '';
  if not Options.DtoOptions.KeyTypes.TryMap(KeyPath, Value) then
    if (Name = KeyPath) or not Options.DtoOptions.KeyTypes.TryMap(Name, Value) then
      Value := '';
  if (Value = '') or SameText(Value, 'string') then
    Result := TStringMetaType.Create
  else
  if SameText(Value, 'integer') then
    Result := TIntegerMetaType.Create
  else
    raise EOpenApiAnalyzerException.CreateFmt('Unsupported dictionary key type "%s" for %s (String or Integer expected)', [Value, KeyPath]);
end;

// Dictionnaire : classe nommee comme un objet (table names.schema applicable), cles String ou Integer, valeurs de
// additionalProperties. Un objet qui porte aussi des proprietes n'est pas supporte.
function TOpenApiCustomAnalyzer.MetaTypeFromDictionary(const Name: string; Schema: TObjectSchema): IMetaType;
var
  TypeName, KeyPath: string;
  Dict: TDictionaryMetaType;
begin
  KeyPath := FKeyPath;
  FKeyPath := '';
  if KeyPath = '' then
    KeyPath := Name;
  if Options.XDataService then
    raise EOpenApiAnalyzerException.CreateFmt('Dictionaries are not supported with the XData flavour (%s)', [Name]);
  if Schema.Properties.Count > 0 then
    raise EOpenApiAnalyzerException.CreateFmt('An object with both properties and additionalProperties is not supported (%s)', [Name]);

  DoGetTypeName(TypeName, Name);
  if FObjectTypes.TryGetValue(TypeName, Result) then
  begin
    if not (Result is TDictionaryMetaType) then
      raise EGeneratorError.Create('E-COLLISION',
        Format('Two schemas of different structure give the same type name %s (schema "%s")', [TypeName, Name]),
        '', 'components.schemas.' + Name);
    Exit;
  end;

  Dict := TDictionaryMetaType.Create(TypeName, KeyTypeFor(KeyPath, Name));
  Result := Dict;
  FObjectTypes.Add(TypeName, Result);
  if FStrict then
    FObjectSources.Add(TypeName, 'dictionary');
  Dict.SetDescription(Schema.Description);
  Dict.ItemType := MetaTypeFromSchema(Schema.AdditionalProperties, Name + 'Value', TListType.ltList);
  MetaClient.AddReference(Dict.ItemType);
end;

// Tuple (D32) : l'element de la liste est un objet qui reunit les champs de tous les elements du tuple ; un champ
// n'est obligatoire que s'il l'est dans tous les elements, deux champs de meme nom doivent avoir le meme type
// (entier et nombre : nombre). Le nom du type vient de la table names.schema (cle : nom par defaut de l'element).
function TOpenApiCustomAnalyzer.MetaTypeFromTuple(Schema: TArraySchema; const ItemTypeName: string): IMetaType;
var
  TypeName, Fingerprint: string;
  Sub: IMetaType;
  SubObject: TObjectMetaType;
  Merged: TMetaProperties;
  Counts: TDictionary<string, Integer>;
  Prop, Existing, Item: TMetaProperty;
  OldType, NewType, Wrapped: IMetaType;
  I, Count: Integer;
  Names: TStringList;
  Union: TObjectMetaType;
begin
  if Schema.ItemSchemas.Count = 0 then
    raise EOpenApiAnalyzerException.CreateFmt('A tuple needs at least one item schema (%s)', [ItemTypeName]);

  Merged := TMetaProperties.Create(True);
  Counts := TDictionary<string, Integer>.Create;
  try
    for I := 0 to Schema.ItemSchemas.Count - 1 do
    begin
      Sub := MetaTypeFromSchema(Schema.ItemSchemas[I], ItemTypeName + 'Tuple' + IntToStr(I), TListType.ltList);
      if not (Sub is TObjectMetaType) then
        raise EOpenApiAnalyzerException.CreateFmt('Tuple items must be objects (%s, item %d)', [ItemTypeName, I]);
      SubObject := TObjectMetaType(Sub);
      for Prop in SubObject.Props do
      begin
        Existing := nil;
        for Item in Merged do
          if Item.RestName = Prop.RestName then
            Existing := Item;
        if Existing = nil then
        begin
          Existing := Prop.Clone;
          Existing.PropType := UnwrapNullable(Prop.PropType);
          Merged.Add(Existing);
          Counts.Add(Prop.RestName, 1);
        end
        else
        begin
          Counts[Prop.RestName] := Counts[Prop.RestName] + 1;
          Existing.Required := Existing.Required and Prop.Required;
          OldType := Existing.PropType;
          NewType := UnwrapNullable(Prop.PropType);
          if OldType.TypeName <> NewType.TypeName then
          begin
            if ((OldType is TIntegerMetaType) or (OldType is TDoubleMetaType)) and
               ((NewType is TIntegerMetaType) or (NewType is TDoubleMetaType)) then
            begin
              // entier et nombre : nombre ; Integer et Int64 : Int64
              if (OldType is TDoubleMetaType) or (NewType is TDoubleMetaType) then
              begin
                Wrapped := TDoubleMetaType.Create;
                MetaClient.AddReference(Wrapped);
                Existing.PropType := Wrapped;
              end
              else
              if NewType is TInt64MetaType then
                Existing.PropType := NewType;
            end
            else
              raise EOpenApiAnalyzerException.CreateFmt('Tuple %s: the field "%s" has two different types (%s and %s)',
                [ItemTypeName, Prop.RestName, OldType.TypeName, NewType.TypeName]);
          end;
        end;
      end;
    end;

    for Item in Merged do
    begin
      if Counts[Item.RestName] < Schema.ItemSchemas.Count then
        Item.Required := False;
      // PropType est une reference faible : le type doit etre retenu par le client de metadonnees
      if Options.XDataService and not Item.Required and not Item.PropType.IsManaged then
      begin
        Wrapped := TNullableMetaType.Create(Item.PropType);
        MetaClient.AddReference(Wrapped);
        Item.PropType := Wrapped;
      end;
      MetaClient.AddReference(Item.PropType);
    end;

    Names := TStringList.Create;
    try
      for Item in Merged do
        Names.Add(Item.RestName + ':' + Item.PropType.TypeName + IfThen(Item.Required, '!', ''));
      Names.Sort;
      Names.Delimiter := ';';
      Names.StrictDelimiter := True;
      Fingerprint := 'tuple:' + Names.DelimitedText;
    finally
      Names.Free;
    end;

    DoGetTypeName(TypeName, ItemTypeName);
    if FObjectTypes.TryGetValue(TypeName, Result) then
    begin
      if FStrict and ((FObjectSources.ContainsKey(TypeName) = False) or (FObjectSources[TypeName] <> Fingerprint)) then
        raise EGeneratorError.Create('E-COLLISION',
          Format('Two schemas of different structure give the same type name %s (tuple "%s")', [TypeName, ItemTypeName]));
      Exit;
    end;

    Union := TObjectMetaType.Create(TypeName);
    Result := Union;
    FObjectTypes.Add(TypeName, Result);
    if FStrict then
      FObjectSources.Add(TypeName, Fingerprint);
    Count := Merged.Count;
    Merged.OwnsObjects := False;
    for I := 0 to Count - 1 do
      Union.Props.Add(Merged[I]);
    Merged.Clear;
    if MetaClient.FindMetaType(TypeName) = nil then
      MetaClient.MetaTypes.Add(Result);
  finally
    Counts.Free;
    Merged.Free;
  end;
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
  // Dictionnaire (additionalProperties, D32)
  if (Schema <> nil) and (Schema.AdditionalProperties <> nil) then
    Exit(MetaTypeFromDictionary(Name, Schema));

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
    // Chemin "Schema.propriete" pour le type de cle d'un dictionnaire en ligne
    if (SchemaProp.Value is TObjectSchema) and (TObjectSchema(SchemaProp.Value).AdditionalProperties <> nil) then
      FKeyPath := Name + '.' + SchemaProp.Key
    else
      FKeyPath := '';
    MetaProp.PropType := MetaTypeFromSchema(SchemaProp.Value, Name + PropName, TListType.ltList);
    FKeyPath := '';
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
  SubSchema, SubSchemaItem: TJsonSchema;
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
    // Les branches nulles (OpenAPI 3.1 : anyOf [X, {type: null}]) ne comptent pas : la valeur reste optionnelle
    Schemas := TOneOfSchema(Schema).Schemas;
    SubSchema := nil;
    I := 0;
    for SubSchemaItem in Schemas do
      if not (SubSchemaItem is TNullSchema) then
      begin
        if SubSchema = nil then
          SubSchema := SubSchemaItem;
        Inc(I);
      end;
    if SubSchema = nil then
      raise EOpenApiAnalyzerException.Create('OneOf schema does not have sub schemas')
    else
    begin
      if I > 1 then
        Logger.Warning(Format('OneOf for type %s has multiple schemas, picking the first schema in list', [DefaultTypeName]));
      Result := MetaTypeFromSchema(SubSchema, DefaultTypeName + 'OneOf', ListType);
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
  if Result is TDictionaryMetaType and (MetaClient.FindMetaType(Result.TypeName) = nil) then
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
var
  Key: string;
begin
  Key := EndpointKey(HttpMethod, Path);
  if not FOptions.ServiceOptions.EndpointNames.TryGetValue(Key, FCurrentNames) then
    FCurrentNames := nil;
  FRecording := nil;
  if FOptions.ServiceOptions.RecordNames then
  begin
    FRecording := TRecordedEndpoint.Create;
    FOptions.ServiceOptions.Recorded.AddOrSetValue(Key, FRecording);
  end;
end;

procedure TOpenApiCustomAnalyzer.ForgetEndpoint(const HttpMethod, Path: string);
begin
  FRecording := nil;
  FOptions.ServiceOptions.Recorded.Remove(EndpointKey(HttpMethod, Path));
end;

procedure TOpenApiCustomAnalyzer.ApplyUrlSplit(Method: TMetaMethod; const HttpMethod, Path: string);
var
  Split: TMetaUrlSplit;
  Param, Other: TMetaParam;
  Countable: ICountableMetaType;
  PropName, Key: string;
  Obj: TObjectMetaType;
  Prop, Candidate: TMetaProperty;
  PropType: IMetaType;

  procedure Fail(const Msg: string);
  begin
    raise EGeneratorError.Create('E-DECOUPAGE-TYPE', Msg, Key);
  end;

begin
  if (FCurrentNames = nil) or not FCurrentNames.SplitActive or Method.Ignore then
    Exit;
  Key := EndpointKey(HttpMethod, Path);
  if FOptions.XDataService then
    Fail('urlSplit is not supported by the XData flavour');

  // Parametre a repartir : un parametre de requete de type tableau, le seul de cette forme
  Param := Method.FindParamRest(FCurrentNames.SplitParam);
  if Param = nil then
    Fail(Format('urlSplit.param "%s" is not a parameter of the endpoint', [FCurrentNames.SplitParam]));
  if (Param.Location <> TParamLocation.plQuery) or (Param.ParamType.QueryInterface(ICountableMetaType, Countable) <> S_OK) then
    Fail(Format('urlSplit.param "%s" must be an array query parameter', [FCurrentNames.SplitParam]));
  for Other in Method.Params do
    if (Other <> Param) and (Other.Location = TParamLocation.plQuery) and (Other.ParamType.QueryInterface(ICountableMetaType, Countable) = S_OK) then
      Fail(Format('urlSplit supports one array query parameter only ("%s" is another one)', [Other.RestName]));

  // Propriete de la reponse ou les lots sont fusionnes : liste ou dictionnaire
  PropName := FCurrentNames.SplitProperty;
  if PropName = '' then
    PropName := 'Message';
  if (Method.ReturnType = nil) or not (Method.ReturnType is TObjectMetaType) then
    Fail('urlSplit needs an object response to merge the batches into');
  Obj := TObjectMetaType(Method.ReturnType);
  Prop := nil;
  for Candidate in Obj.Props do
    if (Prop = nil) and (SameText(Candidate.PropName, PropName) or SameText(Candidate.RestName, PropName)) then
      Prop := Candidate;
  if Prop = nil then
    Fail(Format('urlSplit: the response %s has no property "%s"', [Obj.TypeName, PropName]));
  PropType := Prop.PropType;
  if SameText(FCurrentNames.SplitMerge, 'dictionary') then
  begin
    if not (PropType is TDictionaryMetaType) then
      Fail(Format('urlSplit: property "%s" of %s is not a dictionary', [PropName, Obj.TypeName]));
  end
  else if not (PropType is TListMetaType) then
    Fail(Format('urlSplit: property "%s" of %s is not a list', [PropName, Obj.TypeName]));

  Split := TMetaUrlSplit.Create;
  Method.UrlSplit := Split;
  Split.Param := Param;
  Split.Prop := Prop;
  Split.IsDictionary := SameText(FCurrentNames.SplitMerge, 'dictionary');
  Split.Statuses := FCurrentNames.SplitStatuses;
  Split.MaxLength := FOptions.ServiceOptions.MaxUrlLength;
end;

procedure TOpenApiCustomAnalyzer.ApplyEndpointNames(var ServiceName, MethodName: string);
begin
  if FCurrentNames <> nil then
  begin
    if FCurrentNames.Service <> '' then
      ServiceName := FCurrentNames.Service;
    if FCurrentNames.Method <> '' then
      MethodName := FCurrentNames.Method;
  end;
  if FRecording <> nil then
  begin
    FRecording.Service := ServiceName;
    FRecording.Method := MethodName;
  end;
end;

function TOpenApiCustomAnalyzer.ParamCodeName(const RestName: string): string;
begin
  if (FCurrentNames = nil) or not FCurrentNames.TryParam(RestName, Result) then
    Result := ProcessNaming(RestName, Options.ServiceOptions.ParamNaming);
  if (FRecording <> nil) and not FRecording.ParamRest.Contains(RestName) then
  begin
    FRecording.ParamRest.Add(RestName);
    FRecording.ParamCode.Add(Result);
  end;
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
