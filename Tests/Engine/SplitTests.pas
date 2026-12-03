unit SplitTests;

{ Tests du jalon M8c : decoupage d'URL par endpoint (urlSplit, maxUrlLength). }

interface

procedure RunSplitTests;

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
  // Deux parametres de requete tableau dans /items/two, une reponse sans objet dans /items/plain
  SplitDoc =
    '{''openapi'':''3.0.3'',''info'':{''title'':''t'',''version'':''1''},''servers'':[{''url'':''http://localhost/api''}],''paths'':{' +
    '''/items/detail'':{''get'':{''tags'':[''items''],''operationId'':''detail'',''parameters'':[' +
    '{''name'':''codes'',''in'':''query'',''schema'':{''type'':''array'',''items'':{''type'':''string''}}},' +
    '{''name'':''catalog'',''in'':''query'',''schema'':{''type'':''string''}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Detail''}}}}}}},' +
    '''/items/names'':{''get'':{''tags'':[''items''],''operationId'':''names'',''parameters'':[' +
    '{''name'':''codes'',''in'':''query'',''schema'':{''type'':''array'',''items'':{''type'':''string''}}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Names''}}}}}}},' +
    '''/items/sized'':{''get'':{''tags'':[''items''],''operationId'':''sized'',''parameters'':[' +
    '{''name'':''codes'',''in'':''query'',''schema'':{''type'':''array'',''items'':{''type'':''string''}}},' +
    '{''name'':''size'',''in'':''query'',''schema'':{''type'':''string''}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Detail''}}}}}}},' +
    '''/items/plain'':{''get'':{''tags'':[''items''],''operationId'':''plain'',''parameters'':[' +
    '{''name'':''codes'',''in'':''query'',''schema'':{''type'':''array'',''items'':{''type'':''string''}}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''type'':''string''}}}}}}},' +
    '''/items/two'':{''get'':{''tags'':[''items''],''operationId'':''two'',''parameters'':[' +
    '{''name'':''codes'',''in'':''query'',''schema'':{''type'':''array'',''items'':{''type'':''string''}}},' +
    '{''name'':''others'',''in'':''query'',''schema'':{''type'':''array'',''items'':{''type'':''string''}}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Detail''}}}}}}}},' +
    '''components'':{''schemas'':{' +
    '''Detail'':{''type'':''object'',''properties'':{''Message'':{''type'':''array'',''items'':{''$ref'':''#/components/schemas/Item''}},''Other'':{''type'':''string''}}},' +
    '''Item'':{''type'':''object'',''properties'':{''code'':{''type'':''string''},''label'':{''type'':''string''}}},' +
    '''Names'':{''type'':''object'',''properties'':{''Message'':{''type'':''object'',''additionalProperties'':{''type'':''array'',''items'':{''$ref'':''#/components/schemas/Item''}}}}}}}}';

type
  TConfigure = reference to procedure(O: TBuilderOptions);

procedure AddSplit(O: TBuilderOptions; const Key, Param, Merge, Prop: string; const Statuses: array of Integer);
var
  Names: TEndpointNames;
  I: Integer;
begin
  if not O.ServiceOptions.EndpointNames.TryGetValue(Key, Names) then
  begin
    Names := TEndpointNames.Create;
    O.ServiceOptions.EndpointNames.Add(Key, Names);
  end;
  Names.SplitParam := Param;
  Names.SplitMerge := Merge;
  Names.SplitProperty := Prop;
  SetLength(Names.SplitStatuses, Length(Statuses));
  for I := 0 to High(Statuses) do
    Names.SplitStatuses[I] := Statuses[I];
end;

function Gen(Configure: TConfigure; out R: TGenResult): Boolean;
var
  Options: TBuilderOptions;
  Request: TGenRequest;
begin
  Options := TBuilderOptions.Create;
  try
    Options.ClientName := 'Demo';
    Options.ServiceOptions.SolvingMode := MultipleClientsFromFirstTagAndOperationId;
    Options.ServiceOptions.InterfaceGuids.AddOrSetValue('IItemsService', '{5B0F1A10-0A01-4C2A-9D11-A1B2C3D4E5FF}');
    if Assigned(Configure) then
      Configure(Options);
    Request := Default(TGenRequest);
    Request.InputDocument := '(memoire)';
    Request.Options := Options;
    Request.Reader := TMemoryReader.Create(J(SplitDoc));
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

// Genere avec le decoupage demande sur un endpoint et attend l'erreur E-DECOUPAGE-TYPE
procedure ExpectSplitError(const Title, Key, Param, Merge, Prop, Text: string);
var
  R: TGenResult;
begin
  Check(not Gen(procedure(O: TBuilderOptions)
    begin
      AddSplit(O, Key, Param, Merge, Prop, []);
    end, R), Title + ' : echec');
  Check(Count(R, 'E-DECOUPAGE-TYPE', Text) = 1, Title + ' : E-DECOUPAGE-TYPE');
end;

procedure TestList;
var
  R: TGenResult;
  Client: string;
begin
  Check(Gen(procedure(O: TBuilderOptions)
    begin
      O.ServiceOptions.MaxUrlLength := 300;
      AddSplit(O, 'GET /items/detail', 'codes', 'list', '', [404, 500]);
    end, R), 'liste : generation');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check(Pos('function Detail(Codes: stringArray; Catalog: string): TDetail;', Client) > 0, 'liste : l''interface garde sa signature');
  Check((Pos('function DetailBatch(Codes: stringArray; Catalog: string): TDetail;', Client) > 0) and
    (Pos('procedure DetailMerge(var Target: TDetail; Part: TDetail);', Client) > 0), 'liste : methodes privees de lot et de fusion');
  Check(Pos('Start := UrlBaseLength(''/items/detail'') + EncodedQueryLength(''catalog'', Catalog);', Client) > 0,
    'liste : longueur de base avec les autres parametres de requete');
  Check(Pos('if (Length(Batch) > 0) and (Used + Size > 300) then', Client) > 0, 'liste : seuil de maxUrlLength');
  Check(Pos('if (Response.StatusCode = 404) or (Response.StatusCode = 500) then', Client) > 0, 'liste : statuts ignores dans le lot');
  Check((Pos('Part.Message.OwnsObjects := False;', Client) > 0) and (Pos('Target.Message.AddRange(Part.Message);', Client) > 0),
    'liste : elements deplaces puis lot libere');
  Check(Pos('Result.Free;', Client) > 0, 'liste : une erreur libere le deja fusionne');
  Check(Pos('NamesBatch', Client) = 0, 'liste : un endpoint non declare n''est pas decoupe');
end;

procedure TestDictionary;
var
  R: TGenResult;
  Client: string;
begin
  Check(Gen(procedure(O: TBuilderOptions)
    begin
      AddSplit(O, 'GET /items/names', 'codes', 'dictionary', '', []);
    end, R), 'dictionnaire : generation');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check(Pos('for Key in Part.Message.Keys.ToArray do', Client) > 0, 'dictionnaire : parcours des cles du lot');
  Check(Pos('Target.Message.Add(Key, Part.Message.ExtractPair(Key).Value);', Client) > 0, 'dictionnaire : la premiere valeur d''une cle gagne');
  Check(Pos('Used + Size > 2000', Client) > 0, 'seuil par defaut de 2000');
  Check(Pos('DetailBatch', Client) = 0, 'dictionnaire : le service de liste n''est pas touche');
end;

procedure TestNameCollision;
var
  R: TGenResult;
  Client: string;
begin
  Check(Gen(procedure(O: TBuilderOptions)
    begin
      AddSplit(O, 'GET /items/sized', 'codes', 'list', '', []);
    end, R), 'collision : generation');
  Client := FileText(R.Files, 'DemoClient.pas');
  Check((Pos('Size_: Integer;', Client) > 0) and (Pos('Size_ := EncodedQueryLength(''codes'', Value);', Client) > 0),
    'collision : la variable locale ne heurte pas le parametre Size');
end;

procedure TestErrors;
begin
  ExpectSplitError('parametre absent', 'GET /items/detail', 'nope', 'list', '', 'is not a parameter');
  ExpectSplitError('parametre qui n''est pas un tableau', 'GET /items/detail', 'catalog', 'list', '', 'must be an array query parameter');
  ExpectSplitError('deux tableaux de requete', 'GET /items/two', 'codes', 'list', '', 'one array query parameter only');
  ExpectSplitError('reponse sans objet', 'GET /items/plain', 'codes', 'list', '', 'needs an object response');
  ExpectSplitError('propriete absente', 'GET /items/detail', 'codes', 'list', 'Nothing', 'has no property');
  ExpectSplitError('propriete qui n''est pas une liste', 'GET /items/detail', 'codes', 'list', 'Other', 'is not a list');
  ExpectSplitError('liste declaree sur un dictionnaire', 'GET /items/names', 'codes', 'list', '', 'is not a list');
  ExpectSplitError('dictionnaire declare sur une liste', 'GET /items/detail', 'codes', 'dictionary', '', 'is not a dictionary');
end;

procedure TestSettings;
const
  Head = '{''version'':1,''swagger'':''x.json'',''targets'':[{''name'':''V3'',''outputDir'':''out'',';
var
  S: TSettings;
  T: TTargetSettings;
  Options: TBuilderOptions;
  Names: TEndpointNames;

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
  S := ParseSettings(J(Head + '''maxUrlLength'':600,''endpoints'':[{''key'':''GET /items/detail'',''urlSplit'':{''param'':''codes'',''merge'':''list'',' +
    '''property'':''Message'',''ignoreStatus'':[404,500,404]}}]}]}'), 'C:\tmp');
  try
    T := S.Targets[0];
    Check((T.MaxUrlLength = 600) and (Length(T.UrlSplits) = 1) and (T.UrlSplits[0].Param = 'codes') and (T.UrlSplits[0].Merge = 'list') and
      (T.UrlSplits[0].PropName = 'Message') and (Length(T.UrlSplits[0].Statuses) = 2), 'parametrage : urlSplit lu, statuts sans doublon');
    Options := S.BuildOptions(T);
    try
      Check((Options.ServiceOptions.MaxUrlLength = 600) and Options.ServiceOptions.EndpointNames.TryGetValue('GET /items/detail', Names) and
        Names.SplitActive and (Names.SplitMerge = 'list') and (Length(Names.SplitStatuses) = 2), 'parametrage : options construites');
    finally
      Options.Free;
    end;
  finally
    S.Free;
  end;

  Check(CodeOf(Head + '''endpoints'':[{''key'':''GET /x'',''urlSplit'':{''merge'':''list''}}]}]}') = 'E-PARAM-ILLISIBLE|targets[0].endpoints[0].urlSplit.param',
    'parametrage : urlSplit sans param');
  Check(CodeOf(Head + '''endpoints'':[{''key'':''GET /x'',''urlSplit'':{''param'':''a''}}]}]}') = 'E-PARAM-ILLISIBLE|targets[0].endpoints[0].urlSplit.merge',
    'parametrage : urlSplit sans merge');
  Check(CodeOf(Head + '''endpoints'':[{''key'':''GET /x'',''urlSplit'':{''param'':''a'',''merge'':''set''}}]}]}') = 'E-PARAM-ILLISIBLE|targets[0].endpoints[0].urlSplit.merge',
    'parametrage : merge inconnu');
  Check(CodeOf(Head + '''endpoints'':[{''key'':''GET /x'',''urlSplit'':{''param'':''a'',''merge'':''list'',''ignoreStatus'':[99]}}]}]}') =
    'E-PARAM-ILLISIBLE|targets[0].endpoints[0].urlSplit.ignoreStatus[0]', 'parametrage : statut ignore hors plage');
  Check(CodeOf(Head + '''endpoints'':[{''key'':''GET /x'',''urlSplit'':{''param'':''a'',''merge'':''list'',''zz'':1}}]}]}') =
    'E-CLE-INCONNUE|targets[0].endpoints[0].urlSplit.zz', 'parametrage : cle inconnue de urlSplit');
  Check(CodeOf(Head + '''maxUrlLength'':10,''endpoints'':''all''}]}') = 'E-PARAM-ILLISIBLE|targets[0].maxUrlLength',
    'parametrage : maxUrlLength trop petit');
end;

procedure TestProject;
var
  Dir, SettingsFile, Content: string;
  Request: TProjectRequest;
  R: TProjectResult;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'oadg-m8c-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Dir);
  try
    SettingsFile := TPath.Combine(Dir, 'settings.json');
    TFile.WriteAllText(TPath.Combine(Dir, 'swagger.json'), J(SplitDoc), TEncoding.UTF8);
    TFile.WriteAllText(SettingsFile, J(
      '{''version'':1,''swagger'':''swagger.json'',''options'':{''ClientName'':''Demo'',''ServiceOptions'':{' +
      '''SolvingMode'':''MultipleClientsFromFirstTagAndOperationId'',''InterfaceGuids'':{''IItemsService'':''{5B0F1A10-0A01-4C2A-9D11-A1B2C3D4E5FF}''}}},' +
      '''targets'':[{''name'':''V3'',''outputDir'':''out'',''maxUrlLength'':512,''endpoints'':[' +
      '{''key'':''GET /items/detail'',''urlSplit'':{''param'':''codes'',''merge'':''list'',''ignoreStatus'':[404]}},' +
      '{''key'':''GET /items/names'',''urlSplit'':{''param'':''codes'',''merge'':''dictionary''}}]}]}'), TEncoding.UTF8);
    Request := Default(TProjectRequest);
    Request.SettingsFile := SettingsFile;
    Request.Mode := pmGenerate;
    R := RunProject(Request);
    Check(R.ExitCode = 0, 'projet : generation avec decoupage d''URL');
    Content := TFile.ReadAllText(TPath.Combine(TPath.Combine(Dir, 'out'), 'DemoClient.pas'), TEncoding.UTF8);
    Check((Pos('Used + Size > 512', Content) > 0) and (Pos('NamesMerge', Content) > 0), 'projet : seuil de la cible et deux endpoints decoupes');
    Request.Mode := pmCheck;
    Check(RunProject(Request).ExitCode = 0, 'projet : -check identique');
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure RunSplitTests;
begin
  Writeln;
  Writeln('--- Decoupage d''URL (M8c) ---');
  TestList;
  TestDictionary;
  TestNameCollision;
  TestErrors;
  TestSettings;
  TestProject;
end;

end.
