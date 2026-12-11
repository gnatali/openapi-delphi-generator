unit OpenApiGui.Fragments;

(* Edition d'un fichier de fragment de reponses (responseFragments, jalon M6a) par l'interface, sans VCL :
  l'editeur visuel de OpenApiDelphiGenGui (OpenApiGui.FragmentForm) n'affiche que cet etat.

  Le fichier est un document OpenAPI 3.x (openapi, info, paths, components.schemas). Il est edite directement
  dans l'arbre System.JSON, jamais converti en objets metier : l'ordre des cles et les cles que l'editeur ne
  connait pas (title, enum, minLength, nullable...) sont conserves ; un fichier ecrit par l'outil et relu puis
  ecrit sans modification reste identique octet pour octet (forme de SettingsEditor.FormatJson).

  Un noeud est un schema (objet JSON) designe par un chemin a partir de components.schemas : segments separes
  par "/" (echappement JSON Pointer : "~0" pour "~", "~1" pour "/") ; "Order", "Order/properties/id",
  "Order/properties/lines/items", "Map/additionalProperties", "Mix/allOf/0". Le chemin vide est la racine
  (la liste des schemas).

  Les operations rendent False et un message "error CODE: texte" sans rien changer quand elles sont refusees. *)

interface

uses
  System.SysUtils, System.JSON,
  OpenApiGen.Logging;

type
  /// <summary>Genre d'un schema tel que l'editeur le presente. skOther : composition (allOf, oneOf, anyOf) ou
  /// schema sans type, modifiable seulement par le JSON avance.</summary>
  TSchemaKind = (skString, skInteger, skNumber, skBoolean, skObject, skArray, skReference, skDictionary, skOther);

  /// <summary>Place du noeud : schema nomme, propriete d'un objet, elements d'un tableau, valeurs d'un
  /// dictionnaire, membre d'une composition.</summary>
  TNodeRole = (nrSchema, nrProperty, nrItems, nrValues, nrMember);

  TFragmentNode = record
    Path: string;
    Role: TNodeRole;
    /// <summary>Nom du schema ou de la propriete ; "items", "values", "allOf[0]" pour les autres roles.</summary>
    Name: string;
    Kind: TSchemaKind;
    Format: string;
    Description: string;
    /// <summary>Nom du schema reference (skReference) ; le $ref entier s'il n'est pas de la forme
    /// #/components/schemas/Nom.</summary>
    Ref: string;
    /// <summary>Propriete obligatoire (dans le "required" de l'objet parent).</summary>
    Required: Boolean;
    /// <summary>Cles que l'editeur ne presente pas (title, enum, minLength...), conservees telles quelles.</summary>
    ExtraKeys: TArray<string>;
  end;

  /// <summary>Un schema d'un autre fragment de la meme cible (controle des noms en double).</summary>
  TNameOwner = record
    Name, Owner: string;
  end;

  TFragmentDoc = class
  strict private
    FRoot: TJSONObject;
    FSavedText: string;
    function Schemas(CreateIt: Boolean): TJSONObject;
    function Find(const Path: string; out Role: TNodeRole; out Name: string; out Parent: TJSONObject): TJSONObject;
    function NodeOf(const Path: string; out Msg: string): TJSONObject;
    procedure CollectNodes(const Path: string; var Count: Integer; var Into: TArray<string>);
  public
    /// <summary>Document vide, de la forme ecrite par l'amorcage.</summary>
    constructor Create;
    destructor Destroy; override;

    /// <summary>Remplace le contenu. Leve EGeneratorError (E-PARAM-ILLISIBLE) si le texte n'est pas un objet JSON
    /// ou n'a pas de champ "openapi" (memes regles que la generation) ; rien ne change alors.</summary>
    procedure LoadText(const Text: string; const FileName: string = '');
    /// <summary>Document vide (enveloppe de l'amorcage), considere comme non enregistre.</summary>
    procedure NewDocument(const OpenApiVersion: string = '');
    /// <summary>Le document dans la forme des fichiers de l'outil (deux espaces, LF).</summary>
    function Text: string;
    function Root: TJSONObject;
    /// <summary>Modifie depuis le chargement ou le dernier MarkSaved.</summary>
    function Dirty: Boolean;
    procedure MarkSaved;

    function SchemaNames: TArray<string>;
    function Exists(const Path: string): Boolean;
    /// <summary>Noeuds enfants (proprietes, elements, valeurs, membres) ; Path vide : les schemas.</summary>
    function Children(const Path: string): TArray<string>;
    function NodeInfo(const Path: string): TFragmentNode;
    /// <summary>Resume du genre pour l'arbre : "string (date)", "array of ref Order", "dictionary of integer".</summary>
    function KindText(const Path: string): string;
    /// <summary>Chemin lisible : "Order.lines[].product", "Map{}", "Mix.allOf[0]".</summary>
    function DisplayPath(const Path: string): string;
    /// <summary>Noeud qui contient Path (vide pour un schema).</summary>
    function ParentPath(const Path: string): string;

    function AddSchema(const Name: string; out NewPath, Msg: string): Boolean;
    /// <summary>Copie un schema (du swagger) sous Name ; ses $ref restent vers le document, que la generation
    /// resout (fragment d'abord, puis document).</summary>
    function ImportSchema(const Name: string; Source: TJSONValue; out NewPath, Msg: string): Boolean;
    function DuplicateSchema(const Name, NewName: string; out NewPath, Msg: string): Boolean;
    /// <summary>Renomme et met a jour les $ref du fichier vers ce schema.</summary>
    function RenameSchema(const OldName, NewName: string; out Msg: string): Boolean;
    /// <summary>Refuse si le schema est reference dans le fichier.</summary>
    function DeleteSchema(const Name: string; out Msg: string): Boolean;

    function AddProperty(const Path, Name: string; out NewPath, Msg: string): Boolean;
    /// <summary>Renomme en gardant la position ; "required" suit.</summary>
    function RenameProperty(const Path, NewName: string; out NewPath, Msg: string): Boolean;
    function RemoveProperty(const Path: string; out Msg: string): Boolean;
    function MoveProperty(const Path: string; Delta: Integer; out Msg: string): Boolean;
    /// <summary>Schema ou propriete (renommer, supprimer) ; les autres noeuds sont refuses.</summary>
    function RenameNode(const Path, NewName: string; out NewPath, Msg: string): Boolean;
    function DeleteNode(const Path: string; out Msg: string): Boolean;

    /// <summary>Change le genre : les cles de structure et le format sont retires, les autres cles (description,
    /// title...) sont conservees a leur place. Ref : schema vise pour skReference (obligatoire).</summary>
    function SetKind(const Path: string; Kind: TSchemaKind; const Ref: string; out Msg: string): Boolean;
    function SetFormat(const Path, Value: string; out Msg: string): Boolean;
    function SetDescription(const Path, Value: string; out Msg: string): Boolean;
    function SetRequired(const Path: string; Value: Boolean; out Msg: string): Boolean;
    function SetRef(const Path, SchemaName: string; out Msg: string): Boolean;
    /// <summary>JSON avance d'un noeud (LF).</summary>
    function NodeJson(const Path: string): string;
    /// <summary>Remplace le contenu du noeud ; un texte qui n'est pas un objet JSON est refuse.</summary>
    function SetNodeJson(const Path, Text: string; out Msg: string): Boolean;

    /// <summary>Chemins des noeuds dont le $ref vise Name.</summary>
    function RefsTo(const Name: string): TArray<string>;
    /// <summary>References introuvables (ni dans le fichier, ni dans DocumentNames si DocumentKnown), $ref d'une
    /// autre forme, noms aussi presents dans un autre fragment de la cible.</summary>
    function CheckRefs(const DocumentNames: TArray<string>; DocumentKnown: Boolean;
      const Others: TArray<TNameOwner>): TArray<TLogMessage>;
  end;

