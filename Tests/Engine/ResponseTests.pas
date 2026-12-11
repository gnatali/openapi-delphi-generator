unit ResponseTests;

{ Tests du jalon M6a : adaptation des reponses par fragment (replace, enrich, schemaReplacements), erreurs et
  avertissements, cles de parametrage, projet complet avec fichier de fragment. }

interface

procedure RunResponseTests;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils,
  OpenApiGen.Options,
  OpenApiGen.Logging,
  OpenApiGen.Output,
  OpenApiGen.Engine,
  OpenApiGen.Responses,
  OpenApiGen.Settings,
  OpenApiGen.Project,
  TestSupport;

function Op(const Path, OperationId, Schema: string): string;
begin
  Result := '''' + Path + ''':{''get'':{''operationId'':''' + OperationId + ''',''responses'':{''200'':{''description'':''ok'',' +
    '''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/' + Schema + '''}}}}}}}';
end;

function Doc(const Paths, Schemas: string): string;
begin
  Result := '{''openapi'':''3.0.3'',''info'':{''title'':''t'',''version'':''1''},''servers'':[{''url'':''http://h/''}],' +
    '''paths'':{' + Paths + '},''components'':{''schemas'':{' + Schemas + '}}}';
end;

function Frag(const Schemas: string): string;
begin
  Result := '{''openapi'':''3.0.3'',''info'':{''title'':''f'',''version'':''1''},''paths'':{},' +
    '''components'':{''schemas'':{' + Schemas + '}}}';
end;

