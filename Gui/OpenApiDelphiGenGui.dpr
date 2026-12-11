program OpenApiDelphiGenGui;

{ Interface VCL du generateur (decisions D35, D38). Les unites du moteur sont partagees avec le generateur
  console (dossier Source) ; ce dossier ne contient que l'interface. Usage : OpenApiDelphiGenGui [parametrage.json] }

uses
  Vcl.Forms,
  System.SysUtils,
  OpenApiGen.Options in '..\Source\OpenApiGen.Options.pas',
  OpenApiGen.Config in '..\Source\OpenApiGen.Config.pas',
  OpenApiGen.Logging in '..\Source\OpenApiGen.Logging.pas',
  OpenApiGen.Output in '..\Source\OpenApiGen.Output.pas',
  OpenApiGen.TestProject in '..\Source\OpenApiGen.TestProject.pas',
  OpenApiGen.Engine in '..\Source\OpenApiGen.Engine.pas',
  OpenApiGen.Metadata in '..\Source\OpenApiGen.Metadata.pas',
  OpenApiGen.Builder in '..\Source\OpenApiGen.Builder.pas',
  OpenApiGen.V2.Importer in '..\Source\OpenApiGen.V2.Importer.pas',
  OpenApiGen.V3.Importer in '..\Source\OpenApiGen.V3.Importer.pas',
  OpenApiGen.V2.Analyzer in '..\Source\OpenApiGen.V2.Analyzer.pas',
  OpenApiGen.V3.Analyzer in '..\Source\OpenApiGen.V3.Analyzer.pas',
  OpenApiGen.CustomAnalyzer in '..\Source\OpenApiGen.CustomAnalyzer.pas',
  OpenApiGen.Collections in '..\Source\OpenApiGen.Collections.pas',
  OpenApiGen.Schema in '..\Source\OpenApiGen.Schema.pas',
  OpenApiGen.V2.Document in '..\Source\OpenApiGen.V2.Document.pas',
  OpenApiGen.V3.Document in '..\Source\OpenApiGen.V3.Document.pas',
  OpenApiGen.CodeDom in '..\Source\OpenApiGen.CodeDom.pas',
  OpenApiGen.DelphiWriter in '..\Source\OpenApiGen.DelphiWriter.pas',
  OpenApiGen.TypeOrder in '..\Source\OpenApiGen.TypeOrder.pas',
  OpenApiGen.Responses in '..\Source\OpenApiGen.Responses.pas',
  OpenApiGen.Bootstrap in '..\Source\OpenApiGen.Bootstrap.pas',
  OpenApiGen.EndpointKeys in '..\Source\OpenApiGen.EndpointKeys.pas',
  OpenApiGen.Selection in '..\Source\OpenApiGen.Selection.pas',
  OpenApiGen.Settings in '..\Source\OpenApiGen.Settings.pas',
  OpenApiGen.SettingsEditor in '..\Source\OpenApiGen.SettingsEditor.pas',
  OpenApiGen.Init in '..\Source\OpenApiGen.Init.pas',
  OpenApiGen.Project in '..\Source\OpenApiGen.Project.pas',
  OpenApiGui.Prefs in 'OpenApiGui.Prefs.pas',
  OpenApiGui.Grids in 'OpenApiGui.Grids.pas',
  OpenApiGui.NewForm in 'OpenApiGui.NewForm.pas',
  OpenApiGui.Sections in 'OpenApiGui.Sections.pas',
  OpenApiGui.Fragments in 'OpenApiGui.Fragments.pas',
  OpenApiGui.Session in 'OpenApiGui.Session.pas',
  OpenApiGui.FragmentForm in 'OpenApiGui.FragmentForm.pas' {FragmentForm},
  OpenApiGui.MainForm in 'OpenApiGui.MainForm.pas' {MainForm};

{$R *.res}

{$IFDEF DEBUG}
// Verification visuelle sans clavier : OpenApiDelphiGenGui [parametrage] /shot:<png> [/page:N] [/row:N] [/do:check|msg<N>] [/newshot:<swagger>]
// Fenetre des fragments de la premiere cible : OpenApiDelphiGenGui <parametrage> /fragshot:<png> [/node:<chemin>]
function SwitchValue(const Name: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to ParamCount do
    if SameText(Copy(ParamStr(I), 1, Length(Name) + 2), '/' + Name + ':') then
      Exit(Copy(ParamStr(I), Length(Name) + 3, MaxInt));
end;
{$ENDIF}

begin
{$IFDEF DEBUG}
  ReportMemoryLeaksOnShutdown := True;
{$ENDIF}
  Application.Initialize;
  Application.ShowMainForm := True;
  Application.MainFormOnTaskbar := True;
  Application.Title := 'OpenApiDelphiGenGui';
  Application.CreateForm(TMainForm, MainForm);
  if (ParamCount >= 1) and FileExists(ParamStr(1)) then
    MainForm.OpenFile(ParamStr(1));
{$IFDEF DEBUG}
  if SwitchValue('newshot') <> '' then
  begin
    MainForm.DebugShotNew(SwitchValue('newshot'), SwitchValue('shot'));
    Exit;
  end;
  if SwitchValue('fragshot') <> '' then
  begin
    MainForm.DebugShotFragments(SwitchValue('node'), SwitchValue('fragshot'));
    Exit;
  end;
  if SwitchValue('shot') <> '' then
  begin
    MainForm.DebugShot(SwitchValue('shot'), StrToIntDef(SwitchValue('page'), -1), StrToIntDef(SwitchValue('row'), -1),
      SwitchValue('do'));
    Exit;
  end;
{$ENDIF}
  Application.Run;
end.