const
  SchemaRefPrefix = '#/components/schemas/';

/// <summary>"string", "integer", ..., "reference", "dictionary", "other".</summary>
function SchemaKindName(Kind: TSchemaKind): string;
/// <summary>Formats proposes pour un genre (vide : aucun).</summary>
function FormatsFor(Kind: TSchemaKind): TArray<string>;
function JoinFragmentPath(const Segments: array of string): string;
function SplitFragmentPath(const Path: string): TArray<string>;

implementation

uses
  System.Generics.Collections,
  OpenApiGen.SettingsEditor,
  OpenApiGen.Project;

const
  CompositeKeys: array[0..2] of string = ('allOf', 'oneOf', 'anyOf');
  // cles de structure : retirees quand le genre change, non listees dans ExtraKeys
  StructureKeys: array[0..10] of string = ('type', 'format', 'description', '$ref', 'properties', 'required',
    'items', 'additionalProperties', 'allOf', 'oneOf', 'anyOf');

function SchemaKindName(Kind: TSchemaKind): string;
const
  Names: array[TSchemaKind] of string = ('string', 'integer', 'number', 'boolean', 'object', 'array', 'reference',
    'dictionary', 'other');
begin
  Result := Names[Kind];
end;

function FormatsFor(Kind: TSchemaKind): TArray<string>;
begin
  case Kind of
    skString: Result := ['date', 'date-time', 'time', 'uuid', 'email', 'uri', 'byte', 'binary', 'password'];
    skInteger: Result := ['int32', 'int64'];
    skNumber: Result := ['float', 'double'];
  else
    Result := nil;
  end;
end;

function EscapeSegment(const S: string): string;
begin
  Result := S.Replace('~', '~0').Replace('/', '~1');
end;

function UnescapeSegment(const S: string): string;
begin
  Result := S.Replace('~1', '/').Replace('~0', '~');
end;

function JoinFragmentPath(const Segments: array of string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Segments) do
  begin
    if I > 0 then
      Result := Result + '/';
    Result := Result + EscapeSegment(Segments[I]);
  end;
end;

function SplitFragmentPath(const Path: string): TArray<string>;
var
  I: Integer;
begin
  if Path = '' then
    Exit(nil);
  Result := Path.Split(['/']);
  for I := 0 to High(Result) do
    Result[I] := UnescapeSegment(Result[I]);
end;

function AppendPath(const Path: string; const Segments: array of string): string;
begin
  if Path = '' then
    Result := JoinFragmentPath(Segments)
  else
    Result := Path + '/' + JoinFragmentPath(Segments);
end;

function IsIn(const S: string; const Items: array of string): Boolean;
var
  Item: string;
begin
  for Item in Items do
    if Item = S then
      Exit(True);
  Result := False;
end;

function Fail(out Msg: string; const Code, Text: string): Boolean;
begin
  Msg := Format('error %s: %s', [Code, Text]);
  Result := False;
end;

function StrValue(Obj: TJSONObject; const Key: string): string;
var
  Value: TJSONValue;
begin
  Value := Obj.GetValue(Key);
  if (Value is TJSONString) and not (Value is TJSONNumber) then
    Result := TJSONString(Value).Value
  else
    Result := '';
end;

/// <summary>Le "type" du schema ; en liste (3.1), le premier type non nul.</summary>
function SchemaTypeOf(Obj: TJSONObject): string;
var
  Value: TJSONValue;
  I: Integer;
begin
  Result := '';
  Value := Obj.GetValue('type');
  if (Value is TJSONString) and not (Value is TJSONNumber) then
    Result := TJSONString(Value).Value
  else if Value is TJSONArray then
    for I := 0 to TJSONArray(Value).Count - 1 do
      if (TJSONArray(Value).Items[I] is TJSONString) and (TJSONArray(Value).Items[I].Value <> 'null') then
        Exit(TJSONArray(Value).Items[I].Value);
end;

function KindOf(Obj: TJSONObject): TSchemaKind;
var
  T: string;
  Key: string;
