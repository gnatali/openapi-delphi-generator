unit TestSupport;

{ Outils communs des tests du moteur : verification, lecteur en memoire, aides sur les resultats. }

interface

uses
  System.SysUtils, System.Classes,
  OpenApiGen.Logging,
  OpenApiGen.Output,
  OpenApiGen.Engine;

type
  /// <summary>Lecteur en memoire : le moteur ne touche pas au disque pour le document.</summary>
  TMemoryReader = class(TInterfacedObject, IDocumentReader)
  private
    FContent: string;
  public
    constructor Create(const Content: string);
    function Read(const Source: string; out BaseUrl: string): string;
  end;

var
  Failures: Integer = 0;

procedure Check(Condition: Boolean; const What: string);

/// <summary>Remplace les apostrophes par des guillemets : ecrire du JSON dans une chaine Delphi.</summary>
function J(const Text: string): string;

function HasCode(const Messages: TArray<TLogMessage>; const Code: string): Boolean;
function FindMessage(const Messages: TArray<TLogMessage>; const Code: string): TLogMessage;

/// <summary>Contenu texte (UTF-8) d'un fichier genere.</summary>
function FileText(const Files: TArray<TGeneratedFile>; const FileName: string): string;

implementation

constructor TMemoryReader.Create(const Content: string);
begin
  inherited Create;
  FContent := Content;
end;

function TMemoryReader.Read(const Source: string; out BaseUrl: string): string;
begin
  BaseUrl := '';
  Result := FContent;
end;

procedure Check(Condition: Boolean; const What: string);
begin
  if Condition then
    Writeln('[OK]    ', What)
  else
  begin
    Writeln('[ECHEC] ', What);
    Inc(Failures);
  end;
end;

function J(const Text: string): string;
begin
  Result := Text.Replace('''', '"');
end;

function HasCode(const Messages: TArray<TLogMessage>; const Code: string): Boolean;
var
  Msg: TLogMessage;
begin
  for Msg in Messages do
    if Msg.Code = Code then
      Exit(True);
  Result := False;
end;

function FindMessage(const Messages: TArray<TLogMessage>; const Code: string): TLogMessage;
var
  Msg: TLogMessage;
begin
  for Msg in Messages do
    if Msg.Code = Code then
      Exit(Msg);
  Result := Default(TLogMessage);
end;

function FileText(const Files: TArray<TGeneratedFile>; const FileName: string): string;
var
  F: TGeneratedFile;
begin
  for F in Files do
    if SameText(F.FileName, FileName) then
      Exit(TEncoding.UTF8.GetString(F.Bytes));
  Result := '';
end;

end.
