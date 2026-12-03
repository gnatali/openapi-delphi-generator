unit OutputTests;

{ Tests du jalon M5 : options de sortie (encodage D26, declarations anticipees D33, uses, GUID du client). Les
  defauts sont neutres : Tests\Ref (octets identiques) le verifie deja ; ici, les options demandees. }

interface

procedure RunOutputTests;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Generics.Collections,
  OpenApiGen.Options,
  OpenApiGen.Logging,
  OpenApiGen.Output,
  OpenApiGen.Engine,
  OpenApiGen.Settings,
  TestSupport;

const
  // A et B se referencent (cycle), C se reference lui-meme (pas un cycle), D depend de A, E contient un tableau de E
  // (la classe de liste TEList derive de TObjectList<TE> : vrai cycle)
  CycleDoc =
    '{''openapi'':''3.0.3'',''info'':{''title'':''t'',''version'':''1''},''servers'':[{''url'':''http://h/''}],' +
    '''paths'':{''/d'':{''get'':{''operationId'':''getD'',''responses'':{''200'':{''description'':''ok'',' +
    '''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/D''}}}}}}},' +
    '''/e'':{''get'':{''operationId'':''getE'',''responses'':{''200'':{''description'':''ok'',' +
    '''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/E''}}}}}}},' +
    '''/c'':{''get'':{''operationId'':''getC'',''responses'':{''200'':{''description'':''ok'',' +
    '''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/C''}}}}}}}},' +
    '''components'':{''schemas'':{' +
    '''D'':{''type'':''object'',''properties'':{''a'':{''$ref'':''#/components/schemas/A''}}},' +
    '''A'':{''type'':''object'',''properties'':{''b'':{''$ref'':''#/components/schemas/B''}}},' +
    '''B'':{''type'':''object'',''properties'':{''a'':{''$ref'':''#/components/schemas/A''}}},' +
    '''C'':{''type'':''object'',''properties'':{''self'':{''$ref'':''#/components/schemas/C''}}},' +
    '''E'':{''type'':''object'',''properties'':{''children'':{''type'':''array'',''items'':{''$ref'':''#/components/schemas/E''}}}}}}}';

function Generate(const Doc: string; Configure: TProc<TBuilderOptions>; out R: TGenResult): Boolean;
var
  Options: TBuilderOptions;
  Request: TGenRequest;
begin
  Options := TBuilderOptions.Create;
  try
    Options.ClientName := 'Demo';
    Options.ServiceOptions.SolvingMode := SingleClientFromOperationId;
    Options.ServiceOptions.InterfaceGuids.AddOrSetValue('IService', '{5B0F1A10-0501-4C2A-9D11-A1B2C3D4E5FF}');
    if Assigned(Configure) then
      Configure(Options);
    Request := Default(TGenRequest);
    Request.InputDocument := '(memoire)';
    Request.Options := Options;
    Request.Reader := TMemoryReader.Create(J(Doc));
    R := OpenApiGen.Engine.Run(Request);
    Result := R.Success;
  finally
    Options.Free;
  end;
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

function IndexOfType(const Text, TypeName: string): Integer;
begin
  Result := Pos(sLineBreak + '  ' + TypeName + ' = class', Text);
end;

procedure TestDefaults;
var
  R: TGenResult;
  Dtos: string;
begin
  Check(Generate(CycleDoc, nil, R), 'defauts : generation');  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Check((Pos('TD = class;', Dtos) > 0) and (Pos('TC = class;', Dtos) > 0) and (Pos('TEList = class;', Dtos) > 0),
    'defauts : une declaration anticipee par classe (format historique)');
  Check(R.Files[0].Bytes[0] <> $EF, 'defauts : UTF-8 sans BOM');
end;

procedure TestNoForwardDecls;
var
  R: TGenResult;
  Dtos, Client: string;
  Forwards: Integer;
begin
  Check(Generate(CycleDoc,
    procedure(O: TBuilderOptions) begin O.Output.NoForwardDecls := True end, R), 'noForwardDecls : generation');
  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Forwards := CountOf(Dtos, ' = class;');
  Check(Forwards = 2, 'noForwardDecls : deux declarations anticipees seulement (cycle A/B, cycle E/TEList), pas C ni D');
  Check((Pos('TA = class;', Dtos) > 0) or (Pos('TB = class;', Dtos) > 0), 'noForwardDecls : la declaration anticipee est dans le cycle');
  Check((Pos('TC = class;', Dtos) = 0) and (Pos('TD = class;', Dtos) = 0), 'noForwardDecls : ni une classe qui se reference, ni D, n''ont de declaration anticipee');
  Check((Pos('TE = class;', Dtos) > 0) or (Pos('TEList = class;', Dtos) > 0), 'noForwardDecls : le cycle E / TEList est declare');
  // D depend de A : A est declare avant D ; B (dans le cycle) avant A ou apres selon le parcours, mais A et B avant D
  Check((IndexOfType(Dtos, 'TA') > 0) and (IndexOfType(Dtos, 'TB') > 0) and (IndexOfType(Dtos, 'TD') > 0) and
    (IndexOfType(Dtos, 'TA') < IndexOfType(Dtos, 'TD')) and (IndexOfType(Dtos, 'TB') < IndexOfType(Dtos, 'TD')),
    'noForwardDecls : les dependances precedent leurs dependants');
  // la version avec declarations anticipees a les memes types
  Client := FileText(R.Files, 'DemoClient.pas');
  Check(Pos('= class;', Client) = 0, 'noForwardDecls : plus de declaration anticipee dans l''unite client');
  Check(Pos('interface(IRestClient)', Client) > 0, 'noForwardDecls : l''interface du client est toujours generee');
end;

procedure TestEncoding;
var
  R: TGenResult;
  I: Integer;
  Bom: Boolean;
begin
  Check(Generate(CycleDoc, procedure(O: TBuilderOptions) begin O.Output.Encoding := 'utf-8-bom' end, R), 'utf-8-bom : generation');
  Bom := True;
  for I := 0 to High(R.Files) do
    if not ((R.Files[I].Bytes[0] = $EF) and (R.Files[I].Bytes[1] = $BB) and (R.Files[I].Bytes[2] = $BF)) then
      Bom := False;
  Check(Bom and (Length(R.Files) = 3), 'utf-8-bom : les trois fichiers commencent par le BOM');
  for I := 0 to High(R.Files) do
    if R.Files[I].FileName = 'DemoDtos.pas' then
      Check(Pos('unit DemoDtos;', TEncoding.UTF8.GetString(R.Files[I].Bytes, 3, Length(R.Files[I].Bytes) - 3)) = 1,
        'utf-8-bom : le contenu suit le BOM, sans autre changement');

  Check(not Generate(CycleDoc, procedure(O: TBuilderOptions) begin O.Output.Encoding := 'latin1' end, R), 'encodage inconnu : echec');
  Check((Length(R.Messages) = 1) and (Pos('Unknown encoding', R.Messages[0].Text) > 0), 'encodage inconnu : message clair');
end;

procedure TestUses;
var
  R: TGenResult;
  Client, Dtos: string;
begin
  Check(Generate(CycleDoc,
    procedure(O: TBuilderOptions)
    begin
      O.UsedUnits.Client := TArray<string>.Create('Foo.Types', 'foo.types', 'OpenApiRest', 'DemoClient');
      O.UsedUnits.Model := TArray<string>.Create('Foo.Model');
    end, R), 'uses : generation');
  Client := FileText(R.Files, 'DemoClient.pas');
  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Check(Pos('  DemoDtos, ' + sLineBreak + '  Foo.Types;', Client) > 0, 'uses : unite ajoutee en fin de clause, apres celles du generateur');
  Check(CountOf(Client, 'Foo.Types') = 1, 'uses : doublon (casse differente) ignore');
  Check(CountOf(Client, 'OpenApiRest') = 1, 'uses : une unite deja utilisee n''est pas repetee');
  Check((Pos('  DemoClient;', Client) = 0) and (Pos('  DemoClient, ', Client) = 0), 'uses : l''unite elle-meme n''est pas ajoutee');
  Check(Pos('Foo.Model;', Dtos) > 0, 'uses : unite du modele');
  Check(Pos('Foo.Model', FileText(R.Files, 'DemoJson.pas')) = 0, 'uses : les autres unites ne changent pas');
end;

procedure TestClientGuid;
var
  R: TGenResult;
  Client: string;
  Code: string;
begin
  Check(Generate(CycleDoc, nil, R), 'GUID du client : defaut');
  Check(Pos('interface(IRestClient)' + sLineBreak + '    [''', FileText(R.Files, 'DemoClient.pas')) = 0,
    'GUID du client : aucun sans entree (sortie historique)');

  Check(Generate(CycleDoc,
    procedure(O: TBuilderOptions) begin O.ServiceOptions.InterfaceGuids.AddOrSetValue('IDemoClient', '{5B0F1A10-0502-4C2A-9D11-A1B2C3D4E5FF}') end, R),
    'GUID du client : avec entree');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check(Pos('IDemoClient = interface(IRestClient)' + sLineBreak + '    [''{5B0F1A10-0502-4C2A-9D11-A1B2C3D4E5FF}'']', Client) > 0,
    'GUID du client : emis quand InterfaceGuids le donne (nom final de l''interface)');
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

function Target(const Extra: string): string;
begin
  Result := '{''version'':1,''swagger'':''s.json'',''targets'':[{''name'':''A'',''outputDir'':''o'',' + Extra + '''endpoints'':''all''}]}';
end;

procedure TestSettingsKeys;
var
  S: TSettings;
  Options: TBuilderOptions;
begin
  Check(SettingsCode(Target('''output'':{''encoding'':''utf-8-bom'',''noForwardDecls'':true},''uses'':{''client'':[''A.B''],''model'':[],''json'':[''C'']},')) = '',
    'parametrage : output et uses valides');
  Check(SettingsCode(Target('''output'':{''encoding'':''latin1''},')) = 'E-PARAM-ILLISIBLE|targets[0].output.encoding', 'encodage inconnu : chemin');
  Check(SettingsCode(Target('''output'':{''noForwardDecls'':''oui''},')) = 'E-PARAM-ILLISIBLE|targets[0].output.noForwardDecls', 'noForwardDecls : booleen exige');
  Check(SettingsCode(Target('''uses'':{''client'':''A''},')) = 'E-PARAM-ILLISIBLE|targets[0].uses.client', 'uses : tableau exige');
  Check(SettingsCode(Target('''uses'':{''client'':[''A'','''']},')) = 'E-PARAM-ILLISIBLE|targets[0].uses.client[1]', 'uses : chaine non vide');
  Check(SettingsCode(Target('''uses'':{''server'':[]},')) = 'E-CLE-INCONNUE|targets[0].uses.server', 'uses : cle inconnue');

  S := ParseSettings(J(Target('''output'':{''encoding'':''utf-8-bom'',''noForwardDecls'':true},''uses'':{''client'':[''A.B'']},')), 'C:\tmp');
  try
    Options := S.BuildOptions(S.Targets[0]);
    try
      Check((Options.Output.Encoding = 'utf-8-bom') and Options.Output.NoForwardDecls and
        (Length(Options.UsedUnits.Client) = 1) and (Options.UsedUnits.Client[0] = 'A.B'),
        'BuildOptions : options de sortie et uses de la cible');
    finally
      Options.Free;
    end;
  finally
    S.Free;
  end;
end;

procedure RunOutputTests;
begin
  TestDefaults;
  TestNoForwardDecls;
  TestEncoding;
  TestUses;
  TestClientGuid;
  TestSettingsKeys;
end;

end.