begin
  if Obj.GetValue('$ref') <> nil then
    Exit(skReference);
  T := SchemaTypeOf(Obj);
  if T = 'string' then Exit(skString);
  if T = 'integer' then Exit(skInteger);
  if T = 'number' then Exit(skNumber);
  if T = 'boolean' then Exit(skBoolean);
  if T = 'array' then Exit(skArray);
  for Key in CompositeKeys do
    if Obj.GetValue(Key) is TJSONArray then
      Exit(skOther);
  if (T = 'object') or (T = '') then
  begin
    // un dictionnaire : additionalProperties objet et aucune propriete fixe
    if (Obj.GetValue('additionalProperties') is TJSONObject) and not (Obj.GetValue('properties') is TJSONObject) then
      Exit(skDictionary);
    if (T = 'object') or (Obj.GetValue('properties') is TJSONObject) then
      Exit(skObject);
    if Obj.GetValue('items') is TJSONObject then
      Exit(skArray);
  end;
  Result := skOther;
end;

function RefName(Obj: TJSONObject): string;
begin
  Result := StrValue(Obj, '$ref');
  if Result.StartsWith(SchemaRefPrefix) then
    Result := Result.Substring(Length(SchemaRefPrefix));
end;

function KindTextOf(Obj: TJSONObject): string;
var
  Kind: TSchemaKind;
  Key: string;
begin
  Kind := KindOf(Obj);
  case Kind of
    skReference:
      Result := 'ref ' + RefName(Obj);
    skString, skInteger, skNumber, skBoolean:
      begin
        Result := SchemaKindName(Kind);
        if StrValue(Obj, 'format') <> '' then
          Result := Result + ' (' + StrValue(Obj, 'format') + ')';
      end;
    skArray:
      if Obj.GetValue('items') is TJSONObject then
        Result := 'array of ' + KindTextOf(TJSONObject(Obj.GetValue('items')))
      else
        Result := 'array';
    skDictionary:
      Result := 'dictionary of ' + KindTextOf(TJSONObject(Obj.GetValue('additionalProperties')));
    skObject:
      Result := 'object';
  else
    Result := '';
    for Key in CompositeKeys do
      if Obj.GetValue(Key) is TJSONArray then
        Exit(Key);
    Result := 'any';
  end;
end;

/// <summary>Detache toutes les paires de l'objet (dans l'ordre) ; l'appelant les rattache ou les libere.</summary>
function DetachAll(Obj: TJSONObject): TList<TJSONPair>;
begin
  Result := TList<TJSONPair>.Create;
  while Obj.Count > 0 do
    Result.Add(Obj.RemovePair(Obj.Pairs[0].JsonString.Value));
end;

/// <summary>Valeur de Key (prise) : remplacee a sa place, sinon inseree apres la derniere des cles After presentes
/// (en tete si aucune et AtStart, sinon a la fin).</summary>
procedure PutKey(Obj: TJSONObject; const Key: string; Value: TJSONValue; const After: array of string;
  AtStart: Boolean = False);
var
  I, Position: Integer;
  Pairs: TList<TJSONPair>;
  Pair: TJSONPair;
begin
  for I := 0 to Obj.Count - 1 do
    if Obj.Pairs[I].JsonString.Value = Key then
    begin
      Obj.Pairs[I].JsonValue := Value;
      Exit;
    end;
  Position := -1;
  for I := 0 to Obj.Count - 1 do
    if IsIn(Obj.Pairs[I].JsonString.Value, After) then
      Position := I + 1;
  if (Position < 0) and AtStart then
    Position := 0;
  if (Position < 0) or (Position >= Obj.Count) then
  begin
    Obj.AddPair(Key, Value);
    Exit;
  end;
  Pairs := DetachAll(Obj);
  try
    Pairs.Insert(Position, TJSONPair.Create(Key, Value));
    for Pair in Pairs do
      Obj.AddPair(Pair);
  finally
    Pairs.Free;
  end;
end;

procedure RemoveKey(Obj: TJSONObject; const Key: string);
var
  Pair: TJSONPair;
begin
  Pair := Obj.RemovePair(Key);
  Pair.Free;
end;

function StringItems(Arr: TJSONArray): TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Arr.Count);
  for I := 0 to Arr.Count - 1 do
    Result[I] := Arr.Items[I].Value;
end;

/// <summary>Remplace le contenu d'un tableau de chaines (meme instance).</summary>
procedure SetStringItems(Arr: TJSONArray; const Items: TArray<string>);
var
  S: string;
begin
  while Arr.Count > 0 do
    Arr.Remove(0).Free;
  for S in Items do
    Arr.Add(S);
end;

/// <summary>Remplace les $ref "Old" par "New" dans toute la valeur ; rend le nombre de remplacements.</summary>
function ReplaceRefs(Value: TJSONValue; const OldRef, NewRef: string): Integer;
var
  I: Integer;
  Pair: TJSONPair;
begin
  Result := 0;
  if Value is TJSONObject then
    for I := 0 to TJSONObject(Value).Count - 1 do
    begin
      Pair := TJSONObject(Value).Pairs[I];
      if (Pair.JsonString.Value = '$ref') and (Pair.JsonValue is TJSONString) and (Pair.JsonValue.Value = OldRef) then
      begin
        if NewRef <> '' then
          Pair.JsonValue := TJSONString.Create(NewRef);
        Inc(Result);
      end
      else
        Inc(Result, ReplaceRefs(Pair.JsonValue, OldRef, NewRef));
    end
  else if Value is TJSONArray then
    for I := 0 to TJSONArray(Value).Count - 1 do
      Inc(Result, ReplaceRefs(TJSONArray(Value).Items[I], OldRef, NewRef));
end;

function NewTyped(const TypeName: string): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('type', TypeName);
end;

{ TFragmentDoc }

constructor TFragmentDoc.Create;
begin
  inherited Create;
  FRoot := NewFragmentDocument;
  FSavedText := Text;
end;

destructor TFragmentDoc.Destroy;
begin
  FRoot.Free;
  inherited;
end;

procedure TFragmentDoc.LoadText(const Text: string; const FileName: string);
var
  Value: TJSONValue;
  Name: string;
