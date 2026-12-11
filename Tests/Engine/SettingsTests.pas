unit SettingsTests;

{ Tests du jalon M3 : cles d'endpoint, selection et elagage, parametrage, mode strict, projet (generation et -check). }

interface

procedure RunSettingsTests;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON,
  OpenApiGen.Options,
  OpenApiGen.Logging,
  OpenApiGen.Output,
  OpenApiGen.Engine,
  OpenApiGen.EndpointKeys,
  OpenApiGen.Selection,
  OpenApiGen.Settings,
  OpenApiGen.Project,
  TestSupport;

const
  Petstore3 = 'Tests\Ref\specs\petstore3.json';
  Petstore2 = 'Tests\Ref\specs\petstore2.json';

procedure AddGuids(Options: TBuilderOptions);
const
  Names: array[0..4] of string = ('IService', 'IPetService', 'IStoreService', 'IUserService', 'IDemoService');
var
  I: Integer;
begin
  for I := Low(Names) to High(Names) do
    Options.ServiceOptions.InterfaceGuids.AddOrSetValue(Names[I],
      Format('{5B0F1A10-01%.2d-4C2A-9D11-A1B2C3D4E5FF}', [I]));
end;

// Genere en mode parametrage un document en memoire
function RunSel(const Content: string; const Keys: array of string; All: Boolean; WithGuids: Boolean = True;
  Mode: TServiceSolvingMode = SingleClientFromOperationId): TGenResult;
var
  Options: TBuilderOptions;
  Request: TGenRequest;
  I: Integer;
begin
  Options := TBuilderOptions.Create;
  try
    Options.ClientName := 'Demo';
    Options.ServiceOptions.SolvingMode := Mode;
    if WithGuids then
      AddGuids(Options);
    Request := Default(TGenRequest);
    Request.InputDocument := '(memoire)';
    Request.Options := Options;
    Request.Reader := TMemoryReader.Create(Content);
    Request.Selection.Enabled := True;
    Request.Selection.All := All;
    Request.Selection.TargetName := 'T';
    SetLength(Request.Selection.Keys, Length(Keys));
    for I := 0 to High(Keys) do
      Request.Selection.Keys[I] := Keys[I];
    Result := OpenApiGen.Engine.Run(Request);
  finally
    Options.Free;
  end;
end;

function SettingsCode(const Json: string): string;
var
  S: TSettings;
begin
  try
    S := ParseSettings(J(Json), 'C:\tmp');
    S.Free;
    Result := '';
  except
    on E: EGeneratorError do
      Result := E.Code + '|' + E.JsonPath;
  end;
end;

procedure TestKeys;
var
  Key: string;
begin
  Check(EndpointKey('get', '/pets/{id}/') = 'GET /pets/{id}', 'cle : methode en majuscules, sans / final');
  Check(EndpointKey('GET', '/') = 'GET /', 'cle : la racine garde son /');
  Check(TryNormalizeKey('  post   /a/b/ ', Key) and (Key = 'POST /a/b'), 'cle saisie normalisee');
  Check(not TryNormalizeKey('GET', Key) and not TryNormalizeKey('GET pets', Key), 'cle saisie invalide refusee');
  Check(LogicalKey('GET /api/v3/escaliers/hauteurs-valides/{modele}/{angle}') = 'GET /escaliers/hauteurs-valides/{}/{}',
    'cle logique : sans /api/v3, {x} reduit a {}');
  Check(LogicalKey('GET /escaliers/{a}') = 'GET /escaliers/{}', 'cle logique d''un swagger edite');
  Check(LogicalKey('GET /api/latest/x') = 'GET /x', 'cle logique : latest');
  Check(LogicalKey('GET /api/other/x') = 'GET /api/other/x', 'cle logique : seuls v1 v2 v3 latest sont retires');
  Check((KeyVersion('GET /api/V2/x') = 'v2') and (KeyVersion('GET /api/latest/x') = 'latest') and (KeyVersion('GET /api/x/{id}') = '') and
    (KeyVersion('GET /x') = ''), 'version d''une cle');
end;

procedure TestSelection;
var
  Content: string;
  R: TGenResult;
  All, Sub: string;
  Listed: TListResult;
  Request: TGenRequest;
begin
  Content := TFile.ReadAllText(Petstore3, TEncoding.UTF8);

  Request := Default(TGenRequest);
  Request.InputDocument := '(memoire)';
  Request.Reader := TMemoryReader.Create(Content);
  Listed := ListEndpointsOf(Request);
  Check(Listed.Success and (Length(Listed.Endpoints) = 12), 'lister : 12 operations (le noeud parameters n''est pas une operation)');
  Check(Listed.Endpoints[0].Key = 'POST /pet', 'lister : ordre du swagger');

  R := RunSel(Content, [], True);
  Check(R.Success, 'tous les endpoints : generation reussie');
  All := FileText(R.Files, 'DemoDtos.pas');
  Check((Pos('TPet', All) > 0) and (Pos('TOrder', All) > 0) and (Pos('TCategory', All) > 0), 'tous les endpoints : tous les DTO');

  R := RunSel(Content, ['POST /store/order'], False);
  Check(R.Success, 'un endpoint : generation reussie');
  Sub := FileText(R.Files, 'DemoDtos.pas');
  Check((Pos('TOrder', Sub) > 0) and (Pos('TPet', Sub) = 0) and (Pos('TUser', Sub) = 0) and (Pos('TCategory', Sub) = 0),
    'elagage : seuls les schemas atteignables sont generes');
  Check(Pos('PlaceOrder', FileText(R.Files, 'DemoClient.pas')) > 0, 'un endpoint : la methode choisie est generee');
  Check(Pos('GetPetById', FileText(R.Files, 'DemoClient.pas')) = 0, 'un endpoint : les autres methodes ne le sont pas');

  // Un chemin dont seule une operation est cochee garde ses parametres de chemin
  R := RunSel(Content, ['GET /pet/{petId}'], False);
  Check(R.Success and (Pos('TPet', FileText(R.Files, 'DemoDtos.pas')) > 0) and (Pos('TCategory', FileText(R.Files, 'DemoDtos.pas')) > 0),
    'elagage : la fermeture transitive (Pet -> Category, Tag) est conservee');

  // Ecart d'une cle saisie avec/sans / final et casse de la methode : normalisee par le parametrage, exacte ici
  R := RunSel(Content, ['GET /nope', 'POST /absent'], False);
  Check(not R.Success and (R.ExitCode = 2), 'endpoint disparu : echec, code 2');
  Check(HasCode(R.Messages, 'E-ENDPOINT-DISPARU') and (FindMessage(R.Messages, 'E-ENDPOINT-DISPARU').EndpointKey = 'GET /nope'),
    'endpoint disparu : message avec la cle');
  Check(Length(R.Messages) = 2, 'endpoint disparu : un message par endpoint absent');
  Check(FindMessage(R.Messages, 'E-ENDPOINT-DISPARU').Target = 'T', 'les messages portent le nom de la cible');
end;

procedure TestSettingsErrors;
const
  Ok = '{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',''endpoints'':''all''}]}';
