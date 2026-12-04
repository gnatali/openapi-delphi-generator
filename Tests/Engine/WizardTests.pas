unit WizardTests;

{ Tests de l'assistant « Nouveau » de l'interface (logique sans VCL) : apercu sans ecriture, creation puis ouverture
  par la session, ouverture impossible conservant l'etat, liste des fichiers recents. }

interface

procedure RunWizardTests;

implementation

uses
  System.SysUtils, System.Types, System.Classes, System.IOUtils,
  OpenApiGen.Init,
  OpenApiGen.Options,
  OpenApiGen.Project,
  OpenApiGui.Prefs,
  OpenApiGui.Session,
  TestSupport;

const
  Doc =
    '{''openapi'':''3.0.3'',''info'':{''title'':''Shop'',''version'':''1''},''servers'':[{''url'':''http://h/''}],''paths'':{' +
    '''/orders'':{''get'':{''tags'':[''Orders''],''operationId'':''list_orders'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Order''}}}}}}},' +
    '''/pets'':{''post'':{''tags'':[''Pets''],''operationId'':''create_pet'',''responses'':{''200'':{''description'':''ok'',''content'':{''application/json'':{''schema'':{''$ref'':''#/components/schemas/Order''}}}}}}}},' +
    '''components'':{''schemas'':{''Order'':{''type'':''object'',''properties'':{''reference'':{''type'':''string''}}}}}}';

function NewDir: string;
begin
  Result := TPath.Combine(TPath.GetTempPath, 'oadg-wiz-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
  TDirectory.CreateDirectory(Result);
  TFile.WriteAllText(TPath.Combine(Result, 'swagger.json'), J(Doc), TEncoding.UTF8);
end;

procedure TestPrepareAndCreate;
var
  Dir, SettingsFile: string;
  Session: TGuiSession;
  Request: TInitRequest;
  Build: TInitBuild;
  R: TInitResult;
begin
  Dir := NewDir;
  Session := TGuiSession.Create;
  try
    SettingsFile := TPath.Combine(Dir, 'Shop.settings.json');
    Request := Default(TInitRequest);
    Request.Swagger := TPath.Combine(Dir, 'swagger.json');
    Request.SettingsFile := SettingsFile;

    Build := Session.PrepareNew(Request);
    Check(Build.Success and (Build.EndpointCount = 2) and (Length(Build.Interfaces) = 2), 'apercu : endpoints et interfaces comptes');
    Check(Build.ClientName = 'Shop', 'apercu : nom du client propose');
    Check(not TFile.Exists(SettingsFile) and not Session.Loaded, 'apercu : rien n''est ecrit ni ouvert');

    R := Session.CreateNew(Request);
    Check(R.ExitCode = 0, 'creation : reussie');
    Check(Session.Loaded and (Session.FileName = TPath.GetFullPath(SettingsFile)), 'creation : le parametrage est ouvert');
    Check((Session.TargetCount = 1) and (Session.CheckedCount(0) = 2) and not Session.Dirty, 'creation : une cible, deux endpoints coches, rien a enregistrer');
    Check(Session.SwaggerLoaded, 'creation : le swagger est charge');

    // un second appel est refuse et l'etat precedent reste ouvert
    R := Session.CreateNew(Request);
    Check(R.ExitCode = 2, 'creation sur un fichier existant : refusee');
    Check(Session.Loaded and (Session.CheckedCount(0) = 2), 'creation refusee : l''etat precedent est conserve');

    Request.Swagger := TPath.Combine(Dir, 'absent.json');
    Request.SettingsFile := TPath.Combine(Dir, 'other.settings.json');
    Check(not Session.PrepareNew(Request).Success, 'apercu : swagger absent');
    Check(Session.CreateNew(Request).ExitCode = 2, 'creation : swagger absent refuse');
    Check(Session.Loaded and not TFile.Exists(Request.SettingsFile), 'creation refusee : rien n''est cree');
  finally
    Session.Free;
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TestRecent;
var
  List: TArray<string>;
  I: Integer;
begin
  List := nil;
  List := PushRecent(List, 'a.json');
  List := PushRecent(List, 'b.json');
  List := PushRecent(List, 'A.json');
  Check((Length(List) = 2) and (List[0] = 'A.json') and (List[1] = 'b.json'), 'recents : le dernier ouvert en tete, sans doublon');
  for I := 1 to 20 do
    List := PushRecent(List, Format('f%d.json', [I]));
  Check((Length(List) = MaxRecentFiles) and (List[0] = 'f20.json'), 'recents : liste bornee');
  List := RemoveRecent(List, 'F20.JSON');
  Check((Length(List) = MaxRecentFiles - 1) and (List[0] = 'f19.json'), 'recents : retrait');
  Check(Length(PushRecent(List, '')) = Length(List), 'recents : un nom vide est ignore');
end;

procedure TestFitWindow;
var
  Area, R: TRect;
begin
  Area := Rect(0, 0, 1920, 1040);
  R := FitWindow(Rect(100, 50, 1100, 900), Area);
  Check((R.Left = 100) and (R.Top = 50) and (R.Width = 1000) and (R.Height = 850), 'fenetre : dans la zone, inchangee');
  R := FitWindow(Rect(1800, 900, 2800, 1700), Area);
  Check((R.Right = 1920) and (R.Bottom = 1040) and (R.Width = 1000) and (R.Height = 800), 'fenetre : ramenee dans la zone');
  R := FitWindow(Rect(-3000, -3000, -2000, -2200), Area);
  Check((R.Left = 0) and (R.Top = 0), 'fenetre : un ancien ecran absent ramene au coin');
  R := FitWindow(Rect(0, 0, 4000, 3000), Area);
  Check((R.Width = 1920) and (R.Height = 1040), 'fenetre : jamais plus grande que la zone');
  R := FitWindow(Rect(10, 10, 110, 60), Area);
  Check((R.Width = 640) and (R.Height = 480), 'fenetre : taille minimale');
end;

procedure RunWizardTests;
begin
  TestPrepareAndCreate;
  TestRecent;
  TestFitWindow;
end;

end.
