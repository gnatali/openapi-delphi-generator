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
  OpenApiGen.Engine;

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

procedure Run;
var
  GenOptions: TGeneratorOptions;
  Options: TBuilderOptions;
  Request: TGenRequest;
  Response: TGenResult;
begin
  WriteHeader;
  GenOptions := TGeneratorOptions.Create;
  try
    Options := TBuilderOptions.Create;
    try
      if ParseCommandLine(GenOptions, Options) then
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
