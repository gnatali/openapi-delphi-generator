unit TestProjectTests;

{ Tests du jalon M10 : mini projet de test (testProject, D11 et D34) : table d'appels regeneree et seule comparee,
  gabarits ecrits une fois, squelettes JSON, arguments du constructeur, cles du parametrage. }

interface

procedure RunTestProjectTests;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Generics.Collections,
  OpenApiGen.Options,
  OpenApiGen.Logging,
  OpenApiGen.Metadata,
  OpenApiGen.Output,
  OpenApiGen.Engine,
  OpenApiGen.Settings,
  OpenApiGen.Project,
  OpenApiGen.TestProject,
  TestSupport;

const
  // Deux services (tags pets et store), un parametre de chemin, un corps et une reponse objet
  Doc =
    '{''openapi'':''3.0.3'',''info'':{''title'':''t'',''version'':''1''},''servers'':[{''url'':''https://api.example.com/v1''}],''paths'':{' +
    '''/pets'':{''get'':{''tags'':[''pets''],''operationId'':''listPets'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''type'':''string''}}}}}},' +
    '''post'':{''tags'':[''pets''],''operationId'':''addPet'',''requestBody'':{''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}},' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}}}}},' +
    '''/orders/{id}'':{''delete'':{''tags'':[''store''],''operationId'':''deleteOrder'',''parameters'':[{''name'':''id'',''in'':''path'',''required'':true,''schema'':{''type'':''integer'',''format'':''int64''}}],''responses'':{''204'':{''description'':''gone''}}}}},' +
    '''components'':{''schemas'':{''Pet'':{''type'':''object'',''properties'':{''name'':{''type'':''string''},''age'':{''type'':''integer''}}}}}}';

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
    Options.ServiceOptions.SolvingMode := MultipleClientsFromFirstTagAndOperationId;
    Options.ServiceOptions.InterfaceGuids.AddOrSetValue('IPetsService', '{5B0F1A10-0A01-4C2A-9D11-A1B2C3D4E5FF}');
    Options.ServiceOptions.InterfaceGuids.AddOrSetValue('IStoreService', '{5B0F1A10-0A02-4C2A-9D11-A1B2C3D4E5FF}');
    if Assigned(Configure) then
      Configure(Options);
    Request := Default(TGenRequest);
    Request.InputDocument := '(memoire)';
    Request.Options := Options;
    Request.Reader := TMemoryReader.Create(J(Doc));
    Request.Selection.Enabled := True;
    Request.Selection.All := True;
    Request.Selection.TargetName := 'T';
    R := OpenApiGen.Engine.Run(Request);
    Result := R.Success;
  finally
    Options.Free;
  end;
end;

function Find(const Files: TArray<TGeneratedFile>; const FileName: string; out F: TGeneratedFile): Boolean;
var
  Item: TGeneratedFile;
begin
  for Item in Files do
    if SameText(Item.FileName, FileName) then
    begin
      F := Item;
      Exit(True);
    end;
  F := Default(TGeneratedFile);
  Result := False;
end;

function CodeOfRun(Configure: TConfigure): string;
var
  R: TGenResult;
begin
  Gen(Configure, R);
  Result := FindMessage(R.Messages, 'E-PARAM-ILLISIBLE').Code + '|' + FindMessage(R.Messages, 'E-PARAM-ILLISIBLE').JsonPath;
end;

procedure TestOffByDefault;
var
  R: TGenResult;
begin
  Check(Gen(nil, R), 'sans testProject : generation');
  Check((Length(R.Files) = 3) and (R.Files[0].Dir = '') and not R.Files[0].CreateOnly, 'sans testProject : les trois unites, aucun dossier propre');
end;

procedure TestGeneration;
var
  R: TGenResult;
  F: TGeneratedFile;
  Calls, Main: string;
