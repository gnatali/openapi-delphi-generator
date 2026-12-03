unit EditorTests;

{ Tests de l'editeur de parametrage (OpenApiGen.SettingsEditor, decision D35) : l'interface ne modifie que
  targets[i].endpoints et reecrit le reste sans y toucher. }

interface

procedure RunEditorTests;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON, System.Generics.Collections,
  OpenApiGen.Logging,
  OpenApiGen.SettingsEditor,
  TestSupport;

const
  RefScenarios: array[0..5] of string = ('s2-multi', 's2-single', 's3-multi', 's3-single', 's3-options', 'xdata');

  // Fichier avec des donnees que le premier format ne connait pas encore (response, urlSplit) et des
  // caracteres a ne pas alterer
  RichSettings =
    '{ ''version'': 1, ''swagger'': ''s.json'', ''options'': { ''ClientName'': ''Caf'#$E9''' }, ' +
    '''targets'': [ { ''name'': ''A'', ''outputDir'': ''out'', ''endpoints'': [ ' +
    '{ ''key'': ''GET /pets/{id}'', ''response'': { ''mode'': ''enrich'', ''schema'': { ''type'': ''object'' } } }, ' +
    '{ ''key'': ''POST /pets'' }, ' +
    '{ ''key'': ''GET /stores'', ''urlSplit'': true } ] }, ' +
    '{ ''name'': ''B'', ''outputDir'': ''outB'', ''endpoints'': ''all'' } ] }';

function Same(const A, B: string): Boolean;
var
  VA, VB: TJSONValue;
begin
  VA := TJSONObject.ParseJSONValue(A);
  VB := TJSONObject.ParseJSONValue(B);
  try
    Result := (VA <> nil) and (VB <> nil) and (VA.ToJSON = VB.ToJSON);
  finally
    VA.Free;
    VB.Free;
  end;
end;

function Choice(All: Boolean; const Keys: array of string): TEndpointChoice;
var
  I: Integer;
begin
  Result := Default(TEndpointChoice);
  Result.All := All;
  SetLength(Result.Keys, Length(Keys));
  for I := 0 to High(Keys) do
    Result.Keys[I] := Keys[I];
end;

procedure TestRoundTrip;
var
  Editor: TSettingsEditor;
  Name, Original: string;
begin
  // "charger puis enregistrer sans changement ne change aucune cle" : les six parametrages du depot
  Editor := TSettingsEditor.Create;
  try
    for Name in RefScenarios do
    begin
      Original := TFile.ReadAllText(Format('Tests\Ref\%s\settings.json', [Name]), TEncoding.UTF8);
      Editor.LoadFromText(Original);
      Check(Same(Original, Editor.Text), 'aller-retour ' + Name + ' : meme contenu JSON');
    end;

    // donnees inconnues (response, urlSplit), accents : conservees telles quelles
    Original := J(RichSettings);
    Editor.LoadFromText(Original);    Check(Same(Original, Editor.Text), 'aller-retour : sous-objets inconnus et caracteres accentues conserves');
    Check(Pos('"urlSplit"', Editor.Text) > 0, 'aller-retour : urlSplit present');
    Check((Pos('\/', Editor.Text) = 0) and (Pos('Caf' + #$E9, Editor.Text) > 0), 'texte lisible : ni "\/" ni accent echappes');
    Check(Pos(#13, Editor.Text) = 0, 'Text : fins de ligne neutres (CRLF a l''enregistrement)');
    // une selection identique ne modifie rien
    Editor.SetEndpoints(0, Editor.GetEndpoints(0));
    Check(Same(Original, Editor.Text), 'selection inchangee : aucune cle ne change');
    Editor.SetEndpoints(1, Editor.GetEndpoints(1));
    Check(Same(Original, Editor.Text), 'cible "all" inchangee : aucune cle ne change');
  finally
    Editor.Free;
  end;
end;

procedure TestEditEndpoints;
var
  Editor: TSettingsEditor;
  Before, After: TJSONObject;
  Targets: TJSONArray;
  C: TEndpointChoice;
  Lost: TArray<string>;
begin
  Editor := TSettingsEditor.Create;
  try
    Editor.LoadFromText(J(RichSettings));
    Check(Editor.TargetCount = 2, 'deux cibles');
    Check(Editor.TargetName(0) = 'A', 'nom de la cible');
    Check(Editor.SwaggerFile = 's.json', 'swagger');
    C := Editor.GetEndpoints(0);
    Check((not C.All) and (Length(C.Keys) = 3) and (C.Keys[0] = 'GET /pets/{id}'), 'lecture de la selection');
    Check(Editor.GetEndpoints(1).All, 'cible "all"');
    Check(Editor.EntryHasExtraData(0, 'GET /pets/{id}'), 'entree avec response : donnees annexes');
    Check(not Editor.EntryHasExtraData(0, 'POST /pets'), 'entree simple : pas de donnees annexes');

    // decocher une entree qui porte une response : prevenue avant
    Lost := Editor.KeysLosingData(0, Choice(False, ['POST /pets', 'GET /stores']));
    Check((Length(Lost) = 1) and (Lost[0] = 'GET /pets/{id}'), 'decocher GET /pets/{id} perd sa response');
    Check(Length(Editor.KeysLosingData(0, Choice(False, ['GET /pets/{id}', 'GET /stores']))) = 0, 'garder les cles a donnees annexes ne perd rien');
    Check(Length(Editor.KeysLosingData(0, Choice(True, []))) = 0, 'passer a "all" ne signale rien');

    // retirer POST /pets, ajouter DELETE /pets/{id} : le reste ne bouge pas
    Before := TJSONObject.ParseJSONValue(Editor.Text) as TJSONObject;
    try
      Editor.SetEndpoints(0, Choice(False, ['GET /stores', 'GET /pets/{id}', 'DELETE /pets/{id}']));
      After := TJSONObject.ParseJSONValue(Editor.Text) as TJSONObject;
      try
        Targets := After.GetValue('targets') as TJSONArray;
        C := Editor.GetEndpoints(0);
        Check((Length(C.Keys) = 3) and (C.Keys[0] = 'GET /pets/{id}') and (C.Keys[1] = 'GET /stores') and
          (C.Keys[2] = 'DELETE /pets/{id}'), 'ordre : entrees existantes d''abord, nouvelles a la fin');
        Check(Editor.EntryHasExtraData(0, 'GET /pets/{id}') and Editor.EntryHasExtraData(0, 'GET /stores'),
          'les donnees annexes des cles gardees sont conservees');
        Check((After.GetValue('options').ToJSON = Before.GetValue('options').ToJSON) and
          (TJSONObject(Targets.Items[1]).ToJSON = TJSONObject(TJSONArray(Before.GetValue('targets')).Items[1]).ToJSON) and
          (TJSONObject(Targets.Items[0]).GetValue('outputDir').ToJSON = '"out"'),
          'options et autre cible intactes');
        Check(After.Count = Before.Count, 'meme nombre de cles a la racine');
      finally
        After.Free;
      end;
    finally
      Before.Free;
    end;

    // "all" -> liste, puis liste -> "all"
    Editor.SetEndpoints(1, Choice(False, ['GET /a']));
    C := Editor.GetEndpoints(1);
    Check((not C.All) and (Length(C.Keys) = 1) and (C.Keys[0] = 'GET /a'), 'de "all" vers une liste');
    Editor.SetEndpoints(1, Choice(True, []));
    Check(Editor.GetEndpoints(1).All, 'de la liste vers "all"');
    Check(Pos('"endpoints": "all"', Editor.Text) > 0, 'la cle endpoints reste a sa place (cible B)');
  finally
    Editor.Free;
  end;
end;

procedure TestVersionAndErrors;
var
  Editor: TSettingsEditor;
  Msg: TLogMessage;
  Code: string;
begin
  Editor := TSettingsEditor.Create;
  try
    Editor.LoadFromText(J(RichSettings));

    // version plus recente : refusee, l'editeur garde son contenu
    Code := '';
    try
      Editor.LoadFromText(J('{ ''version'': 2, ''swagger'': ''s.json'', ''targets'': [] }'));
    except
      on E: EGeneratorError do
        Code := E.Code;
    end;
    Check(Code = 'E-VERSION', 'version plus recente : E-VERSION');
    Check(Editor.TargetCount = 2, 'apres un refus, le contenu precedent est conserve');

    Code := '';
    try
      Editor.LoadFromText('{ pas du json');
    except
      on E: EGeneratorError do
        Code := E.Code;
    end;
    Check(Code = 'E-PARAM-ILLISIBLE', 'JSON illisible : E-PARAM-ILLISIBLE');
    Check(Editor.TargetCount = 2, 'apres une erreur, le contenu precedent est conserve');

    Code := '';
    try
      Editor.LoadFromText('[1, 2]');
    except
      on E: EGeneratorError do
        Code := E.Code;
    end;
    Check(Code = 'E-PARAM-ILLISIBLE', 'racine non objet : E-PARAM-ILLISIBLE');

    // la verification complete est celle de -s
    // (urlSplit est connu depuis M8c mais ici il vaut true, et response porte ici un schema qui n'est pas un nom :
    // l'editeur les garde, -s les refuse)
    Check((not Editor.Validate(TPath.GetTempPath, Msg)) and ((Msg.Code = 'E-CLE-INCONNUE') or (Msg.Code = 'E-PARAM-ILLISIBLE')),
      'cle d''un jalon futur : refusee par la verification complete');
    Editor.LoadFromText(J('{ ''version'': 1, ''swagger'': ''s.json'', ''targets'': [ { ''name'': ''A'', ''outputDir'': ''o'', ' +
      '''endpoints'': [ { ''key'': ''GET /a'' } ] } ] }'));
    Check(Editor.Validate(TPath.GetTempPath, Msg), 'parametrage correct : valide');
    Editor.LoadFromText(J('{ ''version'': 1, ''swagger'': ''s.json'', ''inconnu'': 1, ''targets'': [] }'));
    Check((not Editor.Validate(TPath.GetTempPath, Msg)) and (Msg.Code = 'E-CLE-INCONNUE') and (Msg.JsonPath = 'inconnu'),
      'cle inconnue : E-CLE-INCONNUE avec son chemin');
  finally
    Editor.Free;
  end;
