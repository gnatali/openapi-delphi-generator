unit OpenApiGen.Project;

{ Generation et verification d'un projet decrit par un fichier de parametrage (decisions D14, D36).

  Pour chaque cible : generation en memoire par le moteur, puis ecriture (sans reecrire un fichier identique)
  ou comparaison octet a octet (-check, rien n'est ecrit). Aucune sortie console : le resultat et le journal
  sont rendus a l'appelant (ligne de commande ou interface). Codes de sortie : 0 reussi ou identique,
  1 ecart (verification), 2 erreur. }

interface

uses
  System.SysUtils, System.JSON,
  OpenApiGen.Logging,
  OpenApiGen.Engine,
  OpenApiGen.Init;

type
  TProjectMode = (pmGenerate, pmCheck);

  TFileStatus = (
    fsIdentical,  // verification : octets identiques
    fsMissing,    // verification : fichier absent
    fsDiffers,    // verification : contenu different
    fsEolOnly,    // verification : seules les fins de ligne different
    fsWritten,    // generation : fichier ecrit (absent ou different)
    fsUnchanged   // generation : identique, non reecrit
  );

  TFileReport = record
    Target: string;
    FileName: string;
    /// <summary>Dossier du fichier (chemin resolu), pour l'ouvrir depuis l'interface.</summary>
    Dir: string;
    Status: TFileStatus;
  end;

  TProjectRequest = record
    SettingsFile: string;
    Mode: TProjectMode;
    /// <summary>Lecteur du swagger ; nil : lecteur par defaut.</summary>
    Reader: IDocumentReader;
    /// <summary>Recoit les messages au fil de l'eau (optionnel).</summary>
    Logger: ILogger;
  end;

  TProjectResult = record
    ExitCode: Integer;
    Files: TArray<TFileReport>;
    Messages: TArray<TLogMessage>;
  end;

function RunProject(const Request: TProjectRequest): TProjectResult;

type
  /// <summary>Amorcage des noms et du fragment (D29, M6c) : compare la cible au swagger edite.</summary>
  TBootstrapRequest = record
    SettingsFile: string;
    /// <summary>Cible a amorcer ; vide : l'unique cible du fichier.</summary>
    TargetName: string;
    /// <summary>Swagger edite a la main (OpenAPI 3.x).</summary>
    EditedFile: string;
    /// <summary>Ecrit dans le parametrage et le fragment (seulement les cles absentes) ; sinon, simple rapport.</summary>
    Apply: Boolean;
    Reader: IDocumentReader;
    Logger: ILogger;
  end;

  TBootstrapResult = record
    /// <summary>0 reussi, 2 erreur.</summary>
    ExitCode: Integer;
    /// <summary>Une ligne par ajout ("+"), par valeur existante differente conservee ("!") ou endpoint sans
    /// equivalent ("?"), puis le nombre de changements.</summary>
    Report: string;
    /// <summary>Nombre d'ajouts proposes (ou ecrits avec Apply).</summary>
    Changes: Integer;
    Messages: TArray<TLogMessage>;
  end;

function RunBootstrap(const Request: TBootstrapRequest): TBootstrapResult;

type
  /// <summary>Commande « completer » (D29, M11) : ecrit dans le parametrage les noms Delphi par defaut (service,
  /// methode, parametres) des endpoints de la cible auxquels il manque des cles, pour relecture. Les cles deja
  /// presentes ne sont jamais modifiees ; deux appels de suite : le second n'ecrit rien.</summary>
  TCompleteRequest = record
    SettingsFile: string;
    /// <summary>Cible a completer ; vide : l'unique cible du fichier.</summary>
    TargetName: string;
    /// <summary>Ecrit dans le parametrage ; sinon, simple rapport.</summary>
    Apply: Boolean;
    Reader: IDocumentReader;
    Logger: ILogger;
  end;

  TCompleteResult = record
    /// <summary>0 reussi, 2 erreur.</summary>
    ExitCode: Integer;
    /// <summary>Une ligne "+" par cle ajoutee (ou a ajouter), puis le nombre de changements.</summary>
    Report: string;
    Changes: Integer;
    Messages: TArray<TLogMessage>;
  end;

function RunComplete(const Request: TCompleteRequest): TCompleteResult;

type
  /// <summary>Noms Delphi finals d'un endpoint (imposes par le parametrage, sinon par defaut) : service, methode et
  /// parametres (nom du swagger -> nom Delphi, dans l'ordre de la methode ; le corps se nomme Body).</summary>
  TDefaultNames = record
    Key, Service, Method: string;
    ParamRest, ParamCode: TArray<string>;
  end;

  TDefaultNamesResult = record
    Success: Boolean;
    /// <summary>Un service par tag : le nom du service n'a de sens que dans ce mode.</summary>
    TagMode: Boolean;
    Names: TArray<TDefaultNames>;
    Messages: TArray<TLogMessage>;
  end;

/// <summary>Genere la cible Target (indice) du parametrage donne en texte, en memoire, et rend les noms finals de
/// ses endpoints (comme -complete, sans lire ni ecrire le fichier du parametrage). BaseDir resout les chemins.</summary>
function ComputeDefaultNames(const SettingsText, BaseDir: string; Target: Integer; Reader: IDocumentReader = nil): TDefaultNamesResult;

type
  TInitResult = record
    /// <summary>0 reussi, 2 erreur.</summary>
    ExitCode: Integer;
    /// <summary>Ce qui a ete cree : fichier, swagger, cible, mode, endpoints, interfaces.</summary>
    Report: string;
    Build: TInitBuild;
    Messages: TArray<TLogMessage>;
  end;

/// <summary>Cree le parametrage Request.SettingsFile depuis le swagger (OpenApiGen.Init). Refuse d'ecraser un
/// fichier existant.</summary>
function RunInit(const Request: TInitRequest): TInitResult;

function FileStatusText(Status: TFileStatus): string;

/// <summary>Document de fragment de reponses vide (enveloppe ecrite par l'amorcage) : openapi (OpenApiVersion, ou
/// "3.0.3" si vide), info, paths, components.schemas. L'appelant le libere.</summary>
function NewFragmentDocument(const OpenApiVersion: string = ''): TJSONObject;

/// <summary>Ecrit un fichier de fragment de reponses (editeur de l'interface) : UTF-8 sans BOM, CRLF, forme de
/// FormatJson ; le dossier est cree au besoin. Leve EGeneratorError (E-ECRITURE).</summary>
procedure SaveFragmentFile(const FileName: string; Doc: TJSONValue);

implementation

uses
  System.Classes, System.IOUtils, System.StrUtils, System.Generics.Collections,
  OpenApiGen.Options,
  OpenApiGen.Output,
  OpenApiGen.Responses,
  OpenApiGen.Bootstrap,
  OpenApiGen.SettingsEditor,
  OpenApiGen.Settings;

function FileStatusText(Status: TFileStatus): string;
begin
  case Status of
    fsIdentical: Result := 'identical';
    fsMissing: Result := 'missing';
    fsDiffers: Result := 'differs';
    fsEolOnly: Result := 'differs (line endings only)';
    fsWritten: Result := 'written';
  else
    Result := 'unchanged';
  end;
end;

function NewFragmentDocument(const OpenApiVersion: string): TJSONObject;
var
  Info, Components: TJSONObject;
begin
  Result := TJSONObject.Create;
  if OpenApiVersion <> '' then
    Result.AddPair('openapi', OpenApiVersion)
  else
    Result.AddPair('openapi', '3.0.3');
  Info := TJSONObject.Create;
  Info.AddPair('title', 'Response fragment');
  Info.AddPair('version', '1');
  Result.AddPair('info', Info);
  Result.AddPair('paths', TJSONObject.Create);
  Components := TJSONObject.Create;
  Components.AddPair('schemas', TJSONObject.Create);
  Result.AddPair('components', Components);
end;

procedure SaveFragmentFile(const FileName: string; Doc: TJSONValue);
var
  Dir: string;
begin
  try
    Dir := TPath.GetDirectoryName(TPath.GetFullPath(FileName));
    if (Dir <> '') and not TDirectory.Exists(Dir) then
      TDirectory.CreateDirectory(Dir);
    WriteJsonFile(FileName, Doc);
  except
    on E: EGeneratorError do
      raise;
    on E: Exception do
      raise EGeneratorError.Create('E-ECRITURE', Format('Cannot write the fragment "%s": %s', [FileName, E.Message]));
  end;
end;

function SameBytes(const A, B: TBytes): Boolean;
begin
  Result := (Length(A) = Length(B)) and ((Length(A) = 0) or CompareMem(@A[0], @B[0], Length(A)));
end;

// Octets sans les retours chariot : sert a reconnaitre un ecart limite aux fins de ligne
function WithoutCarriageReturns(const A: TBytes): TBytes;
var
  I, N: Integer;
begin
  SetLength(Result, Length(A));
  N := 0;
  for I := 0 to High(A) do
    if A[I] <> 13 then
    begin
      Result[N] := A[I];
      Inc(N);
    end;
  SetLength(Result, N);
end;

function Compare(const Existing: TBytes; Exists: Boolean; const Generated: TBytes): TFileStatus;
begin
  if not Exists then
    Exit(fsMissing);
  if SameBytes(Existing, Generated) then
    Exit(fsIdentical);
  if SameBytes(WithoutCarriageReturns(Existing), WithoutCarriageReturns(Generated)) then
    Exit(fsEolOnly);
  Result := fsDiffers;
end;

procedure LogError(Logger: ILogger; const Code, Text, Target: string);
var
  Msg: TLogMessage;
begin
  Msg := MakeLogMessage(llError, Text);
  Msg.Code := Code;
  Msg.Target := Target;
  Logger.Log(Msg);
end;

procedure LogErrorTyped(Logger: ILogger; E: EGeneratorError);
var
  Msg: TLogMessage;
begin
  Msg := MakeLogMessage(llError, E.Message);
  Msg.Code := E.Code;
  Msg.EndpointKey := E.EndpointKey;
  Msg.JsonPath := E.JsonPath;
  Logger.Log(Msg);
end;

// M6a : lit les fragments de reponses d'une cible (chemins relatifs au fichier de parametrage)
function ReadAdaptation(Settings: TSettings; Target: TTargetSettings): TAdaptation;
var
  I: Integer;
  FullName: string;
begin
  Result := Default(TAdaptation);
  SetLength(Result.Fragments, Length(Target.ResponseFragments));
  for I := 0 to High(Target.ResponseFragments) do
  begin
    FullName := Settings.ResolvePath(Target.ResponseFragments[I]);
    if not TFile.Exists(FullName) then
      raise EGeneratorError.Create('E-FRAGMENT-MANQUANT',
        Format('The response fragment "%s" of target "%s" does not exist', [FullName, Target.Name]), '',
        Format('responseFragments[%d]', [I]));
    Result.Fragments[I].Name := TPath.GetFileName(FullName);
    try
      Result.Fragments[I].Content := TFile.ReadAllText(FullName, TEncoding.UTF8);
    except
      on E: Exception do
        raise EGeneratorError.Create('E-PARAM-ILLISIBLE',
          Format('Cannot read the response fragment "%s": %s', [FullName, E.Message]), '',
          Format('responseFragments[%d]', [I]));
    end;
  end;
  Result.Responses := Target.Responses;
  Result.SchemaReplacements := Target.SchemaReplacements;
end;

function RunProject(const Request: TProjectRequest): TProjectResult;
var
  Collector: TCollectingLogger;
  Logger: ILogger;
  Settings: TSettings;
  Target: TTargetSettings;
  Options: TBuilderOptions;
  GenRequest: TGenRequest;
  GenResult: TGenResult;
  GeneratedFile: TGeneratedFile;
  Report: TList<TFileReport>;
  Item: TFileReport;
  OutputDir, FileDir, FullName: string;
  Existing: TBytes;
  Exists: Boolean;
  Written: TDictionary<string, string>;
  Owner: string;
  Diffs: Boolean;
  Failed: Boolean;
begin
  Result := Default(TProjectResult);
  Collector := TCollectingLogger.Create(Request.Logger);
  Logger := Collector;
  Report := TList<TFileReport>.Create;
  Written := TDictionary<string, string>.Create;
  Settings := nil;
  Diffs := False;
  Failed := False;
  try
    try
      Settings := LoadSettings(Request.SettingsFile);

      for Target in Settings.Targets do
      begin
        Options := Settings.BuildOptions(Target);
        try
          GenRequest := Default(TGenRequest);
          GenRequest.InputDocument := Settings.ResolvePath(Settings.SwaggerFile);
          GenRequest.Options := Options;
          GenRequest.Reader := Request.Reader;
          GenRequest.Logger := Logger;
          GenRequest.Selection.Enabled := True;
          GenRequest.Selection.All := Target.SelectAll;
          GenRequest.Selection.Keys := Target.Keys;
          GenRequest.Selection.TargetName := Target.Name;
          GenRequest.Adaptation := ReadAdaptation(Settings, Target);
          GenResult := OpenApiGen.Engine.Run(GenRequest);
        finally
          Options.Free;
        end;
        if not GenResult.Success then
        begin
          Failed := True;
          Continue;
        end;

        OutputDir := Settings.ResolvePath(Target.OutputDir);
        for GeneratedFile in GenResult.Files do
        begin
          // M10 : le mini projet de test a son propre dossier ; ses gabarits ne sont ni compares ni reecrits
          if GeneratedFile.Dir <> '' then
            FileDir := Settings.ResolvePath(GeneratedFile.Dir)
          else
            FileDir := OutputDir;
          FullName := TPath.Combine(FileDir, GeneratedFile.FileName);
          if GeneratedFile.CreateOnly and TFile.Exists(FullName) then
            Continue;
          if GeneratedFile.CreateOnly and (Request.Mode = pmCheck) then
            Continue;
          // D17 : deux cibles ne peuvent pas ecrire le meme fichier (elles peuvent partager des endpoints)
          if Written.TryGetValue(FullName.ToLower, Owner) then
          begin
            LogError(Logger, 'E-COLLISION', Format('Targets "%s" and "%s" write the same file %s', [Owner, Target.Name, FullName]), Target.Name);
            Failed := True;
            Continue;
          end;
          Written.Add(FullName.ToLower, Target.Name);

          Exists := TFile.Exists(FullName);
          Existing := nil;
          if Exists then
            Existing := TFile.ReadAllBytes(FullName);

          Item.Target := Target.Name;
          Item.FileName := GeneratedFile.FileName;
          Item.Dir := FileDir;
          Item.Status := Compare(Existing, Exists, GeneratedFile.Bytes);
          if Request.Mode = pmCheck then
          begin
            if Item.Status <> fsIdentical then
              Diffs := True;
          end
          else
          if Item.Status = fsIdentical then
            Item.Status := fsUnchanged
          else
          begin
            try
              TDirectory.CreateDirectory(FileDir);
              TFile.WriteAllBytes(FullName, GeneratedFile.Bytes);
              Item.Status := fsWritten;
            except
              on E: Exception do
              begin
                LogError(Logger, 'E-ECRITURE', Format('Cannot write %s: %s', [FullName, E.Message]), Target.Name);
                Failed := True;
                Continue;
              end;
            end;
          end;
          Report.Add(Item);
        end;
      end;
    except
      on E: EGeneratorError do
      begin
        Failed := True;
        LogErrorTyped(Logger, E);
      end;
      on E: Exception do
      begin
        Failed := True;
        LogError(Logger, 'E-ECRITURE', E.ClassName + ': ' + E.Message, '');
      end;
    end;
  finally
    Settings.Free;
    Result.Files := Report.ToArray;
    Report.Free;
    Written.Free;
  end;
  Result.Messages := Collector.ToArray;
  if Failed then
    Result.ExitCode := 2
  else
  if Diffs then
    Result.ExitCode := 1
  else
    Result.ExitCode := 0;
end;

{ Amorcage (M6c) }

function FindPair(const Pairs: TArray<TNamePair>; const Name: string; out Value: string): Boolean;
var
  Item: TNamePair;
begin
  for Item in Pairs do
    if Item.Name = Name then
    begin
      Value := Item.Value;
      Exit(True);
    end;
  Value := '';
  Result := False;
end;

function ReadJsonObject(Reader: IDocumentReader; const Source, What: string): TJSONObject;
var
  BaseUrl, Text: string;
  Value: TJSONValue;
begin
  try
    Text := Reader.Read(Source, BaseUrl);
  except
    on E: Exception do
      raise EGeneratorError.Create('E-SWAGGER-ILLISIBLE', Format('Cannot read the %s document "%s": %s', [What, Source, E.Message]));
  end;
  try
    Value := TJSONObject.ParseJSONValue(Text.TrimLeft([#$FEFF]), True, True);
  except
    on E: Exception do
      raise EGeneratorError.Create('E-SWAGGER-ILLISIBLE', Format('The %s document "%s" is not valid JSON: %s', [What, Source, E.Message]));
  end;
  if not (Value is TJSONObject) then
  begin
    Value.Free;
    raise EGeneratorError.Create('E-SWAGGER-ILLISIBLE', Format('The %s document "%s" is not a JSON object', [What, Source]));
  end;
  Result := TJSONObject(Value);
end;

// Cible visee par une commande d'edition (amorcage, completer) : celle de TargetName, ou l'unique cible ; les
// cibles qui selectionnent "all" sont refusees (aucun endpoint a nommer). Verb complete la phrase d'erreur.
function SelectTarget(Settings: TSettings; const TargetName, Verb: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to Settings.Targets.Count - 1 do
    if (TargetName = '') or (Settings.Targets[I].Name = TargetName) then
    begin
      if (TargetName = '') and (Settings.Targets.Count > 1) then
        raise EGeneratorError.Create('E-PARAM-ILLISIBLE', 'The settings file has several targets: name the target to ' + Verb);
      Result := I;
      Break;
    end;
  if Result < 0 then
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('The target "%s" does not exist', [TargetName]));
  if Settings.Targets[Result].SelectAll then
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE',
      Format('The target "%s" selects "all" endpoints: list the endpoints to %s them', [Settings.Targets[Result].Name, Verb]), '',
      Format('targets[%d].endpoints', [Result]));
end;

function RunBootstrap(const Request: TBootstrapRequest): TBootstrapResult;
var
  Collector: TCollectingLogger;
  Logger: ILogger;
  Reader: IDocumentReader;
  Editor: TSettingsEditor;
  Settings: TSettings;
  Target: TTargetSettings;
  Options: TBuilderOptions;
  Merged, Edited, FragmentDoc: TJSONObject;
  Proposal: TBootstrapProposal;
  Lines: TStringList;
  Index, I, K: Integer;
  Changes: Integer;
  FragmentName, FragmentPath, Existing, Wanted, Name: string;
  Msg: TLogMessage;
  Item: TNamePair;
  Entry: TBootstrapEndpoint;
  Names: TEndpointNameSettings;
  Adaptation: TResponseAdaptation;
  HasNames, HasResponse, FragmentChanged: Boolean;
  FragSchemas: TJSONObject;
  Components: TJSONValue;

  procedure Plus(const Text: string);
  begin
    Lines.Add('+ ' + Text);
    Inc(Changes);
  end;

  procedure Kept(const Text: string);
  begin
    Lines.Add('! ' + Text);
  end;

begin
  Result := Default(TBootstrapResult);
  Collector := TCollectingLogger.Create(Request.Logger);
  Logger := Collector;
  Reader := Request.Reader;
  if Reader = nil then
    Reader := TDefaultDocumentReader.Create;
  Lines := TStringList.Create;
  Editor := TSettingsEditor.Create;
  Settings := nil;
  Merged := nil;
  Edited := nil;
  Proposal := nil;
  Options := nil;
  Changes := 0;
  try
    try
      Settings := LoadSettings(Request.SettingsFile);
      Editor.LoadFromFile(Request.SettingsFile);

      Index := SelectTarget(Settings, Request.TargetName, 'bootstrap');
      Target := Settings.Targets[Index];

      Merged := ReadJsonObject(Reader, Settings.ResolvePath(Settings.SwaggerFile), 'merged');
      Edited := ReadJsonObject(Reader, TPath.GetFullPath(Request.EditedFile), 'edited');
      Options := Settings.BuildOptions(Target);
      Proposal := ComputeBootstrap(Merged, Edited, Options, Target.Keys);

      // names.schema
      for Item in Proposal.Schemas do
        if FindPair(Target.NamesSchema, Item.Name, Existing) then
        begin
          if Existing <> Item.Value then
            Kept(Format('names.schema.%s is "%s", the edited document gives "%s"', [Item.Name, Existing, Item.Value]));
        end
        else
        begin
          Plus(Format('names.schema.%s = %s', [Item.Name, Item.Value]));
          if Request.Apply then
            Editor.SetNameIfAbsent(Index, 'schema', Item.Name, Item.Value);
        end;

      // noms et reponses par endpoint
      for Entry in Proposal.Endpoints do
      begin
        Names := Default(TEndpointNameSettings);
        HasNames := False;
        for K := 0 to High(Target.EndpointNames) do
          if Target.EndpointNames[K].Key = Entry.Key then
          begin
            Names := Target.EndpointNames[K];
            HasNames := True;
          end;
        if Entry.Service <> '' then
          if HasNames and (Names.Service <> '') then
          begin
            if Names.Service <> Entry.Service then
              Kept(Format('%s: service is "%s", the edited document gives "%s"', [Entry.Key, Names.Service, Entry.Service]));
          end
          else
          begin
            Plus(Format('%s: service = %s', [Entry.Key, Entry.Service]));
            if Request.Apply then
              Editor.SetEndpointValueIfAbsent(Index, Entry.Key, ['service'], Entry.Service);
          end;
        if Entry.Method <> '' then
          if HasNames and (Names.Method <> '') then
          begin
            if Names.Method <> Entry.Method then
              Kept(Format('%s: method is "%s", the edited document gives "%s"', [Entry.Key, Names.Method, Entry.Method]));
          end
          else
          begin
            Plus(Format('%s: method = %s', [Entry.Key, Entry.Method]));
            if Request.Apply then
              Editor.SetEndpointValueIfAbsent(Index, Entry.Key, ['method'], Entry.Method);
          end;
        for Item in Entry.Params do
          if HasNames and FindPair(Names.Params, Item.Name, Existing) then
          begin
            if Existing <> Item.Value then
              Kept(Format('%s: params.%s is "%s", the edited document gives "%s"', [Entry.Key, Item.Name, Existing, Item.Value]));
          end
          else
          begin
            Plus(Format('%s: params.%s = %s', [Entry.Key, Item.Name, Item.Value]));
            if Request.Apply then
              Editor.SetEndpointValueIfAbsent(Index, Entry.Key, ['params', Item.Name], Item.Value);
          end;
        if Entry.ResponseSchema <> '' then
        begin
          HasResponse := False;
          for Adaptation in Target.Responses do
            if Adaptation.Key = Entry.Key then
            begin
              HasResponse := True;
              if Adaptation.Schema <> Entry.ResponseSchema then
                Kept(Format('%s: response.schema is "%s", the edited document gives "%s"', [Entry.Key, Adaptation.Schema, Entry.ResponseSchema]));
            end;
          if not HasResponse then
          begin
            Plus(Format('%s: response = %s (replace)', [Entry.Key, Entry.ResponseSchema]));
            if Request.Apply then
            begin
              Editor.SetEndpointValueIfAbsent(Index, Entry.Key, ['response', 'schema'], Entry.ResponseSchema);
              Editor.SetEndpointValueIfAbsent(Index, Entry.Key, ['response', 'mode'], 'replace');
            end;
          end;
        end;
      end;

      // schemaReplacements
      for Name in Proposal.SchemaReplacements do
      begin
        Wanted := '';
        for Existing in Target.SchemaReplacements do
          if Existing = Name then
            Wanted := Name;
        if Wanted = '' then
        begin
          Plus('schemaReplacements += ' + Name);
          if Request.Apply then
            Editor.AddToListIfAbsent(Index, 'schemaReplacements', Name);
        end;
      end;

      // fragment : fichier de la cible, ou "<cible>-responses.json" a creer
      if Proposal.Fragment.Count > 0 then
      begin
        if Length(Target.ResponseFragments) > 0 then
          FragmentName := Target.ResponseFragments[0]
        else
          FragmentName := Target.Name + '-responses.json';
        FragmentPath := Settings.ResolvePath(FragmentName);
        FragmentDoc := nil;
        try
          if TFile.Exists(FragmentPath) then
            FragmentDoc := ReadJsonObject(Reader, FragmentPath, 'fragment')
          else if Edited.GetValue('openapi') is TJSONString then
            FragmentDoc := NewFragmentDocument(TJSONString(Edited.GetValue('openapi')).Value)
          else
            FragmentDoc := NewFragmentDocument;
          Components := FragmentDoc.GetValue('components');
          if not (Components is TJSONObject) then
          begin
            Components := TJSONObject.Create;
            FragmentDoc.AddPair('components', Components);
          end;
          if not (TJSONObject(Components).GetValue('schemas') is TJSONObject) then
            TJSONObject(Components).AddPair('schemas', TJSONObject.Create);
          FragSchemas := TJSONObject(TJSONObject(Components).GetValue('schemas'));

          FragmentChanged := False;
          for I := 0 to Proposal.Fragment.Count - 1 do
          begin
            Name := Proposal.Fragment.Pairs[I].JsonString.Value;
            if FragSchemas.GetValue(Name) <> nil then
            begin
              if FragSchemas.GetValue(Name).ToJSON <> Proposal.Fragment.Pairs[I].JsonValue.ToJSON then
                raise EGeneratorError.Create('E-BOOTSTRAP-AMBIGU',
                  Format('The schema "%s" is already in the fragment "%s" with another content: it is not modified', [Name, FragmentName]),
                  '', 'components.schemas.' + Name);
            end
            else
            begin
              Plus(Format('%s: schema %s', [FragmentName, Name]));
              FragSchemas.AddPair(Name, TJSONValue(Proposal.Fragment.Pairs[I].JsonValue.Clone));
              FragmentChanged := True;
            end;
          end;
          if Length(Target.ResponseFragments) = 0 then
          begin
            Plus('responseFragments += ' + FragmentName);
            if Request.Apply then
              Editor.AddToListIfAbsent(Index, 'responseFragments', FragmentName);
          end;
          if Request.Apply and FragmentChanged then
            WriteJsonFile(FragmentPath, FragmentDoc);
        finally
          FragmentDoc.Free;
        end;
      end;

      for Name in Proposal.Unmatched do
        Lines.Add('? ' + Name + ': no endpoint with this logical key in the edited document');

      if Request.Apply and (Changes > 0) then
      begin
        // le parametrage doit rester valide avant d'etre enregistre
        if not Editor.Validate(TPath.GetDirectoryName(TPath.GetFullPath(Request.SettingsFile)), Msg) then
          raise EGeneratorError.Create(Msg.Code, 'The bootstrapped settings would be invalid: ' + Msg.Text, Msg.EndpointKey, Msg.JsonPath);
        Editor.SaveToFile(Request.SettingsFile);
      end;
      if Request.Apply then
        Lines.Add(Format('%d change(s) written', [Changes]))
      else
        Lines.Add(Format('%d change(s) to apply (use -apply)', [Changes]));
      Result.Changes := Changes;
      Result.ExitCode := 0;
    except
      on E: EGeneratorError do
      begin
        Result.ExitCode := 2;
        LogErrorTyped(Logger, E);
      end;
      on E: Exception do
      begin
        Result.ExitCode := 2;
        LogError(Logger, 'E-GENERATION', E.ClassName + ': ' + E.Message, '');
      end;
    end;
  finally
    Proposal.Free;
    Options.Free;
    Edited.Free;
    Merged.Free;
    Settings.Free;
    Editor.Free;
  end;
  Result.Report := Lines.Text;
  Lines.Free;
  Result.Messages := Collector.ToArray;
end;

{ Completer (M11) }

type
  /// <summary>La generation a echoue : ses messages sont deja dans le journal.</summary>
  ECompleteFailed = class(Exception)
  end;

function RunComplete(const Request: TCompleteRequest): TCompleteResult;
var
  Collector: TCollectingLogger;
  Logger: ILogger;
  Editor: TSettingsEditor;
  Settings: TSettings;
  Target: TTargetSettings;
  Options: TBuilderOptions;
  GenRequest: TGenRequest;
  GenResult: TGenResult;
  Recorded: TRecordedEndpoint;
  Lines: TStringList;
  Index, K, P: Integer;
  Changes: Integer;
  Key, Existing: string;
  Names: TEndpointNameSettings;
  HasNames: Boolean;
  Msg: TLogMessage;

  procedure Plus(const Text: string);
  begin
    Lines.Add('+ ' + Text);
    Inc(Changes);
  end;

begin
  Result := Default(TCompleteResult);
  Collector := TCollectingLogger.Create(Request.Logger);
  Logger := Collector;
  Lines := TStringList.Create;
  Editor := TSettingsEditor.Create;
  Settings := nil;
  Options := nil;
  Changes := 0;
  try
    try
      Settings := LoadSettings(Request.SettingsFile);
      Editor.LoadFromFile(Request.SettingsFile);
      Index := SelectTarget(Settings, Request.TargetName, 'complete');
      Target := Settings.Targets[Index];

      // La generation complete de la cible (rien n'est ecrit) consigne les noms finals de chaque endpoint
      Options := Settings.BuildOptions(Target);
      Options.ServiceOptions.RecordNames := True;
      GenRequest := Default(TGenRequest);
      GenRequest.InputDocument := Settings.ResolvePath(Settings.SwaggerFile);
      GenRequest.Options := Options;
      GenRequest.Reader := Request.Reader;
      GenRequest.Logger := Logger;
      GenRequest.Selection.Enabled := True;
      GenRequest.Selection.All := Target.SelectAll;
      GenRequest.Selection.Keys := Target.Keys;
      GenRequest.Selection.TargetName := Target.Name;
      GenRequest.Adaptation := ReadAdaptation(Settings, Target);
      GenResult := OpenApiGen.Engine.Run(GenRequest);
      if not GenResult.Success then
        raise ECompleteFailed.Create('Generation failed'); // les messages sont deja dans le journal

      for Key in Target.Keys do
      begin
        if not Options.ServiceOptions.Recorded.TryGetValue(Key, Recorded) then
        begin
          Lines.Add('? ' + Key + ': no generated method for this endpoint');
          Continue;
        end;
        Names := Default(TEndpointNameSettings);
        HasNames := False;
        for K := 0 to High(Target.EndpointNames) do
          if Target.EndpointNames[K].Key = Key then
          begin
            Names := Target.EndpointNames[K];
            HasNames := True;
          end;

        // le service ne se nomme que dans les modes a tags
        if (Options.ServiceOptions.SolvingMode = TServiceSolvingMode.MultipleClientsFromFirstTagAndOperationId) and
          (Recorded.Service <> '') and not (HasNames and (Names.Service <> '')) then
        begin
          Plus(Format('%s: service = %s', [Key, Recorded.Service]));
          if Request.Apply then
            Editor.SetEndpointValueIfAbsent(Index, Key, ['service'], Recorded.Service);
        end;
        if (Recorded.Method <> '') and not (HasNames and (Names.Method <> '')) then
        begin
          Plus(Format('%s: method = %s', [Key, Recorded.Method]));
          if Request.Apply then
            Editor.SetEndpointValueIfAbsent(Index, Key, ['method'], Recorded.Method);
        end;
        for P := 0 to Recorded.ParamRest.Count - 1 do
        begin
          if HasNames and FindPair(Names.Params, Recorded.ParamRest[P], Existing) then
            Continue;
          Plus(Format('%s: params.%s = %s', [Key, Recorded.ParamRest[P], Recorded.ParamCode[P]]));
          if Request.Apply then
            Editor.SetEndpointValueIfAbsent(Index, Key, ['params', Recorded.ParamRest[P]], Recorded.ParamCode[P]);
        end;
      end;

      if Request.Apply and (Changes > 0) then
      begin
        // le parametrage doit rester valide avant d'etre enregistre
        if not Editor.Validate(TPath.GetDirectoryName(TPath.GetFullPath(Request.SettingsFile)), Msg) then
          raise EGeneratorError.Create(Msg.Code, 'The completed settings would be invalid: ' + Msg.Text, Msg.EndpointKey, Msg.JsonPath);
        Editor.SaveToFile(Request.SettingsFile);
      end;
      if Request.Apply then
        Lines.Add(Format('%d change(s) written', [Changes]))
      else
        Lines.Add(Format('%d change(s) to apply (use -apply)', [Changes]));
      Result.Changes := Changes;
      Result.ExitCode := 0;
    except
      on E: ECompleteFailed do
        Result.ExitCode := 2;
      on E: EGeneratorError do
      begin
        Result.ExitCode := 2;
        LogErrorTyped(Logger, E);
      end;
      on E: Exception do
      begin
        Result.ExitCode := 2;
        LogError(Logger, 'E-GENERATION', E.ClassName + ': ' + E.Message, '');
      end;
    end;
  finally
    Options.Free;
    Settings.Free;
    Editor.Free;
  end;
  Result.Report := Lines.Text;
  Lines.Free;
  Result.Messages := Collector.ToArray;
end;

{ Noms finals d'une cible (interface) }

function ComputeDefaultNames(const SettingsText, BaseDir: string; Target: Integer; Reader: IDocumentReader): TDefaultNamesResult;
var
  Collector: TCollectingLogger;
  Logger: ILogger;
  Settings: TSettings;
  TargetSettings: TTargetSettings;
  Options: TBuilderOptions;
  GenRequest: TGenRequest;
  GenResult: TGenResult;
  Recorded: TRecordedEndpoint;
  Item: TDefaultNames;
  List: TList<TDefaultNames>;
  Key: string;
  Keys: TArray<string>;
  Msg: TLogMessage;
begin
  Result := Default(TDefaultNamesResult);
  Collector := TCollectingLogger.Create(nil);
  Logger := Collector;
  List := TList<TDefaultNames>.Create;
  Settings := nil;
  Options := nil;
  try
    try
      Settings := ParseSettings(SettingsText, BaseDir);
      if (Target < 0) or (Target >= Settings.Targets.Count) then
        raise EGeneratorError.Create('E-PARAM-ILLISIBLE', 'No such target', '', 'targets');
      TargetSettings := Settings.Targets[Target];
      Options := Settings.BuildOptions(TargetSettings);
      Options.ServiceOptions.RecordNames := True;
      GenRequest := Default(TGenRequest);
      GenRequest.InputDocument := Settings.ResolvePath(Settings.SwaggerFile);
      GenRequest.Options := Options;
      GenRequest.Reader := Reader;
      GenRequest.Logger := Logger;
      GenRequest.Selection.Enabled := True;
      GenRequest.Selection.All := TargetSettings.SelectAll;
      GenRequest.Selection.Keys := TargetSettings.Keys;
      GenRequest.Selection.TargetName := TargetSettings.Name;
      GenRequest.Adaptation := ReadAdaptation(Settings, TargetSettings);
      GenResult := OpenApiGen.Engine.Run(GenRequest);
      if GenResult.Success then
      begin
        Result.TagMode := Options.ServiceOptions.SolvingMode = TServiceSolvingMode.MultipleClientsFromFirstTagAndOperationId;
        if TargetSettings.SelectAll then
          Keys := Options.ServiceOptions.Recorded.Keys.ToArray
        else
          Keys := TargetSettings.Keys;
        for Key in Keys do
          if Options.ServiceOptions.Recorded.TryGetValue(Key, Recorded) then
          begin
            Item := Default(TDefaultNames);
            Item.Key := Key;
            Item.Service := Recorded.Service;
            Item.Method := Recorded.Method;
            Item.ParamRest := Recorded.ParamRest.ToArray;
            Item.ParamCode := Recorded.ParamCode.ToArray;
            List.Add(Item);
          end;
        Result.Success := True;
      end;
    except
      on E: EGeneratorError do
        LogErrorTyped(Logger, E);
      on E: Exception do
        LogError(Logger, 'E-GENERATION', E.ClassName + ': ' + E.Message, '');
    end;
  finally
    Options.Free;
    Settings.Free;
  end;
  Result.Names := List.ToArray;
  List.Free;
  Result.Messages := Collector.ToArray;
end;

{ Init (creation d'un parametrage depuis un swagger) }

function RunInit(const Request: TInitRequest): TInitResult;
var
  Collector: TCollectingLogger;
  Logger: ILogger;
  Editor: TSettingsEditor;
  Lines: TStringList;
  Build: TInitBuild;
  Inner: TInitRequest;
  Msg: TLogMessage;
begin
  Result := Default(TInitResult);
  Collector := TCollectingLogger.Create(Request.Logger);
  Logger := Collector;
  Build := Default(TInitBuild);
  Editor := TSettingsEditor.Create;
  Lines := TStringList.Create;
  try
    try
      if Request.SettingsFile = '' then
        raise EGeneratorError.Create('E-PARAM-ILLISIBLE', 'No settings file name given', '', 'settings');
      if TFile.Exists(Request.SettingsFile) then
        raise EGeneratorError.Create('E-ECRITURE',
          Format('The settings file "%s" already exists: it is not overwritten', [Request.SettingsFile]));
      Inner := Request;
      Inner.Logger := Logger;
      Build := BuildInitialSettings(Inner);
      Result.Build := Build;
      if not Build.Success then
        raise ECompleteFailed.Create('Init failed'); // les messages sont deja dans le journal
      // Le parametrage cree doit etre valide avant d'etre ecrit
      Editor.LoadFromText(Build.Text);
      if not Editor.Validate(TPath.GetDirectoryName(TPath.GetFullPath(Request.SettingsFile)), Msg) then
        raise EGeneratorError.Create(Msg.Code, 'The created settings would be invalid: ' + Msg.Text, Msg.EndpointKey, Msg.JsonPath);
      TDirectory.CreateDirectory(TPath.GetDirectoryName(TPath.GetFullPath(Request.SettingsFile)));
      Editor.SaveToFile(Request.SettingsFile);
      Lines.Add('created ' + Request.SettingsFile);
      Lines.Add(Format('target %s: client %s, %s', [Build.TargetName, Build.ClientName,
        IfThen(Build.Mode = TServiceSolvingMode.MultipleClientsFromFirstTagAndOperationId, 'one service per tag', 'single client')]));
      Lines.Add(Format('%d endpoint(s) listed, %d skipped, %d interface GUID(s) generated', [Build.EndpointCount,
        Build.SkippedCount, Length(Build.Interfaces)]));
      Result.ExitCode := 0;
    except
      on E: ECompleteFailed do
        Result.ExitCode := 2;
      on E: EGeneratorError do
      begin
        Result.ExitCode := 2;
        LogErrorTyped(Logger, E);
      end;
      on E: Exception do
      begin
        Result.ExitCode := 2;
        LogError(Logger, 'E-ECRITURE', E.ClassName + ': ' + E.Message, '');
      end;
    end;
  finally
    Result.Report := Lines.Text;
    Lines.Free;
    Editor.Free;
    Result.Messages := Collector.ToArray;
  end;
end;

end.
