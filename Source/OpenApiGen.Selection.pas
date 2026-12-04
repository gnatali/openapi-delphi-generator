unit OpenApiGen.Selection;

{ Selection des endpoints et elagage du document (decisions D3, D19, D27).

  Travaille sur le JSON du swagger, avant l'analyse : les operations non cochees sont retirees, puis seuls
  les schemas atteignables depuis les operations restantes sont conserves. Un schema inatteignable (donc
  eventuellement illisible) n'est jamais lu par l'analyseur. Valable pour Swagger 2.0 (definitions) et
  OpenAPI 3.x (components.schemas). }

interface

uses
  System.SysUtils, System.JSON, System.Generics.Collections;

type
  TEndpointInfo = record
    Key: string;
    HttpMethod: string;
    Path: string;
    OperationId: string;
    Summary: string;
    /// <summary>Premier tag de l'operation (vide si elle n'en a pas).</summary>
    Tag: string;
    /// <summary>Noms (tels que dans le swagger) des parametres de l'operation, ceux du chemin compris ; "Body" pour le corps.</summary>
    Params: TArray<string>;
  end;

/// <summary>Toutes les operations du document, dans l'ordre du swagger. Aucun schema n'est lu.</summary>
function ListEndpoints(Root: TJSONObject): TArray<TEndpointInfo>;

/// <summary>Noms des schemas du document (components/schemas ou definitions), dans l'ordre du swagger.</summary>
function ListSchemaNames(Root: TJSONObject): TArray<string>;

/// <summary>Les cles de Keys qui ne sont pas dans le document (D10).</summary>
function MissingEndpoints(Root: TJSONObject; const Keys: TArray<string>): TArray<string>;

/// <summary>Garde les operations de Keys (toutes si SelectAll), retire les chemins vides puis les schemas
/// inatteignables. Reach (optionnel) recoit, pour chaque schema conserve, la cle du premier endpoint qui l'atteint.</summary>
procedure SelectAndPrune(Root: TJSONObject; const Keys: TArray<string>; SelectAll: Boolean;
  Reach: TDictionary<string, string>);

implementation

uses
  System.NetEncoding,
  OpenApiGen.EndpointKeys;

const
  HttpMethods: array[0..7] of string = ('get', 'put', 'post', 'delete', 'patch', 'options', 'head', 'trace');

function IsOperationName(const Name: string): Boolean;
var
  M: string;
begin
  for M in HttpMethods do
    if SameText(M, Name) then
      Exit(True);
  Result := False;
end;

function PathsOf(Root: TJSONObject): TJSONObject;
var
  Value: TJSONValue;
begin
  Value := Root.GetValue('paths');
  if Value is TJSONObject then
    Result := TJSONObject(Value)
  else
    Result := nil;
end;

function StringMember(Obj: TJSONObject; const Name: string): string;
var
  Value: TJSONValue;
begin
  Value := Obj.GetValue(Name);
  if Value is TJSONString then
    Result := TJSONString(Value).Value
  else
    Result := '';
end;

function FirstTag(Operation: TJSONObject): string;
var
  Value: TJSONValue;
begin
  Result := '';
  Value := Operation.GetValue('tags');
  if (Value is TJSONArray) and (TJSONArray(Value).Count > 0) and (TJSONArray(Value).Items[0] is TJSONString) then
    Result := TJSONString(TJSONArray(Value).Items[0]).Value;
end;

// Resout un "$ref" local (#/a/b/c) dans le document ; nil si externe ou introuvable
function ResolvePointer(Root: TJSONObject; const Ref: string): TJSONValue; forward;

procedure AddParamNames(Root: TJSONObject; Source: TJSONObject; Names: TList<string>);
var
  Value, Resolved: TJSONValue;
  Param: TJSONObject;
  I: Integer;
  Name: string;
begin
  Value := Source.GetValue('parameters');
  if not (Value is TJSONArray) then
    Exit;
  for I := 0 to TJSONArray(Value).Count - 1 do
  begin
    Resolved := TJSONArray(Value).Items[I];
    if (Resolved is TJSONObject) and (TJSONObject(Resolved).GetValue('$ref') is TJSONString) then
      Resolved := ResolvePointer(Root, TJSONString(TJSONObject(Resolved).GetValue('$ref')).Value);
    if not (Resolved is TJSONObject) then
      Continue;
    Param := TJSONObject(Resolved);
    if SameText(StringMember(Param, 'in'), 'body') then
      Name := 'Body'
    else
      Name := StringMember(Param, 'name');
    if (Name <> '') and not Names.Contains(Name) then
      Names.Add(Name);
  end;
end;

function ParamNamesOf(Root, PathItem, Operation: TJSONObject): TArray<string>;
var
  Names: TList<string>;
