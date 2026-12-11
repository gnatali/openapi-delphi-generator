unit ClientTests;

{ Tests du jalon M8 : classe de configuration du client (clientConfig), table CheckError par service (checkError),
  cles du parametrage. }

interface

procedure RunClientTests;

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
  // Deux services (tags pets et store) ; aucun serveur : l'URL de base n'est donc pas deductible
  NoServerDoc =
    '{''openapi'':''3.0.3'',''info'':{''title'':''t'',''version'':''1''},''paths'':{' +
    '''/pets'':{''get'':{''tags'':[''pets''],''operationId'':''listPets'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''type'':''string''}}}}}}},' +
    '''/orders'':{''get'':{''tags'':[''store''],''operationId'':''listOrders'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''type'':''string''}}}}}}}}}';

  // Meme document, reponse objet du service pets : le convertisseur JSON est genere
  ObjectDoc =
    '{''openapi'':''3.0.3'',''info'':{''title'':''t'',''version'':''1''},''paths'':{' +
    '''/pets'':{''get'':{''tags'':[''pets''],''operationId'':''listPets'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}}}}},' +
    '''/orders'':{''get'':{''tags'':[''store''],''operationId'':''listOrders'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''type'':''string''}}}}}}}},' +
    '''components'':{''schemas'':{''Pet'':{''type'':''object'',''properties'':{''name'':{''type'':''string''}}}}}}';

type
  TConfigure = reference to procedure(O: TBuilderOptions);

function Gen(Configure: TConfigure; out R: TGenResult; const Document: string = NoServerDoc): Boolean;
var
  Options: TBuilderOptions;
  Request: TGenRequest;
begin
  Options := TBuilderOptions.Create;
  try
    Options.ClientName := 'Demo';
    Options.ServiceOptions.SolvingMode := MultipleClientsFromFirstTagAndOperationId;
    Options.ServiceOptions.InterfaceGuids.AddOrSetValue('IPetsService', '{5B0F1A10-0901-4C2A-9D11-A1B2C3D4E5FF}');
    Options.ServiceOptions.InterfaceGuids.AddOrSetValue('IStoreService', '{5B0F1A10-0902-4C2A-9D11-A1B2C3D4E5FF}');
    if Assigned(Configure) then
      Configure(Options);
    Request := Default(TGenRequest);
    Request.InputDocument := '(memoire)';
    Request.Options := Options;
    Request.Reader := TMemoryReader.Create(J(Document));
    Request.Selection.Enabled := True;
    Request.Selection.All := True;
    Request.Selection.TargetName := 'T';
    R := OpenApiGen.Engine.Run(Request);
    Result := R.Success;
  finally
    Options.Free;
  end;
end;

function Count(const R: TGenResult; const Code, Text: string): Integer;
var
  Msg: TLogMessage;
begin
  Result := 0;
  for Msg in R.Messages do
    if (Msg.Level = llError) and (Msg.Code = Code) and ((Text = '') or (Pos(Text, Msg.Text) > 0)) then
      Inc(Result);
end;

procedure ConfigureClient(O: TBuilderOptions);
var
  Params: TArray<TClientConfigParam>;
  Args: TArray<TClientConfigArg>;
begin
  SetLength(Params, 2);
  Params[0].Name := 'pURL';
  Params[0].TypeName := 'String';
  Params[1].Name := 'pKey';
  Params[1].TypeName := 'String';
  SetLength(Args, 3);
  Args[0].IsParam := True;
  Args[0].Value := 'pURL';
  Args[1].IsParam := True;
  Args[1].Value := 'pKey';
  Args[2].IsParam := False;
  Args[2].Value := 'X-Api-Key''s';
  O.ClientConfig.ConfigClass := 'TMyConfig';
  O.ClientConfig.ConfigUnit := 'My.Config';
  O.ClientConfig.IsValide := True;
  O.ClientConfig.Params := Params;
  O.ClientConfig.Args := Args;
end;

procedure TestClientConfig;
var
  R: TGenResult;
  Client: string;
begin
  // Sans classe de configuration et sans URL : erreur, comme avant
  Check(not Gen(nil, R), 'sans serveur ni classe de configuration : echec');

  Check(Gen(ConfigureClient, R), 'classe de configuration : aucune URL exigee, generation');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check(Pos('TDemoConfig', Client) = 0, 'classe de configuration : T<Client>Config n''est pas generee');
  Check(Pos('BaseUrl :=', Client) = 0, 'classe de configuration : aucune URL ecrite');
  Check(Pos('constructor Create(const pURL: String; const pKey: String);', Client) > 0, 'classe de configuration : constructeur du client');
  Check(Pos('inherited Create(TMyConfig.Create(pURL, pKey, ''X-Api-Key''''s''));', Client) > 0, 'classe de configuration : arguments, litteral protege');
  Check((Pos('function IsValide: Boolean;', Client) > 0) and (Pos('Result := Config.BaseUrl <> '''';', Client) > 0), 'classe de configuration : IsValide');
  Check((Pos('function IsValide: Boolean;', Client) < Pos('TDemoClient = class(', Client)) and
    (Pos('function IsValide: Boolean;', Copy(Client, Pos('TDemoClient = class(', Client))) > 0),
    'classe de configuration : IsValide dans l''interface du client et dans la classe');
  Check(Pos('My.Config', Client) > 0, 'classe de configuration : unite citee');

  Check(Gen(procedure(O: TBuilderOptions)
    begin
      ConfigureClient(O);
      O.ClientConfig.IsValide := False;
    end, R), 'classe de configuration sans IsValide : generation');
  Check(Pos('IsValide', FileText(R.Files, 'DemoClient.pas')) = 0, 'IsValide est facultative');
end;

procedure TestCheckError;
var
  R: TGenResult;
  Client: string;
begin
  Check(Gen(procedure(O: TBuilderOptions)
    var
      Entry: TCheckErrorEntry;
    begin
      ConfigureClient(O);
      Entry := TCheckErrorEntry.Create;
      Entry.ExceptionClass := 'EMyError';
      Entry.ExceptionUnit := 'My.Types';
      Entry.DefaultText := 'Erreur BC';
      Entry.Statuses.Add(502, 'Service indisponible');
      Entry.Statuses.Add(404, 'Absent');
      O.CheckErrors.Add('Pets', Entry);
    end, R), 'CheckError : generation');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check(Pos('procedure CheckError(Response: IRestResponse); override;', Client) > 0, 'CheckError : surcharge declaree');
  Check(Pos('procedure TPetsService.CheckError(Response: IRestResponse);', Client) > 0, 'CheckError : implementee dans le service nomme');
  Check(Pos('procedure TStoreService.CheckError', Client) = 0, 'CheckError : un service sans entree garde celui du runtime');
  Check(Pos('raise EMyError.Create(''Service indisponible'', Response.ContentAsString, Response);', Client) > 0, 'CheckError : texte par statut, contrat du constructeur');
  Check(Pos('raise EMyError.Create(''Erreur BC'', Response.ContentAsString, Response);', Client) > 0, 'CheckError : texte par defaut');
  Check(Pos('Response.StatusCode = 404', Client) < Pos('Response.StatusCode = 502', Client), 'CheckError : statuts en ordre croissant');
  Check(Pos('My.Types', Client) > 0, 'CheckError : unite de l''exception citee');

  // Sans texte par defaut : message generique
  Check(Gen(procedure(O: TBuilderOptions)
    var
      Entry: TCheckErrorEntry;
    begin
      ConfigureClient(O);
      Entry := TCheckErrorEntry.Create;
      Entry.ExceptionClass := 'EMyError';
      O.CheckErrors.Add('Store', Entry);
    end, R), 'CheckError sans texte : generation');
  Check(Pos('raise EMyError.Create(''Request failed'', Response.ContentAsString, Response);', FileText(R.Files, 'DemoClient.pas')) > 0,
    'CheckError : texte par defaut generique');

  // Service inexistant
  Check(not Gen(procedure(O: TBuilderOptions)
    var
      Entry: TCheckErrorEntry;
    begin
      ConfigureClient(O);
      Entry := TCheckErrorEntry.Create;
      Entry.ExceptionClass := 'EMyError';
      O.CheckErrors.Add('Nope', Entry);
    end, R), 'CheckError : service inexistant, echec');
  Check(Count(R, 'E-MAPPING-INUTILE', 'Nope') = 1, 'CheckError : service inexistant = E-MAPPING-INUTILE');
end;

// classes : noms du convertisseur et de la classe des services, ancetre ecrit a la main
procedure TestClassNames;
var
  R: TGenResult;
  Client, Json: string;
begin
  Check(Gen(ConfigureClient, R, ObjectDoc), 'classes : generation par defaut');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check((Pos('TRestService = class(TCustomRestService)', Client) > 0) and (Pos('Result := TJsonConverter.Create', Client) > 0),
    'classes : noms par defaut');

  Check(Gen(procedure(O: TBuilderOptions)
    begin
      ConfigureClient(O);
      O.ClassNames.RestService := 'TMyRestService';
      O.ClassNames.RestServiceBase := 'TMyRestBase';
      O.ClassNames.RestServiceUnit := 'My.Rest';
      O.ClassNames.JsonConverter := 'TMyConverter';
    end, R, ObjectDoc), 'classes : generation');
  Client := FileText(R.Files, 'DemoClient.pas');
  Json := FileText(R.Files, 'DemoJson.pas');
  Check(Pos('TMyRestService = class(TMyRestBase)', Client) > 0, 'classes : classe des services et son ancetre');
  Check(Pos('TPetsService = class(TMyRestService, IPetsService)', Client) > 0, 'classes : les services en derivent');
  Check(Pos('  My.Rest', Client) > 0, 'classes : unite de l''ancetre citee');
  Check((Pos('Result := TMyConverter.Create', Client) > 0) and (Pos('function Converter: TMyConverter;', Client) > 0) and
    (Pos('Result := TMyConverter(inherited Converter)', Client) > 0), 'classes : convertisseur nomme dans les services');
  Check(Pos('TMyConverter = class(TCustomJsonConverter)', Json) > 0, 'classes : convertisseur nomme dans l''unite JSON');
  Check((Pos('TJsonConverter', Client + Json) = 0) and (Pos('TRestService', Client) = 0), 'classes : plus aucun nom par defaut');
end;

procedure TestSettings;
const
  Head = '{''version'':1,''swagger'':''x.json'',''targets'':[{''name'':''V3'',''outputDir'':''out'',';
var
  S: TSettings;
  T: TTargetSettings;
  Options: TBuilderOptions;
  Entry: TCheckErrorEntry;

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
  S := ParseSettings(J(Head + '''clientConfig'':{''class'':''TMyConfig'',''unit'':''My.Config'',''isValide'':true,' +
    '''constructorParams'':[{''name'':''pURL'',''type'':''String''}],''args'':[{''param'':''pURL''},{''literal'':''k''}]},' +
    '''checkError'':{''Pets'':{''exception'':''EMyError'',''unit'':''My.Types'',''statuses'':{''502'':''down''},''default'':''bad''}},''endpoints'':''all''}]}'), 'C:\tmp');
  try
    T := S.Targets[0];
    Check(T.HasClientConfig and (T.ClientConfigClass = 'TMyConfig') and (T.ClientConfigUnit = 'My.Config') and T.ClientConfigIsValide and
      (Length(T.ClientConfigParams) = 1) and (Length(T.ClientConfigArgs) = 2) and T.ClientConfigArgs[0].IsParam and not T.ClientConfigArgs[1].IsParam,
      'parametrage : clientConfig lu');
    Check((Length(T.CheckErrors) = 1) and (T.CheckErrors[0].Service = 'Pets') and (T.CheckErrors[0].Statuses[0].Code = 502) and
      (T.CheckErrors[0].DefaultText = 'bad'), 'parametrage : checkError lu');
    Options := S.BuildOptions(T);
    try
      Check(Options.ClientConfig.Active and Options.CheckErrors.TryGet('Pets', Entry) and (Entry.Statuses[502] = 'down'),
        'parametrage : options construites');
    finally
      Options.Free;
    end;
  finally
    S.Free;
  end;

  Check(CodeOf(Head + '''clientConfig'':{''unit'':''x''},''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].clientConfig.class',
    'parametrage : clientConfig sans class');
  Check(CodeOf(Head + '''clientConfig'':{''class'':''C'',''args'':[{''param'':''zz''}]},''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].clientConfig.args[0].param',
    'parametrage : argument qui cite un parametre non declare');
  Check(CodeOf(Head + '''clientConfig'':{''class'':''C'',''args'':[{''param'':''a'',''literal'':''b''}]},''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].clientConfig.args[0]',
    'parametrage : argument param et literal ensemble');
  Check(CodeOf(Head + '''clientConfig'':{''class'':''C'',''constructorParams'':[{''name'':''a b'',''type'':''String''}]},''endpoints'':''all''}]}') =
    'E-PARAM-ILLISIBLE|targets[0].clientConfig.constructorParams[0].name', 'parametrage : nom de parametre invalide');
  Check(CodeOf(Head + '''clientConfig'':{''class'':''C'',''foo'':1},''endpoints'':''all''}]}') = 'E-CLE-INCONNUE|targets[0].clientConfig.foo',
    'parametrage : cle inconnue de clientConfig');
  S := ParseSettings(J(Head + '''classes'':{''restService'':''TA'',''restServiceBase'':''TB'',''restServiceUnit'':''My.B'',' +
    '''jsonConverter'':''TC''},''endpoints'':''all''}]}'), 'C:\tmp');
  try
    T := S.Targets[0];
    Options := S.BuildOptions(T);
    try
      Check((Options.ClassNames.RestService = 'TA') and (Options.ClassNames.RestServiceBase = 'TB') and
        (Options.ClassNames.RestServiceUnit = 'My.B') and (Options.ClassNames.JsonConverter = 'TC'), 'parametrage : classes lu');
    finally
      Options.Free;
    end;
  finally
    S.Free;
  end;
  S := ParseSettings(J(Head + '''classes'':{''jsonConverter'':''TC''},''endpoints'':''all''}]}'), 'C:\tmp');
  try
    Options := S.BuildOptions(S.Targets[0]);
    try
      Check((Options.ClassNames.RestService = 'TRestService') and (Options.ClassNames.RestServiceBase = 'TCustomRestService') and
        (Options.ClassNames.JsonConverter = 'TC'), 'parametrage : classes partiel, defauts conserves');
    finally
      Options.Free;
    end;
  finally
    S.Free;
  end;
  Check(CodeOf(Head + '''classes'':{''restServiceUnit'':''My B''},''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].classes.restServiceUnit',
    'parametrage : classes.restServiceUnit invalide');
  Check(CodeOf(Head + '''classes'':{''restService'':''TA'',''restServiceBase'':''TA''},''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].classes.restService',
    'parametrage : classes, service et ancetre de meme nom');
  Check(CodeOf(Head + '''classes'':{''jsonConverter'':''T C''},''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].classes.jsonConverter',
    'parametrage : classes, nom invalide');
  Check(CodeOf(Head + '''classes'':{''foo'':''TA''},''endpoints'':''all''}]}') = 'E-CLE-INCONNUE|targets[0].classes.foo',
    'parametrage : cle inconnue de classes');
  Check(CodeOf(Head + '''checkError'':{''Pets'':{''statuses'':{''502'':''x''}}},''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].checkError.Pets.exception',
    'parametrage : checkError sans exception');
  Check(CodeOf(Head + '''checkError'':{''Pets'':{''exception'':''E'',''statuses'':{''abc'':''x''}}},''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].checkError.Pets.statuses.abc',
    'parametrage : statut qui n''est pas un code HTTP');
