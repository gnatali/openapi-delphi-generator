unit SectionTests;

{ Tests des formulaires par section (Gui\OpenApiGui.Sections, SettingsEditor.ReadField/WriteField, decision D35) :
  chaque champ ecrit son exemple dans un parametrage que le chargeur strict accepte, se relit a l'identique et,
  vide, ne laisse rien derriere lui ; les textes mal formes sont refuses sans rien changer. }

interface

procedure RunSectionTests;

implementation

uses
  System.SysUtils, System.Classes, System.IOUtils, System.JSON,
  OpenApiGen.Logging,
  OpenApiGen.SettingsEditor,
  OpenApiGui.Sections,
  OpenApiGui.Session,
  TestSupport;

type
  TTempDir = class
  public
    Dir: string;
    constructor Create;
    destructor Destroy; override;
    function Path(const Name: string): string;
    procedure Write(const Name, Content: string);
  end;

constructor TTempDir.Create;
begin
  inherited Create;
  Dir := TPath.Combine(TPath.GetTempPath, 'oadg-d35-' + TGUID.NewGuid.ToString.Replace('{', '').Replace('}', ''));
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

procedure TTempDir.Write(const Name, Content: string);
begin
  TFile.WriteAllText(Path(Name), Content, TEncoding.UTF8);
end;