begin
  Names := TList<string>.Create;
  try
    AddParamNames(Root, PathItem, Names);
    AddParamNames(Root, Operation, Names);
    if (Operation.GetValue('requestBody') <> nil) and not Names.Contains('Body') then
      Names.Add('Body');
    Result := Names.ToArray;
  finally
    Names.Free;
  end;
end;

function ListSchemaNames(Root: TJSONObject): TArray<string>;
var
  Value: TJSONValue;
  Schemas: TJSONObject;
  I: Integer;
begin
  Result := nil;
  Schemas := nil;
  Value := Root.GetValue('components');
  if Value is TJSONObject then
    if TJSONObject(Value).GetValue('schemas') is TJSONObject then
      Schemas := TJSONObject(TJSONObject(Value).GetValue('schemas'));
  if (Schemas = nil) and (Root.GetValue('definitions') is TJSONObject) then
    Schemas := TJSONObject(Root.GetValue('definitions'));
  if Schemas = nil then
    Exit;
  SetLength(Result, Schemas.Count);
  for I := 0 to Schemas.Count - 1 do
    Result[I] := Schemas.Pairs[I].JsonString.Value;
end;

function ListEndpoints(Root: TJSONObject): TArray<TEndpointInfo>;
var
  Paths: TJSONObject;
  I, J: Integer;
  Item: TJSONObject;
  Info: TEndpointInfo;
  List: TList<TEndpointInfo>;
begin
  List := TList<TEndpointInfo>.Create;
  try
    Paths := PathsOf(Root);
    if Paths <> nil then
      for I := 0 to Paths.Count - 1 do
        if Paths.Pairs[I].JsonValue is TJSONObject then
        begin
          Item := TJSONObject(Paths.Pairs[I].JsonValue);
          for J := 0 to Item.Count - 1 do
            if IsOperationName(Item.Pairs[J].JsonString.Value) and (Item.Pairs[J].JsonValue is TJSONObject) then
            begin
              Info := Default(TEndpointInfo);
              Info.HttpMethod := UpperCase(Item.Pairs[J].JsonString.Value);
              Info.Path := Paths.Pairs[I].JsonString.Value;
              Info.Key := EndpointKey(Info.HttpMethod, Info.Path);
              Info.OperationId := StringMember(TJSONObject(Item.Pairs[J].JsonValue), 'operationId');
              Info.Summary := StringMember(TJSONObject(Item.Pairs[J].JsonValue), 'summary');
              Info.Tag := FirstTag(TJSONObject(Item.Pairs[J].JsonValue));
              Info.Params := ParamNamesOf(Root, Item, TJSONObject(Item.Pairs[J].JsonValue));
              List.Add(Info);
            end;
        end;
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function MissingEndpoints(Root: TJSONObject; const Keys: TArray<string>): TArray<string>;
var
  Known: TDictionary<string, Boolean>;
  Info: TEndpointInfo;
  Key: string;
  Missing: TList<string>;
begin
  Known := TDictionary<string, Boolean>.Create;
  Missing := TList<string>.Create;
  try
    for Info in ListEndpoints(Root) do
      Known.AddOrSetValue(Info.Key, True);
    for Key in Keys do
      if not Known.ContainsKey(Key) then
        Missing.Add(Key);
    Result := Missing.ToArray;
  finally
    Missing.Free;
    Known.Free;
  end;
end;

function ResolvePointer(Root: TJSONObject; const Ref: string): TJSONValue;
var
  Parts: TArray<string>;
  Part, Name: string;
  Current: TJSONValue;
  Index: Integer;
begin
  Result := nil;
  if not Ref.StartsWith('#/') then
    Exit;
  Parts := Ref.Substring(2).Split(['/']);
  Current := Root;
  for Part in Parts do
  begin
    Name := Part.Replace('~1', '/').Replace('~0', '~');
    if Current is TJSONObject then
      Current := TJSONObject(Current).GetValue(Name)
    else
    if (Current is TJSONArray) and TryStrToInt(Name, Index) and (Index >= 0) and (Index < TJSONArray(Current).Count) then
      Current := TJSONArray(Current).Items[Index]
    else
      Exit(nil);
    if Current = nil then
      Exit(nil);
  end;
  Result := Current;
end;

type
  TReachWalker = class
  private
    FRoot: TJSONObject;
    FVisited: TDictionary<string, string>; // $ref -> cle du premier endpoint
    FCurrentKey: string;
    procedure Walk(Value: TJSONValue);
  public
    constructor Create(Root: TJSONObject);
    destructor Destroy; override;
    procedure WalkEndpoint(const Key: string; Value: TJSONValue);
    property Visited: TDictionary<string, string> read FVisited;
  end;

constructor TReachWalker.Create(Root: TJSONObject);
begin
  inherited Create;
  FRoot := Root;
  FVisited := TDictionary<string, string>.Create;
end;

