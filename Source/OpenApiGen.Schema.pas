unit OpenApiGen.Schema;

{ Modele JSON Schema minimal et lecture depuis System.JSON
  (remplace XData.JSchema.Classes de TMS BIZ). }

interface

uses
  System.SysUtils, System.Generics.Collections, System.JSON,
  OpenApiGen.Collections;

type
  /// <summary>Erreur de lecture d'un document JSON Schema / OpenAPI.</summary>
  EJSchemaReaderException = class(Exception)
  end;

  TJsonSchema = class
  private
    FDescription: string;
    FFormat: string;
  public
    property Description: string read FDescription write FDescription;
    property Format: string read FFormat write FFormat;
  end;

  TStringSchema = class(TJsonSchema)
  end;

  TNumberSchema = class(TJsonSchema)
  end;

  TIntegerSchema = class(TJsonSchema)
  end;

  TBooleanSchema = class(TJsonSchema)
  end;

  TFileSchema = class(TJsonSchema)
  end;

  TNullSchema = class(TJsonSchema)
  end;

  TReferenceSchema = class(TJsonSchema)
  private
    FRef: string;
  public
    /// <summary>Dernier segment de la reference (ex.: Pet pour #/components/schemas/Pet).</summary>
    function SchemaName: string;
    /// <summary>Idem SchemaName, utilise pour Swagger 2.0 (#/definitions/Pet).</summary>
    function DefinitionName: string;
    property Ref: string read FRef write FRef;
  end;

  TObjectSchema = class(TJsonSchema)
  private
    FProperties: TOrderedObjectMap<TJsonSchema>;
    FRequired: TList<string>;
    FAdditionalProperties: TJsonSchema;
    procedure SetAdditionalProperties(const Value: TJsonSchema);
  public
    constructor Create;
    destructor Destroy; override;
    property Properties: TOrderedObjectMap<TJsonSchema> read FProperties;
    property Required: TList<string> read FRequired;
    /// <summary>Schema des valeurs d'un dictionnaire (additionalProperties objet) ; nil si absent ou booleen.</summary>
    property AdditionalProperties: TJsonSchema read FAdditionalProperties write SetAdditionalProperties;
  end;

  TArraySchema = class(TJsonSchema)
  private
    FItemSchemas: TObjectList<TJsonSchema>;
    FValidateItemByPosition: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    property ItemSchemas: TObjectList<TJsonSchema> read FItemSchemas;
    property ValidateItemByPosition: Boolean read FValidateItemByPosition write FValidateItemByPosition;
  end;

  TCompositeSchema = class(TJsonSchema)
  private
    FSchemas: TObjectList<TJsonSchema>;
  public
    constructor Create;
    destructor Destroy; override;
    property Schemas: TObjectList<TJsonSchema> read FSchemas;
  end;

  TOneOfSchema = class(TCompositeSchema)
  end;

  TAllOfSchema = class(TCompositeSchema)
  end;

/// <summary>Lit un schema JSON. Le chemin sert uniquement aux messages d'erreur.</summary>
function ParseSchema(Value: TJSONValue; const Path: string): TJsonSchema;

{ Utilitaires de lecture JSON partages par les lecteurs de documents }

function JsonString(Obj: TJSONObject; const Name: string; const Default: string = ''): string;
function JsonObject(Obj: TJSONObject; const Name: string): TJSONObject;
function JsonArray(Obj: TJSONObject; const Name: string): TJSONArray;
function JsonBool(Obj: TJSONObject; const Name: string; Default: Boolean; out IsAssigned: Boolean): Boolean;
function LastRefSegment(const Ref: string): string;
function StringList(Arr: TJSONArray): TArray<string>;

implementation

function JsonString(Obj: TJSONObject; const Name: string; const Default: string): string;
var
  V: TJSONValue;
begin
  Result := Default;
  if Obj = nil then Exit;
  V := Obj.GetValue(Name);
  if (V <> nil) and (V is TJSONString) then
    Result := TJSONString(V).Value
  else
  if (V <> nil) and not (V is TJSONNull) and (V is TJSONNumber) then
    Result := V.Value;
end;

function JsonObject(Obj: TJSONObject; const Name: string): TJSONObject;
var
  V: TJSONValue;
begin
  Result := nil;
  if Obj = nil then Exit;
  V := Obj.GetValue(Name);
  if (V <> nil) and (V is TJSONObject) then
    Result := TJSONObject(V);
end;

function JsonArray(Obj: TJSONObject; const Name: string): TJSONArray;
var
  V: TJSONValue;
begin
  Result := nil;
  if Obj = nil then Exit;
  V := Obj.GetValue(Name);
  if (V <> nil) and (V is TJSONArray) then
    Result := TJSONArray(V);
end;