function SpecPath: string;
begin
  Result := TPath.GetFullPath('Tests\Ref\specs\petstore3.json').Replace('\', '/');
end;

function MinimalSettings: string;
begin
  Result := J('{ ''version'': 1, ''swagger'': ''' + SpecPath + ''', ''targets'': [ ' +
    '{ ''name'': ''T'', ''outputDir'': ''out'', ''endpoints'': ''all'' } ] }');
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

/// <summary>Champs ecrits par les tests d'ensemble : ni le fichier swagger, ni le nom, ni le dossier de sortie
/// (obligatoires, ils ont leur test).</summary>
function Skipped(const Field: TGuiField): Boolean;
begin
  Result := (Field.Scope = fsRoot) or ((Field.Scope = fsTarget) and (Length(Field.Path) = 1) and
    ((Field.Path[0] = 'name') or (Field.Path[0] = 'outputDir')));
end;

function Why(const Prefix: string; const Msg: TLogMessage): string;
begin
  Result := Prefix + ' : ' + MessageText(Msg);
end;

procedure TestEveryField;
var
  Temp: TTempDir;
  S: TGuiSession;
  Sec: TGuiSection;
  F: TGuiField;
  Msg: TLogMessage;
  Err, Dyn, Key, Baseline, Written: string;
  Rows: TArray<TGuiEndpoint>;
  I, J2: Integer;
  Sections: TArray<TGuiSection>;
begin
  Temp := TTempDir.Create;
  S := TGuiSession.Create;
  try
    Temp.Write('settings.json', MinimalSettings);
    S.Open(Temp.Path('settings.json'));
    Check(S.Validate(Msg), Why('le parametrage minimal est valide', Msg));
    Sections := GuiSections;
    Check(Length(Sections) >= 7, 'les sections de formulaire existent');

    // une cible "all" n'a pas d'entree : le formulaire de l'endpoint attend qu'elle soit une liste
    Rows := S.Rows(0);
    Key := Rows[0].Key;
    Check(not S.EndpointEditable(0, Key), 'cible "all" : formulaire de l''endpoint non modifiable');
    Check(S.SetChecked(0, Key, False) and S.SetChecked(0, Key, True), 'cible "all" : devient une liste');
    Check(S.EndpointEditable(0, Key), 'cible en liste, endpoint coche : modifiable');
    Baseline := S.Text;

    // chaque champ de chaque section : ecrire l'exemple, le relire
    Written := '';
    for Sec in Sections do
    begin
      Dyn := '';
      if Length(Sec.DynamicPath) > 0 then
      begin
        Dyn := Sec.DynamicExample;
        Check(S.AddDynamic(Sec, 0, Dyn, Err), 'ajouter ' + Sec.Caption + ' ' + Dyn + ' : ' + Err);
        Check(not S.AddDynamic(Sec, 0, Dyn, Err), 'ajouter deux fois le meme nom est refuse');
        Check(Length(S.DynamicNames(Sec, 0)) = 1, 'un nom dynamique liste');
      end;
      for F in Sec.Fields do
      begin
        if Skipped(F) then
          Continue;
        Check(S.SetField(F, 0, Key, Dyn, F.Example, Err), 'ecrire ' + Sec.Caption + '/' + F.Caption + ' : ' + Err);
        Check(S.GetField(F, 0, Key, Dyn) = F.Example, 'relire ' + Sec.Caption + '/' + F.Caption);
        Written := Written + F.Caption + ';';
      end;
    end;
    Check(Written <> '', 'des champs ont ete ecrits');
    Check(S.Dirty, 'les ecritures rendent la session modifiee');
    Check(S.Validate(Msg), Why('tous les exemples ensemble sont acceptes par le chargeur strict', Msg));

    // effacer chaque champ ne laisse rien : on retrouve le texte de depart
    for I := High(Sections) downto 0 do
    begin
      Sec := Sections[I];
      Dyn := '';
      if Length(Sec.DynamicPath) > 0 then
        Dyn := Sec.DynamicExample;
      for J2 := High(Sec.Fields) downto 0 do
      begin
        F := Sec.Fields[J2];
        if Skipped(F) then
          Continue;
        Check(S.SetField(F, 0, Key, Dyn, '', Err), 'effacer ' + Sec.Caption + '/' + F.Caption + ' : ' + Err);
        Check(S.GetField(F, 0, Key, Dyn) = '', 'effacer ' + Sec.Caption + '/' + F.Caption + ' : relu vide');
      end;
    end;
    Check(SamePair(Baseline, S.Text), 'tout effacer : le parametrage de depart revient (parents vides retires)');
  finally
    S.Free;
    Temp.Free;
  end;
end;

procedure TestDynamic;
var
  Temp: TTempDir;
  S: TGuiSession;
  Sec: TGuiSection;
  Field: TGuiField;
  Err, Baseline: string;
  Found: Boolean;
begin
  Temp := TTempDir.Create;
  S := TGuiSession.Create;
  try
    Temp.Write('settings.json', MinimalSettings);
    S.Open(Temp.Path('settings.json'));
    Baseline := S.Text;
    Found := False;
    for Sec in GuiSections do
      if Length(Sec.DynamicPath) > 0 then
      begin
        Found := True;
        Check(Length(S.DynamicNames(Sec, 0)) = 0, 'aucun service au depart');
        Check(S.AddDynamic(Sec, 0, 'A', Err) and S.AddDynamic(Sec, 0, 'B', Err), 'ajouter deux services');
        Check((Length(S.DynamicNames(Sec, 0)) = 2) and (S.DynamicNames(Sec, 0)[0] = 'A') and
          (S.DynamicNames(Sec, 0)[1] = 'B'), 'les services sont listes dans l''ordre du fichier');
        Field := Sec.Fields[0];
        Check(S.SetField(Field, 0, '', 'B', Field.Example, Err), 'ecrire dans le second service');
        Check((S.GetField(Field, 0, '', 'A') = '') and (S.GetField(Field, 0, '', 'B') = Field.Example),
          'chaque service a ses valeurs');
        S.RemoveDynamic(Sec, 0, 'A');
        Check((Length(S.DynamicNames(Sec, 0)) = 1) and (S.DynamicNames(Sec, 0)[0] = 'B'), 'retirer un service');
        S.RemoveDynamic(Sec, 0, 'B');
        Check(Length(S.DynamicNames(Sec, 0)) = 0, 'retirer le dernier service');
        Check(SamePair(Baseline, S.Text), 'retirer tous les services : le parametrage de depart revient');
      end;
    Check(Found, 'une section a choix dynamique existe');
  finally
    S.Free;
    Temp.Free;
  end;
end;

procedure TestErrors;
var
  Temp: TTempDir;
  S: TGuiSession;
  Sec: TGuiSection;
  F: TGuiField;
  Err, Before: string;
  Msg: TLogMessage;
  Count: Integer;
begin
  Temp := TTempDir.Create;
  S := TGuiSession.Create;
  try
    Temp.Write('settings.json', MinimalSettings);
    S.Open(Temp.Path('settings.json'));
    Count := 0;
    for Sec in GuiSections do
      if Length(Sec.DynamicPath) = 0 then
        for F in Sec.Fields do
        begin
          Before := S.Text;
          case F.Kind of
            fkInt, fkIntList:
              begin
                Check(not S.SetField(F, 0, '', '', 'abc', Err) and (Err <> ''), 'entier invalide refuse : ' + F.Caption);
                Inc(Count);
              end;
            fkBool:
              begin
                Check(not S.SetField(F, 0, '', '', 'peut-etre', Err), 'booleen invalide refuse : ' + F.Caption);
                Inc(Count);
              end;
            fkTable, fkPairArray, fkKeyedArray:
              begin
                Check(not S.SetField(F, 0, '', '', 'sans-egal', Err), 'ligne sans = refusee : ' + F.Caption);
                Inc(Count);
              end;
          end;
          Check(S.Text = Before, 'un refus ne change rien : ' + F.Caption);
        end;
    Check(Count >= 9, 'les erreurs de forme ont ete essayees');
    Err := '';
    F := GuiSections[0].Fields[High(GuiSections[0].Fields)];
    Check(not S.SetField(F, 0, '', '', 'abc', Err) and (Pos('error E-PARAM-ILLISIBLE: ', Err) = 1),
      'le message d''erreur est du format "error code: texte"');

    // valeur de forme correcte mais refusee par le chargeur : signalee par Validate, pas par SetField
    for Sec in GuiSections do
      for F in Sec.Fields do
        if (F.Kind = fkInt) and (Length(F.Path) = 1) and (F.Path[0] = 'maxUrlLength') then
        begin
          Check(S.SetField(F, 0, '', '', '10', Err), 'maxUrlLength 10 a la forme d''un entier');
          Check(not S.Validate(Msg), 'maxUrlLength 10 est refuse par le chargeur strict');
        end;
  finally
    S.Free;
    Temp.Free;
  end;
end;

procedure TestRootAndName;
var
  Temp: TTempDir;
  S: TGuiSession;
  Sec: TGuiSection;
  F: TGuiField;
  Err: string;
  Msg: TLogMessage;
begin
  Temp := TTempDir.Create;
  S := TGuiSession.Create;
  try
    Temp.Write('settings.json', MinimalSettings);
    S.Open(Temp.Path('settings.json'));
    Sec := GuiSections[0];
    for F in Sec.Fields do
      if F.Scope = fsRoot then
      begin
        Check(S.GetField(F, 0, '', '') = SpecPath, 'le fichier swagger est relu');
        Check(S.SetField(F, 0, '', '', Temp.Path('absent.json').Replace('\', '/'), Err), 'changer le swagger');
        Check(not S.SwaggerLoaded, 'changer le swagger le relit (absent : non charge)');
        Check(S.SetField(F, 0, '', '', SpecPath, Err) and S.SwaggerLoaded, 'retablir le swagger le recharge');
      end
      else if (F.Scope = fsTarget) and (F.Path[0] = 'name') then
      begin
        Check(S.SetField(F, 0, '', '', 'Autre', Err), 'renommer la cible');
        Check(S.TargetName(0) = 'Autre', 'le nom de la cible suit');
      end;
    Check(S.Validate(Msg), Why('parametrage valide apres renommage et swagger retabli', Msg));

    // une cle inconnue (d'une version plus recente du fichier) est conservee a la place et dans l'ordre
    Temp.Write('other.json', MinimalSettings.Replace('"outputDir"', '"x-note": 1, "outputDir"'));
    S.Open(Temp.Path('other.json'));
    Check(S.SetField(Sec.Fields[0], 0, '', '', SpecPath, Err), 'ecrire a cote d''une cle inconnue');
    Check(S.SetField(GuiSections[0].Fields[5], 0, '', '', 'My.Json', Err), 'ecrire un champ de plus');
    Check(Pos('"x-note": 1', S.Text) > 0, 'la cle inconnue est conservee');
    Check(Pos('"x-note"', S.Text) < Pos('"outputDir"', S.Text), 'la cle inconnue garde sa place');
  finally
    S.Free;
    Temp.Free;
  end;
end;

procedure RunSectionTests;
begin
  TestEveryField;
  TestDynamic;
  TestErrors;
  TestRootAndName;
end;

end.
