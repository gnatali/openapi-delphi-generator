unit ListTests;

{ Tests de la liste des endpoints de l'interface (logique sans VCL) : tags, parametres et schemas du swagger, coche
  groupee, noms Delphi finals (par defaut ou ecrits), completion des noms depuis la session. }

interface

procedure RunListTests;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils,
  OpenApiGen.Logging,
  OpenApiGui.Sections,
  OpenApiGui.Session,
  TestSupport;

const
  Doc =
    '{''openapi'':''3.0.3'',''info'':{''title'':''m'',''version'':''1''},''servers'':[{''url'':''http://h/''}],''paths'':{' +
    '''/orders/{order_id}'':{''parameters'':[{''name'':''order_id'',''in'':''path'',''required'':true,''schema'':{''type'':''integer''}}],' +
    '''get'':{''tags'':[''Orders''],''operationId'':''get_order'',''summary'':''One order'',''parameters'':[' +
    '{''name'':''page_size'',''in'':''query'',''schema'':{''type'':''integer''}}],' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Order''}}}}}}},' +
    '''/orders'':{''get'':{''tags'':[''Orders''],''operationId'':''list_orders'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Order''}}}}}}},' +
    '''/pets'':{''post'':{''tags'':[''Pets''],''operationId'':''create_pet'',''requestBody'':{''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}},' +
    '''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Pet''}}}}}}}},' +
    '''components'':{''schemas'':{' +
    '''Order'':{''type'':''object'',''properties'':{''reference'':{''type'':''string''}}},' +
    '''Pet'':{''type'':''object'',''properties'':{''id'':{''type'':''integer''},''name'':{''type'':''string''}}}}}}';

  Guids = '''IOrdersService'':''{5B0F1A10-0A01-4C2A-9D11-A1B2C3D4E501}'',''IPetsService'':''{5B0F1A10-0A01-4C2A-9D11-A1B2C3D4E502}''';