begin
  Check(Gen(procedure(O: TBuilderOptions)
    begin
      O.TestProject.Dir := 'test';
    end, R), 'testProject : generation');
  Check(Length(R.Files) = 8, 'testProject : trois unites et cinq fichiers du projet');
  Check(Find(R.Files, 'DemoTestCalls.pas', F) and (F.Dir = 'test') and not F.CreateOnly, 'testProject : la table d''appels est regeneree');
  Check(Find(R.Files, 'DemoTest.dpr', F) and (F.Dir = 'test') and F.CreateOnly, 'testProject : .dpr ecrit une fois');
  Check(Find(R.Files, 'DemoTest.dproj', F) and F.CreateOnly, 'testProject : .dproj ecrit une fois');
  Check(Find(R.Files, 'DemoTestMain.pas', F) and F.CreateOnly, 'testProject : fiche ecrite une fois');
  Check(Find(R.Files, 'DemoTestMain.dfm', F) and (F.Dir = 'test') and F.CreateOnly, 'testProject : .dfm de la fiche ecrit une fois');
  Check(Find(R.Files, 'DemoClient.pas', F) and (F.Dir = ''), 'testProject : les unites restent dans le dossier de sortie');

  Calls := FileText(R.Files, 'DemoTestCalls.pas');
  Check(Pos('unit DemoTestCalls;', Calls) = 1, 'table : nom de l''unite');
  Check(Pos('function TestCalls: TArray<TTestCall>;', Calls) > 0, 'table : fonction TestCalls');
  Check(Pos('SetLength(Result, 3);', Calls) > 0, 'table : trois appels');
  Check(Pos('Result[0].Key := ''GET /pets'';', Calls) > 0, 'table : cle d''endpoint');
  Check(Pos('Result[0].DataFile := ''GET__pets.json'';', Calls) > 0, 'table : fichier de donnees');
  Check(Pos('Result[2].DataFile := ''DELETE__orders__id_.json'';', Calls) > 0, 'table : accolades de la cle retirees du nom de fichier');
  Check(Pos('Client.Pets.ListPets', Calls) > 0, 'table : appel de la methode du service');
  Check(Pos('Client.Store.DeleteOrder(P0)', Calls) > 0, 'table : parametre de chemin passe');
  Check(Pos('P0 := Converter.Int64FromJsonValue(V)', Calls) > 0, 'table : parametre lu par le convertisseur');
  Check(Pos('Converter.TPetFromJsonValue(V)', Calls) > 0, 'table : corps lu par le convertisseur');
  Check(Pos('P0.Free;', Calls) > 0, 'table : parametre objet libere');
  Check(Pos('R.Free;', Calls) > 0, 'table : reponse objet liberee');
  Check(Pos('Result[1].Template := ''{"Body":{"name":"","age":0},"Response":{"name":"","age":0}}'';', Calls) > 0, 'table : squelette JSON du corps et de la reponse');
  Check(Pos('cDefaultBaseUrl = ''https://api.example.com/v1/'';', Calls) > 0, 'table : URL de base du swagger');
  Check(Pos('Result := TDemoClient.Create;', Calls) > 0, 'table : client sans parametres de configuration');
  Check(Pos('Result.Config.AccessToken := ApiKey;', Calls) > 0, 'table : cle d''API portee par la configuration');

  Main := FileText(R.Files, 'DemoTestMain.pas');
  Check((Pos('unit DemoTestMain;', Main) = 1) and (Pos('FCalls[Index].DataFile', Main) > 0), 'fiche : gabarit');
  Check(Pos('~', Main) = 0, 'fiche : aucun marqueur de gabarit restant');
  Check((Pos('{$R *.dfm}', Main) > 0) and (Pos('inherited Create(AOwner);', Main) > 0) and (Pos('CreateNew', Main) = 0),
    'fiche : chargee depuis son .dfm');
  Check(Pos('ScaleForPPI(Screen.PixelsPerInch);', Main) > 0, 'fiche : mise a l''echelle de l''ecran');
  Check((Pos('object MainForm: TMainForm', FileText(R.Files, 'DemoTestMain.dfm')) = 1) and
    (Pos('Caption = ''DemoTest''', FileText(R.Files, 'DemoTestMain.dfm')) > 0) and
    (Pos('~', FileText(R.Files, 'DemoTestMain.dfm')) = 0) and (Pos('%', FileText(R.Files, 'DemoTestMain.dfm')) = 0),
    'dfm : fiche principale, titre du projet, aucun marqueur');
  Check(Pos('DemoTestMain in ''DemoTestMain.pas'' {MainForm};', FileText(R.Files, 'DemoTest.dpr')) > 0, 'dpr : la fiche est declaree');
  Check(Pos('<Form>MainForm</Form>', FileText(R.Files, 'DemoTest.dproj')) > 0, 'dproj : la fiche est declaree');
  // .dproj aligne sur un projet VCL vierge de Delphi 11 (l'IDE refusait de compiler l'ancien gabarit)
  Check(Pos('<ProjectVersion>19.5</ProjectVersion>', FileText(R.Files, 'DemoTest.dproj')) > 0, 'dproj : version de projet de Delphi 11');
  Check((Pos('<Base_Win32>true</Base_Win32>', FileText(R.Files, 'DemoTest.dproj')) > 0) and
    (Pos('<Cfg_1_Win32>true</Cfg_1_Win32>', FileText(R.Files, 'DemoTest.dproj')) > 0) and
    (Pos('<Cfg_2_Win32>true</Cfg_2_Win32>', FileText(R.Files, 'DemoTest.dproj')) > 0), 'dproj : groupes par plateforme Win32');
  Check((Pos('<Manifest_File>$(BDS)\bin\default_app.manifest</Manifest_File>', FileText(R.Files, 'DemoTest.dproj')) > 0) and
    (Pos('<Icon_MainIcon>', FileText(R.Files, 'DemoTest.dproj')) > 0) and
    (Pos('<VerInfo_IncludeVerInfo>true</VerInfo_IncludeVerInfo>', FileText(R.Files, 'DemoTest.dproj')) > 0),
    'dproj : manifeste, icone et informations de version par defaut');
  Check(Pos('UserTools.proj', FileText(R.Files, 'DemoTest.dproj')) > 0, 'dproj : imports d''un projet vierge');
  Check(Pos('DCC_UsePackage', FileText(R.Files, 'DemoTest.dproj')) = 0, 'dproj : pas de liste de paquets propre a une installation');
  Check(Pos('{$R *.res}', FileText(R.Files, 'DemoTest.dpr')) > 0, 'dpr : ressources du projet liees');
  Check(Pos('<ProjectGuid>{', FileText(R.Files, 'DemoTest.dproj')) > 0, 'dproj : GUID de projet');
  Check(Pos('%', FileText(R.Files, 'DemoTest.dproj')) = 0, 'dproj : aucun marqueur de gabarit restant');

  // Tout est en ASCII : aucun octet accentue dans le projet de test
  for F in R.Files do
    if F.Dir = 'test' then
      Check(TEncoding.UTF8.GetString(F.Bytes) = TEncoding.ASCII.GetString(F.Bytes), 'ASCII seulement : ' + F.FileName);

  Check(Gen(procedure(O: TBuilderOptions)
    begin
      O.TestProject.Dir := 'test';
      O.TestProject.Name := 'DemoSandbox';
      O.TestProject.BaseUrl := 'https://dev.example.com/it''s';
      O.TestProject.UnitsDir := '..\out';
      SetLength(O.TestProject.SearchPath, 1);
      O.TestProject.SearchPath[0] := '../../Dist';
    end, R), 'testProject : nom, URL et chemins donnes');
  Check(Find(R.Files, 'DemoSandbox.dproj', F), 'testProject : nom du projet');
  Check(Pos('<DCC_UnitSearchPath>..\out;..\..\Dist;$(DCC_UnitSearchPath)', FileText(R.Files, 'DemoSandbox.dproj')) > 0, 'dproj : chemin de recherche des unites');
  Check(Pos('cDefaultBaseUrl = ''https://dev.example.com/it''''s'';', FileText(R.Files, 'DemoSandboxCalls.pas')) > 0, 'table : URL du parametrage prime, apostrophe doublee');
end;

procedure WithConfig(O: TBuilderOptions);
var
  Params: TArray<TClientConfigParam>;
  Args: TArray<TClientConfigArg>;
begin
  SetLength(Params, 3);
  Params[0].Name := 'pURL';
  Params[0].TypeName := 'String';
  Params[1].Name := 'pDelay';
  Params[1].TypeName := 'Integer';
  Params[2].Name := 'pDebug';
  Params[2].TypeName := 'Boolean';
  SetLength(Args, 1);
  Args[0].IsParam := True;
  Args[0].Value := 'pURL';
  O.ClientConfig.ConfigClass := 'TMyConfig';
  O.ClientConfig.ConfigUnit := 'My.Config';
  O.ClientConfig.Params := Params;
  O.ClientConfig.Args := Args;
  O.TestProject.Dir := 'test';
end;

procedure TestConstructorArgs;
var
  R: TGenResult;

begin
  Check(Gen(WithConfig, R), 'arguments : generation avec clientConfig');
  Check(Pos('Result := TDemoClient.Create('''', 0, False);', FileText(R.Files, 'DemoTestCalls.pas')) > 0,
    'arguments : valeurs neutres selon le type des parametres');
  Check(Gen(procedure(O: TBuilderOptions)
    begin
      WithConfig(O);
      SetLength(O.TestProject.ConstructorArgs, 3);
      O.TestProject.ConstructorArgs[0] := '''http://localhost''';
      O.TestProject.ConstructorArgs[1] := '5';
      O.TestProject.ConstructorArgs[2] := 'True';
    end, R), 'arguments : expressions du parametrage');
  Check(Pos('Result := TDemoClient.Create(''http://localhost'', 5, True);', FileText(R.Files, 'DemoTestCalls.pas')) > 0,
    'arguments : expressions reprises telles quelles');

  Check(Gen(procedure(O: TBuilderOptions)
    begin
      WithConfig(O);
      SetLength(O.TestProject.ConstructorArgs, 3);
      O.TestProject.ConstructorArgs[0] := '$baseUrl';
      O.TestProject.ConstructorArgs[1] := '5';
      O.TestProject.ConstructorArgs[2] := '$apiKey';
    end, R), 'arguments : marqueurs de la fiche');
  Check(Pos('Result := TDemoClient.Create(BaseUrl, 5, ApiKey);', FileText(R.Files, 'DemoTestCalls.pas')) > 0,
    'arguments : $baseUrl et $apiKey deviennent les parametres de CreateTestClient');
  Check(Pos('AccessToken', FileText(R.Files, 'DemoTestCalls.pas')) = 0, 'arguments : la cle citee par le constructeur n''est pas aussi un jeton porteur');
  Check(CodeOfRun(procedure(O: TBuilderOptions)
    begin
      WithConfig(O);
      SetLength(O.TestProject.ConstructorArgs, 2);
      O.TestProject.ConstructorArgs[0] := '''a''';
      O.TestProject.ConstructorArgs[1] := '1';
    end) = 'E-PARAM-ILLISIBLE|testProject.constructorArgs', 'arguments : nombre different de constructorParams');
  Check(CodeOfRun(procedure(O: TBuilderOptions)
    begin
      O.TestProject.Dir := 'test';
      SetLength(O.TestProject.ConstructorArgs, 1);
      O.TestProject.ConstructorArgs[0] := '1';
    end) = 'E-PARAM-ILLISIBLE|testProject.constructorArgs', 'arguments : sans parametres de constructeur declares');
  Check(CodeOfRun(procedure(O: TBuilderOptions)
    begin
      O.TestProject.Dir := 'test';
      O.TestProject.Name := 'not valid';
    end) = 'E-PARAM-ILLISIBLE|testProject.name', 'nom du projet invalide');
  Check(CodeOfRun(procedure(O: TBuilderOptions)
    begin
      O.TestProject.Dir := 'test';
      O.XDataService := True;
    end) = 'E-PARAM-ILLISIBLE|testProject', 'saveur XData refusee');
