unit OpenApiGen.Responses;

(* Adaptation des reponses d'un swagger OpenAPI 3.x par un fragment (decisions D39 a D44, jalon M6).

  Le fragment est un document au format du swagger (champ "openapi", components.schemas). Le moteur
  l'applique en memoire, sur le JSON du document, avant l'elagage et l'analyse : le reste de la chaine ne
  change pas.

  - replace : la reponse 2xx de l'endpoint pointe sur le schema du fragment (copie dans le document avec
    ses dependances ; aucun schema du document n'est modifie en place).
  - enrich : copie propre a l'endpoint (nommee comme response.schema) du schema courant de la reponse,
    fusionnee en profondeur avec celui du fragment : une propriete de meme nom est remplacee (recursion si
    les deux sont des objets), une propriete absente du fragment est conservee, un conflit de type est une
    erreur (E-REPONSE-CONFLIT), required est l'union des deux (un required vide explicite le retire),
    additionalProperties booleen est ignore, un dictionnaire enrichi de proprietes fixes est une erreur.
  - schemaReplacements : noms de schemas du document remplaces, pour toute la cible, par le schema de meme
    nom du fragment. Sans cette liste, un schema du fragment de meme nom et de structure differente est une
    collision (E-COLLISION). Structure = ensemble (nom, type) des proprietes a plat.

  Limite connue : W-REPONSE-DERIVE compare les proprietes de premier niveau des deux schemas. *)

interface

uses
  System.SysUtils, System.JSON;

type
  TResponseMode = (rmReplace, rmEnrich);

  TResponseAdaptation = record
    /// <summary>Cle d'endpoint normalisee (D13).</summary>
    Key: string;
    /// <summary>Nom du schema dans le fragment (et nom de la copie dans le document).</summary>
    Schema: string;
    Mode: TResponseMode;
  end;

  TFragmentSource = record
    /// <summary>Nom du fichier, pour les messages.</summary>
    Name: string;
    Content: string;
  end;

  TAdaptation = record
    Fragments: TArray<TFragmentSource>;
    Responses: TArray<TResponseAdaptation>;
    SchemaReplacements: TArray<string>;
    function Active: Boolean;
  end;

/// <summary>Applique l'adaptation au document (modifie Root). Leve EGeneratorError : E-PARAM-ILLISIBLE
/// (document ou fragment illisible), E-REPONSE-INTROUVABLE, E-REPONSE-CONFLIT, E-COLLISION,
/// E-MAPPING-INUTILE. Emet W-REPONSE-DERIVE et W-FRAGMENT-ORPHELIN sur le logger courant.</summary>
procedure ApplyAdaptation(Root: TJSONObject; const Adaptation: TAdaptation);

/// <summary>Structure d'un schema (D12) : ensemble (nom, type) des proprietes a plat, sans required ni
/// nullabilite ; les $ref sont resolus dans Root. Sert a comparer deux schemas (amorcage, M6c).</summary>
function SchemaStructure(Root: TJSONObject; Schema: TJSONValue): string;

/// <summary>Schema de la premiere reponse 2xx JSON d'une operation (nil si aucun).</summary>
function ResponseSchemaOf(Root, Operation: TJSONObject): TJSONValue;

/// <summary>Nom du schema cible d'un $ref "#/components/schemas/X" ('' si ce n'est pas un tel $ref).</summary>
function SchemaRefName(Value: TJSONValue): string;

implementation

uses
  System.Classes, System.StrUtils, System.Generics.Collections,
  OpenApiGen.Logging,
  OpenApiGen.EndpointKeys;

const
  SchemaRefPrefix = '#/components/schemas/';

function TAdaptation.Active: Boolean;
begin
  Result := (Length(Fragments) > 0) or (Length(Responses) > 0) or (Length(SchemaReplacements) > 0);
end;