function JsonBool(Obj: TJSONObject; const Name: string; Default: Boolean; out IsAssigned: Boolean): Boolean;
var
  V: TJSONValue;
begin
  Result := Default;
  IsAssigned := False;
  if Obj = nil then Exit;
  V := Obj.GetValue(Name);
  if (V <> nil) and (V is TJSONBool) then
  begin
    Result := TJSONBool(V).AsBoolean;
    IsAssigned := True;
  end;
end;

function LastRefSegment(const Ref: string): string;
var
  P: Integer;
begin
  P := Ref.LastDelimiter('/');
  if P >= 0 then
    Result := Ref.Substring(P + 1)
  else
    Result := Ref;
  // Echappements JSON Pointer (RFC 6901)
  Result := StringReplace(Result, '~1', '/', [rfReplaceAll]);
  Result := StringReplace(Result, '~0', '~', [rfReplaceAll]);
end;

function StringList(Arr: TJSONArray): TArray<string>;
var
  I: Integer;
begin
  if Arr = nil then
  begin
    SetLength(Result, 0);
    Exit;
  end;
  SetLength(Result, Arr.Count);
  for I := 0 to Arr.Count - 1 do
    if Arr.Items[I] is TJSONString then
      Result[I] := TJSONString(Arr.Items[I]).Value
    else
      Result[I] := Arr.Items[I].ToString;
end;

{ TReferenceSchema }

function TReferenceSchema.SchemaName: string;
begin
  Result := LastRefSegment(FRef);
end;

function TReferenceSchema.DefinitionName: string;
begin
  Result := LastRefSegment(FRef);
end;

{ TObjectSchema }

constructor TObjectSchema.Create;
begin
  inherited Create;
  FProperties := TOrderedObjectMap<TJsonSchema>.Create;
  FRequired := TList<string>.Create;
end;

destructor TObjectSchema.Destroy;
begin
  FAdditionalProperties.Free;
  FRequired.Free;
  FProperties.Free;
  inherited;
end;

procedure TObjectSchema.SetAdditionalProperties(const Value: TJsonSchema);
begin
  if Value <> FAdditionalProperties then
  begin
    FAdditionalProperties.Free;
    FAdditionalProperties := Value;
  end;
end;

{ TArraySchema }

constructor TArraySchema.Create;
begin
  inherited Create;
  FItemSchemas := TObjectList<TJsonSchema>.Create(True);
end;

destructor TArraySchema.Destroy;
begin
  FItemSchemas.Free;
  inherited;
end;

{ TCompositeSchema }

constructor TCompositeSchema.Create;
begin
  inherited Create;
  FSchemas := TObjectList<TJsonSchema>.Create(True);
end;

destructor TCompositeSchema.Destroy;
begin
  FSchemas.Free;
  inherited;
end;

{ ParseSchema }

procedure ParseSchemaList(Arr: TJSONArray; Target: TObjectList<TJsonSchema>; const Path: string);
var
  I: Integer;
begin
  if Arr = nil then Exit;
  for I := 0 to Arr.Count - 1 do
    Target.Add(ParseSchema(Arr.Items[I], Format('%s[%d]', [Path, I])));
end;

// Determine le type JSON Schema ('type' peut etre une liste en OpenAPI 3.1: on garde le premier type non nul)
function SchemaTypeName(Obj: TJSONObject): string;
var
  V: TJSONValue;
  Arr: TJSONArray;
  I: Integer;
  S: string;
begin
  Result := '';
  V := Obj.GetValue('type');
  if V = nil then Exit;
  if V is TJSONString then
    Result := TJSONString(V).Value
  else
  if V is TJSONArray then
  begin
    Arr := TJSONArray(V);
    for I := 0 to Arr.Count - 1 do
    begin
      S := Arr.Items[I].Value;
      if (S <> 'null') and (Result = '') then
        Result := S;
    end;
    if (Result = '') and (Arr.Count > 0) then
      Result := 'null';
  end;
end;

function ParseSchema(Value: TJSONValue; const Path: string): TJsonSchema;
var
  Obj: TJSONObject;
  TypeName: string;
  Props: TJSONObject;
  Items: TJSONValue;
  I: Integer;
  Req: TJSONArray;
  ObjSchema: TObjectSchema;
  ArrSchema: TArraySchema;
  Composite: TCompositeSchema;
  Ref: TReferenceSchema;