begin
  Name := FileName;
  if Name = '' then
    Name := 'fragment';
  try
    Value := TJSONObject.ParseJSONValue(Text.TrimLeft([#$FEFF]), True, True);
  except
    on E: Exception do
      raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('The fragment "%s" is not valid JSON: %s', [Name, E.Message]));
  end;
  if not (Value is TJSONObject) then
  begin
    Value.Free;
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('The fragment "%s" must contain a JSON object', [Name]));
  end;
  if StrValue(TJSONObject(Value), 'openapi') = '' then
  begin
    Value.Free;
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('The fragment "%s" has no "openapi" field', [Name]));
  end;
  FRoot.Free;
  FRoot := TJSONObject(Value);
  FSavedText := Self.Text;
end;

procedure TFragmentDoc.NewDocument(const OpenApiVersion: string);
begin
  FRoot.Free;
  FRoot := NewFragmentDocument(OpenApiVersion);
  FSavedText := '';
end;

function TFragmentDoc.Text: string;
begin
  Result := FormatJson(FRoot);
end;

function TFragmentDoc.Root: TJSONObject;
begin
  Result := FRoot;
end;

function TFragmentDoc.Dirty: Boolean;
begin
  Result := Text <> FSavedText;
end;

procedure TFragmentDoc.MarkSaved;
begin
  FSavedText := Text;
end;

function TFragmentDoc.Schemas(CreateIt: Boolean): TJSONObject;
var
  Components, Value: TJSONValue;
begin
  Result := nil;
  Components := FRoot.GetValue('components');
  if not (Components is TJSONObject) then
  begin
    if not CreateIt then
      Exit;
    if Components <> nil then
      raise EGeneratorError.Create('E-PARAM-ILLISIBLE', '"components" must be a JSON object');
    Components := TJSONObject.Create;
    FRoot.AddPair('components', Components);
  end;
  Value := TJSONObject(Components).GetValue('schemas');
  if not (Value is TJSONObject) then
  begin
    if not CreateIt then
      Exit;
    if Value <> nil then
      raise EGeneratorError.Create('E-PARAM-ILLISIBLE', '"components.schemas" must be a JSON object');
    Value := TJSONObject.Create;
    TJSONObject(Components).AddPair('schemas', Value);
  end;
  Result := TJSONObject(Value);
end;

function TFragmentDoc.Find(const Path: string; out Role: TNodeRole; out Name: string;
  out Parent: TJSONObject): TJSONObject;
var
  Segs: TArray<string>;
  S: TJSONObject;
  Cur, Next, Holder: TJSONValue;
  I, Index: Integer;
  Key: string;
begin
  Result := nil;
  Role := nrSchema;
  Name := '';
  Parent := nil;
  Segs := SplitFragmentPath(Path);
  if Length(Segs) = 0 then
    Exit;
  S := Schemas(False);
  if S = nil then
    Exit;
  Cur := S.GetValue(Segs[0]);
  if not (Cur is TJSONObject) then
    Exit;
  Name := Segs[0];
  I := 1;
  while I < Length(Segs) do
  begin
    Key := Segs[I];
    Next := nil;
    if Key = 'properties' then
    begin
      if I + 1 >= Length(Segs) then
        Exit;
      Holder := TJSONObject(Cur).GetValue('properties');
      if Holder is TJSONObject then
        Next := TJSONObject(Holder).GetValue(Segs[I + 1]);
      Role := nrProperty;
      Name := Segs[I + 1];
      Inc(I, 2);
    end
    else if (Key = 'items') or (Key = 'additionalProperties') then
    begin
      Next := TJSONObject(Cur).GetValue(Key);
      if Key = 'items' then
      begin
        Role := nrItems;
        Name := 'items';
      end
      else
      begin
        Role := nrValues;
        Name := 'values';
      end;
      Inc(I);
    end
    else if IsIn(Key, CompositeKeys) then
    begin
      if I + 1 >= Length(Segs) then
        Exit;
      Holder := TJSONObject(Cur).GetValue(Key);
      Index := StrToIntDef(Segs[I + 1], -1);
      if (Holder is TJSONArray) and (Index >= 0) and (Index < TJSONArray(Holder).Count) then
        Next := TJSONArray(Holder).Items[Index];
      Role := nrMember;
      Name := Format('%s[%d]', [Key, Index]);
      Inc(I, 2);
    end
    else
      Exit;
    if not (Next is TJSONObject) then
      Exit;
    Parent := TJSONObject(Cur);
    Cur := Next;
  end;
  Result := TJSONObject(Cur);
end;

function TFragmentDoc.NodeOf(const Path: string; out Msg: string): TJSONObject;
var
  Role: TNodeRole;
  Name: string;
  Parent: TJSONObject;
begin
  Msg := '';
  Result := Find(Path, Role, Name, Parent);
  if Result = nil then
    Fail(Msg, 'E-PARAM-ILLISIBLE', Format('No schema at "%s"', [DisplayPath(Path)]));
end;

function TFragmentDoc.SchemaNames: TArray<string>;
var
  S: TJSONObject;
  List: TList<string>;
  I: Integer;
begin
  S := Schemas(False);
  if S = nil then
    Exit(nil);
  List := TList<string>.Create;
  try
    for I := 0 to S.Count - 1 do
      if S.Pairs[I].JsonValue is TJSONObject then
        List.Add(S.Pairs[I].JsonString.Value);
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function TFragmentDoc.Exists(const Path: string): Boolean;
var
  Role: TNodeRole;
  Name: string;
  Parent: TJSONObject;
begin
  Result := Find(Path, Role, Name, Parent) <> nil;
end;

function TFragmentDoc.Children(const Path: string): TArray<string>;
var
  Node: TJSONObject;
  Role: TNodeRole;
  Name, Key: string;
  Parent: TJSONObject;
  List: TList<string>;
  Value: TJSONValue;
  I: Integer;