type
  TAdapter = class
  public
    FRoot: TJSONObject;
    FSchemas: TJSONObject;
    FFragSchemas: TDictionary<string, TJSONObject>;
    FFragOwner: TDictionary<string, string>;
    FFragmentDocs: TObjectList<TJSONObject>;
    FFragmentNames: TList<string>;
    FReplacements: TDictionary<string, Boolean>;
    FCopied: TDictionary<string, Boolean>;
    FCurrentKey: string;
    procedure LoadFragments(const Fragments: TArray<TFragmentSource>);
    function RootSchema(const Name: string): TJSONObject;
    function SchemaOf(Value: TJSONValue; InFragment: Boolean): TJSONObject;
    function Structure(Schema: TJSONObject; InFragment: Boolean): string;
    procedure FlatProperties(Schema: TJSONObject; InFragment: Boolean; Props: TStringList; Depth: Integer);
    procedure CollectRefs(Node: TJSONValue; Refs: TList<string>);
    procedure EnsureSchema(const Name, FromPath: string);
    procedure WalkRefs(Node: TJSONValue; const FromPath: string);
    procedure PutRootSchema(const Name: string; Value: TJSONObject);
    function FindOperation(const Key: string): TJSONObject;
    function FindResponseMedia(Operation: TJSONObject): TJSONObject;
    function AddResponseMedia(Operation: TJSONObject): TJSONObject;
    procedure SetResponseRef(Media: TJSONObject; const Name: string);
    procedure MergeInto(Target, Frag: TJSONObject; const Path: string);
    function Enrich(Base, Frag: TJSONObject; const Path: string): TJSONObject;
    procedure Fail(const Code, Text, Path: string);
    procedure Warn(const Code, Text, Key: string);
    procedure ApplyReplacements(const Names: TArray<string>);
    procedure ApplyResponse(const Item: TResponseAdaptation);
    procedure WarnOrphans;
  public
    constructor Create(ARoot: TJSONObject);
    destructor Destroy; override;
    procedure Apply(const Adaptation: TAdaptation);
  end;

function IsNumberValue(Value: TJSONValue): Boolean;
begin
  Result := Value is TJSONNumber;
end;

function StrOf(Obj: TJSONObject; const Name: string): string;
var
  Value: TJSONValue;
begin
  Result := '';
  if Obj = nil then
    Exit;
  Value := Obj.GetValue(Name);
  if (Value is TJSONString) and not IsNumberValue(Value) then
    Result := TJSONString(Value).Value;
end;

function RefName(Value: TJSONValue): string;
var
  Ref: string;
begin
  Result := '';
  if Value is TJSONObject then
  begin
    Ref := StrOf(TJSONObject(Value), '$ref');
    if Ref.StartsWith(SchemaRefPrefix) then
      Result := Ref.Substring(Length(SchemaRefPrefix));
  end;
end;

function Clone(Value: TJSONValue): TJSONValue;
begin
  Result := TJSONValue(Value.Clone);
end;

procedure SetMember(Obj: TJSONObject; const Name: string; Value: TJSONValue);
var
  I: Integer;
begin
  for I := 0 to Obj.Count - 1 do
    if Obj.Pairs[I].JsonString.Value = Name then
    begin
      Obj.Pairs[I].JsonValue := Value;
      Exit;
    end;
  Obj.AddPair(Name, Value);
end;

{ TAdapter }

constructor TAdapter.Create(ARoot: TJSONObject);
var
  Components: TJSONValue;
begin
  inherited Create;
  FRoot := ARoot;
  FFragSchemas := TDictionary<string, TJSONObject>.Create;
  FFragOwner := TDictionary<string, string>.Create;
  FFragmentDocs := TObjectList<TJSONObject>.Create(True);
  FFragmentNames := TList<string>.Create;
  FReplacements := TDictionary<string, Boolean>.Create;
  FCopied := TDictionary<string, Boolean>.Create;

  Components := FRoot.GetValue('components');
  if not (Components is TJSONObject) then
  begin
    Components := TJSONObject.Create;
    FRoot.AddPair('components', Components);
  end;
  FSchemas := TJSONObject(Components).GetValue('schemas') as TJSONObject;
  if FSchemas = nil then
  begin
    FSchemas := TJSONObject.Create;
    TJSONObject(Components).AddPair('schemas', FSchemas);
  end;
end;

destructor TAdapter.Destroy;
begin
  FCopied.Free;
  FReplacements.Free;
  FFragmentNames.Free;
  FFragmentDocs.Free;
  FFragOwner.Free;
  FFragSchemas.Free;
  inherited;
end;

procedure TAdapter.Fail(const Code, Text, Path: string);
begin
  raise EGeneratorError.Create(Code, Text, FCurrentKey, Path);
end;

procedure TAdapter.Warn(const Code, Text, Key: string);
var
  Msg: TLogMessage;
begin
  Msg := MakeLogMessage(llWarning, Text);
  Msg.Code := Code;
  Msg.EndpointKey := Key;
  GetLogger.Log(Msg);
end;

