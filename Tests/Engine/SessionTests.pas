unit SessionTests;

{ Tests de la logique de l'interface (Gui\OpenApiGui.Session, decision D35) : charger, cocher, signaler les
  endpoints absents, enregistrer sans toucher au reste, generer puis verifier. }

interface

procedure RunSessionTests;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON,
  OpenApiGen.Logging,
  OpenApiGen.Project,
  OpenApiGui.Session,
  TestSupport;

type
  TTempDir = class
  public
    Dir: string;
    constructor Create;
    destructor Destroy; override;
    function Path(const Name: string): string;
    function Slashes(const Name: string): string;
    procedure Write(const Name, Content: string);
  end;

constructor TTempDir.Create;
begin
  inherited Create;
  Dir := TPath.Combine(TPath.GetTempPath, 'oadg-m4-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Dir);
end;

destructor TTempDir.Destroy;
begin
  if TDirectory.Exists(Dir) then
    TDirectory.Delete(Dir, True);
  inherited;
end;

function TTempDir.Path(const Name: string): string;
begin
  Result := TPath.Combine(Dir, Name);
end;

function TTempDir.Slashes(const Name: string): string;
begin
  Result := Path(Name).Replace('\', '/');
end;

procedure TTempDir.Write(const Name, Content: string);
begin
  TFile.WriteAllText(Path(Name), Content, TEncoding.UTF8);
end;

function SpecPath: string;
begin
  Result := TPath.GetFullPath('Tests\Ref\specs\petstore3.json').Replace('\', '/');
end;

function SamePair(const A, B: string): Boolean;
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

/// <summary>Parametrage reel de Tests\Ref\s3-multi, le swagger et le dossier de sortie rediriges.</summary>
function RealSettings(Temp: TTempDir): string;
begin
  Result := TFile.ReadAllText('Tests\Ref\s3-multi\settings.json', TEncoding.UTF8)
    .Replace('"../specs/petstore3.json"', '"' + SpecPath + '"')
    .Replace('"expected"', '"' + Temp.Slashes('out') + '"');
end;

procedure TestOpenAndSave;
var
  Temp: TTempDir;
  S: TGuiSession;
  Rows: TArray<TGuiEndpoint>;
  Original: string;
  Msg: TLogMessage;
begin
  Temp := TTempDir.Create;
  S := TGuiSession.Create;
  try
    Original := RealSettings(Temp);
    Temp.Write('settings.json', Original);
    S.Open(Temp.Path('settings.json'));
    Check(S.Loaded and S.SwaggerLoaded, 'ouverture : parametrage et swagger charges');
    Rows := S.Rows(0);
    Check(Length(Rows) > 5, 'ouverture : les endpoints du swagger sont listes');
    Check(S.CheckedCount(0) = Length(Rows), 'cible "all" : tous les endpoints sont coches');
    Check(not S.Dirty, 'ouverture : rien a enregistrer');
    Check(Length(S.MissingKeys(0)) = 0, 'cible "all" : aucun endpoint absent');
    Check(S.Validate(Msg), 'le parametrage ouvert est valide');

    // charger puis enregistrer sans changement ne change aucune cle
    S.Save;
    Check(SamePair(Original, TFile.ReadAllText(Temp.Path('settings.json'), TEncoding.UTF8)),
      'charger puis enregistrer sans changement ne change aucune cle');

    // decocher un endpoint d'une cible "all" : elle devient une liste des autres
    Check(S.SetChecked(0, Rows[0].Key, False), 'decocher un endpoint');
    Check(S.Dirty and (S.CheckedCount(0) = Length(Rows) - 1) and not S.IsChecked(0, Rows[0].Key),
      'cible "all" : devient une liste sans l''endpoint decoche');
    S.Save;
    Check(not S.Dirty, 'enregistrement : plus rien a enregistrer');
    Check(Pos('"endpoints": [', S.Text) > 0, 'enregistrement : endpoints est une liste');
    S.Open(Temp.Path('settings.json'));
    Check((S.CheckedCount(0) = Length(Rows) - 1) and not S.IsChecked(0, Rows[0].Key), 'relire : meme selection');
    Check(S.Validate(Msg), 'la selection enregistree est valide');

    // recocher : la liste complete
    Check(S.SetChecked(0, Rows[0].Key, True) and S.IsChecked(0, Rows[0].Key), 'recocher');
    Check(S.CheckedCount(0) = Length(Rows), 'recocher : tous coches');
  finally
    S.Free;
    Temp.Free;
  end;
end;

procedure TestMissingAndOwner;
var
  Temp: TTempDir;
  S: TGuiSession;
  Rows: TArray<TGuiEndpoint>;
  Row: TGuiEndpoint;
  Found: Boolean;
  R: TProjectResult;
begin
  Temp := TTempDir.Create;
  S := TGuiSession.Create;
  try
    Temp.Write('settings.json', J('{ ''version'': 1, ''swagger'': ''' + SpecPath + ''', ''targets'': [ ' +
      '{ ''name'': ''A'', ''outputDir'': ''outA'', ''endpoints'': [ { ''key'': ''GET /pet/{petId}'' }, { ''key'': ''GET /disparu'' } ] }, ' +
      '{ ''name'': ''B'', ''outputDir'': ''outB'', ''endpoints'': [ { ''key'': ''POST /pet'' } ] } ] }'));
    S.Open(Temp.Path('settings.json'));
    Check(S.TargetCount = 2, 'deux cibles');

    // cle cochee mais absente du swagger : signalee, rangee apres les endpoints du swagger
    Check((Length(S.MissingKeys(0)) = 1) and (S.MissingKeys(0)[0] = 'GET /disparu'), 'cle cochee mais absente du swagger signalee');
    Rows := S.Rows(0);
    Found := False;
    for Row in Rows do
      if Row.Missing and (Row.Key = 'GET /disparu') then
        Found := True;
    Check(Found and Rows[High(Rows)].Missing, 'la cle absente est une ligne marquee, en fin de liste');
    Check(Length(S.MissingKeys(1)) = 0, 'l''autre cible n''a pas d''absent');

    // verification : le moteur refuse l'endpoint disparu (code 2)
    R := S.Run(pmCheck);
    Check((R.ExitCode = 2), 'verification : endpoint absent = code 2');

    // un endpoint appartient a une seule cible (D17)
    Check(S.OwnerOf('POST /pet') = 1, 'proprietaire d''un endpoint');
    Check(not S.SetChecked(0, 'POST /pet', True), 'cocher dans A un endpoint de B est refuse');
    Check(not S.IsChecked(0, 'POST /pet'), 'le refus ne change rien');
    Check(S.SetChecked(1, 'POST /pet', False) and S.SetChecked(0, 'POST /pet', True), 'apres decochage dans B, A peut le cocher');

    // decocher l'absent le retire
    Check(S.SetChecked(0, 'GET /disparu', False) and (Length(S.MissingKeys(0)) = 0), 'decocher l''absent le retire de la liste');
  finally
    S.Free;
    Temp.Free;
  end;
end;

procedure TestExtraDataAndVersion;
var
  Temp: TTempDir;
  S: TGuiSession;
  Code: string;
begin
  Temp := TTempDir.Create;
  S := TGuiSession.Create;
  try
    Temp.Write('settings.json', J('{ ''version'': 1, ''swagger'': ''' + SpecPath + ''', ''targets'': [ ' +
      '{ ''name'': ''A'', ''outputDir'': ''outA'', ''endpoints'': [ ' +
      '{ ''key'': ''GET /pet/{petId}'', ''response'': { ''mode'': ''enrich'' } }, { ''key'': ''POST /pet'' } ] } ] }'));
    S.Open(Temp.Path('settings.json'));
    Check(S.UncheckLosesData(0, 'GET /pet/{petId}'), 'decocher une entree avec response : donnees perdues');
    Check(not S.UncheckLosesData(0, 'POST /pet'), 'decocher une entree simple : rien de perdu');
    // enregistrer sans toucher aux entrees : response conservee
    S.SetChecked(0, 'POST /pet', False);
    S.Save;
    Check(Pos('"response"', TFile.ReadAllText(Temp.Path('settings.json'), TEncoding.UTF8)) > 0,
      'enregistrer : la response des entrees gardees est conservee');

    // fichier de version plus recente : refuse, l'etat precedent est conserve
    Temp.Write('newer.json', J('{ ''version'': 2, ''swagger'': ''x.json'', ''targets'': [] }'));
    Code := '';
    try
      S.Open(Temp.Path('newer.json'));
    except
      on E: EGeneratorError do
        Code := E.Code;
    end;
    Check(Code = 'E-VERSION', 'version plus recente : refusee (E-VERSION)');
    Check(S.Loaded and (ExtractFileName(S.FileName) = 'settings.json') and (S.TargetCount = 1),
      'apres un refus, la session precedente est conservee');

    // swagger illisible : le parametrage s'ouvre, le swagger est signale
    Temp.Write('broken.json', J('{ ''version'': 1, ''swagger'': ''absent.json'', ''targets'': [ ' +
      '{ ''name'': ''A'', ''outputDir'': ''o'', ''endpoints'': ''all'' } ] }'));
    S.Open(Temp.Path('broken.json'));
    Check((not S.SwaggerLoaded) and (Length(S.SwaggerMessages) > 0), 'swagger absent : signale, le parametrage reste ouvert');
    Check(not S.SetChecked(0, 'GET /x', True), 'cible "all" sans swagger : pas de modification');
  finally
    S.Free;
    Temp.Free;
  end;
end;

procedure TestGenerateAndCheck;
var
  Temp: TTempDir;
  S: TGuiSession;
  R: TProjectResult;
  Rows: TArray<TGuiEndpoint>;
begin
  Temp := TTempDir.Create;
  S := TGuiSession.Create;
  try
    Temp.Write('settings.json', RealSettings(Temp));
    S.Open(Temp.Path('settings.json'));

    R := S.Run(pmCheck);
    Check((R.ExitCode = 1) and (Length(R.Files) > 0) and (R.Files[0].Status = fsMissing), 'verifier avant de generer : fichiers absents, code 1');
    R := S.Run(pmGenerate);
    Check((R.ExitCode = 0) and (R.Files[0].Status = fsWritten), 'generer : fichiers ecrits');
    R := S.Run(pmCheck);
    Check(R.ExitCode = 0, 'verifier apres generer : code 0');
    Check((Pos('identical', ReportText(R)) > 0) and (Pos('exit code 0', ReportText(R)) > 0), 'rapport : statut et code de sortie');

    // decocher un endpoint puis verifier sans enregistrer : la verification porte sur le fichier enregistre
    Rows := S.Rows(0);
    S.SetChecked(0, Rows[0].Key, False);
    Check(S.Run(pmCheck).ExitCode = 0, 'verification sur le fichier enregistre (modification non enregistree ignoree)');
    S.Save;
    R := S.Run(pmCheck);
    Check(R.ExitCode = 1, 'apres enregistrement, la sortie differe (un endpoint de moins)');
  finally
    S.Free;
    Temp.Free;
  end;
end;

procedure RunSessionTests;
begin
  TestOpenAndSave;
  TestMissingAndOwner;
  TestExtraDataAndVersion;
  TestGenerateAndCheck;
end;

end.
