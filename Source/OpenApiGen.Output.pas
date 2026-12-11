unit OpenApiGen.Output;

{ Rendu en memoire des unites de code produites par le constructeur (partage par les importeurs V2 et V3).
  Options de forme (M5) : encodage UTF-8 avec ou sans BOM (D26), declarations anticipees (D33). }

interface

uses
  System.SysUtils,
  OpenApiGen.Builder;

type
  /// <summary>Fichier genere : chemin relatif au dossier de sortie et contenu (UTF-8, BOM selon l'option).</summary>
  TGeneratedFile = record
    FileName: string;
    Bytes: TBytes;
    /// <summary>Dossier du fichier tel qu'ecrit dans le parametrage (mini projet de test, M10) ; vide : le dossier de
    /// sortie des unites. Jamais renseigne hors mode parametrage.</summary>
    Dir: string;
    /// <summary>Ecrit seulement s'il n'existe pas et ignore par -check (gabarits du mini projet de test).</summary>
    CreateOnly: Boolean;
  end;

function RenderFiles(Importer: TOpenApiImporter): TArray<TGeneratedFile>;

implementation

uses
  System.IOUtils,
  OpenApiGen.Logging,
  OpenApiGen.CodeDom,
  OpenApiGen.DelphiWriter,
  OpenApiGen.TestProject;

function RenderFiles(Importer: TOpenApiImporter): TArray<TGeneratedFile>;
var
  Generator: TDelphiCodeGenerator;
  CodeUnits: TArray<TCodeUnit>;
  I: Integer;
  WithBom: Boolean;
  Encoding: string;
  Content: TBytes;
  TestFiles: TArray<TTestProjectFile>;
  Count: Integer;
begin
  // D26 : deux encodages, jamais de Windows-1252
  Encoding := LowerCase(Importer.Options.Output.Encoding);
  if (Encoding = 'utf-8') or (Encoding = '') then
    WithBom := False
  else if Encoding = 'utf-8-bom' then
    WithBom := True
  else
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE',
      Format('Unknown encoding "%s" (expected "utf-8" or "utf-8-bom")', [Importer.Options.Output.Encoding]), '', 'output.encoding');

  CodeUnits := Importer.CodeUnits;
  SetLength(Result, Length(CodeUnits));
  Generator := TDelphiCodeGenerator.Create;
  try
    Generator.ForwardDeclarations := not Importer.Options.Output.NoForwardDecls;
    for I := 0 to High(CodeUnits) do
    begin
      // Pas de ChangeExtension : un nom d'unite a points (API.V3.Configurator.Client) perdrait sa fin
      Result[I].FileName := CodeUnits[I].Name + '.pas';
      // Sans BOM : memes octets que TFile.WriteAllText, le format historique est fige
      Content := TEncoding.UTF8.GetBytes(Generator.GenerateCodeFromUnit(CodeUnits[I]));
      if WithBom then
        Content := TEncoding.UTF8.GetPreamble + Content;
      Result[I].Bytes := Content;
    end;
  finally
    Generator.Free;
  end;

  // Mini projet de test (M10) : fichiers dans leur propre dossier, ajoutes apres les trois unites
  if Importer.Options.TestProject.Active then
  begin
    TestFiles := RenderTestProject(Importer.Options, Importer.MetaClient, CodeUnits[0].Name, CodeUnits[1].Name,
      CodeUnits[2].Name);
    Count := Length(Result);
    SetLength(Result, Count + Length(TestFiles));
    for I := 0 to High(TestFiles) do
    begin
      Result[Count + I].FileName := TestFiles[I].FileName;
      Result[Count + I].Dir := Importer.Options.TestProject.Dir;
      Result[Count + I].CreateOnly := TestFiles[I].CreateOnly;
      Content := TEncoding.UTF8.GetBytes(TestFiles[I].Text);
      // le .dproj (XML) et le .dfm (texte ASCII) restent sans BOM
      if WithBom and not TestFiles[I].FileName.EndsWith('.dproj') and not TestFiles[I].FileName.EndsWith('.dfm') then
        Content := TEncoding.UTF8.GetPreamble + Content;
      Result[Count + I].Bytes := Content;
    end;
  end;
end;

end.