end;

procedure TestSkeleton;
var
  A, B: TObjectMetaType;
  Prop: TMetaProperty;
  Str, Num, Flag, Tags, Dbl, When: IMetaType;

  procedure AddProp(Owner: TObjectMetaType; const Name: string; AType: IMetaType);
  begin
    Prop := TMetaProperty.Create;
    Prop.RestName := Name;
    Prop.PropName := Name;
    Prop.PropType := AType;
    Owner.Props.Add(Prop);
  end;

var
  IntfA, IntfB: IMetaType;
begin
  Str := TStringMetaType.Create;
  Num := TInt64MetaType.Create;
  Flag := TBooleanMetaType.Create;
  Tags := TListMetaType.Create(Str);
  Dbl := TDoubleMetaType.Create;
  When := TDateTimeMetaType.Create;
  A := TObjectMetaType.Create('TA');
  IntfA := A;
  B := TObjectMetaType.Create('TB');
  IntfB := B;
  AddProp(B, 'x', Dbl);
  AddProp(B, 'back', IntfA);
  AddProp(A, 'name', Str);
  AddProp(A, 'id', Num);
  AddProp(A, 'ok', Flag);
  AddProp(A, 'tags', Tags);
  AddProp(A, 'child', IntfB);
  AddProp(A, 'self', IntfA);
  AddProp(A, 'when', When);
  Check(JsonSkeleton(IntfA) = '{"name":"","id":0,"ok":false,"tags":[],"child":{"x":0,"back":{}},"self":{},"when":""}',
    'squelette : types simples, liste, objet imbrique, cycle coupe');
  Check(JsonSkeleton(Num) = '0', 'squelette : entier');
  Check(JsonSkeleton(nil) = 'null', 'squelette : type absent');
