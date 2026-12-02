unit OpenApiGen.V3.Importer;

interface

uses
  System.JSON,
  OpenApiGen.Options,
  OpenApiGen.Output;

/// <summary>Genere en memoire les fichiers d'un document OpenAPI 3.0 (aucune ecriture, aucune console).</summary>
function GenerateSourceV3(Root: TJSONObject; Options: TBuilderOptions): TArray<TGeneratedFile>;

implementation

uses
  OpenApiGen.V3.Document,
  OpenApiGen.Builder,
  OpenApiGen.V3.Analyzer;

function GenerateSourceV3(Root: TJSONObject; Options: TBuilderOptions): TArray<TGeneratedFile>;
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