function Settings(const Targets: string): string;
begin
  Result := J('{''version'':1,''swagger'':''swagger.json'',''options'':{''ClientName'':''Demo'',''ServiceOptions'':{' +
    '''SolvingMode'':''MultipleClientsFromFirstTagAndOperationId''}},''targets'':[' + Targets + ']}');
end;

function Target(const Name, Out_, Endpoints: string): string;
begin
  Result := '{''name'':''' + Name + ''',''outputDir'':''' + Out_ + ''',''interfaceGuids'':{' + Guids + '},''endpoints'':' + Endpoints + '}';
end;

function NewSession(const Targets: string; out Dir: string): TGuiSession;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'oadg-list-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Dir);
  TFile.WriteAllText(TPath.Combine(Dir, 'swagger.json'), J(Doc), TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(Dir, 'settings.json'), Settings(Targets), TEncoding.UTF8);
  Result := TGuiSession.Create;
  Result.Open(TPath.Combine(Dir, 'settings.json'));
end;

function Contains(const List: TArray<string>; const Item: string): Boolean;
var
  S: string;
begin
  Result := False;
  for S in List do
    if S = Item then
      Exit(True);
end;

procedure TestSwaggerFacts;
var
  Dir: string;
  Session: TGuiSession;
  Row, Found: TGuiEndpoint;
begin
  Session := NewSession(Target('A', 'out', '[{''key'':''GET /orders/{order_id}''}]'), Dir);
  try
    Check(Session.SwaggerLoaded, 'swagger : charge');
    Check((Length(Session.Tags) = 2) and (Session.Tags[0] = 'Orders') and (Session.Tags[1] = 'Pets'), 'tags : dans l''ordre du swagger, sans doublon');
    Check((Length(Session.SchemaNames) = 2) and (Session.SchemaNames[0] = 'Order'), 'schemas : noms du swagger');
    Found := Default(TGuiEndpoint);
    for Row in Session.Rows(0) do
      if Row.Key = 'GET /orders/{order_id}' then
        Found := Row;
    Check((Found.Tag = 'Orders') and (Found.HttpMethod = 'GET') and (Found.Path = '/orders/{order_id}'), 'ligne : tag, methode et chemin');
    Check((Length(Found.Params) = 2) and Contains(Found.Params, 'order_id') and Contains(Found.Params, 'page_size'),
      'ligne : parametres du chemin et de l''operation');
    for Row in Session.Rows(0) do
      if Row.Key = 'POST /pets' then
        Found := Row;
    Check((Length(Found.Params) = 1) and (Found.Params[0] = 'Body'), 'ligne : le corps se nomme Body');
  finally
    Session.Free;
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TestBulkCheck;
var
  Dir: string;
  Session: TGuiSession;
begin
  Session := NewSession(Target('A', 'a', '[{''key'':''GET /orders/{order_id}'',''method'':''Load''}]') + ',' +
    Target('B', 'b', '[{''key'':''POST /pets''}]'), Dir);
  try
    Check(Session.SetCheckedMany(0, ['GET /orders', 'POST /pets', 'GET /orders/{order_id}'], True) = 2,
      'coche groupee : GET /orders et POST /pets ajoutes (un endpoint deja coche est ignore, celui d''une autre cible est partage)');
    Check(Session.IsChecked(0, 'GET /orders') and Session.IsChecked(0, 'POST /pets') and Session.IsChecked(1, 'POST /pets'),
      'coche groupee : l''autre cible garde son endpoint');
    Check(Length(Session.KeysLosingData(0, ['GET /orders', 'GET /orders/{order_id}', 'POST /pets'])) = 1,
      'decoche groupee : une seule entree perdrait des donnees (celle qui porte method)');
    Check(Session.SetCheckedMany(0, ['GET /orders', 'GET /orders/{order_id}', 'POST /pets'], False) = 3,
      'decoche groupee : trois endpoints retires');
    Check(Session.IsChecked(1, 'POST /pets'), 'decoche groupee : l''autre cible garde son endpoint');
    Check(Session.CheckedCount(0) = 0, 'decoche groupee : plus rien de coche');
    Check(Session.Dirty, 'coche groupee : le parametrage est modifie');
    Check(Session.SetCheckedMany(0, [], True) = 0, 'coche groupee : liste vide sans effet');
  finally
    Session.Free;
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TestNames;
var
  Dir: string;
  Session: TGuiSession;
  Explicit: Boolean;
  Content: string;
begin
  Session := NewSession(Target('A', 'out', '[{''key'':''GET /orders/{order_id}''},{''key'':''POST /pets'',''method'':''AddPet''}]'), Dir);
  try
    Check(not Session.NamesFresh(0), 'noms : inconnus avant le calcul');
    Check(Session.DelphiName(0, 'GET /orders/{order_id}', Explicit) = '', 'noms : pas de nom avant le calcul');
    Check(Session.RefreshNames(0) and Session.NamesFresh(0), 'noms : calcul reussi');
    Check((Session.DelphiName(0, 'GET /orders/{order_id}', Explicit) = 'Orders.GetOrder') and not Explicit, 'noms : par defaut, service.methode, non fige');
    Check((Session.DelphiName(0, 'POST /pets', Explicit) = 'Pets.AddPet') and Explicit, 'noms : methode ecrite dans le parametrage');
    Check((Session.DefaultOf(0, 'GET /orders/{order_id}', 'method') = 'GetOrder') and (Session.DefaultOf(0, 'GET /orders/{order_id}', 'service') = 'Orders'),
      'noms : valeurs par defaut du service et de la methode');
    Check(Pos('order_id=OrderId', Session.DefaultParams(0, 'GET /orders/{order_id}')) = 1, 'noms : parametres par defaut');

    // une modification rend les noms perimes ; le dernier calcul reste affiche
    Check(Session.SetChecked(0, 'GET /orders', True) and not Session.NamesFresh(0), 'noms : perimes apres une modification');
    Check(Session.DelphiName(0, 'POST /pets', Explicit) = 'Pets.AddPet', 'noms : le dernier calcul reste lisible');

    // completer un endpoint, puis toute la cible
    Check(Session.CompleteNames(0, 'GET /orders/{order_id}') > 0, 'completer un endpoint : des cles ajoutees');
    Check(Session.DelphiName(0, 'GET /orders/{order_id}', Explicit) = 'Orders.GetOrder', 'completer : nom inchange');
    Check(Session.RefreshNames(0) and (Session.DelphiName(0, 'GET /orders/{order_id}', Explicit) = 'Orders.GetOrder'), 'completer : nom recalcule identique');
    Check(Explicit, 'completer : la methode est maintenant ecrite');
    Check(Session.CompleteNames(0) > 0, 'completer la cible : cles des autres endpoints');
    Check(Session.CompleteNames(0) = 0, 'completer : idempotent');
    Content := Session.Text;
    Check((Pos('"GetOrder"', Content) > 0) and (Pos('"OrderId"', Content) > 0) and (Pos('"AddPet"', Content) > 0) and
      (Pos('"ListOrders"', Content) > 0), 'completer : noms ecrits dans le texte du parametrage');
    Check(Session.RefreshNames(0), 'completer : le parametrage complete se genere');
  finally
    Session.Free;
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TestNamesUnavailable;
var
  Dir: string;
  Session: TGuiSession;
begin
  // un parametrage dont la generation echoue (GUID manquant) : pas de noms, pas d'exception
  Session := NewSession(StringReplace(Target('A', 'out', '[{''key'':''POST /pets''}]'), '''IPetsService'':''{5B0F1A10-0A01-4C2A-9D11-A1B2C3D4E502}''', '''IOther'':''{5B0F1A10-0A01-4C2A-9D11-A1B2C3D4E503}''', []), Dir);
  try
    Check(not Session.RefreshNames(0), 'noms : generation impossible');
    Check(Session.CompleteNames(0) = 0, 'completer : rien n''est ecrit si la generation est impossible');
    Check(not Session.Dirty, 'completer impossible : parametrage inchange');
  finally
    Session.Free;
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TestSuggestions;
var
  Dir: string;
  Session: TGuiSession;
  Sections: TArray<TGuiSection>;
  Section: TGuiSection;
  Msg: string;
begin
  Session := NewSession(Target('A', 'out', '[{''key'':''GET /orders/{order_id}''}]'), Dir);
  try
    Check(Length(Session.Suggestions(gsTag)) = 2, 'propositions : les tags');
    Check((Length(Session.Suggestions(gsOperationId)) = 3) and Contains(Session.Suggestions(gsOperationId), 'create_pet'),
      'propositions : les operationId');
    Check(Contains(Session.Suggestions(gsSchema), 'Pet'), 'propositions : les schemas');
    Check((Length(Session.Suggestions(gsRestParam)) = 2) and not Contains(Session.Suggestions(gsRestParam), 'Body'),
      'propositions : les parametres REST, sans le corps');
    Check(Contains(Session.Suggestions(gsEndpointParam, 'POST /pets'), 'Body') and
      (Length(Session.Suggestions(gsEndpointParam, 'POST /pets')) = 1), 'propositions : les parametres d''un endpoint, corps compris');
    Check(Length(Session.Suggestions(gsEndpointParam, 'GET /nothing')) = 0, 'propositions : endpoint inconnu');

    // marqueur d'onglet : une section porte des valeurs quand un de ses champs est renseigne
    Sections := GuiSections;
    for Section in Sections do
      if Section.Caption = 'Names' then
      begin
        Check(Session.SectionHasValues(Section, 0), 'section : Names porte les GUID des interfaces');
        Check(Session.SetField(Section.Fields[0], 0, '', '', 'Orders=Commandes', Msg), 'section : ecrire un nom de service');
      end
      else if Section.Caption = 'Responses' then
        Check(not Session.SectionHasValues(Section, 0), 'section : Responses est vide')
      else if Section.Caption = 'CheckError' then
        Check(not Session.SectionHasValues(Section, 0), 'section : CheckError sans service est vide');
    for Section in Sections do
      if Section.Caption = 'CheckError' then
      begin
        Check(Session.AddDynamic(Section, 0, 'Orders', Msg) and Session.SectionHasValues(Section, 0),
          'section : CheckError avec un service porte des valeurs');
      end;
  finally
    Session.Free;
    TDirectory.Delete(Dir, True);
  end;
end;

function Msg(const Target, Key, Path: string): TLogMessage;
begin
  Result := Default(TLogMessage);
  Result.Target := Target;
  Result.EndpointKey := Key;
  Result.JsonPath := Path;
end;

procedure TestLocate;
var
  Dir: string;
  Session: TGuiSession;
  Loc: TGuiLocation;
  Sections: TArray<TGuiSection>;
begin
  Session := NewSession(Target('A', 'out', '[{''key'':''GET /orders/{order_id}''},{''key'':''POST /pets''}]') + ',' +
    Target('B', 'b', '[]'), Dir);
  try
    Sections := GuiSections;
    Check(Session.Locate(Msg('', '', 'targets[0].units.client'), Loc) and (Loc.Target = 0) and
      (Sections[Loc.Section].Caption = 'General') and (Sections[Loc.Section].Fields[Loc.Field].Caption = 'Client unit'),
      'localiser : un champ de la cible par son chemin');
    Check(Session.Locate(Msg('B', '', 'targets[1].interfaceGuids.IFoo'), Loc) and (Loc.Target = 1) and
      (Sections[Loc.Section].Fields[Loc.Field].Caption = 'Interface GUIDs'), 'localiser : table, la cle est au-dela du champ');
    Check(Session.Locate(Msg('', '', 'targets[0].endpoints[1].params.x'), Loc) and (Loc.EndpointKey = 'POST /pets') and
      Sections[Loc.Section].ForEndpoint and (Sections[Loc.Section].Fields[Loc.Field].Caption = 'Parameters'),
      'localiser : un endpoint par son rang, puis son champ');
    Check(Session.Locate(Msg('', '', 'targets[0].checkError.Items.statuses.502'), Loc) and (Loc.Dynamic = 'Items') and
      (Sections[Loc.Section].Fields[Loc.Field].Caption = 'Status messages'), 'localiser : le service de checkError');
    Check(Session.Locate(Msg('A', 'GET /orders/{order_id}', ''), Loc) and (Loc.Target = 0) and (Loc.Field < 0) and
      (Loc.EndpointKey = 'GET /orders/{order_id}'), 'localiser : une cle d''endpoint sans chemin');
    Check(Session.Locate(Msg('', '', 'swagger'), Loc) and (Sections[Loc.Section].Fields[Loc.Field].Caption = 'Swagger file'),
      'localiser : le champ racine, sans cible');
    Check(Session.Locate(Msg('', '', 'targets[0].units.client'), Loc) and (Loc.Target = 0), 'localiser : cible par son rang');
    Check(not Session.Locate(Msg('', '', ''), Loc), 'localiser : un message sans lieu');
    Check(not Session.Locate(Msg('Z', '', ''), Loc), 'localiser : cible inconnue sans chemin');
  finally
    Session.Free;
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TestReadable;
var
  Dir: string;
  Session: TGuiSession;
  M: TLogMessage;
begin
  Session := NewSession(Target('A', 'out', '[{''key'':''GET /orders/{order_id}''},{''key'':''POST /pets''}]'), Dir);
  try
    Check(Session.ReadableText('"targets[0].endpoints[1].response.schema" is bad') = '"A > POST /pets > response.schema" is bad',
      'lisible : cible, endpoint et champ');
    Check(Session.ReadableText('targets[0].units.client') = 'A > units.client', 'lisible : cible seule');
    Check(Session.ReadableText('targets[9].endpoints[1].x') = 'targets[9].endpoints[1].x', 'lisible : cible inconnue inchangee');
    Check(Session.ReadableText('targets[0].endpoints[9].x') = 'targets[0].endpoints[9].x', 'lisible : endpoint inconnu inchange');
    M := Msg('', '', 'targets[0].endpoints[1].response.schema');
    M.Level := llError;
    M.Code := 'E-PARAM-ILLISIBLE';
    M.Text := '"targets[0].endpoints[1].response.schema": needs a name';
    Check(Session.MessageLine(M) = 'error E-PARAM-ILLISIBLE: "A > POST /pets > response.schema": needs a name',
      'lisible : le chemin deja dans le texte n''est pas repete');
    M.Text := 'needs a name';
    Check(Session.MessageLine(M).EndsWith('[A > POST /pets > response.schema]'), 'lisible : le chemin est ajoute sinon');
  finally
    Session.Free;
    TDirectory.Delete(Dir, True);
  end;
end;

procedure RunListTests;
begin
  TestReadable;
  TestLocate;
  TestSuggestions;
  TestSwaggerFacts;
  TestBulkCheck;
  TestNames;
  TestNamesUnavailable;
end;

end.
