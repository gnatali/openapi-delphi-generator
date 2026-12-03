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
  end;

function RenderFiles(Importer: TOpenApiImporter): TArray<TGeneratedFile>;

implementation

uses
  System.IOUtils,
  OpenApiGen.Logging,
  OpenApiGen.CodeDom,
  OpenApiGen.DelphiWriter;

function RenderFiles(Importer: TOpenApiImporter): TArray<TGeneratedFile>;
var
  Generator: TDelphiCodeGenerator;
  CodeUnits: TArray<TCodeUnit>;
  I: Integer;
  WithBom: Boolean;
  Encoding: string;
  Content: TBytes;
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
end;

end.
