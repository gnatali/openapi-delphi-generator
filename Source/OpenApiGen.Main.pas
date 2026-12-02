unit OpenApiGen.Main;

interface

uses
  System.SysUtils, System.StrUtils, System.Classes, System.IOUtils,
  OpenApiGen.Builder, OpenApiGen.Options, OpenApiGen.CommandLine;

procedure Run;

implementation

uses
  System.JSON,
  System.Net.HttpClient,
  OpenApiGen.Logging,
  OpenApiGen.V2.Importer,
  OpenApiGen.V3.Importer;

type
  TOpenApiVersion = (Swagger20, OpenApi30);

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

function LoadHttpContent(Source: string): string;
var
  HttpClient: THttpClient;
  HttpResponse: IHttpResponse;
begin
  HttpClient := THTTPClient.Create;
  try
    HttpResponse := HttpClient.Get(Source);
    if HttpResponse.StatusCode <> 200 then
      raise Exception.CreateFmt('Could not load content from URL %s', [Source]);
    Result := HttpResponse.ContentAsString();
  finally
    HttpClient.Free;
  end;
end;

/// <summary>Retourne "schema://autorite" d'une URL (ex.: https://host:8443), sans chemin ni parametres.</summary>
function UrlRoot(const Url: string): string;
var
  SchemeEnd, AuthorityEnd: Integer;
begin
  SchemeEnd := Pos('://', Url);
  if SchemeEnd = 0 then
    Exit(Url);
  AuthorityEnd := SchemeEnd + 3;
  while (AuthorityEnd <= Length(Url)) and not CharInSet(Url[AuthorityEnd], ['/', '?', '#']) do
    Inc(AuthorityEnd);
  Result := Copy(Url, 1, AuthorityEnd - 1);
end;

function LoadContent(const Source: string; Options: TBuilderOptions): string;
begin
  if StartsText('http://', Source) or StartsText('https://', Source) then
  begin
    Result := LoadHttpContent(Source);
    if Options.DocumentUrl = '' then
      Options.DocumentUrl := UrlRoot(Source);
  end
  else
    Result := TFile.ReadAllText(Source, TEncoding.UTF8);
end;

function ParseDocument(const Content: string): TJSONObject;
var
  Value: TJSONValue;
begin
  try
    // Un eventuel BOM en tete du contenu ne fait pas partie du JSON
    Value := TJSONObject.ParseJSONValue(Content.TrimLeft([#$FEFF]), True, True);
  except
    on E: Exception do
      raise Exception.CreateFmt('Cannot read the OpenApi document - %s (%s)', [E.Message, E.ClassName]);
  end;
  if not (Value is TJSONObject) then
  begin
    Value.Free;
    raise Exception.Create('Cannot read the OpenApi document - the root of the document must be a JSON object');
  end;
  Result := TJSONObject(Value);
end;

function GetOpenApiVersion(Root: TJSONObject): TOpenApiVersion;
var
  Value: TJSONValue;
  Version: string;
begin
  Value := Root.GetValue('swagger');
  if Value is TJSONString then
  begin
    Version := TJSONString(Value).Value;
    if StartsStr('2.0', Version) then
      Exit(Swagger20);
    raise Exception.CreateFmt('Cannot retrieve OpenApi version - unsupported Swagger version "%s"', [Version]);
  end;

  Value := Root.GetValue('openapi');
  if Value is TJSONString then
  begin
    Version := TJSONString(Value).Value;
    if StartsStr('3.0', Version) then
      Exit(OpenApi30);
    if StartsStr('3.1', Version) then
    begin
      // Les documents 3.1 sont lus comme des documents 3.0: seules les constructions
      // reconnues (type, properties, items, $ref, allOf, oneOf/anyOf) sont prises en compte.
      GetLogger.Warning('OpenAPI 3.1 is only partially supported, the document is processed as OpenAPI 3.0');
      Exit(OpenApi30);
    end;
    raise Exception.CreateFmt('Cannot retrieve OpenApi version - unsupported OpenApi version "%s"', [Version]);
  end;

  raise Exception.Create('Cannot retrieve OpenApi version - Version property not found');
end;

procedure Run;
var
  GenOptions: TGeneratorOptions;
  Options: TBuilderOptions;
  Content: string;
  Root: TJSONObject;
begin
  WriteHeader;
  GenOptions := TGeneratorOptions.Create;
  try
    Options := TBuilderOptions.Create;
    try
      if ParseCommandLine(GenOptions, Options) then
      begin
        Content := LoadContent(GenOptions.InputDocument, Options);
        Root := ParseDocument(Content);
        try
          case GetOpenApiVersion(Root) of
            Swagger20: GenerateSourceV2(Root, Options, GenOptions);
            OpenApi30: GenerateSourceV3(Root, Options, GenOptions);
          else
            raise Exception.Create('Unsupported OpenAPI version');
          end;
        finally
          Root.Free;
        end;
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