end;

procedure TestFileName;
begin
  Check(TestDataFileName('GET /pet/{petId}') = 'GET__pet__petId_.json', 'fichier de donnees : cle assainie');
  Check(TestDataFileName('GET /a?b=c') = 'GET__a_b=c.json', 'fichier de donnees : caracteres interdits remplaces');
end;

procedure TestSettings;
const
  Head = '{''version'':1,''swagger'':''x.json'',''targets'':[{''name'':''V3'',''outputDir'':''out'',';
var
  S: TSettings;
  T: TTargetSettings;
  Options: TBuilderOptions;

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
  S := ParseSettings(J(Head + '''testProject'':{''dir'':''test'',''name'':''MyTest'',''baseUrl'':''http://x'',' +
    '''searchPath'':[''../Dist''],''constructorArgs'':[''1'',''2'']},''endpoints'':''all''}]}'), 'C:\tmp');
  try
    T := S.Targets[0];
    Check((T.TestDir = 'test') and (T.TestName = 'MyTest') and (T.TestBaseUrl = 'http://x') and (Length(T.TestSearchPath) = 1) and
      (Length(T.TestConstructorArgs) = 2), 'parametrage : testProject lu');
    Options := S.BuildOptions(T);
    try
      Check(Options.TestProject.Active and (Options.TestProject.Dir = 'test') and (Options.TestProject.Name = 'MyTest'),
        'parametrage : options construites');
      Check(Options.TestProject.UnitsDir = '..\out', 'parametrage : dossier des unites relatif au projet (' + Options.TestProject.UnitsDir + ')');
    finally
      Options.Free;
    end;
  finally
    S.Free;
  end;

  S := ParseSettings(J(Head + '''endpoints'':''all''}]}'), 'C:\tmp');
  try
    Options := S.BuildOptions(S.Targets[0]);
    try
      Check(not Options.TestProject.Active, 'parametrage : sans testProject, inactif');
    finally
      Options.Free;
    end;
  finally
    S.Free;
  end;

  Check(CodeOf(Head + '''testProject'':{''name'':''X''},''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].testProject.dir',
    'parametrage : testProject sans dir');
  Check(CodeOf(Head + '''testProject'':{''dir'':''t'',''foo'':1},''endpoints'':''all''}]}') = 'E-CLE-INCONNUE|targets[0].testProject.foo',
    'parametrage : cle inconnue de testProject');
  Check(CodeOf(Head + '''testProject'':{''dir'':''t'',''name'':''a b''},''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].testProject.name',
    'parametrage : nom de projet invalide');
  Check(CodeOf(Head + '''testProject'':{''dir'':''t'',''searchPath'':''x''},''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].testProject.searchPath',
    'parametrage : searchPath doit etre une liste');
  Check(CodeOf(Head + '''testProject'':''t'',''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].testProject',
    'parametrage : testProject doit etre un objet');