begin
  if Path = '' then
  begin
    Result := SchemaNames;
    for I := 0 to High(Result) do
      Result[I] := JoinFragmentPath([Result[I]]);
    Exit;
  end;
  Node := Find(Path, Role, Name, Parent);
  if Node = nil then
    Exit(nil);
  List := TList<string>.Create;
  try
    Value := Node.GetValue('properties');
    if Value is TJSONObject then
      for I := 0 to TJSONObject(Value).Count - 1 do
        if TJSONObject(Value).Pairs[I].JsonValue is TJSONObject then
          List.Add(AppendPath(Path, ['properties', TJSONObject(Value).Pairs[I].JsonString.Value]));
    if Node.GetValue('items') is TJSONObject then
      List.Add(AppendPath(Path, ['items']));
    if Node.GetValue('additionalProperties') is TJSONObject then
      List.Add(AppendPath(Path, ['additionalProperties']));
    for Key in CompositeKeys do
    begin
      Value := Node.GetValue(Key);
      if Value is TJSONArray then
        for I := 0 to TJSONArray(Value).Count - 1 do
          if TJSONArray(Value).Items[I] is TJSONObject then
            List.Add(AppendPath(Path, [Key, IntToStr(I)]));
    end;
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function TFragmentDoc.NodeInfo(const Path: string): TFragmentNode;
var
  Node, Parent: TJSONObject;
  Required: TJSONValue;
  List: TList<string>;
  I: Integer;
begin
  Result := Default(TFragmentNode);
  Result.Path := Path;
  Node := Find(Path, Result.Role, Result.Name, Parent);
  if Node = nil then
  begin
    Result.Kind := skOther;
    Exit;
  end;
  Result.Kind := KindOf(Node);
  Result.Format := StrValue(Node, 'format');
  Result.Description := StrValue(Node, 'description');
  if Result.Kind = skReference then
    Result.Ref := RefName(Node);
  if (Result.Role = nrProperty) and (Parent <> nil) then
  begin
    Required := Parent.GetValue('required');
    if Required is TJSONArray then
      Result.Required := IsIn(Result.Name, StringItems(TJSONArray(Required)));
  end;
  List := TList<string>.Create;
  try
    for I := 0 to Node.Count - 1 do
      if not IsIn(Node.Pairs[I].JsonString.Value, StructureKeys) then
        List.Add(Node.Pairs[I].JsonString.Value);
    Result.ExtraKeys := List.ToArray;
  finally
    List.Free;
  end;
end;

function TFragmentDoc.KindText(const Path: string): string;
var
  Role: TNodeRole;
  Name: string;
  Parent, Node: TJSONObject;
begin
  Node := Find(Path, Role, Name, Parent);
  if Node = nil then
    Result := ''
  else
    Result := KindTextOf(Node);
end;

function TFragmentDoc.DisplayPath(const Path: string): string;
var
  Segs: TArray<string>;
  I: Integer;
begin
  Segs := SplitFragmentPath(Path);
  if Length(Segs) = 0 then
    Exit('');
  Result := Segs[0];
  I := 1;
  while I < Length(Segs) do
  begin
    if (Segs[I] = 'properties') and (I + 1 < Length(Segs)) then
    begin
      Result := Result + '.' + Segs[I + 1];
      Inc(I, 2);
    end
    else if Segs[I] = 'items' then
    begin
      Result := Result + '[]';
      Inc(I);
    end
    else if Segs[I] = 'additionalProperties' then
    begin
      Result := Result + '{}';
      Inc(I);
    end
    else if I + 1 < Length(Segs) then
    begin
      Result := Result + '.' + Segs[I] + '[' + Segs[I + 1] + ']';
      Inc(I, 2);
    end
    else
    begin
      Result := Result + '.' + Segs[I];
      Inc(I);
    end;
  end;
end;

function TFragmentDoc.ParentPath(const Path: string): string;
var
  Segs: TArray<string>;
  Role: TNodeRole;
  Name: string;
  Parent: TJSONObject;
  Drop: Integer;
begin
  Segs := SplitFragmentPath(Path);
  if Length(Segs) <= 1 then
    Exit('');
  if Find(Path, Role, Name, Parent) = nil then
    Exit('');
  if Role in [nrItems, nrValues] then
    Drop := 1
  else
    Drop := 2;
  Result := JoinFragmentPath(Copy(Segs, 0, Length(Segs) - Drop));
end;

{ Schemas nommes }

function TFragmentDoc.AddSchema(const Name: string; out NewPath, Msg: string): Boolean;
var
  Obj: TJSONObject;
begin
  Obj := TJSONObject.Create;
  Obj.AddPair('type', 'object');
  Obj.AddPair('properties', TJSONObject.Create);
  Result := ImportSchema(Name, Obj, NewPath, Msg);
  Obj.Free;
end;

function TFragmentDoc.ImportSchema(const Name: string; Source: TJSONValue; out NewPath, Msg: string): Boolean;
var
  S: TJSONObject;
  Clean: string;
begin
  NewPath := '';
  Msg := '';
  Clean := Trim(Name);
  if Clean = '' then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', 'A schema needs a name'));
  if not (Source is TJSONObject) then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', Format('The schema "%s" must be a JSON object', [Clean])));
  S := Schemas(True);
  if S.GetValue(Clean) <> nil then
    Exit(Fail(Msg, 'E-COLLISION', Format('The schema "%s" already exists in the fragment', [Clean])));
  S.AddPair(Clean, TJSONValue(Source.Clone));
  NewPath := JoinFragmentPath([Clean]);
  Result := True;
end;

function TFragmentDoc.DuplicateSchema(const Name, NewName: string; out NewPath, Msg: string): Boolean;
var
  S: TJSONObject;
begin
  S := Schemas(False);
  if (S = nil) or not (S.GetValue(Name) is TJSONObject) then
  begin
    NewPath := '';
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', Format('The schema "%s" does not exist', [Name])));
  end;
  Result := ImportSchema(NewName, S.GetValue(Name), NewPath, Msg);
end;

function TFragmentDoc.RenameSchema(const OldName, NewName: string; out Msg: string): Boolean;
var
  S: TJSONObject;
  Clean: string;
  I: Integer;