end;

procedure TestProject;
var
  Dir, SettingsFile, Content: string;
  Request: TProjectRequest;
  R: TProjectResult;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'oadg-m8-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Dir);
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    TFile.WriteAllText(TPath.Combine(Dir, 'swagger.json'), J(NoServerDoc), TEncoding.UTF8);
    TFile.WriteAllText(SettingsFile, J(
      '{''version'':1,''swagger'':''swagger.json'',''options'':{''ClientName'':''Demo'',''ServiceOptions'':{' +
      '''SolvingMode'':''MultipleClientsFromFirstTagAndOperationId'',''InterfaceGuids'':{''IPetsService'':''{5B0F1A10-0901-4C2A-9D11-A1B2C3D4E5FF}'',' +
      '''IStoreService'':''{5B0F1A10-0902-4C2A-9D11-A1B2C3D4E5FF}''}}},' +
      '''targets'':[{''name'':''V3'',''outputDir'':''out'',''clientConfig'':{''class'':''TMyConfig'',''unit'':''My.Config'',' +
      '''constructorParams'':[{''name'':''pURL'',''type'':''String''}],''args'':[{''param'':''pURL''}]},' +
      '''checkError'':{''Pets'':{''exception'':''EMyError'',''statuses'':{''502'':''down''},''default'':''bad''}},''endpoints'':''all''}]}'), TEncoding.UTF8);
    Request := Default(TProjectRequest);
    Request.SettingsFile := SettingsFile;
    Request.Mode := pmGenerate;
    R := RunProject(Request);
    Check(R.ExitCode = 0, 'projet : generation avec classe de configuration et CheckError');
    Content := TFile.ReadAllText(TPath.Combine(TPath.Combine(Dir, 'out'), 'DemoClient.pas'), TEncoding.UTF8);
    Check((Pos('TMyConfig.Create(pURL)', Content) > 0) and (Pos('raise EMyError.Create(''down''', Content) > 0), 'projet : le client porte la configuration et CheckError');
    Request.Mode := pmCheck;
    Check(RunProject(Request).ExitCode = 0, 'projet : -check identique');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure RunClientTests;
begin
  Writeln;
  Writeln('--- Configuration du client et CheckError (M8a, M8b) ---');
  TestClientConfig;
  TestCheckError;
  TestClassNames;
  TestSettings;
  TestProject;
end;

end.