begin
  Check(SettingsCode(Ok) = '', 'parametrage valide');
  Check(SettingsCode('{ pas du json') = 'E-PARAM-ILLISIBLE|', 'JSON invalide : E-PARAM-ILLISIBLE');
  Check(SettingsCode('[]') = 'E-PARAM-ILLISIBLE|$', 'racine non objet : E-PARAM-ILLISIBLE');
  Check(SettingsCode('{''swagger'':''s.json'',''targets'':[]}').StartsWith('E-VERSION'), 'version absente : E-VERSION');
  Check(SettingsCode('{''version'':2,''swagger'':''s.json'',''targets'':[]}') = 'E-VERSION|version', 'version trop recente : E-VERSION');
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''outputt'':1,''targets'':[]}') = 'E-CLE-INCONNUE|outputt',
    'cle inconnue a la racine : E-CLE-INCONNUE avec chemin');
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',''endpoints'':''all'',''output'':{''eol'':''lf''}}]}') =
    'E-CLE-INCONNUE|targets[0].output.eol', 'cle inconnue dans output : chemin targets[0].output.eol');
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',''units'':{''clien'':''x''},''endpoints'':''all''}]}') =
    'E-CLE-INCONNUE|targets[0].units.clien', 'cle inconnue dans units');
  Check(SettingsCode('{''version'':1,''swagger'':null,''targets'':[]}').StartsWith('E-PARAM-ILLISIBLE'), 'null refuse');
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''options'':{''Nope'':1},''targets'':[{''name'':''A'',''outputDir'':''o'',''endpoints'':''all''}]}') =
    'E-CLE-INCONNUE|options', 'option inconnue : E-CLE-INCONNUE');
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',''endpoints'':[{''key'':''GET''}]}]}') =
    'E-PARAM-ILLISIBLE|targets[0].endpoints[0].key', 'cle d''endpoint mal formee');
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',''endpoints'':[{''key'':''GET /a'',''retry'':{}}]}]}') =
    'E-CLE-INCONNUE|targets[0].endpoints[0].retry', 'cle d''endpoint inconnue');
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',''endpoints'':[{''key'':''GET /a''},{''key'':''get /a/''}]}]}') =
    'E-ENDPOINT-DOUBLON|targets[0].endpoints[1].key', 'meme endpoint deux fois : E-ENDPOINT-DOUBLON');
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',''endpoints'':[{''key'':''GET /api/v2/x/{id}''},{''key'':''GET /api/v3/x/{name}''}]}]}') =
    'E-VERSION-MELANGEE|targets[0].endpoints[1].key', 'meme cle logique en V2 et V3 : E-VERSION-MELANGEE');
  // meme cle logique et meme version : deux endpoints de l'API qui ne different que par le nom d'un parametre
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',''endpoints'':[{''key'':''PUT /api/x/{id}''},{''key'':''PUT /api/x/{numero}''}]}]}') = '',
    'meme cle logique, meme version : accepte');
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',''endpoints'':[{''key'':''PUT /api/v2/x/{id}''},{''key'':''PUT /api/v2/x/{n}''},{''key'':''PUT /api/v3/x/{id}''}]}]}') =
    'E-VERSION-MELANGEE|targets[0].endpoints[2].key', 'meme cle logique : une autre version reste E-VERSION-MELANGEE');
  // D17 revisee : plusieurs cibles peuvent partager des endpoints
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',''endpoints'':[{''key'':''GET /a''}]},{''name'':''B'',''outputDir'':''p'',''endpoints'':[{''key'':''GET /a''}]}]}') = '',
    'un endpoint dans deux cibles : accepte');
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',''endpoints'':''all''},{''name'':''B'',''outputDir'':''p'',''endpoints'':''all''}]}') = '',
    'deux cibles "all" : accepte');
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',''endpoints'':''all''},{''name'':''B'',''outputDir'':''p'',''endpoints'':[{''key'':''GET /a''}]}]}') = '',
    'une cible "all" et une liste : accepte');
  Check(SettingsCode('{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',''endpoints'':''all''},{''name'':''A'',''outputDir'':''p'',''endpoints'':[]}]}').StartsWith('E-PARAM-ILLISIBLE'),
    'nom de cible en double');