begin
  Msg := '';
  Clean := Trim(NewName);
  S := Schemas(False);
  if (S = nil) or (S.GetValue(OldName) = nil) then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', Format('The schema "%s" does not exist', [OldName])));
  if Clean = '' then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', 'A schema needs a name'));
  if Clean = OldName then
    Exit(True);
  if S.GetValue(Clean) <> nil then
    Exit(Fail(Msg, 'E-COLLISION', Format('The schema "%s" already exists in the fragment', [Clean])));
  for I := 0 to S.Count - 1 do
    if S.Pairs[I].JsonString.Value = OldName then
    begin
      S.Pairs[I].JsonString := TJSONString.Create(Clean);
      Break;
    end;
  ReplaceRefs(FRoot, SchemaRefPrefix + OldName, SchemaRefPrefix + Clean);
  Result := True;
end;

function TFragmentDoc.DeleteSchema(const Name: string; out Msg: string): Boolean;
var
  S: TJSONObject;
  Refs: TArray<string>;
  I: Integer;
  Where: string;
begin
  Msg := '';
  S := Schemas(False);
  if (S = nil) or (S.GetValue(Name) = nil) then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', Format('The schema "%s" does not exist', [Name])));
  if ReplaceRefs(FRoot, SchemaRefPrefix + Name, '') > 0 then
  begin
    Refs := RefsTo(Name);
    Where := '';
    for I := 0 to High(Refs) do
    begin
      if I > 0 then
        Where := Where + ', ';
      Where := Where + DisplayPath(Refs[I]);
    end;
    if Where = '' then
      Where := 'the document';
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', Format('The schema "%s" is referenced by %s: change these references first', [Name, Where])));
  end;
  RemoveKey(S, Name);
  Result := True;
end;

{ Proprietes }

function TFragmentDoc.AddProperty(const Path, Name: string; out NewPath, Msg: string): Boolean;
var
  Node: TJSONObject;
  Props: TJSONValue;
  Clean: string;
begin
  NewPath := '';
  Node := NodeOf(Path, Msg);
  if Node = nil then
    Exit(False);
  Clean := Trim(Name);
  if Clean = '' then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', 'A property needs a name'));
  if KindOf(Node) <> skObject then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', Format('"%s" is not an object: properties can only be added to an object', [DisplayPath(Path)])));
  Props := Node.GetValue('properties');
  if Props = nil then
  begin
    Props := TJSONObject.Create;
    PutKey(Node, 'properties', Props, ['type', 'format']);
  end
  else if not (Props is TJSONObject) then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', Format('"properties" of "%s" must be a JSON object', [DisplayPath(Path)])));
  if TJSONObject(Props).GetValue(Clean) <> nil then
    Exit(Fail(Msg, 'E-COLLISION', Format('The property "%s" already exists in "%s"', [Clean, DisplayPath(Path)])));
  TJSONObject(Props).AddPair(Clean, NewTyped('string'));
  NewPath := AppendPath(Path, ['properties', Clean]);
  Result := True;
end;

function TFragmentDoc.RenameProperty(const Path, NewName: string; out NewPath, Msg: string): Boolean;
var
  Node, Parent, Props: TJSONObject;
  Role: TNodeRole;
  Name, Clean: string;
  Required: TJSONValue;
  Items: TArray<string>;
  I: Integer;
begin
  NewPath := Path;
  Msg := '';
  Node := Find(Path, Role, Name, Parent);
  if (Node = nil) or (Role <> nrProperty) then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', Format('"%s" is not a property', [DisplayPath(Path)])));
  Clean := Trim(NewName);
  if Clean = '' then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', 'A property needs a name'));
  if Clean = Name then
    Exit(True);
  NewPath := AppendPath(ParentPath(Path), ['properties', Clean]); // avant le renommage : Path n'existera plus
  Props := TJSONObject(Parent.GetValue('properties'));
  if Props.GetValue(Clean) <> nil then
    Exit(Fail(Msg, 'E-COLLISION', Format('The property "%s" already exists in "%s"', [Clean, DisplayPath(ParentPath(Path))])));
  for I := 0 to Props.Count - 1 do
    if Props.Pairs[I].JsonString.Value = Name then
    begin
      Props.Pairs[I].JsonString := TJSONString.Create(Clean);
      Break;
    end;
  Required := Parent.GetValue('required');
  if Required is TJSONArray then
  begin
    Items := StringItems(TJSONArray(Required));
    for I := 0 to High(Items) do
      if Items[I] = Name then
        Items[I] := Clean;
    SetStringItems(TJSONArray(Required), Items);
  end;
  Result := True;
end;

function TFragmentDoc.RemoveProperty(const Path: string; out Msg: string): Boolean;
var
  Node, Parent: TJSONObject;
  Role: TNodeRole;
  Name: string;
  Required: TJSONValue;
  Items: TList<string>;
  Item: string;
begin
  Msg := '';
  Node := Find(Path, Role, Name, Parent);
  if (Node = nil) or (Role <> nrProperty) then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', Format('"%s" is not a property', [DisplayPath(Path)])));
  RemoveKey(TJSONObject(Parent.GetValue('properties')), Name);
  Required := Parent.GetValue('required');
  if Required is TJSONArray then
  begin
    Items := TList<string>.Create;
    try
      for Item in StringItems(TJSONArray(Required)) do
        if Item <> Name then
          Items.Add(Item);
      SetStringItems(TJSONArray(Required), Items.ToArray);
    finally
      Items.Free;
    end;
  end;
  Result := True;
end;

function TFragmentDoc.MoveProperty(const Path: string; Delta: Integer; out Msg: string): Boolean;
var
  Node, Parent, Props: TJSONObject;
  Role: TNodeRole;
  Name: string;
  Pairs: TList<TJSONPair>;
  Pair: TJSONPair;
  I, From, Target: Integer;
