unit BootstrapTests;

{ Tests du jalon M6c : amorcage des noms et du fragment a partir d'un swagger edite (D29). Calcul de la
  proposition, ambiguite, application (cles absentes seulement), idempotence, generation avec le resultat. }

interface

procedure RunBootstrapTests;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON,
  OpenApiGen.Options,
  OpenApiGen.Logging,
  OpenApiGen.Bootstrap,
  OpenApiGen.Settings,
  OpenApiGen.Project,
  TestSupport;

const
  // fusionne : chemins /api/v3, noms a la maniere de l'API (snake_case), reponse generique pour les commandes
  MergedDoc =
    '{''openapi'':''3.0.3'',''info'':{''title'':''m'',''version'':''1''},''servers'':[{''url'':''http://h/''}],''paths'':{' +
    '''/api/v3/orders/{id}'':{''get'':{''operationId'':''get_order'',''parameters'':[{''name'':''id'',''in'':''path'',''required'':true,''schema'':{''type'':''integer''}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/GenericMessage''}}}}}}},' +
    '''/api/v3/pets'':{''post'':{''operationId'':''create_pet'',''requestBody'':{''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/pet_in''}}}},' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}}}}},' +
    '''/api/v3/stats'':{''get'':{''operationId'':''stats'',''parameters'':[{''name'':''page_size'',''in'':''query'',''schema'':{''type'':''integer''}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Stats''}}}}}}},' +
    '''/api/v3/only-merged'':{''get'':{''operationId'':''only'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/GenericMessage''}}}}}}}},' +
    '''components'':{''schemas'':{' +
    '''GenericMessage'':{''type'':''object'',''properties'':{''message'':{''type'':''string''}}},' +
    '''pet_in'':{''type'':''object'',''properties'':{''name'':{''type'':''string''}}},' +
    '''Pet'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''name'':{''type'':''string''}}},' +
    '''Stats'':{''type'':''object'',''properties'':{''count'':{''type'':''integer''}}}}}}';

  // edite : sans prefixe, noms revus, reponse precise pour les commandes
  EditedDoc =
    '{''openapi'':''3.0.3'',''info'':{''title'':''e'',''version'':''1''},''servers'':[{''url'':''http://h/''}],''paths'':{' +
    '''/orders/{number}'':{''get'':{''operationId'':''fetchOrder'',''parameters'':[{''name'':''number'',''in'':''path'',''required'':true,''schema'':{''type'':''integer''}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/OrderDetail''}}}}}}},' +
    '''/pets'':{''post'':{''operationId'':''createPet'',''requestBody'':{''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/PetInput''}}}},' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}}}}},' +
    '''/stats'':{''get'':{''operationId'':''stats'',''parameters'':[{''name'':''limit'',''in'':''query'',''schema'':{''type'':''integer''}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/StatsResult''}}}}}}}},' +
    '''components'':{''schemas'':{' +
    '''OrderDetail'':{''type'':''object'',''properties'':{''reference'':{''type'':''string''},''lines'':{''type'':''array'',''items'':{''$ref'':''#/components/schemas/OrderLine''}}}},' +
    '''OrderLine'':{''type'':''object'',''properties'':{''sku'':{''type'':''string''},''quantity'':{''type'':''integer''}}},' +
    '''PetInput'':{''type'':''object'',''properties'':{''name'':{''type'':''string''}}},' +
    '''Pet'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''name'':{''type'':''string''}}},' +
    '''StatsResult'':{''type'':''object'',''properties'':{''count'':{''type'':''integer''}}}}}}';

  Keys: array[0..3] of string = ('GET /api/v3/orders/{id}', 'POST /api/v3/pets', 'GET /api/v3/stats', 'GET /api/v3/only-merged');

function Compute(const Merged, Edited: string; const KeyList: array of string; out Code: string): TBootstrapProposal;
var
  M, E: TJSONObject;
  Options: TBuilderOptions;
  List: TArray<string>;
  I: Integer;
begin
  Result := nil;
  Code := '';
  SetLength(List, Length(KeyList));
  for I := 0 to High(KeyList) do
    List[I] := KeyList[I];
  M := TJSONObject.ParseJSONValue(J(Merged), True, True) as TJSONObject;
  E := TJSONObject.ParseJSONValue(J(Edited), True, True) as TJSONObject;
  Options := TBuilderOptions.Create;
  try
    try
      Result := ComputeBootstrap(M, E, Options, List);
    except
      on Ex: EGeneratorError do
        Code := Ex.Code;
    end;
  finally
    Options.Free;
    E.Free;
    M.Free;
  end;
end;

function SchemaName(const P: TBootstrapProposal; const Name: string): string;
var
  Item: TNamePair;
begin
  Result := '';
  for Item in P.Schemas do
    if Item.Name = Name then
      Exit(Item.Value);
end;

function EndpointOf(const P: TBootstrapProposal; const Key: string): TBootstrapEndpoint;
var
  Item: TBootstrapEndpoint;
begin
  Result := Default(TBootstrapEndpoint);
  for Item in P.Endpoints do
    if Item.Key = Key then
      Exit(Item);
end;

procedure TestProposal;
var
  P: TBootstrapProposal;
  Code: string;
  Order, Pets, Stats: TBootstrapEndpoint;
begin
  P := Compute(MergedDoc, EditedDoc, Keys, Code);
  try
    Check(P <> nil, 'proposition calculee');
    if P = nil then
      Exit;
    Check(SchemaName(P, 'pet_in') = 'TPetInput', 'schema renomme : pet_in -> TPetInput (nom final complet)');
    Check(SchemaName(P, 'Stats') = 'TStatsResult', 'schema de reponse apparie par la descente : Stats -> TStatsResult');
    Check(SchemaName(P, 'Pet') = '', 'schema au meme nom : aucune entree');
    Check(SchemaName(P, 'GenericMessage') = '', 'schema d''une reponse routee : jamais apparie');

    Order := EndpointOf(P, 'GET /api/v3/orders/{id}');
    Check(Order.Method = 'FetchOrder', 'methode : operationId different -> nom final');
    Check((Length(Order.Params) = 1) and (Order.Params[0].Name = 'id') and (Order.Params[0].Value = 'Number'),
      'parametre renomme apparie par emplacement : id -> Number');
    Check(Order.ResponseSchema = 'OrderDetail', 'reponse dont la structure differe : routee vers le fragment');
    Check((P.Fragment.GetValue('OrderDetail') <> nil) and (P.Fragment.GetValue('OrderLine') <> nil), 'fragment : schema edite et ses dependances copies');
    Check(P.Fragment.Count = 2, 'fragment : seulement ce qui est atteint');

    Pets := EndpointOf(P, 'POST /api/v3/pets');
    Check((Pets.Method = 'CreatePet') or (Pets.Method = ''), 'methode create_pet / createPet : meme nom final, aucune entree');
    Check(Pets.ResponseSchema = '', 'reponse de meme structure : pas de routage');

    Stats := EndpointOf(P, 'GET /api/v3/stats');
    Check((Length(Stats.Params) = 1) and (Stats.Params[0].Name = 'page_size') and (Stats.Params[0].Value = 'Limit'),
      'parametre restant apparie dans l''ordre (un de chaque cote)');

    Check((Length(P.Unmatched) = 1) and (P.Unmatched[0] = 'GET /api/v3/only-merged'), 'endpoint sans equivalent liste');
    Check(Length(P.SchemaReplacements) = 0, 'aucun schema du fragment ne porte le nom d''un schema du fusionne');
  finally
    P.Free;
  end;
end;

procedure TestAmbiguous;
const
  Merged =
    '{''openapi'':''3.0.3'',''info'':{''title'':''m'',''version'':''1''},''paths'':{' +
    '''/api/v3/a'':{''get'':{''operationId'':''a'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Shared''}}}}}}},' +
    '''/api/v3/b'':{''get'':{''operationId'':''b'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Shared''}}}}}}}},' +
    '''components'':{''schemas'':{''Shared'':{''type'':''object'',''properties'':{''x'':{''type'':''integer''}}}}}}';
  Edited =
    '{''openapi'':''3.0.3'',''info'':{''title'':''e'',''version'':''1''},''paths'':{' +
    '''/a'':{''get'':{''operationId'':''a'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Left''}}}}}}},' +
    '''/b'':{''get'':{''operationId'':''b'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Right''}}}}}}}},' +
    '''components'':{''schemas'':{''Left'':{''type'':''object'',''properties'':{''x'':{''type'':''integer''}}},' +
    '''Right'':{''type'':''object'',''properties'':{''x'':{''type'':''integer''}}}}}}';
var
  P: TBootstrapProposal;
  Code: string;
begin
  P := Compute(Merged, Edited, ['GET /api/v3/a', 'GET /api/v3/b'], Code);
  P.Free;
  Check(Code = 'E-BOOTSTRAP-AMBIGU', 'un schema du fusionne apparie a deux noms edites : E-BOOTSTRAP-AMBIGU');

  P := Compute(MergedDoc, '{''info'':{}}', Keys, Code);
  P.Free;
  Check(Code = 'E-PARAM-ILLISIBLE', 'document edite qui n''est pas OpenAPI 3.x : refuse');
end;

procedure TestReplacementsProposed;
const
  Merged =
    '{''openapi'':''3.0.3'',''info'':{''title'':''m'',''version'':''1''},''paths'':{' +
    '''/api/v3/a'':{''get'':{''operationId'':''a'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Box''}}}}}}}},' +
    '''components'':{''schemas'':{''Box'':{''type'':''object'',''properties'':{''x'':{''type'':''integer''}}}}}}';
  Edited =
    '{''openapi'':''3.0.3'',''info'':{''title'':''e'',''version'':''1''},''paths'':{' +
    '''/a'':{''get'':{''operationId'':''a'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Box''}}}}}}}},' +
    '''components'':{''schemas'':{''Box'':{''type'':''object'',''properties'':{''x'':{''type'':''integer''},''y'':{''type'':''string''}}}}}}';
var
  P: TBootstrapProposal;
  Code: string;
begin
  P := Compute(Merged, Edited, ['GET /api/v3/a'], Code);
  try
    Check((P <> nil) and (EndpointOf(P, 'GET /api/v3/a').ResponseSchema = 'Box'), 'reponse routee vers un schema de meme nom');
    Check((P <> nil) and (Length(P.SchemaReplacements) = 1) and (P.SchemaReplacements[0] = 'Box'),
      'schema du fragment de meme nom et de structure differente : propose dans schemaReplacements');
  finally
    P.Free;
  end;
end;

// Difference situee uniquement dans un objet imbrique : le premier niveau est identique, la reponse doit quand meme etre routee
procedure TestNestedDifference;
const
  Merged =
    '{''openapi'':''3.0.3'',''info'':{''title'':''m'',''version'':''1''},''paths'':{' +
    '''/api/v3/a'':{''get'':{''operationId'':''a'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Box''}}}}}}}},' +
    '''components'':{''schemas'':{''Box'':{''type'':''object'',''properties'':{''x'':{''type'':''integer''},' +
    '''inner'':{''type'':''object'',''properties'':{''a'':{''type'':''integer''}}}}}}}}';
  Edited =
    '{''openapi'':''3.0.3'',''info'':{''title'':''e'',''version'':''1''},''paths'':{' +
    '''/a'':{''get'':{''operationId'':''a'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Box''}}}}}}}},' +
    '''components'':{''schemas'':{''Box'':{''type'':''object'',''properties'':{''x'':{''type'':''integer''},' +
    '''inner'':{''type'':''object'',''properties'':{''a'':{''type'':''integer''},''b'':{''type'':''string''}}}}}}}}';
var
  P: TBootstrapProposal;
  Code: string;
begin
  P := Compute(Merged, Edited, ['GET /api/v3/a'], Code);
  try
    Check((P <> nil) and (EndpointOf(P, 'GET /api/v3/a').ResponseSchema = 'Box') and (Length(P.SchemaReplacements) = 1),
      'difference imbriquee seule : reponse routee vers le fragment');
  finally
    P.Free;
  end;
end;

// Projet temporaire : fusionne, edite, parametrage ; l'amorcage est applique puis la generation verifiee
procedure TestApplyAndGenerate;
var
  Dir, SettingsFile, EditedFile, FragmentFile, Content, Client, Dtos: string;
  Bootstrap: TBootstrapRequest;
  R: TBootstrapResult;
  Gen: TProjectRequest;
  G: TProjectResult;
  Before: string;

  function Boot(Apply: Boolean): TBootstrapResult;
  begin
    Bootstrap := Default(TBootstrapRequest);
    Bootstrap.SettingsFile := SettingsFile;
    Bootstrap.EditedFile := EditedFile;
    Bootstrap.Apply := Apply;
    Result := RunBootstrap(Bootstrap);
  end;

begin
  Dir := TPath.Combine(TPath.GetTempPath, 'oadg-m6c-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Dir);
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    EditedFile := TPath.Combine(Dir, 'edited.json');
    FragmentFile := TPath.Combine(Dir, 'V3-responses.json');
    TFile.WriteAllText(TPath.Combine(Dir, 'swagger.json'), J(MergedDoc), TEncoding.UTF8);
    TFile.WriteAllText(EditedFile, J(EditedDoc), TEncoding.UTF8);
    TFile.WriteAllText(SettingsFile, J(
      '{''version'':1,''swagger'':''swagger.json'',''options'':{''ClientName'':''Demo'',''ServiceOptions'':{' +
      '''SolvingMode'':''SingleClientFromOperationId'',''InterfaceGuids'':{''IService'':''{5B0F1A10-0801-4C2A-9D11-A1B2C3D4E5FF}''}}},' +
      '''targets'':[{''name'':''V3'',''outputDir'':''out'',''endpoints'':[{''key'':''GET /api/v3/orders/{id}''},{''key'':''POST /api/v3/pets''},' +
      '{''key'':''GET /api/v3/stats''}]}]}'), TEncoding.UTF8);
    Before := TFile.ReadAllText(SettingsFile, TEncoding.UTF8);

    // rapport seul : rien n'est ecrit
    R := Boot(False);
    Check((R.ExitCode = 0) and (R.Changes > 0), 'amorcage sans -apply : propositions');
    Check((TFile.ReadAllText(SettingsFile, TEncoding.UTF8) = Before) and not TFile.Exists(FragmentFile), 'amorcage sans -apply : rien n''est ecrit');
    Check((Pos('names.schema.pet_in = TPetInput', R.Report) > 0) and (Pos('method = FetchOrder', R.Report) > 0) and
      (Pos('response = OrderDetail', R.Report) > 0), 'rapport : une ligne par ajout');

    // application
    R := Boot(True);
    Check(R.ExitCode = 0, 'amorcage -apply : reussi');
    Check(TFile.Exists(FragmentFile), 'amorcage -apply : fragment cree a cote du parametrage');
    Content := TFile.ReadAllText(SettingsFile, TEncoding.UTF8);
    Check((Pos('"responseFragments"', Content) > 0) and (Pos('"TPetInput"', Content) > 0) and (Pos('"FetchOrder"', Content) > 0) and
      (Pos('"Number"', Content) > 0), 'amorcage -apply : cles ajoutees au parametrage');
    Check(Pos('"key": "GET /api/v3/stats"', Content) > 0, 'amorcage -apply : les entrees d''endpoint gardent leur cle');

    // idempotence
    R := Boot(True);
    Check((R.ExitCode = 0) and (R.Changes = 0), 'amorcage idempotent : second passage sans changement');
    Check(TFile.ReadAllText(SettingsFile, TEncoding.UTF8) = Content, 'amorcage idempotent : parametrage inchange');

    // la generation avec le resultat respecte les noms edites
    Gen := Default(TProjectRequest);
    Gen.SettingsFile := SettingsFile;
    Gen.Mode := pmGenerate;
    G := RunProject(Gen);
    Check(G.ExitCode = 0, 'generation apres amorcage : reussie');
    Client := TFile.ReadAllText(TPath.Combine(TPath.Combine(Dir, 'out'), 'DemoClient.pas'), TEncoding.UTF8);
    Dtos := TFile.ReadAllText(TPath.Combine(TPath.Combine(Dir, 'out'), 'DemoDtos.pas'), TEncoding.UTF8);
    Check((Pos('function FetchOrder(', Client) > 0) and (Pos('Number: ', Client) > 0) and (Pos('Limit: ', Client) > 0),
      'generation apres amorcage : noms de methode et de parametres edites');
    Check((Pos('TPetInput = class', Dtos) > 0) and (Pos('TStatsResult = class', Dtos) > 0) and (Pos('TOrderDetail = class', Dtos) > 0) and
      (Pos('TOrderLine = class', Dtos) > 0), 'generation apres amorcage : noms de DTO edites et reponse precise du fragment');
    Check(Pos('TGenericMessage', Dtos + Client) = 0, 'generation apres amorcage : le DTO generique n''est plus utilise');

    // une valeur existante n'est jamais ecrasee : elle est signalee
    TFile.WriteAllText(SettingsFile, TFile.ReadAllText(SettingsFile, TEncoding.UTF8).Replace('"FetchOrder"', '"LoadOrder"'), TEncoding.UTF8);
    R := Boot(True);
    Check((R.ExitCode = 0) and (R.Changes = 0) and (Pos('! ', R.Report) > 0), 'valeur existante differente : conservee et signalee');
    Check(Pos('"LoadOrder"', TFile.ReadAllText(SettingsFile, TEncoding.UTF8)) > 0, 'valeur existante differente : non ecrasee');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TestTargetErrors;
var
  Dir, SettingsFile: string;
  Request: TBootstrapRequest;
  R: TBootstrapResult;
  Found: Boolean;
  Msg: TLogMessage;
  Fragment, Before: string;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'oadg-m6c2-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Dir);
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    TFile.WriteAllText(TPath.Combine(Dir, 'swagger.json'), J(MergedDoc), TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(Dir, 'edited.json'), J(EditedDoc), TEncoding.UTF8);
    TFile.WriteAllText(SettingsFile, J(
      '{''version'':1,''swagger'':''swagger.json'',''targets'':[{''name'':''V3'',''outputDir'':''out'',''endpoints'':''all''}]}'), TEncoding.UTF8);
    Request := Default(TBootstrapRequest);
    Request.SettingsFile := SettingsFile;
    Request.EditedFile := TPath.Combine(Dir, 'edited.json');
    R := RunBootstrap(Request);
    Found := False;
    for Msg in R.Messages do
      if Msg.Code = 'E-PARAM-ILLISIBLE' then
        Found := True;
    Check((R.ExitCode = 2) and Found, 'amorcage d''une cible "all" : refuse (liste d''endpoints requise)');

    Request.TargetName := 'Absente';
    R := RunBootstrap(Request);
    Check(R.ExitCode = 2, 'amorcage d''une cible inconnue : refuse');

    // un schema deja dans le fragment avec un autre contenu : ambigu, ni le fragment ni le parametrage ne sont modifies
    TFile.WriteAllText(SettingsFile, J(
      '{''version'':1,''swagger'':''swagger.json'',''targets'':[{''name'':''V3'',''outputDir'':''out'',''responseFragments'':[''frag.json''],' +
      '''endpoints'':[{''key'':''GET /api/v3/orders/{id}''}]}]}'), TEncoding.UTF8);
    Fragment := '{''openapi'':''3.0.3'',''info'':{''title'':''f'',''version'':''1''},''paths'':{},''components'':{''schemas'':{' +
      '''OrderDetail'':{''type'':''object'',''properties'':{''other'':{''type'':''string''}}}}}}';
    TFile.WriteAllText(TPath.Combine(Dir, 'frag.json'), J(Fragment), TEncoding.UTF8);
    Before := TFile.ReadAllText(SettingsFile, TEncoding.UTF8);
    Request.TargetName := '';
    Request.Apply := True;
    R := RunBootstrap(Request);
    Found := False;
    for Msg in R.Messages do
      if Msg.Code = 'E-BOOTSTRAP-AMBIGU' then
        Found := True;
    Check((R.ExitCode = 2) and Found, 'schema du fragment existant de contenu different : E-BOOTSTRAP-AMBIGU');
    Check((TFile.ReadAllText(SettingsFile, TEncoding.UTF8) = Before) and
      (TFile.ReadAllText(TPath.Combine(Dir, 'frag.json'), TEncoding.UTF8) = J(Fragment)), 'E-BOOTSTRAP-AMBIGU : rien n''est modifie');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

// Deux chemins qui ne different que par le nom du parametre : chacun est apparie a son endpoint exact
procedure TestSameLogicalKey;
const
  Paths =
    '''/x/{id}'':{''put'':{''operationId'':''%s'',''parameters'':[{''name'':''id'',''in'':''path'',''required'':true,''schema'':{''type'':''string''}}],' +
    '''responses'':{''200'':{''description'':''ok''}}}},' +
    '''/x/{numero}'':{''put'':{''operationId'':''%s'',''parameters'':[{''name'':''numero'',''in'':''path'',''required'':true,''schema'':{''type'':''string''}}],' +
    '''responses'':{''200'':{''description'':''ok''}}}}';
var
  P: TBootstrapProposal;
  Code: string;
begin
  P := Compute('{''openapi'':''3.0.3'',''info'':{''title'':''m'',''version'':''1''},''paths'':{' + Format(Paths, ['a', 'b']) + '}}',
    '{''openapi'':''3.0.3'',''info'':{''title'':''e'',''version'':''1''},''paths'':{' + Format(Paths, ['putById', 'putByNumero']) + '}}',
    ['PUT /x/{id}', 'PUT /x/{numero}'], Code);
  try
    Check(P <> nil, 'meme cle logique : proposition calculee');
    if P = nil then
      Exit;
    Check((Pos('Numero', EndpointOf(P, 'PUT /x/{numero}').Method) > 0) and (Pos('Numero', EndpointOf(P, 'PUT /x/{id}').Method) = 0) and
      (EndpointOf(P, 'PUT /x/{id}').Method <> ''), 'meme cle logique : chaque endpoint apparie a son chemin exact');
  finally
    P.Free;
  end;
end;

procedure RunBootstrapTests;
begin
  Writeln;
  Writeln('--- Amorcage (M6c) ---');
  TestProposal;
  TestAmbiguous;
  TestReplacementsProposed;
  TestNestedDifference;
  TestSameLogicalKey;
  TestApplyAndGenerate;
  TestTargetErrors;
end;

end.
