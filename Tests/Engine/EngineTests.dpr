program EngineTests;

{ Tests du moteur (OpenApiGen.Engine), sans framework : code de sortie 0 si tout passe.
  A lancer depuis la racine du depot (les chemins sont relatifs : Tests\Ref\...). }

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.Classes, System.IOUtils,
  OpenApiGen.Options in '..\..\Source\OpenApiGen.Options.pas',
  OpenApiGen.Config in '..\..\Source\OpenApiGen.Config.pas',
  OpenApiGen.Logging in '..\..\Source\OpenApiGen.Logging.pas',
  OpenApiGen.Output in '..\..\Source\OpenApiGen.Output.pas',
  OpenApiGen.TestProject in '..\..\Source\OpenApiGen.TestProject.pas',
  OpenApiGen.Engine in '..\..\Source\OpenApiGen.Engine.pas',
  OpenApiGen.Metadata in '..\..\Source\OpenApiGen.Metadata.pas',
  OpenApiGen.Builder in '..\..\Source\OpenApiGen.Builder.pas',
  OpenApiGen.V2.Importer in '..\..\Source\OpenApiGen.V2.Importer.pas',
  OpenApiGen.V3.Importer in '..\..\Source\OpenApiGen.V3.Importer.pas',
  OpenApiGen.V2.Analyzer in '..\..\Source\OpenApiGen.V2.Analyzer.pas',
  OpenApiGen.V3.Analyzer in '..\..\Source\OpenApiGen.V3.Analyzer.pas',
  OpenApiGen.CustomAnalyzer in '..\..\Source\OpenApiGen.CustomAnalyzer.pas',
  OpenApiGen.Collections in '..\..\Source\OpenApiGen.Collections.pas',
  OpenApiGen.Schema in '..\..\Source\OpenApiGen.Schema.pas',
  OpenApiGen.V2.Document in '..\..\Source\OpenApiGen.V2.Document.pas',
  OpenApiGen.V3.Document in '..\..\Source\OpenApiGen.V3.Document.pas',
  OpenApiGen.CodeDom in '..\..\Source\OpenApiGen.CodeDom.pas',
  OpenApiGen.DelphiWriter in '..\..\Source\OpenApiGen.DelphiWriter.pas',
  OpenApiGen.TypeOrder in '..\..\Source\OpenApiGen.TypeOrder.pas',
  OpenApiGen.Responses in '..\..\Source\OpenApiGen.Responses.pas',
  OpenApiGen.Bootstrap in '..\..\Source\OpenApiGen.Bootstrap.pas',
  OpenApiGen.EndpointKeys in '..\..\Source\OpenApiGen.EndpointKeys.pas',
  OpenApiGen.Selection in '..\..\Source\OpenApiGen.Selection.pas',
  OpenApiGen.Settings in '..\..\Source\OpenApiGen.Settings.pas',
  OpenApiGen.Init in '..\..\Source\OpenApiGen.Init.pas',
  OpenApiGen.Project in '..\..\Source\OpenApiGen.Project.pas',
  TestSupport in 'TestSupport.pas',
  OpenApiGen.SettingsEditor in '..\..\Source\OpenApiGen.SettingsEditor.pas',
  SettingsTests in 'SettingsTests.pas',
  EditorTests in 'EditorTests.pas',
  ResponseTests in 'ResponseTests.pas',
  NameTests in 'NameTests.pas',
  BootstrapTests in 'BootstrapTests.pas',
  CompleteTests in 'CompleteTests.pas',
  InitTests in 'InitTests.pas',
  ShapeTests in 'ShapeTests.pas',
  ClientTests in 'ClientTests.pas',
  SplitTests in 'SplitTests.pas',
  TestProjectTests in 'TestProjectTests.pas',
  OpenApiGui.Prefs in '..\..\Gui\OpenApiGui.Prefs.pas',
  OpenApiGui.Grids in '..\..\Gui\OpenApiGui.Grids.pas',
  OpenApiGui.Sections in '..\..\Gui\OpenApiGui.Sections.pas',
  OpenApiGui.Fragments in '..\..\Gui\OpenApiGui.Fragments.pas',
  OpenApiGui.Session in '..\..\Gui\OpenApiGui.Session.pas',
  SessionTests in 'SessionTests.pas',
  WizardTests in 'WizardTests.pas',
  ListTests in 'ListTests.pas',
  GridTests in 'GridTests.pas',
  SectionTests in 'SectionTests.pas',
  FragmentTests in 'FragmentTests.pas',
  OutputTests in 'OutputTests.pas';

function LoadOptions(const ConfigPath: string): TBuilderOptions;
begin
  Result := TBuilderOptions.Create;
  try
    LoadOptionsFromJson(TFile.ReadAllText(ConfigPath, TEncoding.UTF8), Result);
  except
    Result.Free;
    raise;
  end;
end;

function SameFiles(const A, B: TArray<TGeneratedFile>): Boolean;
var
  I: Integer;
begin
  Result := Length(A) = Length(B);
  if Result then
    for I := 0 to High(A) do
      if (A[I].FileName <> B[I].FileName) or (Length(A[I].Bytes) <> Length(B[I].Bytes)) or
        (not CompareMem(A[I].Bytes, B[I].Bytes, Length(A[I].Bytes))) then
        Exit(False);
end;

function ExpectedMatches(const Files: TArray<TGeneratedFile>; const ExpectedDir: string): Boolean;
var
  F: TGeneratedFile;
  Expected: TBytes;
begin
  Result := Length(Files) > 0;
  for F in Files do
  begin
    Expected := TFile.ReadAllBytes(TPath.Combine(ExpectedDir, F.FileName));
    if (Length(Expected) <> Length(F.Bytes)) or (not CompareMem(Expected, F.Bytes, Length(Expected))) then
      Result := False;
  end;