end;

procedure TestProject;
var
  Dir, SettingsFile, TestDir, CallsFile, MainFile, DprFile: string;
  Request: TProjectRequest;
  R: TProjectResult;
  Original: string;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'oadg-m10-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Dir);
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    TFile.WriteAllText(TPath.Combine(Dir, 'swagger.json'), J(Doc), TEncoding.UTF8);
    TFile.WriteAllText(SettingsFile, J(
      '{''version'':1,''swagger'':''swagger.json'',''options'':{''ClientName'':''Demo'',''ServiceOptions'':{' +
      '''SolvingMode'':''MultipleClientsFromFirstTagAndOperationId'',''InterfaceGuids'':{''IPetsService'':''{5B0F1A10-0A01-4C2A-9D11-A1B2C3D4E5FF}'',' +
      '''IStoreService'':''{5B0F1A10-0A02-4C2A-9D11-A1B2C3D4E5FF}''}}},' +
      '''targets'':[{''name'':''V3'',''outputDir'':''out'',''testProject'':{''dir'':''test'',''searchPath'':[''../Dist'']},''endpoints'':''all''}]}'), TEncoding.UTF8);
    TestDir := TPath.Combine(Dir, 'test');
    CallsFile := TPath.Combine(TestDir, 'DemoTestCalls.pas');
    MainFile := TPath.Combine(TestDir, 'DemoTestMain.pas');
    DprFile := TPath.Combine(TestDir, 'DemoTest.dpr');

    Request := Default(TProjectRequest);
    Request.SettingsFile := SettingsFile;
    Request.Mode := pmCheck;
    Check(RunProject(Request).ExitCode = 1, 'projet : -check avant generation = ecart (table d''appels absente)');
    Check(not TDirectory.Exists(TestDir), 'projet : -check n''ecrit rien');

    Request.Mode := pmGenerate;
    R := RunProject(Request);
    Check(R.ExitCode = 0, 'projet : generation');
    Check(TFile.Exists(CallsFile) and TFile.Exists(MainFile) and TFile.Exists(DprFile) and
      TFile.Exists(TPath.Combine(TestDir, 'DemoTest.dproj')) and TFile.Exists(TPath.Combine(TestDir, 'DemoTestMain.dfm')),
      'projet : les cinq fichiers sont dans le dossier du projet');
    Check(TFile.Exists(TPath.Combine(TPath.Combine(Dir, 'out'), 'DemoClient.pas')), 'projet : les unites sont dans le dossier de sortie');
    Check(Pos('<DCC_UnitSearchPath>..\out;..\Dist;', TFile.ReadAllText(TPath.Combine(TestDir, 'DemoTest.dproj'), TEncoding.UTF8)) > 0,
      'projet : chemin de recherche relatif au dossier du projet');

    Request.Mode := pmCheck;
    Check(RunProject(Request).ExitCode = 0, 'projet : -check identique');

    // Un gabarit modifie ou supprime ne change pas le resultat de -check, et la generation ne l'ecrase pas
    TFile.AppendAllText(MainFile, '// ma modification', TEncoding.UTF8);
    TFile.Delete(DprFile);
    Check(RunProject(Request).ExitCode = 0, 'projet : -check ignore les gabarits modifies ou absents');
    Request.Mode := pmGenerate;
    Check(RunProject(Request).ExitCode = 0, 'projet : regeneration');
    Check(Pos('// ma modification', TFile.ReadAllText(MainFile, TEncoding.UTF8)) > 0, 'projet : un gabarit existant n''est pas ecrase');
    Check(TFile.Exists(DprFile), 'projet : un gabarit absent est recree');

    // La table d'appels, elle, est comparee et restauree
    Original := TFile.ReadAllText(CallsFile, TEncoding.UTF8);
    TFile.AppendAllText(CallsFile, '// x', TEncoding.UTF8);
    Request.Mode := pmCheck;
    Check(RunProject(Request).ExitCode = 1, 'projet : -check detecte une table d''appels modifiee');
    Request.Mode := pmGenerate;
    Check(RunProject(Request).ExitCode = 0, 'projet : regeneration de la table');
    Check(TFile.ReadAllText(CallsFile, TEncoding.UTF8) = Original, 'projet : table restauree');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure RunTestProjectTests;
begin
  Writeln;
  Writeln('--- Mini projet de test (M10) ---');
  TestOffByDefault;
  TestGeneration;
  TestConstructorArgs;
  TestSkeleton;
  TestFileName;
  TestSettings;
  TestProject;
end;

end.
