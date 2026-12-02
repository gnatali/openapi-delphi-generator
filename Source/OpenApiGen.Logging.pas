unit OpenApiGen.Logging;

{ Journalisation du generateur (remplace Bcl.Logging de TMS BIZ).
  Aucune entree/sortie console ici hors de TConsoleLogger : le moteur injecte son propre journal. }

interface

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

  /// <summary>Logger ecrivant sur la sortie standard (ligne de commande uniquement).</summary>
  TConsoleLogger = class(TLogger)
  public
    procedure Log(const Msg: TLogMessage); override;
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
begin
  case Msg.Level of
    llWarning: Writeln('Warning: ', Msg.Text);
  else
    // Erreurs et informations : texte brut (une erreur reprend le format "Classe: message")
    Writeln(Msg.Text);
  end;
end;

end.