end;

function RunScenario(const Spec, Config: string; Reader: IDocumentReader; Logger: ILogger): TGenResult;
var
  Options: TBuilderOptions;
  Request: TGenRequest;
begin
  Options := LoadOptions(Config);
  try
    // Le mode des scenarios Tests\Ref est donne sur la ligne de commande, pas dans le fichier -c
    Options.ServiceOptions.SolvingMode := MultipleClientsFromFirstTagAndOperationId;
    Request := Default(TGenRequest);
    Request.InputDocument := Spec;
    Request.Options := Options;
    Request.Reader := Reader;
    Request.Logger := Logger;
    Result := OpenApiGen.Engine.Run(Request);
  finally
    Options.Free;
  end;
end;

procedure TestRepeatable;
var
  A, B: TGenResult;
begin
  A := RunScenario('Tests\Ref\specs\petstore3.json', 'Tests\Ref\s3-multi\config.json', nil, nil);
  B := RunScenario('Tests\Ref\specs\petstore3.json', 'Tests\Ref\s3-multi\config.json', nil, nil);
  Check(A.Success and B.Success, 'deux appels reussissent');
  Check(SameFiles(A.Files, B.Files), 'deux appels successifs donnent les memes octets');
  Check(ExpectedMatches(A.Files, 'Tests\Ref\s3-multi\expected'), 'sortie identique a la reference s3-multi');
end;

procedure TestSwagger2;
var
  A: TGenResult;
begin
  A := RunScenario('Tests\Ref\specs\petstore2.json', 'Tests\Ref\s2-multi\config.json', nil, nil);
  Check(A.Success and ExpectedMatches(A.Files, 'Tests\Ref\s2-multi\expected'), 'Swagger 2.0 : identique a la reference s2-multi');
end;

procedure TestInjectedReader;
var
  A, B: TGenResult;
  Content: string;
begin
  Content := TFile.ReadAllText('Tests\Ref\specs\petstore3.json', TEncoding.UTF8);
  A := RunScenario('(memoire)', 'Tests\Ref\s3-multi\config.json', TMemoryReader.Create(Content), nil);
  B := RunScenario('Tests\Ref\specs\petstore3.json', 'Tests\Ref\s3-multi\config.json', nil, nil);
  Check(A.Success and SameFiles(A.Files, B.Files), 'lecteur injecte : meme sortie que la lecture du fichier');
end;

procedure TestInvalidDocument;
var
  A: TGenResult;
begin
  A := RunScenario('(memoire)', 'Tests\Ref\s3-multi\config.json', TMemoryReader.Create('{ pas du json'), nil);
  Check(not A.Success and (A.ExitCode = 1) and (Length(A.Files) = 0), 'document illisible : echec, code 1, aucun fichier');
  Check((Length(A.Messages) = 1) and (A.Messages[0].Level = llError), 'document illisible : un message d''erreur');

  A := RunScenario('(memoire)', 'Tests\Ref\s3-multi\config.json', TMemoryReader.Create('{"openapi":"4.0.0"}'), nil);
  Check(not A.Success and (Length(A.Messages) = 1) and (Pos('unsupported OpenApi version', A.Messages[0].Text) > 0),
    'version non geree : message d''erreur');

  // Apres une erreur, le moteur reste utilisable et ne laisse pas son logger en place
  A := RunScenario('Tests\Ref\specs\petstore3.json', 'Tests\Ref\s3-multi\config.json', nil, nil);
  Check(A.Success, 'le moteur reste utilisable apres une erreur');
end;

type
  TCountingLogger = class(TLogger)
  public
    Count: Integer;
    procedure Log(const Msg: TLogMessage); override;
  end;

procedure TCountingLogger.Log(const Msg: TLogMessage);
begin
  Inc(Count);
end;

procedure TestWarningAndLogger;
var
  A: TGenResult;
  Counter: TCountingLogger;
  Logger: ILogger;
  Content: string;
begin
  // OpenAPI 3.1 : avertissement, document traite comme du 3.0
  Content := TFile.ReadAllText('Tests\Ref\specs\petstore3.json', TEncoding.UTF8).Replace('"3.0.', '"3.1.', []);
  Counter := TCountingLogger.Create;
  Logger := Counter;
  A := RunScenario('(memoire)', 'Tests\Ref\s3-multi\config.json', TMemoryReader.Create(Content), Logger);
  Check(A.Success and (Length(A.Messages) = 1) and (A.Messages[0].Level = llWarning),
    'OpenAPI 3.1 : un avertissement dans le resultat');
  Check(Counter.Count = 1, 'OpenAPI 3.1 : le meme message est relaye au logger injecte');
end;

begin
{$IFDEF DEBUG}
  ReportMemoryLeaksOnShutdown := True;
{$ENDIF}
  try
    TestRepeatable;
    TestSwagger2;
    TestInjectedReader;
    TestInvalidDocument;
    TestWarningAndLogger;
    RunSettingsTests;
    RunEditorTests;
  RunResponseTests;
  RunNameTests;
  RunBootstrapTests;
  RunCompleteTests;
  RunInitTests;
  RunShapeTests;
  RunClientTests;
  RunSplitTests;
    RunTestProjectTests;
    RunSessionTests;
    RunWizardTests;
    RunListTests;
    RunGridTests;
    RunSectionTests;
    RunFragmentTests;
    RunOutputTests;
  except
    on E: Exception do
    begin
      Writeln('Exception : ', E.ClassName, ': ', E.Message);
      Inc(Failures);
    end;
  end;
  if Failures = 0 then
    Writeln('Tous les tests du moteur passent.')
  else
    Writeln(Failures, ' echec(s).');
  ExitCode := Ord(Failures > 0);
end.
