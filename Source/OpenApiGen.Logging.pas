unit OpenApiGen.Logging;

{ Journalisation minimale du generateur (remplace Bcl.Logging de TMS BIZ). }

interface

type
  ILogger = interface
    ['{3C1F5E0A-7B64-4A57-9E0B-5B6D7A4C2F11}']
    procedure Warning(const Msg: string);
  end;

  /// <summary>Logger ecrivant les avertissements sur la sortie standard.</summary>
  TConsoleLogger = class(TInterfacedObject, ILogger)
  public
    procedure Warning(const Msg: string);
  end;

/// <summary>Retourne le logger du generateur (console).</summary>
function GetLogger: ILogger;

implementation

var
  GLogger: ILogger;

function GetLogger: ILogger;
begin
  if GLogger = nil then
    GLogger := TConsoleLogger.Create;
  Result := GLogger;
end;

{ TConsoleLogger }

procedure TConsoleLogger.Warning(const Msg: string);
begin
  Writeln('Warning: ', Msg);
end;

end.