const
  // A : id, name, extra ; B : id, nested{x, y}, tags ; C : id (partage par A et D) ; D : c -> C
  BaseDoc =
    '''A'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''name'':{''type'':''string''},''extra'':{''type'':''string''}}},' +
    '''B'':{''type'':''object'',''required'':[''id''],''properties'':{''id'':{''type'':''integer''},' +
    '''nested'':{''type'':''object'',''properties'':{''x'':{''type'':''integer''},''y'':{''type'':''integer''}}},' +
    '''tags'':{''type'':''array'',''items'':{''type'':''string''}}}},' +
    '''C'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''angle'':{''type'':''string''}}},' +
    '''D'':{''type'':''object'',''properties'':{''c'':{''$ref'':''#/components/schemas/C''}}}';

function BasePaths: string;
begin
  Result := Op('/a', 'getA', 'A') + ',' + Op('/b', 'getB', 'B') + ',' + Op('/d', 'getD', 'D');
end;

function Adapt(const Document: string; const Fragments: array of string; const Responses: array of TResponseAdaptation;
  const Replacements: array of string; out R: TGenResult; const Keys: array of string): Boolean;
var
  Options: TBuilderOptions;
  Request: TGenRequest;
  I: Integer;
begin
  Options := TBuilderOptions.Create;
  try
    Options.ClientName := 'Demo';
    Options.ServiceOptions.SolvingMode := SingleClientFromOperationId;
    Options.ServiceOptions.InterfaceGuids.AddOrSetValue('IService', '{5B0F1A10-0601-4C2A-9D11-A1B2C3D4E5FF}');
    Request := Default(TGenRequest);
    Request.InputDocument := '(memoire)';
    Request.Options := Options;
    Request.Reader := TMemoryReader.Create(J(Document));
    Request.Selection.Enabled := True;
    Request.Selection.TargetName := 'T';
    SetLength(Request.Selection.Keys, Length(Keys));
    for I := 0 to High(Keys) do
      Request.Selection.Keys[I] := Keys[I];
    SetLength(Request.Adaptation.Fragments, Length(Fragments));
    for I := 0 to High(Fragments) do
    begin
      Request.Adaptation.Fragments[I].Name := Format('frag%d.json', [I]);
      Request.Adaptation.Fragments[I].Content := J(Fragments[I]);
    end;
    SetLength(Request.Adaptation.Responses, Length(Responses));
    for I := 0 to High(Responses) do
      Request.Adaptation.Responses[I] := Responses[I];
    SetLength(Request.Adaptation.SchemaReplacements, Length(Replacements));
    for I := 0 to High(Replacements) do
      Request.Adaptation.SchemaReplacements[I] := Replacements[I];
    R := OpenApiGen.Engine.Run(Request);
    Result := R.Success;
  finally
    Options.Free;
  end;
end;

function Resp(const Key, Schema: string; Mode: TResponseMode): TResponseAdaptation;
begin
  Result.Key := Key;
  Result.Schema := Schema;
  Result.Mode := Mode;
end;

function CountOf(const Text, Sub: string): Integer;
var
  P: Integer;
begin
  Result := 0;
  P := Pos(Sub, Text);
  while P > 0 do
  begin
    Inc(Result);
    P := Pos(Sub, Text, P + Length(Sub));
  end;
end;

// Nombre de definitions d'une classe (les declarations anticipees "= class;" ne comptent pas)
function DefinitionCount(const Text, TypeName: string): Integer;
begin
  Result := CountOf(Text, TypeName + ' = class') - CountOf(Text, TypeName + ' = class;');
end;

function FirstError(const R: TGenResult): string;
var
  Msg: TLogMessage;
begin
  for Msg in R.Messages do
    if Msg.Level = llError then
      Exit(Msg.Code);
  Result := '';
end;

procedure TestReplace;
var
  R: TGenResult;
  Dtos, Client: string;
begin
  // A est remplace par A2 : flag a la place de extra -> W-REPONSE-DERIVE, A n'est plus genere
  Check(Adapt(Doc(BasePaths, BaseDoc),
    [Frag('''A2'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''name'':{''type'':''string''},''flag'':{''type'':''boolean''}}}')],
    [Resp('GET /a', 'A2', rmReplace)], [], R, ['GET /a']), 'replace : generation');
  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check((Pos('TA2 = class', Dtos) > 0) and (Pos('TA = class', Dtos) = 0), 'replace : le DTO du fragment remplace celui du document');
  Check(Pos('TA2', Client) > 0, 'replace : le service renvoie le DTO du fragment');
  Check((Pos('Flag', Dtos) > 0) and (Pos('Extra', Dtos) = 0), 'replace : proprietes du fragment');
  Check(HasCode(R.Messages, 'W-REPONSE-DERIVE'), 'replace : W-REPONSE-DERIVE quand les proprietes different');
  Check(FindMessage(R.Messages, 'W-REPONSE-DERIVE').EndpointKey = 'GET /a', 'replace : W-REPONSE-DERIVE porte la cle d''endpoint');

  // Meme structure : pas d'avertissement
  Check(Adapt(Doc(BasePaths, BaseDoc),
    [Frag('''A2'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''name'':{''type'':''string''},''extra'':{''type'':''string''}}}')],
    [Resp('GET /a', 'A2', rmReplace)], [], R, ['GET /a']), 'replace : meme structure, generation');
  Check(not HasCode(R.Messages, 'W-REPONSE-DERIVE'), 'replace : meme structure, pas d''avertissement');

  // Dependances du fragment copiees avec le schema
  Check(Adapt(Doc(BasePaths, BaseDoc),
    [Frag('''A2'':{''type'':''object'',''properties'':{''inner'':{''$ref'':''#/components/schemas/Inner''}}},' +
      '''Inner'':{''type'':''object'',''properties'':{''v'':{''type'':''integer''}}}')],
    [Resp('GET /a', 'A2', rmReplace)], [], R, ['GET /a']), 'replace : dependance du fragment');
  Check(Pos('TInner = class', FileText(R.Files, 'DemoDtos.pas')) > 0, 'replace : le schema reference est copie avec ses dependances');
end;

procedure TestSharedAndOrphan;
var
  R: TGenResult;
  Dtos: string;
begin
  // Deux endpoints adaptes avec le meme schema du fragment : un seul DTO
  Check(Adapt(Doc(BasePaths, BaseDoc),
    [Frag('''Shared'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''}}},''Unused'':{''type'':''object'',''properties'':{''q'':{''type'':''string''}}}')],
    [Resp('GET /a', 'Shared', rmReplace), Resp('GET /b', 'Shared', rmReplace)], [], R, ['GET /a', 'GET /b']),
    'schema partage : generation');
  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Check(DefinitionCount(Dtos, 'TShared') = 1, 'schema partage : un seul DTO pour deux endpoints');
  Check(HasCode(R.Messages, 'W-FRAGMENT-ORPHELIN'), 'schema du fragment inutilise : W-FRAGMENT-ORPHELIN');
  Check(Pos('Unused', FindMessage(R.Messages, 'W-FRAGMENT-ORPHELIN').Text) > 0, 'W-FRAGMENT-ORPHELIN cite le schema');
end;

procedure TestEnrich;
var
  R: TGenResult;
  Dtos: string;
  Frg: string;
begin
  Frg := '''BPlus'':{''type'':''object'',''properties'':{''label'':{''type'':''string''},' +
    '''nested'':{''type'':''object'',''properties'':{''y'':{''type'':''integer''},''z'':{''type'':''integer''}}}}}';
  Check(Adapt(Doc(BasePaths, BaseDoc), [Frag(Frg)], [Resp('GET /b', 'BPlus', rmEnrich)], [], R, ['GET /b']), 'enrich : generation');
  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Check(Pos('TBPlus = class', Dtos) > 0, 'enrich : copie nommee comme response.schema');
  Check(Pos('TB = class', Dtos) = 0, 'enrich : le schema du document n''est pas modifie (la reponse pointe sur la copie)');
  Check((Pos('Label', Dtos) > 0) and (Pos('Tags', Dtos) > 0) and (Pos('Id', Dtos) > 0), 'enrich : proprietes du fragment ajoutees, proprietes du document conservees');
  Check((Pos('Z:', Dtos) > 0) and (Pos('X:', Dtos) > 0) and (Pos('Y:', Dtos) > 0), 'enrich : fusion en profondeur de l''objet imbrique');
  Check(not HasCode(R.Messages, 'W-REPONSE-DERIVE'), 'enrich : pas de W-REPONSE-DERIVE');

  // Conflit de type
  Check(not Adapt(Doc(BasePaths, BaseDoc),
    [Frag('''BPlus'':{''type'':''object'',''properties'':{''id'':{''type'':''string''}}}')],
    [Resp('GET /b', 'BPlus', rmEnrich)], [], R, ['GET /b']), 'enrich : conflit de type refuse');
  Check(FirstError(R) = 'E-REPONSE-CONFLIT', 'enrich : conflit de type = E-REPONSE-CONFLIT');
  Check(FindMessage(R.Messages, 'E-REPONSE-CONFLIT').EndpointKey = 'GET /b', 'enrich : E-REPONSE-CONFLIT porte la cle d''endpoint');

  // Enrichir un dictionnaire par des proprietes fixes
  Check(not Adapt(Doc(Op('/m', 'getM', 'M'), '''M'':{''type'':''object'',''additionalProperties'':{''type'':''string''}}'),
    [Frag('''MPlus'':{''type'':''object'',''properties'':{''k'':{''type'':''string''}}}')],
    [Resp('GET /m', 'MPlus', rmEnrich)], [], R, ['GET /m']), 'enrich : dictionnaire + proprietes fixes refuse');
  Check(FirstError(R) = 'E-REPONSE-CONFLIT', 'enrich : dictionnaire = E-REPONSE-CONFLIT');

  // required : l'union, un required vide retire
  Check(Adapt(Doc(BasePaths, BaseDoc),
    [Frag('''BPlus'':{''type'':''object'',''required'':[],''properties'':{''label'':{''type'':''string''}}}')],
    [Resp('GET /b', 'BPlus', rmEnrich)], [], R, ['GET /b']), 'enrich : required vide, generation');
  Check(Pos('TBPlus = class', FileText(R.Files, 'DemoDtos.pas')) > 0, 'enrich : required vide, DTO genere');
end;

procedure TestReplacementsAndCollisions;
var
  R: TGenResult;
  Dtos: string;
  Frg: string;
begin
  // Le fragment porte un C de structure differente (angle entier) cite par A2
  Frg := '''A2'':{''type'':''object'',''properties'':{''c'':{''$ref'':''#/components/schemas/C''}}},' +
    '''C'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''angle'':{''type'':''integer''}}}';
  Check(not Adapt(Doc(BasePaths, BaseDoc), [Frag(Frg)], [Resp('GET /a', 'A2', rmReplace)], [], R, ['GET /a']),
    'collision : meme nom, structure differente, sans schemaReplacements');
  Check(FirstError(R) = 'E-COLLISION', 'collision : E-COLLISION');

  // Avec schemaReplacements : C est remplace pour toute la cible, D en profite
  Check(Adapt(Doc(BasePaths, BaseDoc), [Frag(Frg)], [Resp('GET /a', 'A2', rmReplace)], ['C'], R, ['GET /a', 'GET /d']),
    'schemaReplacements : generation');
  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Check(DefinitionCount(Dtos, 'TC') = 1, 'schemaReplacements : un seul DTO C');
  Check((Pos('Angle: Integer', Dtos) > 0) and (Pos('Angle: string', Dtos) = 0), 'schemaReplacements : C a la structure du fragment');

  // Remplacement seul, sans response
  Check(Adapt(Doc(BasePaths, BaseDoc), [Frag(Frg)], [], ['C'], R, ['GET /d']), 'schemaReplacements seul : generation');
  Check(Pos('Angle: Integer', FileText(R.Files, 'DemoDtos.pas')) > 0, 'schemaReplacements seul : C remplace dans le DTO atteint');

  // Meme nom, meme structure : dedoublonne, pas de collision
  Check(Adapt(Doc(BasePaths, BaseDoc),
    [Frag('''A2'':{''type'':''object'',''properties'':{''c'':{''$ref'':''#/components/schemas/C''}}},' +
      '''C'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''angle'':{''type'':''string''}}}')],
    [Resp('GET /a', 'A2', rmReplace)], [], R, ['GET /a']), 'meme structure : dedoublonnage sans collision');

  // Erreurs de schemaReplacements
  Check(not Adapt(Doc(BasePaths, BaseDoc), [Frag(Frg)], [], ['Nope'], R, ['GET /a']) and (FirstError(R) = 'E-REPONSE-INTROUVABLE'),
    'schemaReplacements : nom absent du fragment = E-REPONSE-INTROUVABLE');
  Check(not Adapt(Doc(BasePaths, BaseDoc), [Frag('''Nouveau'':{''type'':''object'',''properties'':{''q'':{''type'':''string''}}}')], [], ['Nouveau'], R, ['GET /a'])
    and (FirstError(R) = 'E-MAPPING-INUTILE'), 'schemaReplacements : nom absent du document = E-MAPPING-INUTILE');
end;

// replace sur une reponse sans corps, replace vers un schema du document, $ref compares par le nom du schema vise
procedure TestReplaceExtensions;
var
  R: TGenResult;
  Client, Dtos, Frg: string;
begin
  // Reponse 200 decrite sans corps : replace lui donne le corps JSON du fragment
  Check(Adapt(Doc(BasePaths + ',''/n'':{''get'':{''operationId'':''getN'',''responses'':{''200'':{''description'':''ok''}}}}', BaseDoc),
    [Frag('''A2'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''}}}')],
    [Resp('GET /n', 'A2', rmReplace)], [], R, ['GET /n']), 'replace sans corps : generation');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check((Pos('function GetN: TA2;', Client) > 0) and (Pos('Converter.TA2FromJson(Response.ContentAsString)', Client) > 0),
    'replace sans corps : la methode renvoie le schema du fragment');
  Check(not Adapt(Doc(BasePaths + ',''/n'':{''get'':{''operationId'':''getN'',''responses'':{''200'':{''description'':''ok''}}}}', BaseDoc),
    [Frag('''A2'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''}}}')],
    [Resp('GET /n', 'A2', rmEnrich)], [], R, ['GET /n']) and (FirstError(R) = 'E-REPONSE-INTROUVABLE'),
    'enrich sans corps : E-REPONSE-INTROUVABLE');

  // replace vers un schema du document, sans copie dans le fragment
  Check(Adapt(Doc(BasePaths, BaseDoc), [Frag('''X'':{''type'':''object''}')], [Resp('GET /a', 'C', rmReplace)], [], R, ['GET /a']),
    'replace vers un schema du document : generation');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check((Pos('function GetA: TC;', Client) > 0) and (Pos('TA = class', FileText(R.Files, 'DemoDtos.pas')) = 0),
    'replace vers un schema du document : la methode le renvoie');
  Check(not Adapt(Doc(BasePaths, BaseDoc), [Frag('''X'':{''type'':''object''}')], [Resp('GET /b', 'C', rmEnrich)], [], R, ['GET /b'])
    and (FirstError(R) = 'E-REPONSE-INTROUVABLE'), 'enrich vers un schema du document seul : E-REPONSE-INTROUVABLE');

  // Un fragment D dont le $ref vise C2 et non C n'a pas la structure du D du document
  Frg := '''A2'':{''type'':''object'',''properties'':{''d'':{''$ref'':''#/components/schemas/D''}}},' +
    '''D'':{''type'':''object'',''properties'':{''c'':{''$ref'':''#/components/schemas/C2''}}},' +
    '''C2'':{''type'':''object'',''properties'':{''z'':{''type'':''string''}}}';
  Check(not Adapt(Doc(BasePaths, BaseDoc), [Frag(Frg)], [Resp('GET /a', 'A2', rmReplace)], [], R, ['GET /a'])
    and (FirstError(R) = 'E-COLLISION'), '$ref vers un autre schema : E-COLLISION sans schemaReplacements');
  Check(Adapt(Doc(BasePaths, BaseDoc), [Frag(Frg)], [Resp('GET /a', 'A2', rmReplace)], ['D'], R, ['GET /a', 'GET /d']),
    '$ref vers un autre schema : schemaReplacements, generation');
  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Check((Pos('property C: TC2', Dtos) > 0) and (Pos('TC = class', Dtos) = 0), '$ref vers un autre schema : le D du fragment est utilise');
end;

// Substitution de type (D44) : un schema partage par un parametre, un corps et une reponse est remplace partout
procedure TestTypeSubstitution;
const
  Schemas =
    '''StairAngle'':{''enum'':[''0'',''90'']},' +
    '''S'':{''type'':''object'',''properties'':{''angle'':{''$ref'':''#/components/schemas/StairAngle''}}},' +
    '''T'':{''type'':''object'',''properties'':{''angle'':{''$ref'':''#/components/schemas/StairAngle''}}}';
var
  R: TGenResult;
  Paths, Dtos, Client: string;
begin
  Paths := '''/s'':{''get'':{''operationId'':''getS'',''parameters'':[{''name'':''angle'',''in'':''query'',''schema'':{''$ref'':''#/components/schemas/StairAngle''}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/S''}}}}}}},' +
    '''/t'':{''post'':{''operationId'':''postT'',''requestBody'':{''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/T''}}}},' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/S''}}}}}}}';

  Check(Adapt(Doc(Paths, Schemas), [], [], [], R, ['GET /s', 'POST /t']), 'sans remplacement : generation');
  Check(Pos('TStairAngle = class', FileText(R.Files, 'DemoDtos.pas')) > 0, 'sans remplacement : l''enumeration sans type devient une classe');

  Check(Adapt(Doc(Paths, Schemas), [Frag('''StairAngle'':{''type'':''string''}')], [], ['StairAngle'], R, ['GET /s', 'POST /t']),
    'StairAngle remplace par une chaine : generation');
  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check((Pos('TStairAngle', Dtos + Client) = 0), 'StairAngle remplace : plus de classe TStairAngle ni dans les DTO ni dans le client');
  Check(Pos('Angle: string', Dtos) > 0, 'StairAngle remplace : propriete des DTO de reponse et de corps de type chaine');
  Check(Pos('Angle: string', Client) > 0, 'StairAngle remplace : parametre de methode de type chaine');
end;

procedure TestErrors;
var
  R: TGenResult;
begin
  Check(not Adapt(Doc(BasePaths, BaseDoc), [Frag('''X'':{''type'':''object''}')], [Resp('GET /a', 'Absent', rmReplace)], [], R, ['GET /a'])
    and (FirstError(R) = 'E-REPONSE-INTROUVABLE'), 'schema de la reponse absent du fragment = E-REPONSE-INTROUVABLE');

  Check(not Adapt(Doc(BasePaths, BaseDoc), [Frag('''A2'':{''type'':''object'',''properties'':{''r'':{''$ref'':''#/components/schemas/Absent''}}}')],
    [Resp('GET /a', 'A2', rmReplace)], [], R, ['GET /a']) and (FirstError(R) = 'E-REPONSE-INTROUVABLE'),
    'dependance introuvable = E-REPONSE-INTROUVABLE');

  Check(not Adapt(Doc(BasePaths, BaseDoc), [Frag('''A2'':{''type'':''object''}')], [Resp('GET /zzz', 'A2', rmReplace)], [], R, ['GET /zzz'])
    and (FirstError(R) = 'E-ENDPOINT-DISPARU'), 'endpoint adapte absent du document = E-ENDPOINT-DISPARU');

  Check(not Adapt(Doc(BasePaths, BaseDoc), [Frag('''A2'':{''type'':''object''}'), Frag('''A2'':{''type'':''object''}')], [], [], R, ['GET /a'])
    and (FirstError(R) = 'E-COLLISION'), 'meme schema dans deux fragments = E-COLLISION');

  Check(not Adapt(Doc(BasePaths, BaseDoc), ['{''components'':{''schemas'':{}}}'], [], [], R, ['GET /a'])
    and (FirstError(R) = 'E-PARAM-ILLISIBLE'), 'fragment sans "openapi" = E-PARAM-ILLISIBLE');

  Check(not Adapt(Doc(BasePaths, BaseDoc), ['{ pas du json'], [], [], R, ['GET /a'])
    and (FirstError(R) = 'E-PARAM-ILLISIBLE'), 'fragment illisible = E-PARAM-ILLISIBLE');

  // Swagger 2.0 : refuse
  Check(not Adapt('{''swagger'':''2.0'',''info'':{''title'':''t'',''version'':''1''},''host'':''h'',''paths'':{},''definitions'':{}}',
    [Frag('''A2'':{''type'':''object''}')], [], [], R, []) and (FirstError(R) = 'E-PARAM-ILLISIBLE'),
    'Swagger 2.0 : adaptation refusee');
end;

procedure TestSettingsKeys;
const
  Head = '{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',';
var
  S: TSettings;
  Target: TTargetSettings;
  Code: string;

  function CodeOf(const Json: string): string;
  var
    T: TSettings;
  begin
    try
      T := ParseSettings(J(Json), 'C:\tmp');
      T.Free;
      Result := '';
    except
      on E: EGeneratorError do
        Result := E.Code + '|' + E.JsonPath;
    end;
  end;

begin
  S := ParseSettings(J(Head + '''responseFragments'':[''f1.json'',''f2.json''],''schemaReplacements'':[''C''],' +
    '''endpoints'':[{''key'':''GET /a'',''response'':{''schema'':''A2''}},{''key'':''GET /b'',''response'':{''schema'':''BPlus'',''mode'':''enrich''}},{''key'':''GET /d''}]}]}'),
    'C:\tmp');
  try
    Target := S.Targets[0];
    Check((Length(Target.ResponseFragments) = 2) and (Target.ResponseFragments[1] = 'f2.json'), 'parametrage : responseFragments lus');
    Check((Length(Target.SchemaReplacements) = 1) and (Target.SchemaReplacements[0] = 'C'), 'parametrage : schemaReplacements lus');
    Check(Length(Target.Responses) = 2, 'parametrage : deux endpoints adaptes');
    Check((Target.Responses[0].Key = 'GET /a') and (Target.Responses[0].Mode = rmReplace) and (Target.Responses[0].Schema = 'A2'),
      'parametrage : mode replace par defaut');
    Check((Target.Responses[1].Mode = rmEnrich), 'parametrage : mode enrich');
    Check(Length(Target.Keys) = 3, 'parametrage : les trois cles restent selectionnees');
  finally
    S.Free;
  end;

  Code := CodeOf(Head + '''endpoints'':[{''key'':''GET /a'',''response'':{''schema'':''A2''}}]}]}');
  Check(Code = 'E-PARAM-ILLISIBLE|targets[0].responseFragments', 'parametrage : response sans responseFragments');
  Code := CodeOf(Head + '''schemaReplacements'':[''C''],''endpoints'':''all''}]}');
  Check(Code = 'E-PARAM-ILLISIBLE|targets[0].responseFragments', 'parametrage : schemaReplacements sans responseFragments');
  Code := CodeOf(Head + '''responseFragments'':[''f.json''],''endpoints'':[{''key'':''GET /a'',''response'':{}}]}]}');
  Check(Code = 'E-PARAM-ILLISIBLE|targets[0].endpoints[0].response.schema', 'parametrage : response sans schema');
  Code := CodeOf(Head + '''responseFragments'':[''f.json''],''endpoints'':[{''key'':''GET /a'',''response'':{''schema'':''A2'',''mode'':''merge''}}]}]}');
  Check(Code = 'E-CLE-INCONNUE|targets[0].endpoints[0].response.mode', 'parametrage : mode inconnu');
  Code := CodeOf(Head + '''responseFragments'':[''f.json''],''endpoints'':[{''key'':''GET /a'',''response'':{''schema'':''A2'',''extra'':1}}]}]}');
  Check(Code = 'E-CLE-INCONNUE|targets[0].endpoints[0].response.extra', 'parametrage : cle inconnue dans response');
  Code := CodeOf(Head + '''responseFragments'':''f.json'',''endpoints'':''all''}]}');
  Check(Code = 'E-PARAM-ILLISIBLE|targets[0].responseFragments', 'parametrage : responseFragments doit etre un tableau');
end;

procedure TestProjectWithFragment;
const
  Fragment =
    '{''openapi'':''3.0.3'',''info'':{''title'':''f'',''version'':''1''},''paths'':{},''components'':{''schemas'':{' +
    '''A2'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''flag'':{''type'':''boolean''}}}}}}';
var
  Dir, SettingsFile, OutDir, FragmentFile, Text: string;
  Request: TProjectRequest;
  R: TProjectResult;
  Msg: TLogMessage;
  Found: Boolean;

  function Run(Mode: TProjectMode): TProjectResult;
  begin
    Request := Default(TProjectRequest);
    Request.SettingsFile := SettingsFile;
    Request.Mode := Mode;
    Result := RunProject(Request);
  end;

begin
  Dir := TPath.Combine(TPath.GetTempPath, 'oadg-m6-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Dir);
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    OutDir := TPath.Combine(Dir, 'out');
    FragmentFile := TPath.Combine(Dir, 'frag.json');
    TFile.WriteAllText(TPath.Combine(Dir, 'swagger.json'), J(Doc(BasePaths, BaseDoc)), TEncoding.UTF8);
    TFile.WriteAllText(SettingsFile, J(
      '{''version'':1,''swagger'':''swagger.json'',''options'':{''ClientName'':''Demo'',''ServiceOptions'':{' +
      '''SolvingMode'':''SingleClientFromOperationId'',''InterfaceGuids'':{''IService'':''{5B0F1A10-0601-4C2A-9D11-A1B2C3D4E5FF}''}}},' +
      '''targets'':[{''name'':''V3'',''outputDir'':''out'',''responseFragments'':[''frag.json''],' +
      '''endpoints'':[{''key'':''GET /a'',''response'':{''schema'':''A2''}}]}]}'), TEncoding.UTF8);

    R := Run(pmGenerate);
    Found := False;
    for Msg in R.Messages do
      if Msg.Code = 'E-FRAGMENT-MANQUANT' then
        Found := True;
    Check((R.ExitCode = 2) and Found, 'projet : fragment absent = E-FRAGMENT-MANQUANT, code 2');

    TFile.WriteAllText(FragmentFile, J(Fragment), TEncoding.UTF8);
    R := Run(pmGenerate);
    Check(R.ExitCode = 0, 'projet : generation avec fragment');
    Text := TFile.ReadAllText(TPath.Combine(OutDir, 'DemoDtos.pas'), TEncoding.UTF8);
    Check(Pos('TA2 = class', Text) > 0, 'projet : le DTO vient du fragment');
    Found := False;
    for Msg in R.Messages do
      if Msg.Code = 'W-REPONSE-DERIVE' then
        Found := True;
    Check(Found and (R.ExitCode = 0), 'projet : W-REPONSE-DERIVE sans faire echouer');

    Check(Run(pmCheck).ExitCode = 0, 'projet : -check identique');

    // Un octet du fragment qui change la sortie : -check echoue
    TFile.WriteAllText(FragmentFile, J(Fragment).Replace('flag', 'flog'), TEncoding.UTF8);
    Check(Run(pmCheck).ExitCode = 1, 'projet : un octet du fragment change la sortie, -check echoue');
    // Un octet qui ne la change pas (espace en tete, nom d'origine) : -check passe
    TFile.WriteAllText(FragmentFile, ' ' + J(Fragment), TEncoding.UTF8);
    Check(Run(pmCheck).ExitCode = 0, 'projet : un octet du fragment sans effet sur la sortie, -check passe');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure RunResponseTests;
begin
  Writeln;
  Writeln('--- Adaptation des reponses (M6a) ---');
  TestReplace;
  TestSharedAndOrphan;
  TestEnrich;
  TestReplacementsAndCollisions;
  TestReplaceExtensions;
  TestTypeSubstitution;
  TestErrors;
  TestSettingsKeys;
  TestProjectWithFragment;
end;

end.
