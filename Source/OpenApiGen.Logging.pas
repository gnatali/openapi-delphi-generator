unit OpenApiGen.Logging;

{ Journalisation du generateur (remplace Bcl.Logging de TMS BIZ).
  Aucune entree/sortie console ici hors de TConsoleLogger : le moteur injecte son propre journal. }

interface

uses
  System.SysUtils, System.StrUtils, System.Generics.Collections;

type
  TLogLevel = (llError, llWarning, llInfo);

  /// <summary>Message du generateur. Code, Target, EndpointKey et JsonPath sont vides tant que
  /// l'emetteur ne les renseigne pas (ils servent aux controles de reglages, jalon M3).</summary>
  TLogMessage = record
    Level: TLogLevel;
    Code: string;
    Text: string;
    Target: string;
    EndpointKey: string;
    JsonPath: string;
  end;

  /// <summary>Erreur du generateur portant son code du catalogue (E-xxx) et son contexte.
  /// Le moteur la convertit en message ; sans code, l'exception est une erreur generique.</summary>
  EGeneratorError = class(Exception)
  public
    Code: string;
    EndpointKey: string;
    JsonPath: string;
    constructor Create(const ACode, Msg: string; const AEndpointKey: string = ''; const AJsonPath: string = '');
  end;

  ILogger = interface
    ['{3C1F5E0A-7B64-4A57-9E0B-5B6D7A4C2F11}']
    procedure Log(const Msg: TLogMessage);
    procedure Error(const Msg: string);
    procedure Info(const Msg: string);
    procedure Warning(const Msg: string);
  end;

  /// <summary>Base des loggers : les methodes Error/Info/Warning appellent Log.</summary>
  TLogger = class(TInterfacedObject, ILogger)
  public
    procedure Log(const Msg: TLogMessage); virtual; abstract;
    procedure Error(const Msg: string);
    procedure Info(const Msg: string);
    procedure Warning(const Msg: string);
  end;

  /// <summary>Logger ecrivant sur la console (ligne de commande uniquement). Mode historique : avertissements
  /// "Warning: texte" sur la sortie standard. Mode parametrage (StructuredOutput) : "niveau CODE: texte [contexte]"
  /// sur la sortie d'erreur pour les erreurs et avertissements, sur la sortie standard pour les informations.</summary>
  TConsoleLogger = class(TLogger)
  strict private
    FStructuredOutput: Boolean;
  public
    procedure Log(const Msg: TLogMessage); override;
    property StructuredOutput: Boolean read FStructuredOutput write FStructuredOutput;
  end;

  /// <summary>Collecte les messages (pour le resultat du moteur) et les relaie a un logger optionnel.
  /// DefaultTarget renseigne la cible des messages qui n'en ont pas.</summary>
  TCollectingLogger = class(TLogger)
  strict private
    FMessages: TList<TLogMessage>;
    FForward: ILogger;
    FDefaultTarget: string;
  public
    constructor Create(const Forward: ILogger; const DefaultTarget: string = '');
    destructor Destroy; override;
    procedure Log(const Msg: TLogMessage); override;
    function ToArray: TArray<TLogMessage>;
    function HasErrors: Boolean;
  end;

/// <summary>Retourne le logger courant (console par defaut).</summary>
function GetLogger: ILogger;

/// <summary>Remplace le logger courant (nil : retour a la console) et retourne l'ancien, a restaurer.</summary>
function SetLogger(const Logger: ILogger): ILogger;

function MakeLogMessage(Level: TLogLevel; const Text: string): TLogMessage;

implementation

var
  GLogger: ILogger;

function GetLogger: ILogger;
begin
  if GLogger = nil then
    GLogger := TConsoleLogger.Create;
  Result := GLogger;
end;

function SetLogger(const Logger: ILogger): ILogger;
begin
  Result := GLogger;
  GLogger := Logger;
end;

function MakeLogMessage(Level: TLogLevel; const Text: string): TLogMessage;
begin
  Result := Default(TLogMessage);
  Result.Level := Level;
  Result.Text := Text;
end;

{ TLogger }

procedure TLogger.Error(const Msg: string);
begin
  Log(MakeLogMessage(llError, Msg));
end;

procedure TLogger.Info(const Msg: string);
begin
  Log(MakeLogMessage(llInfo, Msg));
end;

procedure TLogger.Warning(const Msg: string);
begin
  Log(MakeLogMessage(llWarning, Msg));
end;

{ TConsoleLogger }

procedure TConsoleLogger.Log(const Msg: TLogMessage);
var
  Line, Context: string;
begin
  if not FStructuredOutput then
  begin
    case Msg.Level of
      llWarning: Writeln('Warning: ', Msg.Text);
    else
      // Erreurs et informations : texte brut (une erreur reprend le format "Classe: message")
      Writeln(Msg.Text);
    end;
    Exit;
  end;

  case Msg.Level of
    llError: Line := 'error';
    llWarning: Line := 'warning';
  else
    Line := 'info';
  end;
  if Msg.Code <> '' then
    Line := Line + ' ' + Msg.Code;
  Line := Line + ': ' + Msg.Text;
  Context := '';
  if Msg.Target <> '' then
    Context := 'target ' + Msg.Target;
  if Msg.EndpointKey <> '' then
    Context := Context + IfThen(Context <> '', ', ', '') + 'endpoint ' + Msg.EndpointKey;
  if Msg.JsonPath <> '' then
    Context := Context + IfThen(Context <> '', ', ', '') + 'path ' + Msg.JsonPath;
  if Context <> '' then
    Line := Line + ' [' + Context + ']';
  if Msg.Level = llInfo then
    Writeln(Line)
  else
    Writeln(ErrOutput, Line);
end;

{ TCollectingLogger }

constructor TCollectingLogger.Create(const Forward: ILogger; const DefaultTarget: string);
begin
  inherited Create;
  FMessages := TList<TLogMessage>.Create;
  FForward := Forward;
  FDefaultTarget := DefaultTarget;
end;

destructor TCollectingLogger.Destroy;
begin
  FMessages.Free;
  inherited;
end;

procedure TCollectingLogger.Log(const Msg: TLogMessage);
var
  Copy: TLogMessage;
begin
  Copy := Msg;
  if Copy.Target = '' then
    Copy.Target := FDefaultTarget;
  FMessages.Add(Copy);
  if FForward <> nil then
    FForward.Log(Copy);
end;

function TCollectingLogger.ToArray: TArray<TLogMessage>;
begin
  Result := FMessages.ToArray;
end;

function TCollectingLogger.HasErrors: Boolean;
var
  Msg: TLogMessage;
begin
  for Msg in FMessages do
    if Msg.Level = llError then
      Exit(True);
  Result := False;
end;

{ EGeneratorError }

constructor EGeneratorError.Create(const ACode, Msg, AEndpointKey, AJsonPath: string);
begin
  inherited Create(Msg);
  Code := ACode;
  EndpointKey := AEndpointKey;
  JsonPath := AJsonPath;
end;

end.