procedure TAdapter.LoadFragments(const Fragments: TArray<TFragmentSource>);
var
  Fragment: TFragmentSource;
  Doc: TJSONValue;
  Schemas: TJSONValue;
  I: Integer;
  Name, Owner: string;
begin
  for Fragment in Fragments do
  begin
    try
      Doc := TJSONObject.ParseJSONValue(Fragment.Content.TrimLeft([#$FEFF]), True, True);
    except
      on E: Exception do
        raise EGeneratorError.Create('E-PARAM-ILLISIBLE',
          Format('The fragment "%s" is not valid JSON: %s', [Fragment.Name, E.Message]));
    end;
    if not (Doc is TJSONObject) then
    begin
      Doc.Free;
      raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('The fragment "%s" must contain a JSON object', [Fragment.Name]));
    end;
    FFragmentDocs.Add(TJSONObject(Doc));
    FFragmentNames.Add(Fragment.Name);
    if StrOf(TJSONObject(Doc), 'openapi') = '' then
      raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('The fragment "%s" has no "openapi" field', [Fragment.Name]));

    Schemas := nil;
    if TJSONObject(Doc).GetValue('components') is TJSONObject then
      Schemas := TJSONObject(TJSONObject(Doc).GetValue('components')).GetValue('schemas');
    if Schemas is TJSONObject then
      for I := 0 to TJSONObject(Schemas).Count - 1 do
      begin
        Name := TJSONObject(Schemas).Pairs[I].JsonString.Value;
        if not (TJSONObject(Schemas).Pairs[I].JsonValue is TJSONObject) then
          Continue;
        if FFragOwner.TryGetValue(Name, Owner) then
          raise EGeneratorError.Create('E-COLLISION',
            Format('The schema "%s" is in the fragments "%s" and "%s"', [Name, Owner, Fragment.Name]), '',
            'components.schemas.' + Name);
        FFragSchemas.Add(Name, TJSONObject(TJSONObject(Schemas).Pairs[I].JsonValue));
        FFragOwner.Add(Name, Fragment.Name);
      end;
  end;
end;

function TAdapter.RootSchema(const Name: string): TJSONObject;
var
  Value: TJSONValue;
begin
  Value := FSchemas.GetValue(Name);
  if Value is TJSONObject then
    Result := TJSONObject(Value)
  else
    Result := nil;
end;

// Suit les $ref (au plus quelques niveaux : un cycle de $ref ne boucle pas). InFragment : les noms se
// resolvent d'abord dans le fragment, puis dans le document.
function TAdapter.SchemaOf(Value: TJSONValue; InFragment: Boolean): TJSONObject;
var
  Name: string;
  Guard: Integer;
  Next: TJSONObject;
begin
  Result := nil;
  Guard := 0;
  while (Value is TJSONObject) and (Guard < 16) do
  begin
    Name := RefName(Value);
    if Name = '' then
      Exit(TJSONObject(Value));
    Next := nil;
    if InFragment and FFragSchemas.TryGetValue(Name, Next) then
      Value := Next
    else
    begin
      Next := RootSchema(Name);
      if Next = nil then
        Exit(nil);
      Value := Next;
      InFragment := False;
    end;
    Inc(Guard);
  end;
end;

procedure TAdapter.FlatProperties(Schema: TJSONObject; InFragment: Boolean; Props: TStringList; Depth: Integer);
var
  Properties, AllOf: TJSONValue;
  I: Integer;
  Prop: TJSONValue;
  Resolved, Items: TJSONObject;
  TypeText: string;
begin
  if (Schema = nil) or (Depth > 8) then
    Exit;
  Properties := Schema.GetValue('properties');
  if Properties is TJSONObject then
    for I := 0 to TJSONObject(Properties).Count - 1 do
    begin
      Prop := TJSONObject(Properties).Pairs[I].JsonValue;
      TypeText := '';
      if Prop is TJSONObject then
      begin
        // le nom du schema vise fait partie du type : un fragment dont les $ref visent d'autres schemas que ceux du
        // document n'a pas la meme structure (sinon il serait dedoublonne et ses $ref perdus sans message)
        if RefName(Prop) <> '' then
          TypeText := '$ref:' + RefName(Prop)
        else
        begin
          TypeText := StrOf(TJSONObject(Prop), 'type');
          if TypeText = '' then
            TypeText := 'object';
          if TypeText = 'array' then
          begin
            Items := nil;
            if TJSONObject(Prop).GetValue('items') is TJSONObject then
              Items := TJSONObject(TJSONObject(Prop).GetValue('items'));
            if RefName(Items) <> '' then
              TypeText := 'array<$ref:' + RefName(Items) + '>'
            else if Items <> nil then
              TypeText := 'array<' + StrOf(Items, 'type') + '>';
          end;
        end;
      end;
      Props.Values[TJSONObject(Properties).Pairs[I].JsonString.Value] := TypeText;
    end;
  AllOf := Schema.GetValue('allOf');
  if AllOf is TJSONArray then
    for I := 0 to TJSONArray(AllOf).Count - 1 do
    begin
      Resolved := SchemaOf(TJSONArray(AllOf).Items[I], InFragment);
      FlatProperties(Resolved, InFragment, Props, Depth + 1);
    end;
end;

// Structure d'un schema (D12) : ensemble (nom, type) des proprietes a plat, sans required ni nullabilite
function TAdapter.Structure(Schema: TJSONObject; InFragment: Boolean): string;
var
  Props: TStringList;
  I: Integer;
  Builder: TStringBuilder;
begin
  Props := TStringList.Create;
  Builder := TStringBuilder.Create;
  try
    FlatProperties(SchemaOf(Schema, InFragment), InFragment, Props, 0);
    Props.Sort;
    for I := 0 to Props.Count - 1 do
      Builder.Append(Props.Names[I]).Append(':').Append(Props.ValueFromIndex[I]).Append(';');
    Result := Builder.ToString;
  finally
    Builder.Free;
    Props.Free;
  end;
end;

procedure TAdapter.CollectRefs(Node: TJSONValue; Refs: TList<string>);
var
  I: Integer;
  Name: string;
begin
  if Node is TJSONObject then
  begin
    for I := 0 to TJSONObject(Node).Count - 1 do
      if TJSONObject(Node).Pairs[I].JsonString.Value = '$ref' then
      begin
        Name := RefName(Node);
        if (Name <> '') and (not Refs.Contains(Name)) then
          Refs.Add(Name);
      end
      else
        CollectRefs(TJSONObject(Node).Pairs[I].JsonValue, Refs);
  end
  else if Node is TJSONArray then
    for I := 0 to TJSONArray(Node).Count - 1 do
      CollectRefs(TJSONArray(Node).Items[I], Refs);
end;

procedure TAdapter.WalkRefs(Node: TJSONValue; const FromPath: string);
var
  Refs: TList<string>;
  Name: string;
begin
  Refs := TList<string>.Create;
  try
    CollectRefs(Node, Refs);
    for Name in Refs do
      EnsureSchema(Name, FromPath);
  finally
    Refs.Free;
  end;
end;

procedure TAdapter.PutRootSchema(const Name: string; Value: TJSONObject);
begin
  SetMember(FSchemas, Name, Value);
end;

// Le schema Name du fragment est present dans le document (copie avec ses dependances)
procedure TAdapter.EnsureSchema(const Name, FromPath: string);
var
  Frag, Existing, Copy: TJSONObject;
begin
  if FCopied.ContainsKey(Name) then
    Exit;
  if not FFragSchemas.TryGetValue(Name, Frag) then
  begin
    // Pas dans le fragment : doit deja etre dans le document
    if RootSchema(Name) = nil then
      Fail('E-REPONSE-INTROUVABLE', Format('The schema "%s" (referenced from %s) is in neither the fragment nor the document', [Name, FromPath]), FromPath);
    Exit;
  end;
  Existing := RootSchema(Name);
  if Existing <> nil then
  begin
    if Structure(Existing, False) = Structure(Frag, True) then
    begin
      // meme nom, meme structure : dedoublonne, le schema du document est conserve
      FCopied.Add(Name, True);
      Exit;
    end;
    Fail('E-COLLISION',
      Format('The schema "%s" of the fragment "%s" has the same name as a schema of the document but a different structure; list it in "schemaReplacements" to replace it',
        [Name, FFragOwner[Name]]), 'components.schemas.' + Name);
  end;
  Copy := TJSONObject(Clone(Frag));
  PutRootSchema(Name, Copy);
  FCopied.Add(Name, True);
  WalkRefs(Copy, 'components.schemas.' + Name);
end;

procedure TAdapter.ApplyReplacements(const Names: TArray<string>);
var
  Name: string;
  Frag, Copy: TJSONObject;
begin
  for Name in Names do
    FReplacements.AddOrSetValue(Name, True);
  for Name in Names do
  begin
    if not FFragSchemas.TryGetValue(Name, Frag) then
      Fail('E-REPONSE-INTROUVABLE', Format('schemaReplacements: the schema "%s" is not in the fragments', [Name]), 'schemaReplacements');
    if RootSchema(Name) = nil then
      Fail('E-MAPPING-INUTILE', Format('schemaReplacements: the schema "%s" is not in the document, the entry is useless', [Name]), 'schemaReplacements');
    Copy := TJSONObject(Clone(Frag));
    PutRootSchema(Name, Copy);
    FCopied.AddOrSetValue(Name, True);
  end;
  // dependances apres coup : un schema remplace peut en citer un autre de la liste
  for Name in Names do
    WalkRefs(RootSchema(Name), 'components.schemas.' + Name);
end;

function TAdapter.FindOperation(const Key: string): TJSONObject;
var
  Paths: TJSONValue;
  Item: TJSONObject;
  I, J: Integer;
begin
  Result := nil;
  Paths := FRoot.GetValue('paths');
  if not (Paths is TJSONObject) then
    Exit;
  for I := 0 to TJSONObject(Paths).Count - 1 do
    if TJSONObject(Paths).Pairs[I].JsonValue is TJSONObject then
    begin
      Item := TJSONObject(TJSONObject(Paths).Pairs[I].JsonValue);
      for J := 0 to Item.Count - 1 do
        if (Item.Pairs[J].JsonValue is TJSONObject) and
          (EndpointKey(Item.Pairs[J].JsonString.Value, TJSONObject(Paths).Pairs[I].JsonString.Value) = Key) then
          Exit(TJSONObject(Item.Pairs[J].JsonValue));
    end;
end;

// Objet "media type" JSON de la premiere reponse 2xx qui en a un
function TAdapter.FindResponseMedia(Operation: TJSONObject): TJSONObject;
var
  Responses, Content, Response: TJSONValue;
  I, J: Integer;
  Code, Ref: string;
  Components, Table: TJSONValue;
begin
  Result := nil;
  Responses := Operation.GetValue('responses');
  if not (Responses is TJSONObject) then
    Exit;
  for I := 0 to TJSONObject(Responses).Count - 1 do
  begin
    Code := TJSONObject(Responses).Pairs[I].JsonString.Value;
    if not Code.StartsWith('2') then
      Continue;
    Response := TJSONObject(Responses).Pairs[I].JsonValue;
    Ref := StrOf(TJSONObject(Response), '$ref');
    if Ref.StartsWith('#/components/responses/') then
    begin
      Components := FRoot.GetValue('components');
      Table := nil;
      if Components is TJSONObject then
        Table := TJSONObject(Components).GetValue('responses');
      if Table is TJSONObject then
        Response := TJSONObject(Table).GetValue(Ref.Substring(Length('#/components/responses/')));
    end;
    if not (Response is TJSONObject) then
      Continue;
    Content := TJSONObject(Response).GetValue('content');
    if not (Content is TJSONObject) then
      Continue;
    for J := 0 to TJSONObject(Content).Count - 1 do
      if (Pos('json', LowerCase(TJSONObject(Content).Pairs[J].JsonString.Value)) > 0) and
        (TJSONObject(Content).Pairs[J].JsonValue is TJSONObject) then
        Exit(TJSONObject(TJSONObject(Content).Pairs[J].JsonValue));
  end;
end;

// replace sur une reponse 2xx decrite sans corps JSON (seulement "description") : la premiere reponse 2xx ecrite
// dans l'operation (pas une reponse partagee de components.responses) recoit un corps application/json, que
// SetResponseRef fait ensuite pointer sur le schema du fragment. nil si l'operation n'a aucune reponse 2xx propre.
function TAdapter.AddResponseMedia(Operation: TJSONObject): TJSONObject;
var
  Responses: TJSONValue;
  Response: TJSONObject;
  Content: TJSONObject;
  I: Integer;
begin
  Result := nil;
  Responses := Operation.GetValue('responses');
  if not (Responses is TJSONObject) then
    Exit;
  for I := 0 to TJSONObject(Responses).Count - 1 do
  begin
    if not TJSONObject(Responses).Pairs[I].JsonString.Value.StartsWith('2') then
      Continue;
    if not (TJSONObject(Responses).Pairs[I].JsonValue is TJSONObject) then
      Continue;
    Response := TJSONObject(TJSONObject(Responses).Pairs[I].JsonValue);
    if StrOf(Response, '$ref') <> '' then
      Continue;
    if Response.GetValue('content') is TJSONObject then
      Content := TJSONObject(Response.GetValue('content'))
    else
    begin
      Content := TJSONObject.Create;
      SetMember(Response, 'content', Content);
    end;
    Result := TJSONObject.Create;
    SetMember(Content, 'application/json', Result);
    Exit;
  end;
end;

procedure TAdapter.SetResponseRef(Media: TJSONObject; const Name: string);
var
  Ref: TJSONObject;
begin
  Ref := TJSONObject.Create;
  Ref.AddPair('$ref', SchemaRefPrefix + Name);
  SetMember(Media, 'schema', Ref);
end;

function SchemaKind(Schema: TJSONObject): string;
begin
  Result := StrOf(Schema, 'type');
  if Result = '' then
    if Schema.GetValue('properties') is TJSONObject then
      Result := 'object'
    else if Schema.GetValue('items') <> nil then
      Result := 'array';
end;

function IsDictionary(Schema: TJSONObject): Boolean;
begin
  Result := Schema.GetValue('additionalProperties') is TJSONObject;
end;

function RequiredList(Schema: TJSONObject): TJSONArray;
begin
  if Schema.GetValue('required') is TJSONArray then
    Result := TJSONArray(Schema.GetValue('required'))
  else
    Result := nil;
end;

// Fusion en profondeur (D43). Base et Frag sont resolus ; le resultat est un nouvel objet.
procedure TAdapter.MergeInto(Target, Frag: TJSONObject; const Path: string);
var
  BaseProps, FragProps, ResultProps: TJSONObject;
  I, J: Integer;
  Name, BaseKind, FragKind: string;
  BaseProp, FragProp: TJSONObject;
  BaseResolved, FragResolved: TJSONObject;
  Req, FragReq: TJSONArray;
  Known: TList<string>;
  Merged: TJSONArray;
begin
  // additionalProperties booleen : ignore avant la fusion
  if Target.GetValue('additionalProperties') is TJSONBool then
    Target.RemovePair('additionalProperties').Free;

  if IsDictionary(Target) and (Frag.GetValue('properties') is TJSONObject) then
    Fail('E-REPONSE-CONFLIT', Format('Cannot enrich the dictionary at %s with fixed properties', [Path]), Path);

  if not (Frag.GetValue('properties') is TJSONObject) then
    Exit;
  FragProps := TJSONObject(Frag.GetValue('properties'));

  if not (Target.GetValue('properties') is TJSONObject) then
  begin
    if IsDictionary(Target) then
      Fail('E-REPONSE-CONFLIT', Format('Cannot enrich the dictionary at %s with fixed properties', [Path]), Path);
    Target.AddPair('properties', TJSONObject.Create);
  end;
  ResultProps := TJSONObject(Target.GetValue('properties'));
  BaseProps := ResultProps;

  for I := 0 to FragProps.Count - 1 do
  begin
    Name := FragProps.Pairs[I].JsonString.Value;
    FragProp := nil;
    if FragProps.Pairs[I].JsonValue is TJSONObject then
      FragProp := TJSONObject(FragProps.Pairs[I].JsonValue);
    if FragProp = nil then
      Continue;
    BaseProp := nil;
    if BaseProps.GetValue(Name) is TJSONObject then
      BaseProp := TJSONObject(BaseProps.GetValue(Name));

    if BaseProp = nil then
    begin
      SetMember(ResultProps, Name, Clone(FragProp));
      Continue;
    end;

    BaseResolved := SchemaOf(BaseProp, False);
    FragResolved := SchemaOf(FragProp, True);
    if (BaseResolved <> nil) and (FragResolved <> nil) then
    begin
      BaseKind := SchemaKind(BaseResolved);
      FragKind := SchemaKind(FragResolved);
      if (BaseKind <> '') and (FragKind <> '') and (BaseKind <> FragKind) and
        not (((BaseKind = 'integer') and (FragKind = 'number')) or ((BaseKind = 'number') and (FragKind = 'integer'))) then
        Fail('E-REPONSE-CONFLIT',
          Format('Type conflict on "%s": the document has "%s", the fragment has "%s"', [Path + '.' + Name, BaseKind, FragKind]),
          Path + '.' + Name);
      if (BaseKind = 'object') and (FragKind = 'object') and
        (BaseResolved.GetValue('properties') is TJSONObject) and (FragResolved.GetValue('properties') is TJSONObject) then
      begin
        SetMember(ResultProps, Name, Enrich(BaseResolved, FragResolved, Path + '.' + Name));
        Continue;
      end;
    end;
    // meme type (ou non comparable) : la propriete du fragment remplace
    SetMember(ResultProps, Name, Clone(FragProp));
  end;

  // required : union, sauf required vide explicite dans le fragment (le retire)
  FragReq := RequiredList(Frag);
  if (FragReq <> nil) and (FragReq.Count = 0) then
    Target.RemovePair('required').Free
  else if FragReq <> nil then
  begin
    Req := RequiredList(Target);
    Known := TList<string>.Create;
    try
      if Req <> nil then
        for J := 0 to Req.Count - 1 do
          Known.Add(TJSONString(Req.Items[J]).Value);
      Merged := TJSONArray.Create;
      for J := 0 to Known.Count - 1 do
        Merged.Add(Known[J]);
      for J := 0 to FragReq.Count - 1 do
        if not Known.Contains(TJSONString(FragReq.Items[J]).Value) then
          Merged.Add(TJSONString(FragReq.Items[J]).Value);
      SetMember(Target, 'required', Merged);
    finally
      Known.Free;
    end;
  end;
end;

function TAdapter.Enrich(Base, Frag: TJSONObject; const Path: string): TJSONObject;
begin
  Result := TJSONObject(Clone(Base));
  try
    MergeInto(Result, Frag, Path);
  except
    Result.Free;
    raise;
  end;
end;

procedure TAdapter.ApplyResponse(const Item: TResponseAdaptation);
var
  Operation, Media, Frag, BaseSchema, Merged, OldResolved, NewResolved: TJSONObject;
  Existing: TJSONObject;
  OldProps, NewProps: TStringList;
  OnlyOld, OnlyNew: string;
  I: Integer;
  Path: string;
begin
  FCurrentKey := Item.Key;
  Path := 'components.schemas.' + Item.Schema;
  Operation := FindOperation(Item.Key);
  if Operation = nil then
    Exit; // E-ENDPOINT-DISPARU sera signale par la selection
  Media := FindResponseMedia(Operation);
  // replace : une reponse 2xx sans corps JSON en recoit un (enrich exige un schema a enrichir)
  if (Media = nil) and (Item.Mode = rmReplace) then
    Media := AddResponseMedia(Operation);
  if Media = nil then
    Fail('E-REPONSE-INTROUVABLE', 'The endpoint has no 2xx response with a JSON body to adapt', Item.Key);
  if not FFragSchemas.TryGetValue(Item.Schema, Frag) then
  begin
    // replace vers un schema du document (une liste ramenee a son element, par exemple) : pas de copie a faire
    if (Item.Mode = rmReplace) and (RootSchema(Item.Schema) <> nil) then
    begin
      SetResponseRef(Media, Item.Schema);
      Exit;
    end;
    Fail('E-REPONSE-INTROUVABLE', Format('The schema "%s" is not in the fragments', [Item.Schema]), Path);
  end;

  if Item.Mode = rmReplace then
  begin
    OldResolved := nil;
    if Media.GetValue('schema') is TJSONObject then
      OldResolved := SchemaOf(Media.GetValue('schema'), False);
    EnsureSchema(Item.Schema, 'response of ' + Item.Key);
    NewResolved := SchemaOf(Frag, True);

    // W-REPONSE-DERIVE (D42) : proprietes de premier niveau qui ne se retrouvent pas des deux cotes
    if (OldResolved <> nil) and (NewResolved <> nil) then
    begin
      OldProps := TStringList.Create;
      NewProps := TStringList.Create;
      try
        FlatProperties(OldResolved, False, OldProps, 0);
        FlatProperties(NewResolved, True, NewProps, 0);
        OnlyOld := '';
        OnlyNew := '';
        for I := 0 to OldProps.Count - 1 do
          if NewProps.IndexOfName(OldProps.Names[I]) < 0 then
            OnlyOld := OnlyOld + IfThen(OnlyOld <> '', ', ', '') + OldProps.Names[I];
        for I := 0 to NewProps.Count - 1 do
          if OldProps.IndexOfName(NewProps.Names[I]) < 0 then
            OnlyNew := OnlyNew + IfThen(OnlyNew <> '', ', ', '') + NewProps.Names[I];
        if (OnlyOld <> '') or (OnlyNew <> '') then
          Warn('W-REPONSE-DERIVE',
            Format('Response "%s" of the document and fragment schema differ (only in the document: %s; only in the fragment: %s)',
              [Item.Schema, IfThen(OnlyOld <> '', OnlyOld, '-'), IfThen(OnlyNew <> '', OnlyNew, '-')]), Item.Key);
      finally
        NewProps.Free;
        OldProps.Free;
      end;
    end;
    SetResponseRef(Media, Item.Schema);
    Exit;
  end;

  // enrich : copie propre a l'endpoint, nommee comme response.schema
  BaseSchema := nil;
  if Media.GetValue('schema') is TJSONObject then
    BaseSchema := SchemaOf(Media.GetValue('schema'), False);
  if BaseSchema = nil then
    Fail('E-REPONSE-INTROUVABLE', 'The 2xx response has no schema to enrich', Item.Key);
  NewResolved := SchemaOf(Frag, True);
  if NewResolved = nil then
    Fail('E-REPONSE-INTROUVABLE', Format('The schema "%s" cannot be resolved in the fragments', [Item.Schema]), Path);
  Merged := Enrich(BaseSchema, NewResolved, Path);
  Existing := RootSchema(Item.Schema);
  if Existing <> nil then
  begin
    if Structure(Existing, False) <> Structure(Merged, False) then
    begin
      Merged.Free;
      Fail('E-COLLISION',
        Format('The enriched schema "%s" has the same name as a schema of the document but a different structure', [Item.Schema]), Path);
    end;
    Merged.Free; // meme nom, meme structure : dedoublonne
  end
  else
  begin
    PutRootSchema(Item.Schema, Merged);
    FCopied.AddOrSetValue(Item.Schema, True);
    WalkRefs(Merged, Path);
  end;
  SetResponseRef(Media, Item.Schema);
end;

procedure TAdapter.WarnOrphans;
var
  Pair: TPair<string, string>;
  Names: TStringList;
  Fragment: string;
begin
  Names := TStringList.Create;
  try
    for Fragment in FFragmentNames do
    begin
      Names.Clear;
      for Pair in FFragOwner do
        if (Pair.Value = Fragment) and not FCopied.ContainsKey(Pair.Key) then
          Names.Add(Pair.Key);
      Names.Sort;
      if Names.Count > 0 then
      begin
        Names.Delimiter := ',';
        Names.StrictDelimiter := True;
        Warn('W-FRAGMENT-ORPHELIN',
          Format('%d schema(s) of the fragment "%s" are not used: %s', [Names.Count, Fragment, Names.DelimitedText.Replace(',', ', ')]), '');
      end;
    end;
  finally
    Names.Free;
  end;
end;

procedure TAdapter.Apply(const Adaptation: TAdaptation);
var
  Item: TResponseAdaptation;
begin
  if FRoot.GetValue('openapi') = nil then
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE',
      '"responseFragments", "schemaReplacements" and "response" only apply to OpenAPI 3.x documents');
  LoadFragments(Adaptation.Fragments);
  ApplyReplacements(Adaptation.SchemaReplacements);
  for Item in Adaptation.Responses do
    ApplyResponse(Item);
  FCurrentKey := '';
  WarnOrphans;
end;

function SchemaRefName(Value: TJSONValue): string;
begin
  Result := RefName(Value);
end;

function SchemaStructure(Root: TJSONObject; Schema: TJSONValue): string;
var
  Adapter: TAdapter;
begin
  Result := '';
  if not (Schema is TJSONObject) then
    Exit;
  Adapter := TAdapter.Create(Root);
  try
    Result := Adapter.Structure(TJSONObject(Schema), False);
  finally
    Adapter.Free;
  end;
end;

function ResponseSchemaOf(Root, Operation: TJSONObject): TJSONValue;
var
  Adapter: TAdapter;
  Media: TJSONObject;
begin
  Result := nil;
  Adapter := TAdapter.Create(Root);
  try
    Media := Adapter.FindResponseMedia(Operation);
    if Media <> nil then
      Result := Media.GetValue('schema');
  finally
    Adapter.Free;
  end;
end;

procedure ApplyAdaptation(Root: TJSONObject; const Adaptation: TAdaptation);
var
  Adapter: TAdapter;
begin
  if not Adaptation.Active then
    Exit;
  Adapter := TAdapter.Create(Root);
  try
    Adapter.Apply(Adaptation);
  finally
    Adapter.Free;
  end;
end;

end.
