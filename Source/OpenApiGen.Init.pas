unit OpenApiGen.Init;

(* Creation d'un parametrage a partir d'un swagger (commande -init, assistant « Nouveau » de l'interface).

  Le parametrage propose est complet et valide : version, swagger (chemin relatif au fichier cree), options
  (nom du client, mode), une cible dont tous les endpoints importables sont listes un par un (donc modifiables
  par l'interface et par -complete) et un GUID aleatoire pour chaque interface de service. Rien n'est ecrit ici :
  le texte est rendu a l'appelant (OpenApiGen.Project ecrit le fichier). La generation d'essai qui decouvre les
  interfaces et les endpoints importables se fait en memoire, comme -complete (TServiceOptions.RecordNames). *)

interface

uses
  System.SysUtils,
  OpenApiGen.Logging,
  OpenApiGen.Options,
  OpenApiGen.Engine;

type
  TInitRequest = record
    /// <summary>Swagger a utiliser : chemin (relatif au dossier courant) ou URL, tel que saisi.</summary>
    Swagger: string;
    /// <summary>Parametrage a creer (seul son dossier sert ici : chemin relatif du swagger).</summary>
    SettingsFile: string;
    /// <summary>Vide : deduit du titre du swagger.</summary>
    ClientName: string;
    /// <summary>Vide : le nom du client.</summary>
    TargetName: string;
    /// <summary>Dossier de sortie, relatif au parametrage ; vide : "src".</summary>
    OutputDir: string;
    /// <summary>URL de l'API quand le swagger n'en donne pas (options.DocumentUrl) ; vide : celle du swagger.</summary>
    DocumentUrl: string;
    /// <summary>Faux : un service par tag si toutes les operations ont un tag, sinon un client unique.</summary>
    ModeGiven: Boolean;
    Mode: TServiceSolvingMode;
    Reader: IDocumentReader;
    Logger: ILogger;
  end;

  TInitBuild = record
    Success: Boolean;
    /// <summary>Contenu du parametrage (JSON indente, forme des fichiers de l'outil).</summary>
    Text: string;
    ClientName: string;
    TargetName: string;
    OutputDir: string;
    Mode: TServiceSolvingMode;
    /// <summary>Endpoints listes dans la cible, puis endpoints du swagger que le generateur ne sait pas importer.</summary>
    EndpointCount: Integer;
    SkippedCount: Integer;
    Tags: TArray<string>;
    Interfaces: TArray<string>;
    Messages: TArray<TLogMessage>;
  end;

/// <summary>Construit le parametrage en memoire. Les erreurs (swagger illisible, aucun endpoint importable...) ne
/// sont pas levees : elles sont dans Messages et Success est faux.</summary>
function BuildInitialSettings(const Request: TInitRequest): TInitBuild;

/// <summary>Nom de client deduit du titre d'un swagger : mots accoles en majuscule initiale, lettres et chiffres
/// ASCII seulement, "Api" si rien n'en reste.</summary>
function ClientNameFromTitle(const Title: string): string;

/// <summary>Le fichier est-il un document OpenAPI/Swagger (et non un parametrage) ? Faux s'il est illisible.</summary>
function IsOpenApiDocument(const FileName: string): Boolean;

implementation

uses
  System.Classes, System.IOUtils, System.JSON, System.TypInfo, System.Generics.Collections,
  OpenApiGen.Selection,
  OpenApiGen.Settings,
  OpenApiGen.SettingsEditor;

function IsUrl(const Source: string): Boolean;
begin
  Result := Source.StartsWith('http://', True) or Source.StartsWith('https://', True);
end;

function ClientNameFromTitle(const Title: string): string;
var
  Builder: TStringBuilder;
  C: Char;
  NewWord: Boolean;
begin
  Builder := TStringBuilder.Create;
  try
    NewWord := True;
    for C in Title do
      if CharInSet(C, ['A'..'Z', 'a'..'z', '0'..'9']) then
      begin
        if NewWord then
          Builder.Append(UpCase(C))
        else
          Builder.Append(C);
        NewWord := False;
      end
      else
        NewWord := True;
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
  if (Result = '') or CharInSet(Result[1], ['0'..'9']) then
    Result := 'Api' + Result;
end;

function IsOpenApiDocument(const FileName: string): Boolean;
var
  Value: TJSONValue;
begin
  Result := False;
  try
    Value := TJSONObject.ParseJSONValue(TFile.ReadAllText(FileName, TEncoding.UTF8).TrimLeft([#$FEFF]), True, True);
  except
    Exit;
  end;
  try
    Result := (Value is TJSONObject) and (TJSONObject(Value).GetValue('targets') = nil) and
      ((TJSONObject(Value).GetValue('openapi') <> nil) or (TJSONObject(Value).GetValue('swagger') <> nil));
  finally
    Value.Free;
  end;
end;

function RelativeSwagger(const Swagger, SettingsFile: string): string;
var
  Dir: string;
begin
  if IsUrl(Swagger) then
    Exit(Swagger);
  Dir := IncludeTrailingPathDelimiter(TPath.GetDirectoryName(TPath.GetFullPath(SettingsFile)));
  Result := ExtractRelativePath(Dir, TPath.GetFullPath(Swagger)).Replace('\', '/');
end;

function BuildInitialSettings(const Request: TInitRequest): TInitBuild;
var
  Collector: TCollectingLogger;
  Logger: ILogger;
  Reader: IDocumentReader;
  BaseUrl, Content, Title: string;
  Root, Info: TJSONObject;
  Value, InfoValue: TJSONValue;
  Endpoints: TArray<TEndpointInfo>;
  Endpoint: TEndpointInfo;
  Options: TBuilderOptions;
  GenRequest: TGenRequest;
  GenResult: TGenResult;
  Doc, Target, Opts, ServiceOpts, Guids, Entry: TJSONObject;
  Msg: TLogMessage;
  List, Targets: TJSONArray;
  TagList: TStringList;
  Source, Name: string;
  Listed: TList<string>;
  AllTagged: Boolean;
begin
  Result := Default(TInitBuild);
  Collector := TCollectingLogger.Create(Request.Logger);
  Logger := Collector;
  Reader := Request.Reader;
  if Reader = nil then
    Reader := TDefaultDocumentReader.Create;
  Root := nil;
  Options := nil;
  TagList := TStringList.Create;
  Listed := TList<string>.Create;
  try
    try
      if Request.Swagger = '' then
        raise EGeneratorError.Create('E-PARAM-ILLISIBLE', 'No swagger given', '', 'swagger');
      if IsUrl(Request.Swagger) then
        Source := Request.Swagger
      else
        Source := TPath.GetFullPath(Request.Swagger);
      try
        Content := Reader.Read(Source, BaseUrl);
      except
        on E: Exception do
          raise EGeneratorError.Create('E-SWAGGER-ILLISIBLE', Format('Cannot read the swagger "%s": %s', [Source, E.Message]));
      end;
      try
        Value := TJSONObject.ParseJSONValue(Content.TrimLeft([#$FEFF]), True, True);
      except
        on E: Exception do
          raise EGeneratorError.Create('E-SWAGGER-ILLISIBLE', Format('The swagger "%s" is not valid JSON: %s', [Source, E.Message]));
      end;
      if not (Value is TJSONObject) then
      begin
        Value.Free;
        raise EGeneratorError.Create('E-SWAGGER-ILLISIBLE', Format('The swagger "%s" is not a JSON object', [Source]));
      end;
      Root := TJSONObject(Value);
      if (Root.GetValue('openapi') = nil) and (Root.GetValue('swagger') = nil) then
        raise EGeneratorError.Create('E-SWAGGER-ILLISIBLE', Format('"%s" is not an OpenAPI or Swagger document (no "openapi" or "swagger" member)', [Source]));

      Title := '';
      InfoValue := Root.GetValue('info');
      if InfoValue is TJSONObject then
      begin
        Info := TJSONObject(InfoValue);
        if Info.GetValue('title') is TJSONString then
          Title := TJSONString(Info.GetValue('title')).Value;
      end;
      Endpoints := ListEndpoints(Root);

      Result.ClientName := Request.ClientName;
      if Result.ClientName = '' then
        Result.ClientName := ClientNameFromTitle(Title);
      Result.TargetName := Request.TargetName;
      if Result.TargetName = '' then
        Result.TargetName := Result.ClientName;
      Result.OutputDir := Request.OutputDir;
      if Result.OutputDir = '' then
        Result.OutputDir := 'src';

      if Request.ModeGiven then
        Result.Mode := Request.Mode
      else
      begin
        AllTagged := Length(Endpoints) > 0;
        for Endpoint in Endpoints do
          if Endpoint.Tag = '' then
            AllTagged := False;
        if AllTagged then
          Result.Mode := TServiceSolvingMode.MultipleClientsFromFirstTagAndOperationId
        else
          Result.Mode := TServiceSolvingMode.SingleClientFromOperationId;
      end;

      // Generation d'essai en memoire (mode historique, rien n'est ecrit) : elle designe les endpoints que le
      // generateur sait importer et les interfaces de service qu'il produira.
      Options := TBuilderOptions.Create;
      Options.ClientName := Result.ClientName;
      Options.ServiceOptions.SolvingMode := Result.Mode;
      Options.ServiceOptions.RecordNames := True;
      if Request.DocumentUrl <> '' then
        Options.DocumentUrl := Request.DocumentUrl;
      GenRequest := Default(TGenRequest);
      GenRequest.InputDocument := Source;
      GenRequest.Options := Options;
      GenRequest.Reader := Reader;
      GenRequest.Logger := Logger;
      GenResult := OpenApiGen.Engine.Run(GenRequest);
      if not GenResult.Success then
        Exit;

      for Endpoint in Endpoints do
        if Options.ServiceOptions.Recorded.ContainsKey(Endpoint.Key) then
        begin
          Listed.Add(Endpoint.Key);
          if (Endpoint.Tag <> '') and (TagList.IndexOf(Endpoint.Tag) < 0) then
            TagList.Add(Endpoint.Tag);
        end
        else
          begin
            Msg := MakeLogMessage(llWarning, Format('Endpoint %s cannot be imported, it is not listed', [Endpoint.Key]));
            Msg.Code := 'W-ENDPOINT-IGNORE';
            Msg.EndpointKey := Endpoint.Key;
            Logger.Log(Msg);
          end;
      if Listed.Count = 0 then
        raise EGeneratorError.Create('E-ENDPOINT-NON-GENERE', 'The document has no endpoint the generator can import');
      Result.EndpointCount := Listed.Count;
      Result.SkippedCount := Length(Endpoints) - Listed.Count;
      Result.Tags := TagList.ToStringArray;
      Result.Interfaces := Options.ServiceOptions.RecordedInterfaces.ToStringArray;

      Doc := TJSONObject.Create;
      try
        Doc.AddPair('version', TJSONNumber.Create(SettingsVersion));
        Doc.AddPair('swagger', RelativeSwagger(Request.Swagger, Request.SettingsFile));
        Opts := TJSONObject.Create;
        Opts.AddPair('ClientName', Result.ClientName);
        if Request.DocumentUrl <> '' then
          Opts.AddPair('DocumentUrl', Request.DocumentUrl);
        ServiceOpts := TJSONObject.Create;
        ServiceOpts.AddPair('SolvingMode', GetEnumName(TypeInfo(TServiceSolvingMode), Ord(Result.Mode)));
        Opts.AddPair('ServiceOptions', ServiceOpts);
        Doc.AddPair('options', Opts);
        Target := TJSONObject.Create;
        Target.AddPair('name', Result.TargetName);
        Target.AddPair('outputDir', Result.OutputDir);
        if Length(Result.Interfaces) > 0 then
        begin
          Guids := TJSONObject.Create;
          for Name in Result.Interfaces do
            Guids.AddPair(Name, GUIDToString(TGUID.NewGuid));
          Target.AddPair('interfaceGuids', Guids);
        end;
        List := TJSONArray.Create;
        for Name in Listed do
        begin
          Entry := TJSONObject.Create;
          Entry.AddPair('key', Name);
          List.AddElement(Entry);
        end;
        Target.AddPair('endpoints', List);
        Targets := TJSONArray.Create;
        Targets.AddElement(Target);
        Doc.AddPair('targets', Targets);
        Result.Text := FormatJson(Doc);
      finally
        Doc.Free;
      end;
      Result.Success := True;
    except
      on E: EGeneratorError do
      begin
        Msg := MakeLogMessage(llError, E.Message);
        Msg.Code := E.Code;
        Msg.EndpointKey := E.EndpointKey;
        Msg.JsonPath := E.JsonPath;
        Logger.Log(Msg);
      end;
      on E: Exception do
      begin
        Msg := MakeLogMessage(llError, E.ClassName + ': ' + E.Message);
        Msg.Code := 'E-GENERATION';
        Logger.Log(Msg);
      end;
    end;
  finally
    Listed.Free;
    TagList.Free;
    Options.Free;
    Root.Free;
  end;
  Result.Messages := Collector.ToArray;
end;

end.