begin
  Msg := '';
  Node := Find(Path, Role, Name, Parent);
  if (Node = nil) or (Role <> nrProperty) then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', Format('"%s" is not a property', [DisplayPath(Path)])));
  Props := TJSONObject(Parent.GetValue('properties'));
  From := -1;
  for I := 0 to Props.Count - 1 do
    if Props.Pairs[I].JsonString.Value = Name then
      From := I;
  Target := From + Delta;
  if (From < 0) or (Target < 0) or (Target >= Props.Count) then
    Exit(False); // deja en tete ou en fin : rien a faire, sans message
  Pairs := DetachAll(Props);
  try
    Pairs.Move(From, Target);
    for Pair in Pairs do
      Props.AddPair(Pair);
  finally
    Pairs.Free;
  end;
  Result := True;
end;

function TFragmentDoc.RenameNode(const Path, NewName: string; out NewPath, Msg: string): Boolean;
var
  Info: TFragmentNode;
begin
  Info := NodeInfo(Path);
  case Info.Role of
    nrSchema:
      begin
        Result := RenameSchema(Info.Name, NewName, Msg);
        if Result then
          NewPath := JoinFragmentPath([Trim(NewName)])
        else
          NewPath := Path;
      end;
    nrProperty:
      Result := RenameProperty(Path, NewName, NewPath, Msg);
  else
    NewPath := Path;
    Result := Fail(Msg, 'E-PARAM-ILLISIBLE', Format('"%s" has no name of its own', [DisplayPath(Path)]));
  end;
end;

function TFragmentDoc.DeleteNode(const Path: string; out Msg: string): Boolean;
var
  Info: TFragmentNode;
begin
  if not Exists(Path) then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', Format('No schema at "%s"', [DisplayPath(Path)])));
  Info := NodeInfo(Path);
  case Info.Role of
    nrSchema: Result := DeleteSchema(Info.Name, Msg);
    nrProperty: Result := RemoveProperty(Path, Msg);
  else
    Result := Fail(Msg, 'E-PARAM-ILLISIBLE',
      Format('"%s" cannot be removed: change the type of the schema that contains it', [DisplayPath(Path)]));
  end;
end;

