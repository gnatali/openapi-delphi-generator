unit ShapeTests;

{ Tests du jalon M7 : tuples (prefixItems), dictionnaires (additionalProperties), branches nulles d'OpenAPI 3.1,
  type des cles (keyTypes), noms par la table names.schema. }

interface

procedure RunShapeTests;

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
  // Un seul endpoint ; le schema de la reponse est donne par Body (JSON, apostrophes simples), les composants par Comps
  DocHead = '{''openapi'':''3.1.0'',''info'':{''title'':''t'',''version'':''1''},''servers'':[{''url'':''http://h/''}],''paths'':{' +
    '''/t'':{''get'':{''operationId'':''getT'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':';
  DocMid = '}}}}}}},''components'':{''schemas'':{';
  DocTail = '}}}';

type
  TConfigure = reference to procedure(O: TBuilderOptions);

function Gen(const Doc: string; Configure: TConfigure; out R: TGenResult): Boolean;
var
  Options: TBuilderOptions;
  Request: TGenRequest;
begin
  Options := TBuilderOptions.Create;
  try
    Options.ClientName := 'Demo';
    Options.ServiceOptions.SolvingMode := SingleClientFromOperationId;
    Options.ServiceOptions.InterfaceGuids.AddOrSetValue('IService', '{5B0F1A10-0801-4C2A-9D11-A1B2C3D4E5FF}');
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

function Count(const R: TGenResult; Level: TLogLevel; const Code, Text: string): Integer;
var
  Msg: TLogMessage;
begin
  Result := 0;
  for Msg in R.Messages do
    if (Msg.Level = Level) and ((Code = '') or (Msg.Code = Code)) and ((Text = '') or (Pos(Text, Msg.Text) > 0)) then
      Inc(Result);
end;

// Reponse = Building, qui porte un tuple, quatre dictionnaires et des branches nulles
const
  BuildingDoc = DocHead + '{''$ref'':''#/components/schemas/Building''}' + DocMid +
    '''Building'':{''type'':''object'',''required'':[''floors''],''properties'':{' +
    '''floors'':{''type'':''array'',''items'':{''type'':''array'',''prefixItems'':[{''$ref'':''#/components/schemas/Structure''},{''$ref'':''#/components/schemas/Finish''}]}},' +
    '''prices'':{''type'':''object'',''additionalProperties'':{''type'':''number''}},' +
    '''rooms'':{''type'':''object'',''additionalProperties'':{''$ref'':''#/components/schemas/Room''}},' +
    '''zones'':{''type'':''object'',''additionalProperties'':{''type'':''array'',''items'':{''$ref'':''#/components/schemas/Room''}}},' +
    '''owner'':{''anyOf'':[{''type'':''null''},{''$ref'':''#/components/schemas/Room''}]},' +
    '''note'':{''type'':[''string'',''null'']}}},' +
    '''Structure'':{''type'':''object'',''required'':[''area'',''height''],''properties'':{''area'':{''type'':''number''},''height'':{''type'':''integer''},''material'':{''type'':''string''}}},' +
    '''Finish'':{''type'':''object'',''required'':[''area''],''properties'':{''area'':{''type'':''integer''},''color'':{''type'':''string''},''material'':{''type'':''string''}}},' +
    '''Room'':{''type'':''object'',''properties'':{''name'':{''type'':''string''}}}' + DocTail;

procedure TestTupleAndDictionaries;
var
  R: TGenResult;
  Dtos, Json: string;
begin
  Check(Gen(BuildingDoc, nil, R), 'forme 3.1 : generation sans erreur');
  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Json := FileText(R.Files, 'DemoJson.pas');

  // Tuple : la liste a pour element l'union des champs ; obligatoire seulement s'il l'est partout
  Check(Pos('TBuildingFloorsItemItem = class' + sLineBreak, Dtos) > 0, 'tuple : classe de l''union, nommee d''apres le chemin');
  Check(Pos('TBuildingFloorsItemItemList = class(TObjectList<TBuildingFloorsItemItem>)', Dtos) > 0, 'tuple : liste de l''union');
  Check(Pos('property Area: Double read FArea write FArea;', Dtos) > 0, 'tuple : area est obligatoire partout, nombre et entier donnent un nombre');
  Check(Pos('HeightHasValue', Dtos) > 0, 'tuple : height n''est pas dans tous les elements, donc facultatif');
  Check(Pos('property Color: string read FColor write SetColor;', Dtos) > 0, 'tuple : champ d''un seul element conserve');

  // Dictionnaires
  Check(Pos('TBuildingPrices = class(TDictionary<string, Double>)', Dtos) > 0, 'dictionnaire a valeurs simples : TDictionary');
  Check(Pos('TBuildingRooms = class(TObjectDictionary<string, TRoom>)', Dtos) > 0, 'dictionnaire a valeurs objets : TObjectDictionary');
  Check(Pos('TBuildingZones = class(TObjectDictionary<string, TRoomList>)', Dtos) > 0, 'dictionnaire a valeurs listes : TObjectDictionary');
  Check((Pos('constructor TBuildingRooms.Create;', Dtos) > 0) and (Pos('inherited Create([doOwnsValues]);', Dtos) > 0),
    'dictionnaire proprietaire : constructeur avec doOwnsValues');
  Check(Pos('inherited Create([doOwnsValues])', Dtos) > 0, 'dictionnaire proprietaire : doOwnsValues');
  Check(Pos('constructor TBuildingPrices', Dtos) = 0, 'dictionnaire a valeurs simples : pas de constructeur');
  Check((Pos('Json.ObjKeys(Source)', Json) > 0) and (Pos('for Key in Source.Keys do', Json) > 0), 'dictionnaire : JSON par les cles de l''objet');

  // 3.1 : branche nulle d'un anyOf et type liste ["string","null"]
  Check(Count(R, llWarning, '', 'OneOf') = 0, 'anyOf avec une branche nulle : pas d''avertissement de choix');
  Check(Pos('TRoom', Dtos) > 0, 'anyOf [null, X] : retient X');
  Check(Pos('property Note: string', Dtos) > 0, 'type ["string","null"] : chaine');
end;

procedure TestKeyTypes;
var
  R: TGenResult;
  Dtos, Json: string;
begin
  Check(Gen(BuildingDoc, procedure(O: TBuilderOptions)
    begin
      O.DtoOptions.KeyTypes.Require('Building.prices', 'Integer');
    end, R), 'keyTypes : generation');
  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Json := FileText(R.Files, 'DemoJson.pas');
  Check(Pos('TBuildingPrices = class(TDictionary<Integer, Double>)', Dtos) > 0, 'keyTypes : cles entieres');
  Check((Pos('IntToStr(Key)', Json) > 0) and (Pos('StrToInt(Key)', Json) > 0) and (Pos('SysUtils', Json) > 0),
    'keyTypes : conversion des cles en texte JSON et retour, SysUtils cite');
  Check(Pos('TBuildingRooms = class(TObjectDictionary<string, TRoom>)', Dtos) > 0, 'keyTypes : les autres dictionnaires gardent des cles texte');

  // Le nom du dictionnaire sert aussi de cle
  Check(Gen(BuildingDoc, procedure(O: TBuilderOptions)
    begin
      O.DtoOptions.KeyTypes.Require('BuildingZones', 'integer');
    end, R), 'keyTypes : cle par nom de dictionnaire');
  Check(Pos('TBuildingZones = class(TObjectDictionary<Integer, TRoomList>)', FileText(R.Files, 'DemoDtos.pas')) > 0,
    'keyTypes : cles entieres par le nom du dictionnaire');

  // Entree jamais utilisee
  Check(not Gen(BuildingDoc, procedure(O: TBuilderOptions)
    begin
      O.DtoOptions.KeyTypes.Require('Building.absent', 'Integer');
    end, R), 'keyTypes : entree inutile, echec');
  Check(Count(R, llError, 'E-MAPPING-INUTILE', 'Building.absent') = 1, 'keyTypes : E-MAPPING-INUTILE');

  // Type de cle inconnu
  Check(not Gen(BuildingDoc, procedure(O: TBuilderOptions)
    begin
      O.DtoOptions.KeyTypes.Require('Building.prices', 'Float');
    end, R), 'keyTypes : type de cle inconnu, echec');
  Check(Count(R, llError, 'E-ENDPOINT-NON-GENERE', 'key type') = 1, 'keyTypes : type de cle inconnu = E-ENDPOINT-NON-GENERE');
end;

procedure TestTupleNames;
var
  R: TGenResult;
  Dtos: string;
begin
  Check(Gen(BuildingDoc, procedure(O: TBuilderOptions)
    begin
      O.DtoOptions.ClassNaming.Require('BuildingFloorsItemItem', 'TFloor');
    end, R), 'tuple : nom par names.schema, generation');
  Dtos := FileText(R.Files, 'DemoDtos.pas');
  Check((Pos('TFloor = class' + sLineBreak, Dtos) > 0) and (Pos('TFloorList = class(TObjectList<TFloor>)', Dtos) > 0) and
    (Pos('TBuildingFloorsItemItem', Dtos) = 0), 'tuple : names.schema nomme la classe de l''union');
end;

procedure TestErrors;
var
  R: TGenResult;
begin
  // Deux elements de tuple qui donnent un meme champ de types differents
  Check(not Gen(DocHead + '{''$ref'':''#/components/schemas/Pair''}' + DocMid +
    '''Pair'':{''type'':''object'',''properties'':{''p'':{''type'':''array'',''prefixItems'':[{''$ref'':''#/components/schemas/A''},{''$ref'':''#/components/schemas/B''}]}}},' +
    '''A'':{''type'':''object'',''properties'':{''x'':{''type'':''integer''}}},' +
    '''B'':{''type'':''object'',''properties'':{''x'':{''type'':''string''}}}' + DocTail, nil, R), 'tuple : champ de deux types, echec');
  Check(Count(R, llError, 'E-ENDPOINT-NON-GENERE', 'two different types') = 1, 'tuple : champ de deux types = E-ENDPOINT-NON-GENERE');

  // Element de tuple qui n'est pas un objet
  Check(not Gen(DocHead + '{''$ref'':''#/components/schemas/Pair''}' + DocMid +
    '''Pair'':{''type'':''object'',''properties'':{''p'':{''type'':''array'',''prefixItems'':[{''type'':''string''},{''type'':''integer''}]}}}' + DocTail, nil, R),
    'tuple : elements non objets, echec');
  Check(Count(R, llError, 'E-ENDPOINT-NON-GENERE', 'must be objects') = 1, 'tuple : elements non objets = E-ENDPOINT-NON-GENERE');

  // Objet avec proprietes et additionalProperties
  Check(not Gen(DocHead + '{''$ref'':''#/components/schemas/Mixed''}' + DocMid +
    '''Mixed'':{''type'':''object'',''properties'':{''a'':{''type'':''string''}},''additionalProperties'':{''type'':''string''}}' + DocTail, nil, R),
    'dictionnaire avec proprietes, echec');
  Check(Count(R, llError, 'E-ENDPOINT-NON-GENERE', 'both properties and additionalProperties') = 1,
    'dictionnaire avec proprietes = E-ENDPOINT-NON-GENERE');

  // additionalProperties booleen ou vide : ignore
  Check(Gen(DocHead + '{''$ref'':''#/components/schemas/Open''}' + DocMid +
    '''Open'':{''type'':''object'',''properties'':{''a'':{''type'':''string''},''b'':{''type'':''object'',''additionalProperties'':true},' +
    '''c'':{''type'':''object'',''properties'':{''z'':{''type'':''string''}},''additionalProperties'':{}}}}' + DocTail, nil, R),
    'additionalProperties booleen ou vide : ignore');
end;

procedure TestSettingsKeyTypes;
const
  Head = '{''version'':1,''swagger'':''x.json'',''targets'':[{''name'':''V3'',''outputDir'':''out'',';
var
  S: TSettings;
  Options: TBuilderOptions;
  Value: string;
  Code: string;
begin
  S := ParseSettings(J(Head + '''keyTypes'':{''Building.prices'':''Integer''},''endpoints'':''all''}]}'), 'C:\tmp');
  try
    Check((Length(S.Targets[0].KeyTypes) = 1) and (S.Targets[0].KeyTypes[0].Name = 'Building.prices'), 'parametrage : keyTypes lu');
    Options := S.BuildOptions(S.Targets[0]);
    try
      Check(Options.DtoOptions.KeyTypes.Mapping.TryGetValue('Building.prices', Value) and (Value = 'Integer') and
        (Length(Options.DtoOptions.KeyTypes.UnusedRequired) = 1), 'parametrage : keyTypes dans les options, exige');
    finally
      Options.Free;
    end;
  finally
    S.Free;
  end;

  Code := '';
  try
    S := ParseSettings(J(Head + '''keyTypes'':{''Building.prices'':5},''endpoints'':''all''}]}'), 'C:\tmp');
    S.Free;
  except
    on E: EGeneratorError do
      Code := E.Code + '|' + E.JsonPath;
  end;
  Check(Code = 'E-PARAM-ILLISIBLE|targets[0].keyTypes.Building.prices', 'parametrage : keyTypes doit contenir des textes');
end;

procedure RunShapeTests;
begin
  Writeln;
  Writeln('--- Tuples et dictionnaires (M7) ---');
  TestTupleAndDictionaries;
  TestKeyTypes;
  TestTupleNames;
  TestErrors;
  TestSettingsKeyTypes;
end;

end.