end;

procedure TestSave;
var
  Editor, Again: TSettingsEditor;
  FileName: string;
  Bytes: TBytes;
begin
  FileName := TPath.Combine(TPath.GetTempPath, 'oadg-editor-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', '') + '.json');
  Editor := TSettingsEditor.Create;
  Again := TSettingsEditor.Create;
  try
    Editor.LoadFromText(J(RichSettings));
    Editor.SaveToFile(FileName);
    Bytes := TFile.ReadAllBytes(FileName);
    Check((Length(Bytes) > 3) and not ((Bytes[0] = $EF) and (Bytes[1] = $BB) and (Bytes[2] = $BF)), 'enregistrement : UTF-8 sans BOM');
    Check(Pos(#13#10, TEncoding.UTF8.GetString(Bytes)) > 0, 'enregistrement : fins de ligne CRLF');
    Again.LoadFromFile(FileName);
    Check(Same(Editor.Text, Again.Text), 'enregistrer puis relire : meme contenu');
  finally
    Again.Free;
    Editor.Free;
    if TFile.Exists(FileName) then
      TFile.Delete(FileName);
  end;
end;

procedure RunEditorTests;
begin
  TestRoundTrip;
  TestEditEndpoints;
  TestVersionAndErrors;
  TestSave;
end;

end.