{ Valeurs d'un noeud }

function TFragmentDoc.SetKind(const Path: string; Kind: TSchemaKind; const Ref: string; out Msg: string): Boolean;
var
  Node: TJSONObject;
  Old: TSchemaKind;
  Added, Kept: TList<TJSONPair>;
  Pairs: TList<TJSONPair>;
  Pair: TJSONPair;
  Inserted: Boolean;
begin
  Node := NodeOf(Path, Msg);
  if Node = nil then
    Exit(False);
  if Kind = skOther then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', 'Use the advanced JSON to write a composition (allOf, oneOf, anyOf)'));
  Old := KindOf(Node);
  if Kind = skReference then
  begin
    if Trim(Ref) = '' then
      Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', 'Choose the referenced schema'));
    if Old = skReference then
      Exit(SetRef(Path, Ref, Msg));
  end
  else if Kind = Old then
    Exit(True);

  Added := TList<TJSONPair>.Create;
  Kept := TList<TJSONPair>.Create;
  try
    case Kind of
      skString, skInteger, skNumber, skBoolean:
        Added.Add(TJSONPair.Create('type', SchemaKindName(Kind)));
      skObject:
        begin
          Added.Add(TJSONPair.Create('type', 'object'));
          Added.Add(TJSONPair.Create('properties', TJSONObject.Create));
        end;
      skArray:
        begin
          Added.Add(TJSONPair.Create('type', 'array'));
          Added.Add(TJSONPair.Create('items', NewTyped('string')));
        end;
      skDictionary:
        begin
          Added.Add(TJSONPair.Create('type', 'object'));
          Added.Add(TJSONPair.Create('additionalProperties', NewTyped('string')));
        end;
      skReference:
        Added.Add(TJSONPair.Create('$ref', SchemaRefPrefix + Trim(Ref)));
    end;
    // les nouvelles cles prennent la place de la premiere cle de structure retiree (en tete s'il n'y en a pas)
    Pairs := DetachAll(Node);
    try
      Inserted := False;
      for Pair in Pairs do
        if IsIn(Pair.JsonString.Value, StructureKeys) and (Pair.JsonString.Value <> 'description') then
        begin
          if not Inserted then
          begin
            Kept.AddRange(Added);
            Inserted := True;
          end;
          Pair.Free;
        end
        else
          Kept.Add(Pair);
      if not Inserted then
        Kept.InsertRange(0, Added);
      Added.Clear;
      for Pair in Kept do
        Node.AddPair(Pair);
      Kept.Clear;
    finally
      Pairs.Free;
    end;
  finally
    for Pair in Added do
      Pair.Free;
    Added.Free;
    Kept.Free;
  end;
  Result := True;
end;

function TFragmentDoc.SetFormat(const Path, Value: string; out Msg: string): Boolean;
var
  Node: TJSONObject;
begin
  Node := NodeOf(Path, Msg);
  if Node = nil then
    Exit(False);
  if Trim(Value) = '' then
    RemoveKey(Node, 'format')
  else if KindOf(Node) in [skString, skInteger, skNumber] then
    PutKey(Node, 'format', TJSONString.Create(Trim(Value)), ['type'])
  else
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', 'A format applies to a string, an integer or a number only'));
  Result := True;
end;

function TFragmentDoc.SetDescription(const Path, Value: string; out Msg: string): Boolean;
var
  Node: TJSONObject;
begin
  Node := NodeOf(Path, Msg);
  if Node = nil then
    Exit(False);
  if Value = '' then
    RemoveKey(Node, 'description')
  else
    PutKey(Node, 'description', TJSONString.Create(Value), ['$ref', 'type', 'format']);
  Result := True;
end;

function TFragmentDoc.SetRequired(const Path: string; Value: Boolean; out Msg: string): Boolean;
var
  Node, Parent: TJSONObject;
  Role: TNodeRole;
  Name: string;
  Required: TJSONValue;
  Items: TList<string>;
  Item: string;
begin
  Msg := '';
  Node := Find(Path, Role, Name, Parent);
  if (Node = nil) or (Role <> nrProperty) then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', Format('"%s" is not a property', [DisplayPath(Path)])));
  Required := Parent.GetValue('required');
  if (Required <> nil) and not (Required is TJSONArray) then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', Format('"required" of "%s" must be an array', [DisplayPath(ParentPath(Path))])));
  if Value then
  begin
    if Required = nil then
    begin
      Required := TJSONArray.Create;
      PutKey(Parent, 'required', Required, ['properties']);
    end;
    if not IsIn(Name, StringItems(TJSONArray(Required))) then
      TJSONArray(Required).Add(Name);
  end
  else if Required <> nil then
  begin
    // la liste vide est gardee : en mode enrich, "required": [] retire les obligations du document
    Items := TList<string>.Create;
    try
      for Item in StringItems(TJSONArray(Required)) do
        if Item <> Name then
          Items.Add(Item);
      SetStringItems(TJSONArray(Required), Items.ToArray);
    finally
      Items.Free;
    end;
  end;
  Result := True;
end;

function TFragmentDoc.SetRef(const Path, SchemaName: string; out Msg: string): Boolean;
var
  Node: TJSONObject;
begin
  Node := NodeOf(Path, Msg);
  if Node = nil then
    Exit(False);
  if Trim(SchemaName) = '' then
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', 'Choose the referenced schema'));
  if KindOf(Node) <> skReference then
    Exit(SetKind(Path, skReference, SchemaName, Msg));
  PutKey(Node, '$ref', TJSONString.Create(SchemaRefPrefix + Trim(SchemaName)), []);
  Result := True;
end;

function TFragmentDoc.NodeJson(const Path: string): string;
var
  Node: TJSONObject;
  Msg: string;
begin
  Node := NodeOf(Path, Msg);
  if Node = nil then
    Result := ''
  else
    Result := FormatJson(Node);
end;

function TFragmentDoc.SetNodeJson(const Path, Text: string; out Msg: string): Boolean;
var
  Node: TJSONObject;
  Value: TJSONValue;
  Old: TList<TJSONPair>;
  Pair: TJSONPair;
begin
  Node := NodeOf(Path, Msg);
  if Node = nil then
    Exit(False);
  try
    Value := TJSONObject.ParseJSONValue(Text, True, True);
  except
    on E: Exception do
      Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', 'The text is not valid JSON: ' + E.Message));
  end;
  if not (Value is TJSONObject) then
  begin
    Value.Free;
    Exit(Fail(Msg, 'E-PARAM-ILLISIBLE', 'A schema must be a JSON object'));
  end;
  Old := DetachAll(Node);
  try
    for Pair in Old do
      Pair.Free;
  finally
    Old.Free;
  end;
  while TJSONObject(Value).Count > 0 do
    Node.AddPair(TJSONObject(Value).RemovePair(TJSONObject(Value).Pairs[0].JsonString.Value));
  Value.Free;
  Result := True;
end;

{ References }

procedure TFragmentDoc.CollectNodes(const Path: string; var Count: Integer; var Into: TArray<string>);
var
  Child: string;
begin
  if Count >= Length(Into) then
    SetLength(Into, Count * 2 + 16);
  Into[Count] := Path;
  Inc(Count);
  for Child in Children(Path) do
    CollectNodes(Child, Count, Into);
end;

function TFragmentDoc.RefsTo(const Name: string): TArray<string>;
var
  All: TArray<string>;
  Count, I: Integer;
  Schema: string;
  List: TList<string>;
  Info: TFragmentNode;
begin
  Count := 0;
  All := nil;
  for Schema in Children('') do
    CollectNodes(Schema, Count, All);
  List := TList<string>.Create;
  try
    for I := 0 to Count - 1 do
    begin
      Info := NodeInfo(All[I]);
      if (Info.Kind = skReference) and (Info.Ref = Name) then
        List.Add(All[I]);
    end;
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function TFragmentDoc.CheckRefs(const DocumentNames: TArray<string>; DocumentKnown: Boolean;
  const Others: TArray<TNameOwner>): TArray<TLogMessage>;
var
  All, Own: TArray<string>;
  Count, I: Integer;
  Schema, RawRef: string;
  Info: TFragmentNode;
  Messages: TList<TLogMessage>;
  Msg: TLogMessage;
  Other: TNameOwner;
  Node, Parent: TJSONObject;
begin
  Own := SchemaNames;
  Count := 0;
  All := nil;
  for Schema in Children('') do
    CollectNodes(Schema, Count, All);
  Messages := TList<TLogMessage>.Create;
  try
    for I := 0 to Count - 1 do
    begin
      Info := NodeInfo(All[I]);
      if Info.Kind <> skReference then
        Continue;
      Node := Find(All[I], Info.Role, Info.Name, Parent);
      RawRef := StrValue(Node, '$ref');
      if not RawRef.StartsWith(SchemaRefPrefix) then
      begin
        Msg := MakeLogMessage(llWarning, Format('Only references "%s<name>" are read: "%s"', [SchemaRefPrefix, RawRef]));
        Msg.JsonPath := DisplayPath(All[I]);
        Messages.Add(Msg);
      end
      else if not IsIn(Info.Ref, Own) and DocumentKnown and not IsIn(Info.Ref, DocumentNames) then
      begin
        Msg := MakeLogMessage(llError, Format('The schema "%s" is in neither the fragment nor the swagger', [Info.Ref]));
        Msg.Code := 'E-REPONSE-INTROUVABLE';
        Msg.JsonPath := DisplayPath(All[I]);
        Messages.Add(Msg);
      end;
    end;
    for Other in Others do
      if IsIn(Other.Name, Own) then
      begin
        Msg := MakeLogMessage(llError, Format('The schema "%s" is also in the fragment "%s"', [Other.Name, Other.Owner]));
        Msg.Code := 'E-COLLISION';
        Msg.JsonPath := Other.Name;
        Messages.Add(Msg);
      end;
    Result := Messages.ToArray;
  finally
    Messages.Free;
  end;
end;

end.