destructor TReachWalker.Destroy;
begin
  FVisited.Free;
  inherited;
end;

procedure TReachWalker.Walk(Value: TJSONValue);
var
  I: Integer;
  Pair: TJSONPair;
  Ref: string;
  Target: TJSONValue;
begin
  if Value is TJSONObject then
  begin
    for I := 0 to TJSONObject(Value).Count - 1 do
    begin
      Pair := TJSONObject(Value).Pairs[I];
      if (Pair.JsonString.Value = '$ref') and (Pair.JsonValue is TJSONString) then
      begin
        Ref := TNetEncoding.URL.Decode(TJSONString(Pair.JsonValue).Value);
        if not FVisited.ContainsKey(Ref) then
        begin
          FVisited.Add(Ref, FCurrentKey);
          Target := ResolvePointer(FRoot, Ref);
          if Target <> nil then
            Walk(Target);
        end;
      end
      else
        Walk(Pair.JsonValue);
    end;
  end
  else
  if Value is TJSONArray then
    for I := 0 to TJSONArray(Value).Count - 1 do
      Walk(TJSONArray(Value).Items[I]);
end;

procedure TReachWalker.WalkEndpoint(const Key: string; Value: TJSONValue);
begin
  FCurrentKey := Key;
  Walk(Value);
end;

procedure SelectAndPrune(Root: TJSONObject; const Keys: TArray<string>; SelectAll: Boolean;
  Reach: TDictionary<string, string>);
var
  Wanted: TDictionary<string, Boolean>;
  Paths, Item, SchemaHolder: TJSONObject;
  I, J: Integer;
  Name, Key, Prefix: string;
  Walker: TReachWalker;
  Components: TJSONValue;
  HasOperation: Boolean;
begin
  Wanted := TDictionary<string, Boolean>.Create;
  Walker := TReachWalker.Create(Root);
  try
    for Key in Keys do
      Wanted.AddOrSetValue(Key, True);

    Paths := PathsOf(Root);
    if Paths <> nil then
    begin
      // Retire les operations non cochees, puis les chemins sans operation
      for I := Paths.Count - 1 downto 0 do
      begin
        if not (Paths.Pairs[I].JsonValue is TJSONObject) then
          Continue;
        Item := TJSONObject(Paths.Pairs[I].JsonValue);
        HasOperation := False;
        for J := Item.Count - 1 downto 0 do
          if IsOperationName(Item.Pairs[J].JsonString.Value) then
          begin
            Key := EndpointKey(Item.Pairs[J].JsonString.Value, Paths.Pairs[I].JsonString.Value);
            if SelectAll or Wanted.ContainsKey(Key) then
              HasOperation := True
            else
              Item.RemovePair(Item.Pairs[J].JsonString.Value).Free;
          end;
        if not HasOperation then
          Paths.RemovePair(Paths.Pairs[I].JsonString.Value).Free;
      end;

      // Atteignabilite, endpoint par endpoint dans l'ordre du document (parametres du chemin compris)
      for I := 0 to Paths.Count - 1 do
        if Paths.Pairs[I].JsonValue is TJSONObject then
        begin
          Item := TJSONObject(Paths.Pairs[I].JsonValue);
          for J := 0 to Item.Count - 1 do
            if IsOperationName(Item.Pairs[J].JsonString.Value) then
            begin
              Key := EndpointKey(Item.Pairs[J].JsonString.Value, Paths.Pairs[I].JsonString.Value);
              Walker.WalkEndpoint(Key, Item.Pairs[J].JsonValue);
              if Item.GetValue('parameters') <> nil then
                Walker.WalkEndpoint(Key, Item.GetValue('parameters'));
            end;
        end;
    end;

    // Schemas : Swagger 2.0 (definitions) ou OpenAPI 3.x (components.schemas)
    SchemaHolder := nil;
    Prefix := '';
    if Root.GetValue('definitions') is TJSONObject then
    begin
      SchemaHolder := TJSONObject(Root.GetValue('definitions'));
      Prefix := '#/definitions/';
    end
    else
    begin
      Components := Root.GetValue('components');
      if (Components is TJSONObject) and (TJSONObject(Components).GetValue('schemas') is TJSONObject) then
      begin
        SchemaHolder := TJSONObject(TJSONObject(Components).GetValue('schemas'));
        Prefix := '#/components/schemas/';
      end;
    end;

    if SchemaHolder <> nil then
      for I := SchemaHolder.Count - 1 downto 0 do
      begin
        Name := SchemaHolder.Pairs[I].JsonString.Value;
        if Walker.Visited.TryGetValue(Prefix + Name, Key) then
        begin
          if Reach <> nil then
            Reach.AddOrSetValue(Name, Key);
        end
        else
          SchemaHolder.RemovePair(Name).Free;
      end;
  finally
    Walker.Free;
    Wanted.Free;
  end;
end;

end.
