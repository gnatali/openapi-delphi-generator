unit InitTests;

{ Tests de la commande « init » : creation d'un parametrage valide depuis un swagger (nom du client deduit du titre,
  mode choisi selon les tags, endpoints importables listes un par un, GUID d'interface generes, chemin du swagger
  relatif), refus d'ecraser un fichier, erreurs, reconnaissance d'un swagger par l'interface. }

interface

procedure RunInitTests;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils,
  OpenApiGen.Logging,
  OpenApiGen.Options,
  OpenApiGen.Init,
  OpenApiGen.Project,
  TestSupport;

const
  Doc =
    '{''openapi'':''3.0.3'',''info'':{''title'':''Pet Store - v2'',''version'':''1''},''servers'':[{''url'':''http://h/''}],''paths'':{' +
    '''/orders/{order_id}'':{''get'':{''tags'':[''Orders''],''operationId'':''get_order'',''parameters'':[' +
    '{''name'':''order_id'',''in'':''path'',''required'':true,''schema'':{''type'':''integer''}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Order''}}}}}}},' +
    '''/pets'':{''post'':{''tags'':[''Pets''],''operationId'':''create_pet'',''requestBody'':{''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}},' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}}}}},' +
    '''/upload'':{''post'':{''tags'':[''Pets''],''operationId'':''upload'',''requestBody'':{''content'':{''multipart/form-data'':{''schema'':{''type'':''object''}}}},' +
    '''responses'':{''200'':{''description'':''ok''}}}}},' +
    '''components'':{''schemas'':{' +
    '''Order'':{''type'':''object'',''properties'':{''reference'':{''type'':''string''}}},' +
    '''Pet'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''name'':{''type'':''string''}}}}}}';

  // une operation sans tag : le mode par tag n'est pas adapte
  DocUntagged =
    '{''openapi'':''3.0.3'',''info'':{''title'':''x'',''version'':''1''},''servers'':[{''url'':''http://h/''}],''paths'':{' +
    '''/a'':{''get'':{''tags'':[''T''],''operationId'':''a'',''responses'':{''200'':{''description'':''ok''}}}},' +
    '''/b'':{''get'':{''operationId'':''b'',''responses'':{''200'':{''description'':''ok''}}}}}}';

  DocNothing =
    '{''openapi'':''3.0.3'',''info'':{''title'':''x'',''version'':''1''},''servers'':[{''url'':''http://h/''}],''paths'':{' +
    '''/upload'':{''post'':{''operationId'':''upload'',''requestBody'':{''content'':{''multipart/form-data'':{''schema'':{''type'':''object''}}}},' +
    '''responses'':{''200'':{''description'':''ok''}}}}}}';

function NewDir(const Prefix, SwaggerText: string): string;
begin
  Result := TPath.Combine(TPath.GetTempPath, Prefix + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Result);
  TFile.WriteAllText(TPath.Combine(Result, 'swagger.json'), J(SwaggerText), TEncoding.UTF8);
end;

function Init(const Swagger, SettingsFile: string): TInitResult;
var
  Request: TInitRequest;
begin
  Request := Default(TInitRequest);
  Request.Swagger := Swagger;
  Request.SettingsFile := SettingsFile;
  Result := RunInit(Request);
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

procedure TestClientName;
begin
  Check(ClientNameFromTitle('Pet Store - v2') = 'PetStoreV2', 'nom du client : mots accoles en majuscule initiale');
  Check(ClientNameFromTitle('swagger petstore') = 'SwaggerPetstore', 'nom du client : minuscules initiales');
  Check(ClientNameFromTitle('') = 'Api', 'nom du client : titre vide');
  Check(ClientNameFromTitle('3d api') = 'Api3dApi', 'nom du client : ne commence pas par un chiffre');
  Check(ClientNameFromTitle('Café & co') = 'CafCo', 'nom du client : lettres ASCII seulement');
end;

// Un swagger bien tague : un service par tag, GUID pour chaque interface, endpoints importables seulement
procedure TestTagged;
var
  Dir, SettingsFile, Content, Client: string;
  R: TInitResult;
begin
  Dir := NewDir('oadg-init-', Doc);
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    R := Init(TPath.Combine(Dir, 'swagger.json'), SettingsFile);
    Check(R.ExitCode = 0, 'init : reussi');
    Check(TFile.Exists(SettingsFile), 'init : fichier cree');
    Check(R.Build.Mode = TServiceSolvingMode.MultipleClientsFromFirstTagAndOperationId, 'init : un service par tag quand tout est tague');
    Check(R.Build.ClientName = 'PetStoreV2', 'init : nom du client deduit du titre');
    Check(R.Build.TargetName = 'PetStoreV2', 'init : la cible porte le nom du client');
    Check((R.Build.EndpointCount = 2) and (R.Build.SkippedCount = 1), 'init : deux endpoints listes, le multipart est ignore');
    Check(HasCode(R.Messages, 'W-ENDPOINT-IGNORE'), 'init : avertissement pour l''endpoint ignore');
    Check(Length(R.Build.Interfaces) = 2, 'init : une interface par service');
    Content := TFile.ReadAllText(SettingsFile, TEncoding.UTF8);
    Check(Pos('"swagger": "swagger.json"', Content) > 0, 'init : swagger relatif au parametrage');
    Check((Pos('"IOrdersService": "{', Content) > 0) and (Pos('"IPetsService": "{', Content) > 0), 'init : GUID de chaque interface');
    Check((Pos('"key": "GET /orders/{order_id}"', Content) > 0) and (Pos('"key": "POST /pets"', Content) > 0) and
      (Pos('upload', Content) = 0), 'init : endpoints importables listes un par un');
    Check(Pos('"endpoints": "all"', Content) = 0, 'init : pas de "all"');
    Check((Pos('"outputDir": "src"', Content) > 0) and (Pos('PetStoreV2', Content) > 0), 'init : dossier de sortie par defaut');

    // le parametrage cree se genere et se verifie sans autre saisie
    Check(Generate(SettingsFile, pmGenerate) = 0, 'init : la generation reussit');
    Check(Generate(SettingsFile, pmCheck) = 0, 'init : -check identique');
    Client := TFile.ReadAllText(TPath.Combine(TPath.Combine(Dir, 'src'), 'PetStoreV2Client.pas'), TEncoding.UTF8);
    Check((Pos('IOrdersService', Client) > 0) and (Pos('IPetsService', Client) > 0), 'init : les services du swagger sont generes');

    // refus d'ecraser
    R := Init(TPath.Combine(Dir, 'swagger.json'), SettingsFile);
    Check((R.ExitCode = 2) and HasCode(R.Messages, 'E-ECRITURE'), 'init : un fichier existant n''est pas ecrase');
    Check(TFile.ReadAllText(SettingsFile, TEncoding.UTF8) = Content, 'init : fichier existant intact');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

// Une operation sans tag : client unique ; noms, dossier et cible donnes ; swagger dans un autre dossier
procedure TestChoices;
var
  Dir, SettingsFile, Content: string;
  Request: TInitRequest;
  R: TInitResult;
begin
  Dir := NewDir('oadg-init2-', DocUntagged);
  try
    SettingsFile := TPath.Combine(TPath.Combine(Dir, 'conf'), 'settings.json');
    Request := Default(TInitRequest);
    Request.Swagger := TPath.Combine(Dir, 'swagger.json');
    Request.SettingsFile := SettingsFile;
    R := RunInit(Request);
    Check((R.ExitCode = 0) and (R.Build.Mode = TServiceSolvingMode.SingleClientFromOperationId), 'init : client unique si une operation n''a pas de tag');
    Content := TFile.ReadAllText(SettingsFile, TEncoding.UTF8);
    Check(Pos('"swagger": "../swagger.json"', Content) > 0, 'init : chemin relatif vers un autre dossier');
    Check(Pos('"IService": "{', Content) > 0, 'init : GUID de l''interface du client unique');
    TFile.Delete(SettingsFile);

    Request.ClientName := 'Shop';
    Request.TargetName := 'V1';
    Request.OutputDir := '..\gen';
    Request.ModeGiven := True;
    Request.Mode := TServiceSolvingMode.SingleClientFromOperationId;
    R := RunInit(Request);
    Check(R.ExitCode = 0, 'init avec choix : reussi');
    Content := TFile.ReadAllText(SettingsFile, TEncoding.UTF8);
    Check((Pos('"ClientName": "Shop"', Content) > 0) and (Pos('"name": "V1"', Content) > 0) and
      (Pos('"outputDir": "..\\gen"', Content) > 0), 'init avec choix : nom, cible et dossier ecrits');
    Check(Generate(SettingsFile, pmGenerate) = 0, 'init avec choix : la generation reussit');
    Check(TFile.Exists(TPath.Combine(TPath.Combine(Dir, 'gen'), 'ShopClient.pas')), 'init avec choix : fichiers dans le dossier demande');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TestErrors;
var
  Dir, SettingsFile: string;
  Request: TInitRequest;
  R: TInitResult;
begin
  Dir := NewDir('oadg-init3-', Doc);
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    R := Init(TPath.Combine(Dir, 'absent.json'), SettingsFile);
    Check((R.ExitCode = 2) and HasCode(R.Messages, 'E-SWAGGER-ILLISIBLE') and not TFile.Exists(SettingsFile), 'erreur : swagger absent');

    TFile.WriteAllText(TPath.Combine(Dir, 'other.json'), '{"a":1}', TEncoding.UTF8);
    R := Init(TPath.Combine(Dir, 'other.json'), SettingsFile);
    Check((R.ExitCode = 2) and HasCode(R.Messages, 'E-SWAGGER-ILLISIBLE') and not TFile.Exists(SettingsFile), 'erreur : document qui n''est pas OpenAPI');

    TFile.WriteAllText(TPath.Combine(Dir, 'bad.json'), '{not json', TEncoding.UTF8);
    R := Init(TPath.Combine(Dir, 'bad.json'), SettingsFile);
    Check((R.ExitCode = 2) and HasCode(R.Messages, 'E-SWAGGER-ILLISIBLE'), 'erreur : JSON invalide');

    TFile.WriteAllText(TPath.Combine(Dir, 'nothing.json'), J(DocNothing), TEncoding.UTF8);
    R := Init(TPath.Combine(Dir, 'nothing.json'), SettingsFile);
    Check((R.ExitCode = 2) and HasCode(R.Messages, 'E-ENDPOINT-NON-GENERE') and not TFile.Exists(SettingsFile), 'erreur : aucun endpoint importable');

    R := Init('', SettingsFile);
    Check(R.ExitCode = 2, 'erreur : aucun swagger donne');

    // sans serveur dans le swagger : l'URL de l'API se donne a l'init et s'ecrit dans options.DocumentUrl
    TFile.WriteAllText(TPath.Combine(Dir, 'noserver.json'),
      J(StringReplace(DocUntagged, '''servers'':[{''url'':''http://h/''}],', '', [])), TEncoding.UTF8);
    R := Init(TPath.Combine(Dir, 'noserver.json'), SettingsFile);
    Check((R.ExitCode = 2) and not TFile.Exists(SettingsFile), 'erreur : swagger sans serveur ni URL donnee');
    Request := Default(TInitRequest);
    Request.Swagger := TPath.Combine(Dir, 'noserver.json');
    Request.SettingsFile := SettingsFile;
    Request.DocumentUrl := 'http://api.example.com';
    R := RunInit(Request);
    Check(R.ExitCode = 0, 'URL donnee : init reussi');
    Check(Pos('"DocumentUrl": "http://api.example.com"', TFile.ReadAllText(SettingsFile, TEncoding.UTF8)) > 0, 'URL donnee : ecrite dans les options');
    Check(Generate(SettingsFile, pmGenerate) = 0, 'URL donnee : la generation reussit');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TestIsOpenApiDocument;
var
  Dir, Settings: string;
begin
  Dir := NewDir('oadg-init4-', Doc);
  try
    Check(IsOpenApiDocument(TPath.Combine(Dir, 'swagger.json')), 'reconnaissance : un swagger OpenAPI');
    TFile.WriteAllText(TPath.Combine(Dir, 'v2.json'), '{"swagger":"2.0","paths":{}}', TEncoding.UTF8);
    Check(IsOpenApiDocument(TPath.Combine(Dir, 'v2.json')), 'reconnaissance : un swagger 2.0');
    Settings := TPath.Combine(Dir, 'settings.json');
    TFile.WriteAllText(Settings, '{"version":1,"swagger":"swagger.json","targets":[]}', TEncoding.UTF8);
    Check(not IsOpenApiDocument(Settings), 'reconnaissance : un parametrage n''est pas un swagger');
    TFile.WriteAllText(TPath.Combine(Dir, 'junk.json'), 'junk', TEncoding.UTF8);
    Check(not IsOpenApiDocument(TPath.Combine(Dir, 'junk.json')), 'reconnaissance : un fichier illisible n''est pas un swagger');
    Check(not IsOpenApiDocument(TPath.Combine(Dir, 'missing.json')), 'reconnaissance : un fichier absent n''est pas un swagger');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure RunInitTests;
begin
  TestClientName;
  TestTagged;
  TestChoices;
  TestErrors;
  TestIsOpenApiDocument;
end;

end.
