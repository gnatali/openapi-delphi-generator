unit OpenApiGen.Project;

{ Generation et verification d'un projet decrit par un fichier de parametrage (decisions D14, D36).

  Pour chaque cible : generation en memoire par le moteur, puis ecriture (sans reecrire un fichier identique)
  ou comparaison octet a octet (-check, rien n'est ecrit). Aucune sortie console : le resultat et le journal
  sont rendus a l'appelant (ligne de commande ou interface). Codes de sortie : 0 reussi ou identique,
  1 ecart (verification), 2 erreur. }

interface

uses
  System.SysUtils,
  OpenApiGen.Logging,
  OpenApiGen.Engine;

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

function FileStatusText(Status: TFileStatus): string;

implementation

uses
  System.Classes, System.IOUtils, System.Generics.Collections,
  OpenApiGen.Options,
  OpenApiGen.Output,
  OpenApiGen.Responses,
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
  OutputDir, FullName: string;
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
          FullName := TPath.Combine(OutputDir, GeneratedFile.FileName);
          // D17 : deux cibles ne peuvent pas ecrire le meme fichier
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
              TDirectory.CreateDirectory(OutputDir);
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

end.
