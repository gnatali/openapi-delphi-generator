unit OpenApiGen.Main;

{ Ligne de commande du generateur : arguments, en-tete, ecriture des fichiers.
  La generation elle-meme est dans OpenApiGen.Engine (sans console). }

interface

uses
  System.SysUtils, System.Classes, System.IOUtils,
  OpenApiGen.Builder, OpenApiGen.Options, OpenApiGen.CommandLine;

procedure Run;

implementation

uses
  OpenApiGen.Logging,
  OpenApiGen.Output,
  OpenApiGen.Engine,
  OpenApiGen.Init,
  OpenApiGen.Project;

function ProductVersion: string;
var
  Major, Minor, Build: Cardinal;
begin
  if GetProductVersion(ParamStr(0), Major, Minor, Build) then
    Result := Major.ToString + '.' + Minor.ToString + '.' + Build.ToString
  else
    Result := '(unknown)';
end;

procedure WriteHeader;
begin
  WriteLn(Format('OpenApi Client Generator for Delphi version %s', [ProductVersion]));
  WriteLn('Copyright (c) Landgraf.dev - all rights reserved.');
  WriteLn('');
end;

procedure WriteFiles(const Files: TArray<TGeneratedFile>; const OutputFolder: string);
var
  GeneratedFile: TGeneratedFile;
  FullOutputFolder: string;
begin
  FullOutputFolder := TPath.GetFullPath(OutputFolder);
  TDirectory.CreateDirectory(FullOutputFolder);
  for GeneratedFile in Files do
    TFile.WriteAllBytes(TPath.Combine(OutputFolder, GeneratedFile.FileName), GeneratedFile.Bytes);
  WriteLn(Format('Files generated succesfully in folder %s.', [FullOutputFolder]));
end;

// Mode parametrage (-s) : rapport sur la sortie standard, messages sur la sortie d'erreur, codes 0/1/2
procedure RunSettings(const SettingsFile: string; CheckOnly: Boolean);
var
  Logger: TConsoleLogger;
  LoggerRef: ILogger;
  Request: TProjectRequest;
  Response: TProjectResult;
  Item: TFileReport;
begin
  Logger := TConsoleLogger.Create;
  LoggerRef := Logger;
  Logger.StructuredOutput := True;
  Request := Default(TProjectRequest);
  Request.SettingsFile := SettingsFile;
  if CheckOnly then
    Request.Mode := pmCheck
  else
    Request.Mode := pmGenerate;
  Request.Logger := LoggerRef;
  Response := RunProject(Request);
  for Item in Response.Files do
    WriteLn(Format('%s: %s: %s', [Item.Target, Item.FileName, FileStatusText(Item.Status)]));
  ExitCode := Response.ExitCode;
end;

// Amorcage des noms et du fragment (D29) : rapport sur la sortie standard, messages sur la sortie d'erreur, codes 0/2
procedure RunBootstrapCommand(const GenOptions: TGeneratorOptions);
var
  Logger: TConsoleLogger;
  LoggerRef: ILogger;
  Request: TBootstrapRequest;
  Response: TBootstrapResult;
begin
  Logger := TConsoleLogger.Create;
  LoggerRef := Logger;
  Logger.StructuredOutput := True;
  Request := Default(TBootstrapRequest);
  Request.SettingsFile := GenOptions.SettingsFile;
  Request.TargetName := GenOptions.TargetName;
  Request.EditedFile := GenOptions.BootstrapFile;
  Request.Apply := GenOptions.Apply;
  Request.Logger := LoggerRef;
  Response := RunBootstrap(Request);
  Write(Response.Report);
  ExitCode := Response.ExitCode;
end;

// Completer (D29, M11) : meme sortie que l'amorcage, rapport sur la sortie standard, codes 0/2
procedure RunCompleteCommand(const GenOptions: TGeneratorOptions);
var
  Logger: TConsoleLogger;
  LoggerRef: ILogger;
  Request: TCompleteRequest;
  Response: TCompleteResult;