end;

const
  BadBody =
    '{''openapi'':''3.0.3'',''info'':{''title'':''t'',''version'':''1''},''servers'':[{''url'':''http://h/''}],' +
    '''paths'':{''/ok'':{''get'':{''operationId'':''getOk'',''responses'':{''200'':{''description'':''ok''}}}},' +
    '''/up'':{''post'':{''operationId'':''upload'',''requestBody'':{''content'':{''multipart/form-data'':{''schema'':{''type'':''object''}}}},' +
    '''responses'':{''200'':{''description'':''ok''}}}}}}';

  BadSchema =
    '{''openapi'':''3.0.3'',''info'':{''title'':''t'',''version'':''1''},''servers'':[{''url'':''http://h/''}],' +
    '''paths'':{''/g'':{''get'':{''operationId'':''getG'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Good''}}}}}}},' +
    '''/b'':{''get'':{''operationId'':''getB'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Bad''}}}}}}}},' +
    '''components'':{''schemas'':{''Good'':{''type'':''object'',''properties'':{''a'':{''type'':''string''}}},' +
    '''Bad'':{''type'':''object'',''properties'':{''x'':{''$ref'':''#/components/schemas/Nope''}}}}}}';

  Collisions =
    '{''openapi'':''3.0.3'',''info'':{''title'':''t'',''version'':''1''},''servers'':[{''url'':''http://h/''}],' +
    '''paths'':{''/a'':{''get'':{''operationId'':''getThing'',''responses'':{''200'':{''description'':''ok''}}}},' +
    '''/b'':{''get'':{''operationId'':''GetThing'',''responses'':{''200'':{''description'':''ok''}}}}}}';

  TypeCollision =
    '{''openapi'':''3.0.3'',''info'':{''title'':''t'',''version'':''1''},''servers'':[{''url'':''http://h/''}],' +
    '''paths'':{''/a'':{''get'':{''operationId'':''getA'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Foo_bar''}}}}}}},' +
    '''/b'':{''get'':{''operationId'':''getB'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/FooBar''}}}}}}}},' +
    '''components'':{''schemas'':{''Foo_bar'':{''type'':''object'',''properties'':{''a'':{''type'':''string''}}},' +
    '''FooBar'':{''type'':''object'',''properties'':{''b'':{''type'':''integer''}}}}}}';

procedure TestStrictMode;
var
  R: TGenResult;
  Msg: TLogMessage;
begin
  // Mode historique : l'endpoint illisible est ignore avec un avertissement
  R := Default(TGenResult);
  begin
    var Options := TBuilderOptions.Create;
    try
      var Request := Default(TGenRequest);
      Request.InputDocument := '(memoire)';
      Request.Options := Options;
      Request.Reader := TMemoryReader.Create(J(BadBody));
      R := OpenApiGen.Engine.Run(Request);
    finally
      Options.Free;
    end;
  end;
  Check(R.Success and (Length(R.Messages) = 1) and (R.Messages[0].Level = llWarning), 'mode historique : endpoint illisible = avertissement, succes');

  R := RunSel(J(BadBody), ['GET /ok', 'POST /up'], False);
  Msg := FindMessage(R.Messages, 'E-ENDPOINT-NON-GENERE');
  Check(not R.Success and (R.ExitCode = 2) and (Msg.EndpointKey = 'POST /up'), 'mode parametrage : endpoint illisible coche = E-ENDPOINT-NON-GENERE avec sa cle');

  R := RunSel(J(BadBody), ['GET /ok'], False);
  Check(R.Success, 'l''endpoint illisible non coche n''empeche rien');

  R := RunSel(J(BadSchema), ['GET /g'], False);
  Check(R.Success and (Pos('TBad', FileText(R.Files, 'DemoDtos.pas')) = 0), 'schema illisible inatteignable : ignore sans avertissement');
  Check(Length(R.Messages) = 0, 'schema illisible inatteignable : aucun message');

  R := RunSel(J(BadSchema), ['GET /g', 'GET /b'], False);
  Msg := FindMessage(R.Messages, 'E-ENDPOINT-NON-GENERE');
  Check(not R.Success and (Msg.EndpointKey = 'GET /b') and (Msg.JsonPath = 'components.schemas.Bad'),
    'schema illisible atteignable : erreur avec l''endpoint et le chemin du schema');

  R := RunSel(J(Collisions), [], True);
  Msg := FindMessage(R.Messages, 'E-COLLISION');
  Check(not R.Success and (Pos('/a', Msg.Text) > 0) and (Pos('/b', Msg.Text) > 0), 'collision de noms de methodes : E-COLLISION nomme les deux endpoints');

  R := RunSel(J(TypeCollision), [], True);
  Check(not R.Success and HasCode(R.Messages, 'E-COLLISION'), 'collision de DTO de structure differente : E-COLLISION');

  R := RunSel(TFile.ReadAllText(Petstore3, TEncoding.UTF8), [], True, False);
  Check(not R.Success and HasCode(R.Messages, 'E-GUID'), 'GUID d''interface absent : E-GUID');

  R := Default(TGenResult);
  begin
    var Options := TBuilderOptions.Create;
    try
      Options.ServiceOptions.InterfaceGuids.Add('IService', 'pas-un-guid');
      var Request := Default(TGenRequest);
      Request.InputDocument := '(memoire)';
      Request.Options := Options;
      Request.Reader := TMemoryReader.Create(TFile.ReadAllText(Petstore3, TEncoding.UTF8));
      Request.Selection.Enabled := True;
      Request.Selection.All := True;
      R := OpenApiGen.Engine.Run(Request);
    finally
      Options.Free;
    end;
  end;
  Check(not R.Success and HasCode(R.Messages, 'E-GUID'), 'GUID d''interface invalide : E-GUID');

  R := RunSel('{ pas du json', [], True);
  Check(not R.Success and HasCode(R.Messages, 'E-SWAGGER-ILLISIBLE') and (R.ExitCode = 2), 'swagger illisible : E-SWAGGER-ILLISIBLE');
  R := RunSel('{"openapi":"4.0.0"}', [], True);
  Check(not R.Success and HasCode(R.Messages, 'E-SWAGGER-ILLISIBLE'), 'version OpenAPI non geree : E-SWAGGER-ILLISIBLE');
  R := RunSel(TFile.ReadAllText(Petstore3, TEncoding.UTF8).Replace('"3.0.3"', '"3.1.0"'), [], True);
  Check(R.Success and HasCode(R.Messages, 'W-3.1'), 'OpenAPI 3.1 : avertissement W-3.1');
end;

procedure TestUnitNames;
var
  R: TGenResult;
  Options: TBuilderOptions;
  Request: TGenRequest;
begin
  Options := TBuilderOptions.Create;
  try
    AddGuids(Options);
    Options.UnitNames.ClientUnit := 'Api.V3.Demo.Client';
    Options.UnitNames.ModelUnit := 'Api.V3.Demo.Modele';
    Options.UnitNames.JsonUnit := 'Api.V3.Demo.Json';
    Request := Default(TGenRequest);
    Request.InputDocument := '(memoire)';
    Request.Options := Options;
    Request.Reader := TMemoryReader.Create(TFile.ReadAllText(Petstore3, TEncoding.UTF8));
    Request.Selection.Enabled := True;
    Request.Selection.All := True;
    R := OpenApiGen.Engine.Run(Request);
  finally
    Options.Free;
  end;
  Check(R.Success and (Length(R.Files) = 3), 'noms d''unites a points : generation reussie');
  Check(FileText(R.Files, 'Api.V3.Demo.Client.pas') <> '', 'noms d''unites a points : fichier Api.V3.Demo.Client.pas');
  Check(FileText(R.Files, 'Api.V3.Demo.Modele.pas').StartsWith('unit Api.V3.Demo.Modele;'), 'noms d''unites a points : en-tete de l''unite');
  Check(Pos('Api.V3.Demo.Modele', FileText(R.Files, 'Api.V3.Demo.Json.pas')) > 0, 'noms d''unites a points : les uses suivent');
end;

// Dossier de projet temporaire : swagger, parametrage, dossier de sortie
type
  TTempProject = class
  public
    Dir: string;
    Settings: string;
    Out: string;
    constructor Create(const SettingsJson: string);
    destructor Destroy; override;
  end;

constructor TTempProject.Create(const SettingsJson: string);
begin
  inherited Create;
  Dir := TPath.Combine(TPath.GetTempPath, 'oadg-m3-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Dir);
  TFile.Copy(Petstore3, TPath.Combine(Dir, 'swagger.json'));
  Settings := TPath.Combine(Dir, 'settings.json');
  TFile.WriteAllText(Settings, J(SettingsJson), TEncoding.UTF8);
  Out := TPath.Combine(Dir, 'out');
end;

destructor TTempProject.Destroy;
begin
  if TDirectory.Exists(Dir) then
    TDirectory.Delete(Dir, True);
  inherited;
end;

function RunMode(const P: TTempProject; Mode: TProjectMode): TProjectResult;
var
  Request: TProjectRequest;
begin
  Request := Default(TProjectRequest);
  Request.SettingsFile := P.Settings;
  Request.Mode := Mode;
  Result := RunProject(Request);
end;

function StatusOf(const R: TProjectResult; const FileName: string): TFileStatus;
var
  Item: TFileReport;
begin
  for Item in R.Files do
    if SameText(Item.FileName, FileName) then
      Exit(Item.Status);
  Result := fsUnchanged;
  Check(False, 'fichier absent du rapport : ' + FileName);
end;

const
  ProjectSettings =
    '{''version'':1,''swagger'':''swagger.json'',' +
    '''options'':{''ClientName'':''Demo'',''ServiceOptions'':{''SolvingMode'':''MultipleClientsFromFirstTagAndOperationId'',' +
    '''InterfaceGuids'':{''IPetService'':''{5B0F1A10-0101-4C2A-9D11-A1B2C3D4E501}'',''IStoreService'':''{5B0F1A10-0102-4C2A-9D11-A1B2C3D4E502}'',' +
    '''IUserService'':''{5B0F1A10-0103-4C2A-9D11-A1B2C3D4E503}''}}},' +
    '''targets'':[{''name'':''V3'',''outputDir'':''out'',''endpoints'':''all''}]}';

procedure TestProject;
var
  P: TTempProject;
  R: TProjectResult;
  FileName: string;
  Bytes: TBytes;
begin
  P := TTempProject.Create(ProjectSettings);
  try
    R := RunMode(P, pmCheck);
    Check((R.ExitCode = 1) and (StatusOf(R, 'DemoClient.pas') = fsMissing) and not TDirectory.Exists(P.Out),
      'verification sans sortie : fichiers absents, code 1, rien n''est ecrit');

    R := RunMode(P, pmGenerate);
    Check((R.ExitCode = 0) and (Length(R.Files) = 3) and (StatusOf(R, 'DemoDtos.pas') = fsWritten), 'generation : 3 fichiers ecrits');

    R := RunMode(P, pmGenerate);
    Check((R.ExitCode = 0) and (StatusOf(R, 'DemoDtos.pas') = fsUnchanged), 'generation : un fichier identique n''est pas reecrit');

    R := RunMode(P, pmCheck);
    Check((R.ExitCode = 0) and (StatusOf(R, 'DemoClient.pas') = fsIdentical), 'verification : identique, code 0');

    // Un octet change
    FileName := TPath.Combine(P.Out, 'DemoDtos.pas');
    Bytes := TFile.ReadAllBytes(FileName);
    Bytes[High(Bytes) - 5] := Bytes[High(Bytes) - 5] xor 1;
    TFile.WriteAllBytes(FileName, Bytes);
    R := RunMode(P, pmCheck);
    Check((R.ExitCode = 1) and (StatusOf(R, 'DemoDtos.pas') = fsDiffers), 'verification : un octet different, code 1');
    R := RunMode(P, pmCheck);
    Check(TFile.ReadAllBytes(FileName)[High(Bytes) - 5] = Bytes[High(Bytes) - 5], 'verification : n''ecrit jamais');
    R := RunMode(P, pmGenerate);
    Check((R.ExitCode = 0) and (StatusOf(R, 'DemoDtos.pas') = fsWritten), 'generation : reecrit un fichier different');

    // Fins de ligne
    FileName := TPath.Combine(P.Out, 'DemoJson.pas');
    TFile.WriteAllText(FileName, TFile.ReadAllText(FileName, TEncoding.UTF8).Replace(#13#10, #10), TEncoding.UTF8);
    // WriteAllText avec TEncoding.UTF8 ajoute un BOM : on le retire pour ne changer que les fins de ligne
    Bytes := TFile.ReadAllBytes(FileName);
    if (Length(Bytes) > 3) and (Bytes[0] = $EF) then
      TFile.WriteAllBytes(FileName, Copy(Bytes, 3, Length(Bytes) - 3));
    R := RunMode(P, pmCheck);
    Check((R.ExitCode = 1) and (StatusOf(R, 'DemoJson.pas') = fsEolOnly), 'verification : ecart limite aux fins de ligne signale');
    RunMode(P, pmGenerate);

    // Fichier manquant, fichier en trop
    TFile.Delete(TPath.Combine(P.Out, 'DemoClient.pas'));
    TFile.WriteAllText(TPath.Combine(P.Out, 'Helpers.pas'), 'unit Helpers;');
    R := RunMode(P, pmCheck);
    Check((R.ExitCode = 1) and (StatusOf(R, 'DemoClient.pas') = fsMissing), 'verification : fichier absent = ecart');
    RunMode(P, pmGenerate);
    R := RunMode(P, pmCheck);
    Check((R.ExitCode = 0) and TFile.Exists(TPath.Combine(P.Out, 'Helpers.pas')) and (Length(R.Files) = 3), 'fichiers en trop ignores');
  finally
    P.Free;
  end;
end;

procedure TestProjectErrors;
var
  P: TTempProject;
  R: TProjectResult;
  Request: TProjectRequest;
begin
  Request := Default(TProjectRequest);
  Request.SettingsFile := 'Tests\Engine\n-existe-pas.json';
  R := RunProject(Request);
  Check((R.ExitCode = 2) and HasCode(R.Messages, 'E-PARAM-ILLISIBLE'), 'parametrage absent : E-PARAM-ILLISIBLE, code 2');

  P := TTempProject.Create(ProjectSettings.Replace('swagger.json', 'absent.json'));
  try
    R := RunMode(P, pmCheck);
    Check((R.ExitCode = 2) and HasCode(R.Messages, 'E-SWAGGER-ILLISIBLE'), 'swagger absent : E-SWAGGER-ILLISIBLE, code 2');
  finally
    P.Free;
  end;

  P := TTempProject.Create(ProjectSettings.Replace('''endpoints'':''all''', '''endpoints'':[{''key'':''GET /nope''}]').Replace('''', '"'));
  try
    R := RunMode(P, pmCheck);
    Check((R.ExitCode = 2) and HasCode(R.Messages, 'E-ENDPOINT-DISPARU'), 'endpoint coche absent du swagger : erreur, code 2');
  finally
    P.Free;
  end;

  // Sortie impossible : le dossier de sortie est un fichier
  P := TTempProject.Create(ProjectSettings);
  try
    TFile.WriteAllText(P.Out, 'je suis un fichier');
    R := RunMode(P, pmGenerate);
    Check((R.ExitCode = 2) and HasCode(R.Messages, 'E-ECRITURE'), 'ecriture impossible : E-ECRITURE, code 2');
  finally
    P.Free;
  end;

  // Deux cibles qui ecrivent les memes fichiers
  P := TTempProject.Create(
    '{''version'':1,''swagger'':''swagger.json'',''options'':{''ClientName'':''Demo'',''ServiceOptions'':{''SolvingMode'':''MultipleClientsFromFirstTagAndOperationId'',' +
    '''InterfaceGuids'':{''IPetService'':''{5B0F1A10-0101-4C2A-9D11-A1B2C3D4E501}'',''IStoreService'':''{5B0F1A10-0102-4C2A-9D11-A1B2C3D4E502}'',' +
    '''IUserService'':''{5B0F1A10-0103-4C2A-9D11-A1B2C3D4E503}''}}},' +
    '''targets'':[{''name'':''A'',''outputDir'':''out'',''endpoints'':[{''key'':''GET /pet/{petId}''}]},' +
    '{''name'':''B'',''outputDir'':''out'',''endpoints'':[{''key'':''POST /user''}]}]}');
  try
    R := RunMode(P, pmCheck);
    Check((R.ExitCode = 2) and HasCode(R.Messages, 'E-COLLISION'), 'deux cibles ecrivent le meme fichier : E-COLLISION');
  finally
    P.Free;
  end;

  // D17 revisee : deux cibles partagent un endpoint et ecrivent dans des dossiers differents
  P := TTempProject.Create(
    '{''version'':1,''swagger'':''swagger.json'',''options'':{''ClientName'':''Demo'',''ServiceOptions'':{''SolvingMode'':''MultipleClientsFromFirstTagAndOperationId'',' +
    '''InterfaceGuids'':{''IPetService'':''{5B0F1A10-0101-4C2A-9D11-A1B2C3D4E501}'',''IStoreService'':''{5B0F1A10-0102-4C2A-9D11-A1B2C3D4E502}'',' +
    '''IUserService'':''{5B0F1A10-0103-4C2A-9D11-A1B2C3D4E503}''}}},' +
    '''targets'':[{''name'':''A'',''outputDir'':''outA'',''endpoints'':[{''key'':''GET /pet/{petId}''}]},' +
    '{''name'':''B'',''outputDir'':''outB'',''endpoints'':[{''key'':''GET /pet/{petId}''},{''key'':''POST /user''}]}]}');
  try
    R := RunMode(P, pmGenerate);
    Check(R.ExitCode = 0, 'endpoint partage par deux cibles : generation, code 0');
    Check((Length(TDirectory.GetFiles(TPath.Combine(P.Dir, 'outA'), '*.pas')) = 3) and
      (Length(TDirectory.GetFiles(TPath.Combine(P.Dir, 'outB'), '*.pas')) = 3), 'endpoint partage : trois unites par cible');
    Check(TFile.ReadAllText(TPath.Combine(P.Dir, 'outA\DemoClient.pas')).Contains('GetPetById') and
      TFile.ReadAllText(TPath.Combine(P.Dir, 'outB\DemoClient.pas')).Contains('GetPetById'), 'endpoint partage : present dans les deux clients');
    R := RunMode(P, pmCheck);
    Check(R.ExitCode = 0, 'endpoint partage : -check 0 apres generation');
  finally
    P.Free;
  end;
end;

procedure TestSwagger2Selection;
var
  R: TGenResult;
  Content: string;
begin
  Content := TFile.ReadAllText(Petstore2, TEncoding.UTF8);
  R := RunSel(Content, ['POST /store/order'], False);
  Check(R.Success and (Pos('TPet', FileText(R.Files, 'DemoDtos.pas')) = 0) and (Pos('TOrder', FileText(R.Files, 'DemoDtos.pas')) > 0),
    'Swagger 2.0 : elagage des definitions');
  R := RunSel(Content, ['GET /absent'], False);
  Check(HasCode(R.Messages, 'E-ENDPOINT-DISPARU'), 'Swagger 2.0 : endpoint disparu');
end;

procedure RunSettingsTests;
begin
  TestKeys;
  TestSelection;
  TestSettingsErrors;
  TestStrictMode;
  TestUnitNames;
  TestSwagger2Selection;
  TestProject;
  TestProjectErrors;
end;

end.
