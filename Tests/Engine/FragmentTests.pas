unit FragmentTests;

{ Tests de l'editeur de fragments de reponses de l'interface (OpenApiGui.Fragments et fonctions de fragment de
  OpenApiGui.Session) : aller-retour octet pour octet, enveloppe, erreurs de lecture, operations sur les schemas
  et les proprietes, cles inconnues conservees, import depuis le swagger, controle des references, generation
  d'un projet avec un fragment ecrit par l'editeur, report des renommages dans le parametrage. }

interface

procedure RunFragmentTests;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON,
  OpenApiGen.Logging,
  OpenApiGen.SettingsEditor,
  OpenApiGen.Project,
  OpenApiGui.Fragments,
  OpenApiGui.Session,
  TestSupport;

function Parse(const Text: string): TJSONObject;
begin
  Result := TJSONObject.ParseJSONValue(J(Text), True, True) as TJSONObject;
end;

/// <summary>Texte d'un fragment dans la forme de l'outil.</summary>
function ToolText(const Text: string): string;
var
  Value: TJSONObject;
begin
  Value := Parse(Text);
  try
    Result := FormatJson(Value);
  finally
    Value.Free;
  end;
end;

function Frag(const Schemas: string): string;
begin
  Result := '{''openapi'':''3.0.3'',''info'':{''title'':''Response fragment'',''version'':''1''},''paths'':{},' +
    '''components'':{''schemas'':{' + Schemas + '}}}';
end;

/// <summary>JSON compact d'un noeud (sans espaces), pour comparer l'ordre des cles.</summary>
function Compact(Doc: TFragmentDoc; const Path: string): string;
var
  Value: TJSONValue;
begin
  Value := TJSONObject.ParseJSONValue(Doc.NodeJson(Path), True, True);
  try
    Result := Value.ToJSON;
  finally
    Value.Free;
  end;
end;

/// <summary>JSON compact (ToJSON) d'un texte a apostrophes : meme echappement que Compact.</summary>
function Norm(const Text: string): string;
var
  Value: TJSONObject;
begin
  Value := Parse(Text);
  try
    Result := Value.ToJSON;
  finally
    Value.Free;
  end;
end;

function HasLevel(const Messages: TArray<TLogMessage>; const Code: string; Level: TLogLevel): Boolean;
var
  Msg: TLogMessage;
begin
  for Msg in Messages do
    if (Msg.Code = Code) and (Msg.Level = Level) then
      Exit(True);
  Result := False;
end;

function TempDir(const Prefix: string): string;
begin
  Result := TPath.Combine(TPath.GetTempPath, Prefix + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Result);
end;

function FileBytesText(const FileName: string): string;
begin
  Result := TEncoding.UTF8.GetString(TFile.ReadAllBytes(FileName));
end;

procedure TestRoundTrip;
var
  Doc: TFragmentDoc;
  Source, Expected, Dir, FileName: string;
  Accent: string;
begin
  // description accentuee sur deux lignes, cles que l'editeur ne connait pas (title, minLength, exclusiveMinimum)
  Accent := 'Quantit' + #$00E9 + ' command' + #$00E9 + 'e\npar ligne';
  Source := ToolText(Frag('''Line'':{''type'':''object'',''title'':''message'',''properties'':{' +
    '''qty'':{''type'':''integer'',''minimum'':0,''exclusiveMinimum'':true,''description'':''' + Accent + '''},' +
    '''ref'':{''type'':''string'',''minLength'':1,''maxLength'':20}},''description'':''''}'));
  Doc := TFragmentDoc.Create;
  try
    Doc.LoadText(Source, 'Mix-responses.json');
    Check(Doc.Text = Source, 'fragment : relu puis ecrit, texte identique');
    Check(not Doc.Dirty, 'fragment : non modifie apres lecture');
    Check(Pos(#$00E9, Doc.Text) > 0, 'fragment : accents non echappes');
    Dir := TempDir('oadg-frag-');
    try
      FileName := TPath.Combine(Dir, 'Mix-responses.json');
      SaveFragmentFile(FileName, Doc.Root);
      Expected := Source.Replace(#10, #13#10) + #13#10;
      Check(FileBytesText(FileName) = Expected, 'fragment : fichier UTF-8 sans BOM, CRLF');
      Check(TFile.ReadAllBytes(FileName)[0] <> $EF, 'fragment : pas de BOM');
      // relire le fichier ecrit puis le reecrire : octets identiques
      Doc.LoadText(TFile.ReadAllText(FileName, TEncoding.UTF8));
      SaveFragmentFile(FileName, Doc.Root);
      Check(FileBytesText(FileName) = Expected, 'fragment : fichier relu puis reecrit, octets identiques');
      // le dossier est cree au besoin
      SaveFragmentFile(TPath.Combine(Dir, 'sub\f.json'), Doc.Root);
      Check(TFile.Exists(TPath.Combine(Dir, 'sub\f.json')), 'fragment : dossier cree a l''ecriture');
    finally
      TDirectory.Delete(Dir, True);
    end;
  finally
    Doc.Free;
  end;
end;

procedure TestEnvelope;
var
  Doc: TFragmentDoc;
  Expected: TJSONObject;
begin
  Doc := TFragmentDoc.Create;
  Expected := NewFragmentDocument;
  try
    Check(Doc.Text = FormatJson(Expected), 'enveloppe : document vide = enveloppe de l''amorcage');
    Check((Pos('"openapi": "3.0.3"', Doc.Text) > 0) and (Pos('"title": "Response fragment"', Doc.Text) > 0) and
      (Pos('"schemas": {}', Doc.Text) > 0), 'enveloppe : openapi, info, components.schemas');
    Check(Length(Doc.SchemaNames) = 0, 'enveloppe : aucun schema');
    Doc.NewDocument('3.1.0');
    Check((Pos('"openapi": "3.1.0"', Doc.Text) > 0) and Doc.Dirty, 'enveloppe : version du swagger, nouveau = a enregistrer');
  finally
    Expected.Free;
    Doc.Free;
  end;
end;

procedure TestLoadErrors;
var
  Doc: TFragmentDoc;
  Before: string;

  function CodeOf(const Text: string): string;
  begin
    Result := '';
    try
      Doc.LoadText(Text, 'f.json');
    except
      on E: EGeneratorError do
        Result := E.Code;
    end;
  end;

begin
  Doc := TFragmentDoc.Create;
  try
    Doc.LoadText(J(Frag('''A'':{''type'':''string''}')));
    Before := Doc.Text;
    Check(CodeOf('pas du json') = 'E-PARAM-ILLISIBLE', 'lecture : texte qui n''est pas du JSON refuse');
    Check(CodeOf('[1]') = 'E-PARAM-ILLISIBLE', 'lecture : tableau refuse');
    Check(CodeOf(J('{''components'':{''schemas'':{}}}')) = 'E-PARAM-ILLISIBLE', 'lecture : sans "openapi" refuse');
    Check(Doc.Text = Before, 'lecture : document inchange apres un refus');
    Doc.LoadText(J('{''openapi'':''3.0.3''}'));
    Check(Length(Doc.SchemaNames) = 0, 'lecture : document sans components accepte');
    Check(Doc.Text = J('{'#10'  ''openapi'': ''3.0.3'''#10'}'), 'lecture : components non ajoute tant qu''on n''ajoute rien');
  finally
    Doc.Free;
  end;
end;

procedure TestNodes;
var
  Doc: TFragmentDoc;
  Kids: TArray<string>;
  Info: TFragmentNode;
begin
  Doc := TFragmentDoc.Create;
  try
    Doc.LoadText(J(Frag(
      '''Order'':{''type'':''object'',''required'':[''id''],''properties'':{' +
        '''id'':{''type'':''string'',''format'':''uuid''},' +
        '''lines'':{''type'':''array'',''items'':{''$ref'':''#/components/schemas/Line''}},' +
        '''tags'':{''type'':''object'',''additionalProperties'':{''type'':''integer''}}}},' +
      '''Line'':{''type'':''object'',''properties'':{''qty'':{''type'':''integer''}}},' +
      '''Mix'':{''allOf'':[{''$ref'':''#/components/schemas/Line''},{''type'':''object''}]},' +
      '''Path/Name'':{''type'':''string''}')));
    Kids := Doc.Children('');
    Check((Length(Kids) = 4) and (Kids[0] = 'Order') and (Kids[3] = 'Path~1Name'), 'noeuds : schemas, "/" echappe');
    Check(Doc.Exists('Path~1Name') and (Doc.NodeInfo('Path~1Name').Name = 'Path/Name'), 'noeuds : nom a "/" retrouve');
    Kids := Doc.Children('Order');
    Check((Length(Kids) = 3) and (Kids[0] = 'Order/properties/id') and (Kids[1] = 'Order/properties/lines'),
      'noeuds : proprietes dans l''ordre');
    Check(Doc.Children('Order/properties/lines')[0] = 'Order/properties/lines/items', 'noeuds : elements d''un tableau');
    Check(Doc.Children('Order/properties/tags')[0] = 'Order/properties/tags/additionalProperties', 'noeuds : valeurs d''un dictionnaire');
    Check(Length(Doc.Children('Mix')) = 2, 'noeuds : membres d''une composition');
    Info := Doc.NodeInfo('Order/properties/id');
    Check((Info.Role = nrProperty) and (Info.Name = 'id') and (Info.Kind = skString) and (Info.Format = 'uuid') and Info.Required,
      'noeuds : propriete obligatoire, genre et format');
    Check(not Doc.NodeInfo('Order/properties/lines').Required, 'noeuds : propriete facultative');
    Check(Doc.KindText('Order/properties/lines') = 'array of ref Line', 'noeuds : resume tableau de references');
    Check(Doc.KindText('Order/properties/tags') = 'dictionary of integer', 'noeuds : resume dictionnaire');
    Check(Doc.KindText('Order/properties/id') = 'string (uuid)', 'noeuds : resume avec format');
    Check((Doc.NodeInfo('Mix').Kind = skOther) and (Doc.KindText('Mix') = 'allOf'), 'noeuds : composition = autre');
    Check(Doc.NodeInfo('Order/properties/lines/items').Ref = 'Line', 'noeuds : schema reference');
    Check(Doc.DisplayPath('Order/properties/lines/items') = 'Order.lines[]', 'noeuds : chemin lisible d''un element');
    Check(Doc.DisplayPath('Mix/allOf/1') = 'Mix.allOf[1]', 'noeuds : chemin lisible d''un membre');
    Check(Doc.ParentPath('Order/properties/lines/items') = 'Order/properties/lines', 'noeuds : parent d''un element');
    Check(Doc.ParentPath('Order/properties/id') = 'Order', 'noeuds : parent d''une propriete');
    Check(not Doc.Exists('Order/properties/nope') and not Doc.Exists('Nope'), 'noeuds : chemin inconnu');
    Check((Length(Doc.RefsTo('Line')) = 2) and (Doc.RefsTo('Line')[0] = 'Order/properties/lines/items'), 'noeuds : references a un schema');
  finally
    Doc.Free;
  end;
end;

procedure TestEditing;
var
  Doc: TFragmentDoc;
  Path, Msg, Before: string;
begin
  Doc := TFragmentDoc.Create;
  try
    Doc.LoadText(J(Frag(
      '''Order'':{''type'':''object'',''required'':[''id''],''properties'':{' +
        '''id'':{''type'':''string''},''lines'':{''type'':''array'',''items'':{''$ref'':''#/components/schemas/Line''}}}},' +
      '''Line'':{''type'':''object'',''properties'':{''qty'':{''type'':''integer''}}}')));

    // proprietes : ajout, renommage, deplacement, obligation, suppression
    Check(Doc.AddProperty('Order', 'date', Path, Msg) and (Path = 'Order/properties/date'), 'edition : propriete ajoutee');
    Check(Doc.SetFormat(Path, 'date', Msg) and (Doc.KindText(Path) = 'string (date)'), 'edition : format');
    Check(not Doc.AddProperty('Order', 'date', Path, Msg) and Msg.StartsWith('error E-COLLISION'), 'edition : propriete en double refusee');
    Check(not Doc.AddProperty('Line/properties/qty', 'x', Path, Msg), 'edition : propriete sur un non-objet refusee');
    Check(not Doc.AddProperty('Order', '  ', Path, Msg), 'edition : propriete sans nom refusee');
    Check(Doc.RenameProperty('Order/properties/id', 'code', Path, Msg) and (Path = 'Order/properties/code'), 'edition : propriete renommee');
    Check(Compact(Doc, 'Order') = Norm('{''type'':''object'',''required'':[''code''],''properties'':{''code'':{''type'':''string''},' +
      '''lines'':{''type'':''array'',''items'':{''$ref'':''#/components/schemas/Line''}},''date'':{''type'':''string'',''format'':''date''}}}'),
      'edition : position gardee, required suit le renommage');
    Check(Doc.MoveProperty('Order/properties/date', -1, Msg), 'edition : propriete montee');
    Check(Doc.Children('Order')[1] = 'Order/properties/date', 'edition : nouvel ordre');
    Check(not Doc.MoveProperty('Order/properties/code', -1, Msg) and (Msg = ''), 'edition : deja en tete, sans message');
    Check(Doc.SetRequired('Order/properties/date', True, Msg) and Doc.NodeInfo('Order/properties/date').Required, 'edition : obligatoire');
    Check(Doc.SetRequired('Order/properties/code', False, Msg) and not Doc.NodeInfo('Order/properties/code').Required, 'edition : facultative');
    Check(Doc.RemoveProperty('Order/properties/date', Msg), 'edition : propriete supprimee');
    Check(Pos('"required": []', Doc.NodeJson('Order')) > 0, 'edition : liste required vide gardee (sens en mode enrich)');

    // schemas : renommage avec references, suppression refusee si reference
    Check(Doc.RenameSchema('Line', 'OrderLine', Msg), 'edition : schema renomme');
    Check(Doc.NodeInfo('Order/properties/lines/items').Ref = 'OrderLine', 'edition : $ref suit le renommage');
    Check(not Doc.DeleteSchema('OrderLine', Msg) and (Pos('Order.lines[]', Msg) > 0), 'edition : schema reference non supprime');
    Check(Doc.SetKind('Order/properties/lines', skString, '', Msg) and (Compact(Doc, 'Order/properties/lines') = Norm('{''type'':''string''}')),
      'edition : tableau devenu texte, items retire');
    Check(Doc.DeleteSchema('OrderLine', Msg) and not Doc.Exists('OrderLine'), 'edition : schema plus reference supprime');
    Check(not Doc.RenameSchema('Order', '', Msg), 'edition : schema sans nom refuse');
    Check(Doc.DuplicateSchema('Order', 'Order2', Path, Msg) and (Compact(Doc, 'Order2') = Compact(Doc, 'Order')), 'edition : schema duplique');
    Check(not Doc.AddSchema('Order', Path, Msg) and Msg.StartsWith('error E-COLLISION'), 'edition : schema en double refuse');
    Check(Doc.DeleteNode('Order2/properties/lines', Msg) and not Doc.Exists('Order2/properties/lines'), 'edition : propriete supprimee par DeleteNode');

    // genre : cles inconnues et description gardees a leur place
    Check(Doc.AddProperty('Order', 'note', Path, Msg), 'genre : propriete de test');
    Check(Doc.SetNodeJson(Path, J('{''type'':''string'',''format'':''uuid'',''title'':''T'',''minLength'':2,''description'':''d''}'), Msg),
      'genre : JSON avance applique');
    Check(Length(Doc.NodeInfo(Path).ExtraKeys) = 2, 'genre : cles inconnues listees');
    Check(Doc.SetKind(Path, skObject, '', Msg) and
      (Compact(Doc, Path) = Norm('{''type'':''object'',''properties'':{},''title'':''T'',''minLength'':2,''description'':''d''}')),
      'genre : objet, format retire, cles inconnues gardees');
    Check(not Doc.SetKind(Path, skReference, '', Msg), 'genre : reference sans schema refusee');
    Check(Doc.SetKind(Path, skReference, 'Order2', Msg) and
      (Compact(Doc, Path) = Norm('{''$ref'':''#/components/schemas/Order2'',''title'':''T'',''minLength'':2,''description'':''d''}')),
      'genre : reference');
    Check(Doc.SetRef(Path, 'Order', Msg) and (Doc.NodeInfo(Path).Ref = 'Order'), 'genre : autre schema reference');
    Check(Doc.SetKind(Path, skArray, '', Msg) and (Doc.KindText(Path) = 'array of string'), 'genre : tableau');
    Check(Doc.SetKind(Path + '/items', skReference, 'Order2', Msg) and (Doc.KindText(Path) = 'array of ref Order2'),
      'genre : tableau de references');
    Check(Doc.SetKind(Path, skDictionary, '', Msg) and (Doc.KindText(Path) = 'dictionary of string'), 'genre : dictionnaire');
    Check(not Doc.DeleteNode(Path + '/additionalProperties', Msg), 'genre : valeurs d''un dictionnaire non supprimables');
    Check(not Doc.SetFormat(Path, 'date', Msg), 'genre : format refuse sur un dictionnaire');
    Check(not Doc.SetKind(Path, skOther, '', Msg), 'genre : composition seulement par le JSON avance');
    Check(Doc.SetDescription(Path, 'texte', Msg) and (Doc.NodeInfo(Path).Description = 'texte'), 'genre : description');
    Check(Doc.SetDescription(Path, '', Msg) and (Pos('description', Doc.NodeJson(Path)) = 0), 'genre : description retiree');

    // JSON avance refuse sans rien changer
    Before := Doc.Text;
    Check(not Doc.SetNodeJson(Path, '{pas du json', Msg) and (Doc.Text = Before), 'JSON avance : texte invalide refuse');
    Check(not Doc.SetNodeJson(Path, '[1]', Msg) and (Doc.Text = Before), 'JSON avance : tableau refuse');

    Check(Doc.Dirty, 'edition : document modifie');
    Doc.MarkSaved;
    Check(not Doc.Dirty, 'edition : enregistre');
  finally
    Doc.Free;
  end;
end;

procedure TestImportAndCheck;
var
  Doc: TFragmentDoc;
  Source: TJSONObject;
  Path, Msg: string;
  Others: TArray<TNameOwner>;
  Messages: TArray<TLogMessage>;
begin
  Doc := TFragmentDoc.Create;
  Source := Parse('{''type'':''object'',''properties'':{''c'':{''$ref'':''#/components/schemas/C''}}}');
  try
    Check(Doc.ImportSchema('D', Source, Path, Msg) and (Doc.RefsTo('C')[0] = 'D/properties/c'), 'import : schema copie, $ref garde');
    Doc.SetKind('D/properties/c', skString, '', Msg);
    Check(Pos('$ref', Source.ToJSON) > 0, 'import : le schema du swagger n''est pas modifie');
    Doc.SetRef('D/properties/c', 'C', Msg);

    Messages := Doc.CheckRefs(['C'], True, nil);
    Check(Length(Messages) = 0, 'controle : reference vers le swagger acceptee');
    Messages := Doc.CheckRefs(nil, True, nil);
    Check(HasLevel(Messages, 'E-REPONSE-INTROUVABLE', llError) and (Messages[0].JsonPath = 'D.c'), 'controle : reference introuvable');
    Check(Length(Doc.CheckRefs(nil, False, nil)) = 0, 'controle : swagger inconnu, reference non jugee');
    SetLength(Others, 1);
    Others[0].Name := 'D';
    Others[0].Owner := 'autre.json';
    Check(HasLevel(Doc.CheckRefs(['C'], True, Others), 'E-COLLISION', llError), 'controle : nom aussi dans un autre fragment');
    Doc.SetNodeJson('D/properties/c', J('{''$ref'':''other.json#/x''}'), Msg);
    Check(Doc.CheckRefs(['C'], True, nil)[0].Level = llWarning, 'controle : $ref d''une autre forme signale');
  finally
    Source.Free;
    Doc.Free;
  end;
end;

const
  Swagger =
    '{''openapi'':''3.0.3'',''info'':{''title'':''t'',''version'':''1''},''servers'':[{''url'':''http://h/''}],''paths'':{' +
    '''/a'':{''get'':{''operationId'':''getA'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':' +
      '{''schema'':{''$ref'':''#/components/schemas/A''}}}}}}},' +
    '''/b'':{''get'':{''operationId'':''getB'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':' +
      '{''schema'':{''$ref'':''#/components/schemas/B''}}}}}}}},' +
    '''components'':{''schemas'':{' +
    '''A'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''name'':{''type'':''string''}}},' +
    '''B'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''c'':{''$ref'':''#/components/schemas/C''}}},' +
    '''C'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''}}}}}}';
  Guids = '''InterfaceGuids'':{''IService'':''{5B0F1A10-0601-4C2A-9D11-A1B2C3D4E5FF}''}';

procedure TestProjectWithEditedFragment;
var
  Dir, SettingsFile, FragmentFile, Text, Path, Msg: string;
  Doc: TFragmentDoc;
  Request: TProjectRequest;
  R: TProjectResult;
  M: TLogMessage;

  function Run(Mode: TProjectMode): TProjectResult;
  begin
    Request := Default(TProjectRequest);
    Request.SettingsFile := SettingsFile;
    Request.Mode := Mode;
    Result := RunProject(Request);
  end;

begin
  Dir := TempDir('oadg-frag-');
  Doc := TFragmentDoc.Create;
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    FragmentFile := TPath.Combine(Dir, 'frag.json');
    TFile.WriteAllText(TPath.Combine(Dir, 'swagger.json'), J(Swagger), TEncoding.UTF8);
    TFile.WriteAllText(SettingsFile, J(
      '{''version'':1,''swagger'':''swagger.json'',''options'':{''ClientName'':''Demo'',''ServiceOptions'':{' +
      '''SolvingMode'':''SingleClientFromOperationId'',' + Guids + '}},' +
      '''targets'':[{''name'':''V3'',''outputDir'':''out'',''responseFragments'':[''frag.json''],''endpoints'':[' +
      '{''key'':''GET /a'',''response'':{''schema'':''A2''}},' +
      '{''key'':''GET /b'',''response'':{''schema'':''B2'',''mode'':''enrich''}}]}]}'), TEncoding.UTF8);

    // replace : A2 ecrit sans JSON ; enrich : B2 = B du document plus une propriete
    Doc.AddSchema('A2', Path, Msg);
    Doc.AddProperty('A2', 'id', Path, Msg);
    Doc.SetKind(Path, skInteger, '', Msg);
    Doc.AddProperty('A2', 'flag', Path, Msg);
    Doc.SetKind(Path, skBoolean, '', Msg);
    Doc.SetRequired(Path, True, Msg);
    Doc.AddSchema('B2', Path, Msg);
    Doc.AddProperty('B2', 'comment', Path, Msg);
    SaveFragmentFile(FragmentFile, Doc.Root);

    R := Run(pmGenerate);
    Check(R.ExitCode = 0, 'projet : generation avec un fragment ecrit par l''editeur');
    if R.ExitCode <> 0 then
      for M in R.Messages do
        Writeln('        ', M.Code, ': ', M.Text);
    Text := TFile.ReadAllText(TPath.Combine(Dir, 'out\DemoDtos.pas'), TEncoding.UTF8);
    Check((Pos('TA2 = class', Text) > 0) and (Pos('Flag', Text) > 0), 'projet : replace, DTO du fragment');
    Check((Pos('TB2 = class', Text) > 0) and (Pos('Comment', Text) > 0) and (Pos('TC = class', Text) > 0), 'projet : enrich, propriete ajoutee et reference du document gardee');
    Check(Run(pmCheck).ExitCode = 0, 'projet : -check identique');

    Doc.RenameProperty('A2/properties/flag', 'active', Path, Msg);
    SaveFragmentFile(FragmentFile, Doc.Root);
    Check(Run(pmCheck).ExitCode = 1, 'projet : propriete renommee dans l''editeur, -check signale l''ecart');
  finally
    Doc.Free;
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TestSessionFragments;
var
  Dir, SettingsFile, Frag1, Frag2, Path, Msg: string;
  Session: TGuiSession;
  Doc: TFragmentDoc;
  Targets: TArray<Integer>;
  Notes: TArray<string>;
  Swag: TJSONObject;
  Messages: TArray<TLogMessage>;
begin
  Dir := TempDir('oadg-frag-');
  Session := TGuiSession.Create;
  Doc := TFragmentDoc.Create;
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    Frag1 := TPath.Combine(Dir, 'frag.json');
    Frag2 := TPath.Combine(Dir, 'mix.json');
    TFile.WriteAllText(TPath.Combine(Dir, 'swagger.json'), J(Swagger), TEncoding.UTF8);
    TFile.WriteAllText(SettingsFile, J(
      '{''version'':1,''swagger'':''swagger.json'',''options'':{''ClientName'':''Demo''},''targets'':[' +
      '{''name'':''V2'',''outputDir'':''v2'',''responseFragments'':[''frag.json''],' +
        '''endpoints'':[{''key'':''GET /a'',''response'':{''schema'':''A2''}}]},' +
      '{''name'':''Mix'',''outputDir'':''mix'',''responseFragments'':[''frag.json'',''mix.json''],''schemaReplacements'':[''C''],' +
        '''endpoints'':[{''key'':''GET /a'',''response'':{''schema'':''A2'',''mode'':''enrich''}},{''key'':''GET /b''}]}]}'),
      TEncoding.UTF8);
    TFile.WriteAllText(Frag2, J(Frag('''M'':{''type'':''string''}')), TEncoding.UTF8);
    Session.Open(SettingsFile);

    Check((Length(Session.FragmentFiles(1)) = 2) and (Session.FragmentFiles(1)[1] = 'mix.json'), 'session : fragments de la cible');
    Targets := Session.TargetsUsingFragment(Frag1);
    Check((Length(Targets) = 2) and (Targets[0] = 0) and (Targets[1] = 1), 'session : cibles qui partagent le fragment');
    Check(Length(Session.SchemaUsage(Frag1, 'A2')) = 2, 'session : usages du schema');
    Check(Session.SchemaUsage(Frag1, 'A2')[1] = 'Mix: GET /a (enrich)', 'session : usage lisible avec le mode');
    Check(Session.IsReplacement(Frag1, 'C') and not Session.IsReplacement(Frag1, 'A2'), 'session : schema de schemaReplacements');

    Check(Session.RenameSchemaRefs(Frag1, 'A2', 'A3', Notes) = 2, 'session : renommage reporte dans les deux cibles');
    Check((Pos('"schema": "A3"', Session.Text) > 0) and (Pos('"A2"', Session.Text) = 0) and Session.Dirty,
      'session : parametrage modifie, non enregistre');
    Check((Session.RenameSchemaRefs(Frag1, 'C', 'C2', Notes) = 0) and (Length(Notes) = 1) and (Pos('"C"', Session.Text) > 0),
      'session : schemaReplacements non renomme, signale');

    Check(Session.AddFragmentToTarget(0, TPath.Combine(Dir, 'sub\new.json')) and (Pos('"sub/new.json"', Session.Text) > 0),
      'session : nouveau fragment ajoute a la cible, chemin relatif');
    Check(not Session.AddFragmentToTarget(0, TPath.Combine(Dir, 'sub\new.json')), 'session : pas de doublon');
    Check(not Session.AddFragmentToTarget(1, Frag1), 'session : fragment deja cite');
    Check(Session.RelativeFile(TPath.Combine(Dir, 'a\b.json')) = 'a/b.json', 'session : chemin relatif au parametrage');

    Swag := Session.SwaggerSchemaJson('B');
    try
      Check((Swag <> nil) and (Pos('#/components/schemas/C', FormatJson(Swag)) > 0), 'session : schema du swagger copie');
    finally
      Swag.Free;
    end;
    Check(Session.SwaggerSchemaJson('Nope') = nil, 'session : schema absent du swagger');
    Check(Session.SwaggerOpenApiVersion = '3.0.3', 'session : version du swagger');

    // enregistrement puis relecture
    Doc.AddSchema('A3', Path, Msg);
    Doc.AddSchema('M', Path, Msg);
    Doc.AddSchema('Orphan', Path, Msg);
    Session.SaveFragment(Frag1, Doc);
    Check(not Doc.Dirty and TFile.Exists(Frag1), 'session : fragment enregistre');
    Doc.NewDocument;
    Session.LoadFragment(Frag1, Doc);
    Check(Length(Doc.SchemaNames) = 3, 'session : fragment relu');

    Check((Length(Session.OtherFragmentSchemas(Frag1)) = 1) and (Session.OtherFragmentSchemas(Frag1)[0].Owner = 'mix.json'),
      'session : schemas des autres fragments');
    Messages := Session.CheckFragment(Frag1, Doc);
    Check(HasLevel(Messages, 'E-COLLISION', llError), 'session : controle, nom en double avec mix.json');
    Check(HasLevel(Messages, 'W-FRAGMENT-ORPHELIN', llWarning) and (FindMessage(Messages, 'W-FRAGMENT-ORPHELIN').JsonPath = 'M'),
      'session : controle, schema inutilise');
    Messages := Session.CheckFragment(TPath.Combine(Dir, 'loose.json'), Doc);
    Check((Length(Messages) > 0) and (Messages[High(Messages)].Level = llWarning), 'session : controle, fichier cite par aucune cible');
  finally
    Doc.Free;
    Session.Free;
    TDirectory.Delete(Dir, True);
  end;
end;

procedure RunFragmentTests;
begin
  Writeln;
  Writeln('--- Editeur de fragments de reponses (interface) ---');
  TestRoundTrip;
  TestEnvelope;
  TestLoadErrors;
  TestNodes;
  TestEditing;
  TestImportAndCheck;
  TestProjectWithEditedFragment;
  TestSessionFragments;
end;

end.