begin
  Result := nil;
  if (Value = nil) or not (Value is TJSONObject) then
    raise EJSchemaReaderException.CreateFmt('Schema missing or not an object at %s', [Path]);
  Obj := TJSONObject(Value);

  // Reference: les mots-cles voisins ($ref) sont ignores, sauf la description
  if Obj.GetValue('$ref') <> nil then
  begin
    Ref := TReferenceSchema.Create;
    Result := Ref;
    Ref.Ref := JsonString(Obj, '$ref');
    Ref.Description := JsonString(Obj, 'description');
    Exit;
  end;

  // Compositions
  Composite := nil;
  if Obj.GetValue('allOf') is TJSONArray then
  begin
    Composite := TAllOfSchema.Create;
    Result := Composite;
    try
      ParseSchemaList(JsonArray(Obj, 'allOf'), Composite.Schemas, Path + '.allOf');
    except
      Composite.Free;
      raise;
    end;
  end
  else
  if Obj.GetValue('oneOf') is TJSONArray then
  begin
    Composite := TOneOfSchema.Create;
    Result := Composite;
    try
      ParseSchemaList(JsonArray(Obj, 'oneOf'), Composite.Schemas, Path + '.oneOf');
    except
      Composite.Free;
      raise;
    end;
  end
  else
  if Obj.GetValue('anyOf') is TJSONArray then
  begin
    // anyOf est traite comme oneOf (le premier schema est retenu)
    Composite := TOneOfSchema.Create;
    Result := Composite;
    try
      ParseSchemaList(JsonArray(Obj, 'anyOf'), Composite.Schemas, Path + '.anyOf');
    except
      Composite.Free;
      raise;
    end;
  end;
  if Composite <> nil then
  begin
    Composite.Description := JsonString(Obj, 'description');
    Composite.Format := JsonString(Obj, 'format');
    Exit;
  end;

  TypeName := SchemaTypeName(Obj);
  if TypeName = '' then
  begin
    // Sans type, on suit l'usage de la bibliotheque d'origine: un schema sans type est un objet
    if (Obj.GetValue('items') <> nil) or (Obj.GetValue('prefixItems') is TJSONArray) then
      TypeName := 'array'
    else
      TypeName := 'object';
  end;

  if TypeName = 'string' then
    Result := TStringSchema.Create
  else
  if TypeName = 'number' then
    Result := TNumberSchema.Create
  else
  if TypeName = 'integer' then
    Result := TIntegerSchema.Create
  else
  if TypeName = 'boolean' then
    Result := TBooleanSchema.Create
  else
  if TypeName = 'file' then
    Result := TFileSchema.Create
  else
  if TypeName = 'null' then
    Result := TNullSchema.Create
  else
  if TypeName = 'object' then
  begin
    ObjSchema := TObjectSchema.Create;
    Result := ObjSchema;
    try
      Props := JsonObject(Obj, 'properties');
      if Props <> nil then
        for I := 0 to Props.Count - 1 do
          ObjSchema.Properties.Add(Props.Pairs[I].JsonString.Value,
            ParseSchema(Props.Pairs[I].JsonValue, Path + '.properties.' + Props.Pairs[I].JsonString.Value));
      Req := JsonArray(Obj, 'required');
      if Req <> nil then
        for I := 0 to Req.Count - 1 do
          if Req.Items[I] is TJSONString then
            ObjSchema.Required.Add(TJSONString(Req.Items[I]).Value);
      // Dictionnaire : additionalProperties objet non vide ({} et les booleens sont ignores)
      if (Obj.GetValue('additionalProperties') is TJSONObject) and
         (TJSONObject(Obj.GetValue('additionalProperties')).Count > 0) then
        ObjSchema.AdditionalProperties := ParseSchema(Obj.GetValue('additionalProperties'), Path + '.additionalProperties');
    except
      ObjSchema.Free;
      raise;
    end;
  end
  else
  if TypeName = 'array' then
  begin
    ArrSchema := TArraySchema.Create;
    Result := ArrSchema;
    try
      Items := Obj.GetValue('items');
      if Obj.GetValue('prefixItems') is TJSONArray then
      begin
        // OpenAPI 3.1 : tuple ; un eventuel "items" (elements au-dela du tuple) est ignore
        ArrSchema.ValidateItemByPosition := True;
        ParseSchemaList(TJSONArray(Obj.GetValue('prefixItems')), ArrSchema.ItemSchemas, Path + '.prefixItems');
      end
      else
      if Items is TJSONArray then
      begin
        ArrSchema.ValidateItemByPosition := True;
        ParseSchemaList(TJSONArray(Items), ArrSchema.ItemSchemas, Path + '.items');
      end
      else
      if Items <> nil then
        ArrSchema.ItemSchemas.Add(ParseSchema(Items, Path + '.items'));
    except
      ArrSchema.Free;
      raise;
    end;
  end
  else
    raise EJSchemaReaderException.CreateFmt('Invalid JSON schema type %s at %s', [TypeName, Path]);

  Result.Description := JsonString(Obj, 'description');
  Result.Format := JsonString(Obj, 'format');
end;

end.
