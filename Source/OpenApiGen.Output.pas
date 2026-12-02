unit OpenApiGen.Output;

{ Rendu en memoire des unites de code produites par le constructeur (partage par les importeurs V2 et V3). }

interface

uses
  System.SysUtils,
  OpenApiGen.Builder;

type
  /// <summary>Fichier genere : chemin relatif au dossier de sortie et contenu (UTF-8 sans BOM).</summary>
  TGeneratedFile = record
    FileName: string;
    Bytes: TBytes;
  end;

function RenderFiles(Importer: TOpenApiImporter): TArray<TGeneratedFile>;

implementation

uses
  System.IOUtils,
  OpenApiGen.CodeDom,
  OpenApiGen.DelphiWriter;

function RenderFiles(Importer: TOpenApiImporter): TArray<TGeneratedFile>;
var
  Generator: TDelphiCodeGenerator;
  CodeUnits: TArray<TCodeUnit>;
  I: Integer;
begin
  CodeUnits := Importer.CodeUnits;
  SetLength(Result, Length(CodeUnits));
  Generator := TDelphiCodeGenerator.Create;
  try
    for I := 0 to High(CodeUnits) do
    begin
      // Pas de ChangeExtension : un nom d'unite a points (API.V3.Configurator.Client) perdrait sa fin
      Result[I].FileName := CodeUnits[I].Name + '.pas';
      // Meme octets que TFile.WriteAllText (UTF-8 sans BOM) : le format est fige
      Result[I].Bytes := TEncoding.UTF8.GetBytes(Generator.GenerateCodeFromUnit(CodeUnits[I]));
    end;
  finally
    Generator.Free;
  end;
end;

end.
