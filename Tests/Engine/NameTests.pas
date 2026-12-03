unit NameTests;

{ Tests du jalon M6b : tables de noms de la cible (names), noms imposes par endpoint (service, method, params),
  E-MAPPING-INUTILE, collisions, cles du parametrage, projet complet. }

interface

procedure RunNameTests;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Generics.Collections,
  OpenApiGen.Options,
  OpenApiGen.Logging,
  OpenApiGen.Output,
  OpenApiGen.Engine,
  OpenApiGen.Settings,
  OpenApiGen.Project,
  TestSupport;

const
  // A : parametre de requete page_size ; B : corps et reponse Pet ; C : parametre de chemin id
  NamesDoc =
    '{''openapi'':''3.0.3'',''info'':{''title'':''t'',''version'':''1''},''servers'':[{''url'':''http://h/''}],''paths'':{' +
    '''/a'':{''get'':{''operationId'':''getA'',''parameters'':[{''name'':''page_size'',''in'':''query'',''schema'':{''type'':''integer''}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/A''}}}}}}},' +
    '''/b'':{''post'':{''operationId'':''createB'',''requestBody'':{''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}},' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}}}}},' +
    '''/c/{id}'':{''get'':{''operationId'':''getC'',''parameters'':[{''name'':''id'',''in'':''path'',''required'':true,''schema'':{''type'':''integer''}},' +
    '{''name'':''page_size'',''in'':''query'',''schema'':{''type'':''integer''}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/A''}}}}}}}},' +
    '''components'':{''schemas'':{''A'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''}}},' +
    '''Pet'':{''type'':''object'',''properties'':{''name'':{''type'':''string''}}}}}}';

type
  TConfigure = reference to procedure(O: TBuilderOptions);

function Gen(Configure: TConfigure; out R: TGenResult): Boolean;
var
  Options: TBuilderOptions;
  Request: TGenRequest;
begin
  Options := TBuilderOptions.Create;
  try
    Options.ClientName := 'Demo';
    Options.ServiceOptions.SolvingMode := SingleClientFromOperationId;
    Options.ServiceOptions.InterfaceGuids.AddOrSetValue('IService', '{5B0F1A10-0701-4C2A-9D11-A1B2C3D4E5FF}');
    Options.ServiceOptions.InterfaceGuids.AddOrSetValue('IExtraService', '{5B0F1A10-0702-4C2A-9D11-A1B2C3D4E5FF}');
    if Assigned(Configure) then
      Configure(Options);
    Request := Default(TGenRequest);
    Request.InputDocument := '(memoire)';
    Request.Options := Options;
    Request.Reader := TMemoryReader.Create(J(NamesDoc));
    Request.Selection.Enabled := True;
    Request.Selection.All := True;
    Request.Selection.TargetName := 'T';
    R := OpenApiGen.Engine.Run(Request);
    Result := R.Success;
  finally
    Options.Free;
  end;
end;

function Names(const Key: string; Options: TBuilderOptions): TEndpointNames;
begin
  Result := TEndpointNames.Create;
  Options.ServiceOptions.EndpointNames.Add(Key, Result);
end;

function ErrorsWith(const R: TGenResult; const Code: string): Integer;
var
  Msg: TLogMessage;
begin
  Result := 0;
  for Msg in R.Messages do
    if (Msg.Level = llError) and (Msg.Code = Code) then
      Inc(Result);
end;

procedure TestTables;
var
  R: TGenResult;
  Dtos, Client: string;
begin
  Check(Gen(nil, R), 'noms par defaut : generation');
  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check((Pos('TPet = class', Dtos) > 0) and (Pos('function GetA(', Client) > 0) and (Pos('PageSize', Client) > 0), 'noms par defaut : TPet, GetA, PageSize');

  Check(Gen(procedure(O: TBuilderOptions)
    begin
      O.DtoOptions.ClassNaming.Require('Pet', 'TAnimal');
      O.ServiceOptions.MethodNaming.Require('getA', 'FetchA');
      O.ServiceOptions.ParamNaming.Require('page_size', 'Taille');
    end, R), 'tables : generation');
  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check((Pos('TAnimal = class', Dtos) > 0) and (Pos('TPet', Dtos + Client) = 0), 'names.schema : le DTO prend le nom impose, valeur = nom final complet');
  Check((Pos('function FetchA(', Client) > 0) and (Pos('function GetA(', Client) = 0), 'names.method : la methode prend le nom impose');
  Check((Pos('Taille: ', Client) > 0) and (Pos('PageSize', Client) = 0), 'names.param : le parametre prend le nom impose, pour tous les endpoints');
end;

procedure TestEndpointNames;
var
  R: TGenResult;
  Client: string;
begin
  Check(Gen(procedure(O: TBuilderOptions)
    var
      N: TEndpointNames;
    begin
      N := Names('GET /a', O);
      N.Method := 'Lister';
      N.Params.Add('page_size', 'Taille');
      N := Names('GET /c/{id}', O);
      N.Service := 'Extra';
    end, R), 'par endpoint : generation');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check(Pos('function Lister(', Client) > 0, 'par endpoint : methode imposee');
  Check((Pos('Taille: ', Client) > 0) and (Pos('PageSize: ', Client) > 0), 'par endpoint : le parametre n''est renomme que pour son endpoint (GET /c garde PageSize)');
  Check((Pos('IExtraService', Client) > 0) and (Pos('IService', Client) > 0), 'par endpoint : le service impose cree sa propre interface');
  Check(Pos('function GetC(', Client) > 0, 'par endpoint : un endpoint sans nom impose garde ses noms');

  // Le nom du corps ("Body") est un parametre comme un autre
  Check(Gen(procedure(O: TBuilderOptions)
    begin
      Names('POST /b', O).Params.Add('Body', 'Animal');
    end, R), 'par endpoint : parametre Body, generation');
  Check(Pos('Animal: ', FileText(R.Files, 'DemoClient.pas')) > 0, 'par endpoint : le corps prend le nom impose');
end;

procedure TestUnused;
var
  R: TGenResult;
  Msg: TLogMessage;
begin
  Check(not Gen(procedure(O: TBuilderOptions)
    begin
      O.DtoOptions.ClassNaming.Require('Nope', 'TNope');
      O.ServiceOptions.MethodNaming.Require('getZ', 'Z');
      O.ServiceOptions.ParamNaming.Require('absent', 'Q');
      O.ServiceOptions.ServiceNaming.Require('absent', 'Q');
    end, R), 'entrees inutiles : refusees');
  Check(ErrorsWith(R, 'E-MAPPING-INUTILE') = 4, 'entrees inutiles : une erreur par entree');
  Msg := FindMessage(R.Messages, 'E-MAPPING-INUTILE');
  Check(Msg.JsonPath <> '', 'entrees inutiles : le chemin JSON de l''entree est donne');

  Check(not Gen(procedure(O: TBuilderOptions)
    begin
      Names('GET /a', O).Params.Add('zzz', 'Z');
    end, R), 'parametre inutile d''un endpoint : refuse');
  Msg := FindMessage(R.Messages, 'E-MAPPING-INUTILE');
  Check((Msg.EndpointKey = 'GET /a') and (Msg.JsonPath = 'params.zzz'), 'parametre inutile : cle d''endpoint et chemin');

  // Une entree utilisee n'est pas signalee
  Check(Gen(procedure(O: TBuilderOptions)
    begin
      O.DtoOptions.ClassNaming.Require('A', 'TAA');
    end, R) and (ErrorsWith(R, 'E-MAPPING-INUTILE') = 0), 'entree utilisee : aucune erreur');
end;

procedure TestCollision;
var
  R: TGenResult;
begin
  Check(not Gen(procedure(O: TBuilderOptions)
    begin
      Names('GET /a', O).Method := 'GetC';
    end, R), 'deux methodes de meme nom dans un service : refuse');
  Check(HasCode(R.Messages, 'E-COLLISION'), 'deux methodes de meme nom : E-COLLISION');
end;

procedure TestSettingsKeys;
const
  Head = '{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',';
var
  S: TSettings;
  T: TTargetSettings;
  Options: TBuilderOptions;
  Mapped: string;

  function CodeOf(const Json: string): string;
  var
    X: TSettings;
  begin
    try
      X := ParseSettings(J(Json), 'C:\tmp');
      X.Free;
      Result := '';
    except
      on E: EGeneratorError do
        Result := E.Code + '|' + E.JsonPath;
    end;
  end;

begin
  S := ParseSettings(J(Head + '''names'':{''service'':{''tag'':''Svc''},''method'':{''getA'':''FetchA''},''param'':{''page_size'':''Taille''},''schema'':{''Pet'':''TAnimal''}},' +
    '''endpoints'':[{''key'':''GET /a'',''service'':''Extra'',''method'':''Lister'',''params'':{''x'':''Y''}},{''key'':''GET /b''}]}]}'), 'C:\tmp');
  try
    T := S.Targets[0];
    Check((Length(T.NamesService) = 1) and (T.NamesService[0].Name = 'tag') and (T.NamesService[0].Value = 'Svc'), 'parametrage : names.service');
    Check((Length(T.NamesMethod) = 1) and (Length(T.NamesParam) = 1) and (Length(T.NamesSchema) = 1), 'parametrage : names.method, param, schema');
    Check((Length(T.EndpointNames) = 1) and (T.EndpointNames[0].Key = 'GET /a') and (T.EndpointNames[0].Method = 'Lister') and
      (T.EndpointNames[0].Service = 'Extra') and (Length(T.EndpointNames[0].Params) = 1), 'parametrage : noms imposes d''un endpoint');
    Options := S.BuildOptions(T);
    try
      Check(Options.DtoOptions.ClassNaming.Mapping.TryGetValue('Pet', Mapped) and (Mapped = 'TAnimal') and
        (Options.ServiceOptions.EndpointNames.ContainsKey('GET /a')), 'parametrage : options construites');
      Check(Length(Options.DtoOptions.ClassNaming.UnusedRequired) = 1, 'parametrage : entree de table exigee');
    finally
      Options.Free;
    end;
  finally
    S.Free;
  end;

  Check(CodeOf(Head + '''names'':{''foo'':{}},''endpoints'':''all''}]}') = 'E-CLE-INCONNUE|targets[0].names.foo', 'parametrage : table inconnue');
  Check(CodeOf(Head + '''names'':{''schema'':{''Pet'':''''}},''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].names.schema.Pet', 'parametrage : nom vide');
  Check(CodeOf(Head + '''names'':{''schema'':{''Pet'':3}},''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].names.schema.Pet', 'parametrage : nom non texte');
  Check(CodeOf(Head + '''names'':[],''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].names', 'parametrage : names doit etre un objet');
  Check(CodeOf(Head + '''endpoints'':[{''key'':''GET /a'',''params'':[]}]}]}') = 'E-PARAM-ILLISIBLE|targets[0].endpoints[0].params',
    'parametrage : params doit etre un objet');
  Check(CodeOf(Head + '''endpoints'':[{''key'':''GET /a'',''method'':3}]}]}') = 'E-PARAM-ILLISIBLE|targets[0].endpoints[0].method', 'parametrage : method doit etre un texte');
end;

procedure TestProject;
var
  Dir, SettingsFile: string;
  Request: TProjectRequest;
  R: TProjectResult;
  Content: string;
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
  Dir := TPath.Combine(TPath.GetTempPath, 'oadg-m6b-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Dir);
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    TFile.WriteAllText(TPath.Combine(Dir, 'swagger.json'), J(NamesDoc), TEncoding.UTF8);
    TFile.WriteAllText(SettingsFile, J(
      '{''version'':1,''swagger'':''swagger.json'',''options'':{''ClientName'':''Demo'',''ServiceOptions'':{' +
      '''SolvingMode'':''SingleClientFromOperationId'',''InterfaceGuids'':{''IService'':''{5B0F1A10-0701-4C2A-9D11-A1B2C3D4E5FF}''}}},' +
      '''targets'':[{''name'':''V3'',''outputDir'':''out'',''names'':{''schema'':{''Pet'':''TAnimal''},''param'':{''page_size'':''Taille''}},' +
      '''endpoints'':[{''key'':''GET /a'',''method'':''Lister''},{''key'':''POST /b'',''params'':{''Body'':''Animal''}},{''key'':''GET /c/{id}''}]}]}'), TEncoding.UTF8);

    R := Run(pmGenerate);
    Check(R.ExitCode = 0, 'projet : generation avec noms imposes');
    Content := TFile.ReadAllText(TPath.Combine(TPath.Combine(Dir, 'out'), 'DemoClient.pas'), TEncoding.UTF8);
    Check((Pos('function Lister(', Content) > 0) and (Pos('Taille: ', Content) > 0) and (Pos('Animal: ', Content) > 0), 'projet : les noms imposes sont dans le client');
    Check(Run(pmCheck).ExitCode = 0, 'projet : -check identique');

    // Une entree de table qui ne sert plus : -s echoue en code 2
    TFile.WriteAllText(SettingsFile, TFile.ReadAllText(SettingsFile, TEncoding.UTF8).Replace('"Pet"', '"Chien"'), TEncoding.UTF8);
    R := Run(pmCheck);
    Found := False;
    for Msg in R.Messages do
      if Msg.Code = 'E-MAPPING-INUTILE' then
        Found := True;
    Check((R.ExitCode = 2) and Found, 'projet : entree de table inutile = E-MAPPING-INUTILE, code 2');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure RunNameTests;
begin
  Writeln;
  Writeln('--- Noms imposes (M6b) ---');
  TestTables;
  TestEndpointNames;
  TestUnused;
  TestCollision;
  TestSettingsKeys;
  TestProject;
end;

end.
