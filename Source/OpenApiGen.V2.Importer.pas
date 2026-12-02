unit OpenApiGen.V2.Importer;

interface

uses
  System.JSON,
  OpenApiGen.Options,
  OpenApiGen.Output;

/// <summary>Genere en memoire les fichiers d'un document Swagger 2.0 (aucune ecriture, aucune console).</summary>
function GenerateSourceV2(Root: TJSONObject; Options: TBuilderOptions): TArray<TGeneratedFile>;

implementation

uses
  OpenApiGen.V2.Document,
  OpenApiGen.Builder,
  OpenApiGen.V2.Analyzer;

function GenerateSourceV2(Root: TJSONObject; Options: TBuilderOptions): TArray<TGeneratedFile>;
var
  Document: TOpenApiDocument;
  Importer: TOpenApiImporter;
  Analyzer: TOpenApiAnalyzer;
begin
  Document := TOpenApiDeserializer.JsonToDocument(Root);
  try
    Analyzer := TOpenApiAnalyzer.Create(Options);
    try
      Analyzer.Analyze(Document);
      Importer := TOpenApiImporter.Create(Options);
      try
        Importer.Build(Analyzer.MetaClient);
        Result := RenderFiles(Importer);
      finally
        Importer.Free;
      end;
    finally
      Analyzer.Free;
    end;
  finally
    Document.Free;
  end;
end;

end.
