program OpenApiDelphiGen;

{$APPTYPE CONSOLE}

{$R 'version.res' 'version.rc'}
{$R *.res}

uses
  System.SysUtils,
  OpenApiGen.Metadata in 'OpenApiGen.Metadata.pas',
  OpenApiGen.Builder in 'OpenApiGen.Builder.pas',
  OpenApiGen.Main in 'OpenApiGen.Main.pas',
  OpenApiGen.Options in 'OpenApiGen.Options.pas',
  OpenApiGen.CommandLine in 'OpenApiGen.CommandLine.pas',
  OpenApiGen.V2.Importer in 'OpenApiGen.V2.Importer.pas',
  OpenApiGen.V3.Importer in 'OpenApiGen.V3.Importer.pas',
  OpenApiGen.V2.Analyzer in 'OpenApiGen.V2.Analyzer.pas',
  OpenApiGen.CustomAnalyzer in 'OpenApiGen.CustomAnalyzer.pas',
  OpenApiGen.Collections in 'OpenApiGen.Collections.pas',
  OpenApiGen.Logging in 'OpenApiGen.Logging.pas',
  OpenApiGen.Schema in 'OpenApiGen.Schema.pas',
  OpenApiGen.V2.Document in 'OpenApiGen.V2.Document.pas',
  OpenApiGen.V3.Document in 'OpenApiGen.V3.Document.pas',
  OpenApiGen.CodeDom in 'OpenApiGen.CodeDom.pas',
  OpenApiGen.DelphiWriter in 'OpenApiGen.DelphiWriter.pas',
  OpenApiGen.TypeOrder in 'OpenApiGen.TypeOrder.pas',
  OpenApiGen.Responses in 'OpenApiGen.Responses.pas',
  OpenApiGen.Bootstrap in 'OpenApiGen.Bootstrap.pas',
  OpenApiGen.Config in 'OpenApiGen.Config.pas',
  OpenApiGen.V3.Analyzer in 'OpenApiGen.V3.Analyzer.pas',
  OpenApiGen.Output in 'OpenApiGen.Output.pas',
  OpenApiGen.TestProject in 'OpenApiGen.TestProject.pas',
  OpenApiGen.Engine in 'OpenApiGen.Engine.pas',
  OpenApiGen.EndpointKeys in 'OpenApiGen.EndpointKeys.pas',
  OpenApiGen.Selection in 'OpenApiGen.Selection.pas',
  OpenApiGen.Settings in 'OpenApiGen.Settings.pas',
  OpenApiGen.Init in 'OpenApiGen.Init.pas',
  OpenApiGen.Project in 'OpenApiGen.Project.pas';

begin
{$IFDEF DEBUG}
  ReportMemoryLeaksOnShutdown := True;
{$ENDIF}

  try
    OpenApiGen.Main.Run;
  except
    on E: Exception do
    begin
      Writeln(E.ClassName, ': ', E.Message);
      ExitCode := 1;
    end;
  end;

{$IFDEF DEBUG}
{$IFDEF MSWINDOWS}
{$WARNINGS OFF}
  if (DebugHook <> 0) then ReadLn;
{$WARNINGS ON}
{$ENDIF}
{$ENDIF}

end.
