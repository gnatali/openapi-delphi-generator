unit CompleteTests;

{ Tests du jalon M11 : commande « completer » (D29). Les noms Delphi par defaut des endpoints d'une cible sont ecrits
  dans le parametrage pour relecture, sans jamais modifier une cle existante ; la sortie generee ne change pas. }

interface

procedure RunCompleteTests;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils,
  OpenApiGen.Logging,
  OpenApiGen.Project,
  TestSupport;

const
  Doc =
    '{''openapi'':''3.0.3'',''info'':{''title'':''m'',''version'':''1''},''servers'':[{''url'':''http://h/''}],''paths'':{' +
    '''/orders/{order_id}'':{''get'':{''tags'':[''Orders''],''operationId'':''get_order'',''parameters'':[' +
    '{''name'':''order_id'',''in'':''path'',''required'':true,''schema'':{''type'':''integer''}},' +
    '{''name'':''page_size'',''in'':''query'',''schema'':{''type'':''integer''}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Order''}}}}}}},' +
    '''/pets'':{''post'':{''tags'':[''Pets''],''operationId'':''create_pet'',''requestBody'':{''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}},' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}}}}},' +
    '''/other'':{''get'':{''tags'':[''Pets''],''operationId'':''other'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}}}}}},' +
    '''components'':{''schemas'':{' +
    '''Order'':{''type'':''object'',''properties'':{''reference'':{''type'':''string''}}},' +
    '''Pet'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''name'':{''type'':''string''}}}}}}';

  SingleGuid = '{5B0F1A10-0801-4C2A-9D11-A1B2C3D4E5FF}';

function SettingsText(const Mode, Endpoints: string): string;
begin
  Result := J('{''version'':1,''swagger'':''swagger.json'',''options'':{''ClientName'':''Demo'',''ServiceOptions'':{' +
    '''SolvingMode'':''' + Mode + ''',''InterfaceGuids'':{''IService'':''' + SingleGuid + ''',' +
    '''IOrdersService'':''{5B0F1A10-0801-4C2A-9D11-A1B2C3D4E501}'',''IPetsService'':''{5B0F1A10-0801-4C2A-9D11-A1B2C3D4E502}''}}},' +
    '''targets'':[{''name'':''V3'',''outputDir'':''out'',''endpoints'':' + Endpoints + '}]}');
end;

function NewDir(const Prefix: string): string;
begin
  Result := TPath.Combine(TPath.GetTempPath, Prefix + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Result);
  TFile.WriteAllText(TPath.Combine(Result, 'swagger.json'), J(Doc), TEncoding.UTF8);
end;

function Complete(const SettingsFile, Target: string; Apply: Boolean): TCompleteResult;
var
  Request: TCompleteRequest;
begin
  Request := Default(TCompleteRequest);
  Request.SettingsFile := SettingsFile;
  Request.TargetName := Target;
  Request.Apply := Apply;
  Result := RunComplete(Request);
end;

function HasCode(const Messages: TArray<TLogMessage>; const Code: string): Boolean;
var
  Msg: TLogMessage;
begin
  Result := False;
  for Msg in Messages do
    if Msg.Code = Code then
      Result := True;
end;

function Generate(const SettingsFile: string; Mode: TProjectMode): Integer;
var
  Request: TProjectRequest;
begin
  Request := Default(TProjectRequest);
  Request.SettingsFile := SettingsFile;
  Request.Mode := Mode;
  Result := RunProject(Request).ExitCode;
end;

// Un client unique : la methode et les parametres sont completes, le service jamais ; la sortie reste identique
procedure TestSingleClient;
var
  Dir, SettingsFile, Before, Content, Client, ClientAfter: string;
  R: TCompleteResult;
begin
  Dir := NewDir('oadg-m11-');
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    TFile.WriteAllText(SettingsFile, SettingsText('SingleClientFromOperationId',
      '[{''key'':''GET /orders/{order_id}''},{''key'':''POST /pets''}]'), TEncoding.UTF8);
    Before := TFile.ReadAllText(SettingsFile, TEncoding.UTF8);
    Check(Generate(SettingsFile, pmGenerate) = 0, 'reference : generation reussie');
    Client := TFile.ReadAllText(TPath.Combine(TPath.Combine(Dir, 'out'), 'DemoClient.pas'), TEncoding.UTF8);

    // rapport seul : rien n'est ecrit
    R := Complete(SettingsFile, '', False);
    Check((R.ExitCode = 0) and (R.Changes > 0), 'completer sans -apply : propositions');
    Check(TFile.ReadAllText(SettingsFile, TEncoding.UTF8) = Before, 'completer sans -apply : rien n''est ecrit');
    Check((Pos('GET /orders/{order_id}: method = GetOrder', R.Report) > 0) and
      (Pos('GET /orders/{order_id}: params.order_id = OrderId', R.Report) > 0) and
      (Pos('GET /orders/{order_id}: params.page_size = PageSize', R.Report) > 0) and
      (Pos('POST /pets: method = CreatePet', R.Report) > 0) and (Pos('POST /pets: params.Body = Body', R.Report) > 0),
      'rapport : une ligne par cle absente (methode, parametres, corps)');
    Check(Pos('service =', R.Report) = 0, 'client unique : le service n''est pas complete');

    // application
    R := Complete(SettingsFile, '', True);
    Check((R.ExitCode = 0) and (R.Changes > 0), 'completer -apply : reussi');
    Content := TFile.ReadAllText(SettingsFile, TEncoding.UTF8);
    Check((Pos('"GetOrder"', Content) > 0) and (Pos('"OrderId"', Content) > 0) and (Pos('"PageSize"', Content) > 0) and
      (Pos('"CreatePet"', Content) > 0), 'completer -apply : noms ecrits dans le parametrage');
    Check(Pos('"key": "GET /orders/{order_id}"', Content) > 0, 'completer -apply : les entrees gardent leur cle');

    // idempotence
    R := Complete(SettingsFile, '', True);
    Check((R.ExitCode = 0) and (R.Changes = 0), 'completer idempotent : second passage sans changement');
    Check(TFile.ReadAllText(SettingsFile, TEncoding.UTF8) = Content, 'completer idempotent : parametrage inchange');

    // les noms par defaut sont neutres : la sortie ne change pas
    Check(Generate(SettingsFile, pmCheck) = 0, 'apres completer : -check identique a la sortie d''avant');
    ClientAfter := TFile.ReadAllText(TPath.Combine(TPath.Combine(Dir, 'out'), 'DemoClient.pas'), TEncoding.UTF8);
    Check(ClientAfter = Client, 'apres completer : client inchange');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

// Les valeurs deja ecrites ne sont jamais modifiees ; les autres cles de l'endpoint sont completees
procedure TestExistingValuesKept;
var
  Dir, SettingsFile, Content, Client: string;
  R: TCompleteResult;
begin
  Dir := NewDir('oadg-m11b-');
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    TFile.WriteAllText(SettingsFile, SettingsText('SingleClientFromOperationId',
      '[{''key'':''GET /orders/{order_id}'',''method'':''LoadOrder'',''params'':{''page_size'':''Limit''}},{''key'':''POST /pets''}]'), TEncoding.UTF8);

    R := Complete(SettingsFile, '', True);
    Check(R.ExitCode = 0, 'valeurs existantes : completer reussi');
    Check((Pos('GET /orders/{order_id}: method', R.Report) = 0) and (Pos('params.page_size', R.Report) = 0),
      'valeurs existantes : ni la methode ni le parametre deja nommes ne sont proposes');
    Check(Pos('GET /orders/{order_id}: params.order_id = OrderId', R.Report) > 0, 'valeurs existantes : le parametre manquant est propose');
    Content := TFile.ReadAllText(SettingsFile, TEncoding.UTF8);
    Check((Pos('"LoadOrder"', Content) > 0) and (Pos('"Limit"', Content) > 0) and (Pos('"GetOrder"', Content) = 0),
      'valeurs existantes : conservees telles quelles');

    Check(Generate(SettingsFile, pmGenerate) = 0, 'valeurs existantes : generation reussie');
    Client := TFile.ReadAllText(TPath.Combine(TPath.Combine(Dir, 'out'), 'DemoClient.pas'), TEncoding.UTF8);
    Check((Pos('function LoadOrder(', Client) > 0) and (Pos('Limit: ', Client) > 0) and (Pos('OrderId: ', Client) > 0),
      'valeurs existantes : la generation utilise les noms imposes et les noms completes');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

// Modes a tags : le service est complete avec le nom du premier tag
procedure TestTagMode;
var
  Dir, SettingsFile, Content: string;
  R: TCompleteResult;
begin
  Dir := NewDir('oadg-m11c-');
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    TFile.WriteAllText(SettingsFile, SettingsText('MultipleClientsFromFirstTagAndOperationId',
      '[{''key'':''GET /orders/{order_id}''},{''key'':''GET /other''}]'), TEncoding.UTF8);
    R := Complete(SettingsFile, '', True);
    Check(R.ExitCode = 0, 'mode a tags : completer reussi');
    Check((Pos('GET /orders/{order_id}: service = Orders', R.Report) > 0) and (Pos('GET /other: service = Pets', R.Report) > 0),
      'mode a tags : service = nom du premier tag');
    Content := TFile.ReadAllText(SettingsFile, TEncoding.UTF8);
    Check((Pos('"Orders"', Content) > 0) and (Pos('"Pets"', Content) > 0), 'mode a tags : services ecrits');
    R := Complete(SettingsFile, '', True);
    Check((R.ExitCode = 0) and (R.Changes = 0), 'mode a tags : idempotent');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TestErrors;
var
  Dir, SettingsFile, Before: string;
  R: TCompleteResult;
begin
  Dir := NewDir('oadg-m11d-');
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    TFile.WriteAllText(SettingsFile, SettingsText('SingleClientFromOperationId', '''all'''), TEncoding.UTF8);
    R := Complete(SettingsFile, '', True);
    Check((R.ExitCode = 2) and HasCode(R.Messages, 'E-PARAM-ILLISIBLE'), 'cible "all" : refusee (liste d''endpoints requise)');

    TFile.WriteAllText(SettingsFile, SettingsText('SingleClientFromOperationId', '[{''key'':''GET /orders/{order_id}''}]'), TEncoding.UTF8);
    R := Complete(SettingsFile, 'Absente', True);
    Check(R.ExitCode = 2, 'cible inconnue : refusee');

    // un endpoint absent du swagger : la generation echoue (E-ENDPOINT-DISPARU), le parametrage reste intact
    TFile.WriteAllText(SettingsFile, SettingsText('SingleClientFromOperationId', '[{''key'':''GET /disparu''}]'), TEncoding.UTF8);
    Before := TFile.ReadAllText(SettingsFile, TEncoding.UTF8);
    R := Complete(SettingsFile, '', True);
    Check((R.ExitCode = 2) and HasCode(R.Messages, 'E-ENDPOINT-DISPARU'), 'endpoint disparu : erreur de la generation');
    Check(TFile.ReadAllText(SettingsFile, TEncoding.UTF8) = Before, 'endpoint disparu : parametrage non modifie');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure RunCompleteTests;
begin
  Writeln;
  Writeln('--- Completer (M11) ---');
  TestSingleClient;
  TestExistingValuesKept;
  TestTagMode;
  TestErrors;
end;

end.