begin
  Logger := TConsoleLogger.Create;
  LoggerRef := Logger;
  Logger.StructuredOutput := True;
  Request := Default(TCompleteRequest);
  Request.SettingsFile := GenOptions.SettingsFile;
  Request.TargetName := GenOptions.TargetName;
  Request.Apply := GenOptions.Apply;
  Request.Logger := LoggerRef;
  Response := RunComplete(Request);
  Write(Response.Report);
  ExitCode := Response.ExitCode;
end;

// Creation d'un parametrage depuis un swagger (-init) : rapport sur la sortie standard, messages sur la sortie d'erreur, codes 0/2
procedure RunInitCommand(const GenOptions: TGeneratorOptions; Options: TBuilderOptions);
var
  Logger: TConsoleLogger;
  LoggerRef: ILogger;
  Request: TInitRequest;
  Response: TInitResult;
begin
  Logger := TConsoleLogger.Create;
  LoggerRef := Logger;
  Logger.StructuredOutput := True;
  Request := Default(TInitRequest);
  Request.Swagger := GenOptions.InputDocument;
  Request.SettingsFile := GenOptions.InitFile;
  if GenOptions.NameGiven then
    Request.ClientName := Options.ClientName;
  Request.TargetName := GenOptions.TargetName;
  Request.OutputDir := GenOptions.OutputFolder;
  Request.DocumentUrl := Options.DocumentUrl;
  Request.ModeGiven := GenOptions.ModeGiven;
  Request.Mode := Options.ServiceOptions.SolvingMode;
  Request.Logger := LoggerRef;
  Response := RunInit(Request);
  Write(Response.Report);
  ExitCode := Response.ExitCode;
end;

// Vrai si la ligne de commande contient l'option -s / --settings ou -init (avant l'analyse complete)
function HasSettingsArgument: Boolean;
var
  I, P: Integer;
  Name: string;
begin
  for I := 1 to ParamCount do
  begin
    Name := ParamStr(I);
    if not (Name.StartsWith('-') or Name.StartsWith('/')) then
      Continue;
    Name := Name.TrimLeft(['-', '/']);
    P := Pos(':', Name);
    if P = 0 then
      P := Pos('=', Name);
    if P > 0 then
      Name := Copy(Name, 1, P - 1);
    if SameText(Name, 's') or SameText(Name, 'settings') or SameText(Name, 'init') then
      Exit(True);
  end;
  Result := False;
end;

procedure Run;
var
  GenOptions: TGeneratorOptions;
  Options: TBuilderOptions;
  Request: TGenRequest;
  Response: TGenResult;
  Parsed: Boolean;
begin
  // Pas d'en-tete de version en mode parametrage : la sortie est un rapport
  if not HasSettingsArgument then
    WriteHeader;
  GenOptions := TGeneratorOptions.Create;
  try
    Options := TBuilderOptions.Create;
    try
      Parsed := ParseCommandLine(GenOptions, Options);
      if GenOptions.InitFile <> '' then
      begin
        if Parsed then
          RunInitCommand(GenOptions, Options)
        else
        if not GenOptions.HelpRequested then
          ExitCode := 2;
      end
      else
      if GenOptions.SettingsFile <> '' then
      begin
        // Mode parametrage : 2 pour une ligne de commande invalide (E-ARGS)
        if Parsed and (GenOptions.BootstrapFile <> '') then
          RunBootstrapCommand(GenOptions)
        else
        if Parsed and GenOptions.Complete then
          RunCompleteCommand(GenOptions)
        else
        if Parsed then
          RunSettings(GenOptions.SettingsFile, GenOptions.CheckOnly)
        else
        if not GenOptions.HelpRequested then
          ExitCode := 2;
      end
      else
      if Parsed then
      begin
        Request := Default(TGenRequest);
        Request.InputDocument := GenOptions.InputDocument;
        Request.Options := Options;
        Request.Logger := GetLogger; // console, au fil de l'eau
        Response := OpenApiGen.Engine.Run(Request);
        if Response.Success then
          WriteFiles(Response.Files, GenOptions.OutputFolder)
        else
          ExitCode := Response.ExitCode;
      end
      else
      if not GenOptions.HelpRequested then
        ExitCode := 1;
    finally
      Options.Free;
    end;
  finally
    GenOptions.Free;
  end;
end;

end.
