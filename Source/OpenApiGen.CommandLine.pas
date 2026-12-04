unit OpenApiGen.CommandLine;

{ Analyse de la ligne de commande (remplace VSoft.CommandLineParser).

  Formes acceptees pour une option, avec le nom long ou court et les prefixes
  "-", "--" ou "/":
    -i:valeur   -i=valeur   -i valeur   --input:valeur   --input=valeur }

interface

uses
  System.SysUtils, System.IOUtils, System.Classes, System.TypInfo,
  System.Generics.Collections, System.Generics.Defaults,
  OpenApiGen.Config,
  OpenApiGen.Options;

/// <summary>
///   Analyse la ligne de commande et renseigne les options. Retourne False si le
///   generateur ne doit pas s'executer (ligne invalide ou aide demandee).
/// </summary>
function ParseCommandLine(GenOptions: TGeneratorOptions; Options: TBuilderOptions): Boolean;

/// <summary>Variante testable: analyse la liste d'arguments fournie.</summary>
function ParseArguments(const Args: TArray<string>; GenOptions: TGeneratorOptions;
  Options: TBuilderOptions): Boolean;

implementation

type
  TOptionDefinition = class
  public
    LongName: string;
    ShortName: string;
    ValueName: string;
    Description: string;
    Required: Boolean;
    WasSet: Boolean;
    /// <summary>Option sans valeur (-check).</summary>
    IsFlag: Boolean;
    /// <summary>Noms longs (separes par des virgules) des options dont la presence dispense de celle-ci (ex.: -s dispense -i et -o).</summary>
    RequiredUnless: string;
    /// <summary>Noms longs des options avec lesquelles celle-ci est incompatible.</summary>
    IncompatibleWith: TArray<string>;
    Handler: TProc<string>;
  end;

  TCommandLineParser = class
  strict private
    FDefinitions: TObjectList<TOptionDefinition>;
    FErrors: TStringList;
    FHelpRequested: Boolean;
    function Find(const Name: string): TOptionDefinition;
    function ExemptedBy(Definition: TOptionDefinition): Boolean;
    function MatchOption(const Arg: string; out Definition: TOptionDefinition;
      out HasInlineValue: Boolean; out InlineValue: string): Boolean;
    procedure PrintUsage;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const LongName, ShortName, ValueName, Description: string; Required: Boolean;
      Handler: TProc<string>);
    procedure AddFlag(const LongName, Description: string; Handler: TProc<string>);
    procedure SetRequiredUnless(const LongName, OtherLongName: string);
    procedure SetIncompatible(const LongName: string; const Others: TArray<string>);
    function Parse(const Args: TArray<string>): Boolean;
    property HelpRequested: Boolean read FHelpRequested;
  end;

{ TCommandLineParser }

constructor TCommandLineParser.Create;
begin
  inherited Create;
  FDefinitions := TObjectList<TOptionDefinition>.Create(True);
  FErrors := TStringList.Create;
end;

destructor TCommandLineParser.Destroy;
begin
  FErrors.Free;
  FDefinitions.Free;
  inherited;
end;

procedure TCommandLineParser.Add(const LongName, ShortName, ValueName, Description: string; Required: Boolean;
  Handler: TProc<string>);
var
  Definition: TOptionDefinition;
begin
  Definition := TOptionDefinition.Create;
  Definition.LongName := LongName;
  Definition.ShortName := ShortName;
  Definition.ValueName := ValueName;
  Definition.Description := Description;
  Definition.Required := Required;
  Definition.Handler := Handler;
  FDefinitions.Add(Definition);
end;

procedure TCommandLineParser.AddFlag(const LongName, Description: string; Handler: TProc<string>);
begin
  Add(LongName, '', '', Description, False, Handler);
  FDefinitions.Last.IsFlag := True;
end;

procedure TCommandLineParser.SetRequiredUnless(const LongName, OtherLongName: string);
begin
  Find(LongName).RequiredUnless := OtherLongName;
end;

procedure TCommandLineParser.SetIncompatible(const LongName: string; const Others: TArray<string>);
begin
  Find(LongName).IncompatibleWith := Others;
end;

function TCommandLineParser.Find(const Name: string): TOptionDefinition;
var
  Definition: TOptionDefinition;
begin
  for Definition in FDefinitions do
    if SameText(Definition.LongName, Name) or ((Definition.ShortName <> '') and SameText(Definition.ShortName, Name)) then
      Exit(Definition);
  Result := nil;
end;

function TCommandLineParser.ExemptedBy(Definition: TOptionDefinition): Boolean;
var
  Other: string;
begin
  for Other in Definition.RequiredUnless.Split([',']) do
    if (Other <> '') and Find(Other).WasSet then
      Exit(True);
  Result := False;
end;

// Reconnait une option au format [-|--|/]nom[:|=valeur]
function TCommandLineParser.MatchOption(const Arg: string; out Definition: TOptionDefinition;
  out HasInlineValue: Boolean; out InlineValue: string): Boolean;
var
  Body, Name: string;
  P: Integer;
begin
  Result := False;
  Definition := nil;
  HasInlineValue := False;
  InlineValue := '';

  if Arg.StartsWith('--') then
    Body := Arg.Substring(2)
  else
  if Arg.StartsWith('-') or Arg.StartsWith('/') then
    Body := Arg.Substring(1)
  else
    Exit;

  P := 0;
  while P < Body.Length do
  begin
    if (Body.Chars[P] = ':') or (Body.Chars[P] = '=') then
      Break;
    Inc(P);
  end;
  if P < Body.Length then
  begin
    Name := Body.Substring(0, P);
    InlineValue := Body.Substring(P + 1);
    HasInlineValue := True;
  end
  else
    Name := Body;

  Definition := Find(Name);
  Result := Definition <> nil;
end;

function TCommandLineParser.Parse(const Args: TArray<string>): Boolean;
var
  I: Integer;
  Arg, Value, Other: string;
  Definition: TOptionDefinition;
  HasInlineValue: Boolean;
  Shown: string;
begin
  FErrors.Clear;
  FHelpRequested := False;
  for Definition in FDefinitions do
    Definition.WasSet := False;

  I := 0;
  while I < Length(Args) do
  begin
    Arg := Args[I];
    Inc(I);

    // Aide
    if (Arg = '-?') or (Arg = '/?') or SameText(Arg, '-h') or SameText(Arg, '--help') or SameText(Arg, '-help') or
       SameText(Arg, '/h') or SameText(Arg, '/help') then
    begin
      FHelpRequested := True;
      Writeln('');
      PrintUsage;
      Exit(False);
    end;

    if not MatchOption(Arg, Definition, HasInlineValue, Value) then
    begin
      FErrors.Add('Unknown command line option : ' + Arg);
      Continue;
    end;

    // La valeur peut etre l'argument suivant: -i valeur (sauf pour une option sans valeur)
    if Definition.IsFlag and not HasInlineValue then
      Value := ''
    else
    if not HasInlineValue then
    begin
      if I < Length(Args) then
      begin
        Value := Args[I];
        Inc(I);
      end
      else
      begin
        FErrors.Add(Format('Missing value for option : %s', [Arg]));
        Continue;
      end;
    end;

    Shown := Arg;
    if HasInlineValue and not Definition.IsFlag then
    begin
      // Nom de l'option tel que saisi, sans prefixe ni valeur
      Shown := Arg.TrimLeft(['-', '/']);
      Shown := Shown.Substring(0, Shown.Length - Value.Length - 1);
    end;

    try
      Definition.Handler(Value);
      Definition.WasSet := True;
    except
      on E: Exception do
        FErrors.Add(Format('Error setting option : %s to %s : %s', [Shown, Value, E.Message]));
    end;
  end;

  for Definition in FDefinitions do
  begin
    if Definition.Required and not Definition.WasSet and not ExemptedBy(Definition) then
      FErrors.Add(Format('Required option [%s] was not specified', [Definition.LongName]));
    if Definition.WasSet then
      for Other in Definition.IncompatibleWith do
        if Find(Other).WasSet then
          FErrors.Add(Format('E-ARGS: option [%s] cannot be used with [%s]', [Definition.LongName, Other]));
  end;

  Result := FErrors.Count = 0;
  if not Result then
  begin
    Writeln('Invalid command line :');
    Writeln(Trim(FErrors.Text));
    Writeln('');
    Writeln('');
    PrintUsage;
  end;
end;

procedure TCommandLineParser.PrintUsage;
var
  Sorted: TList<TOptionDefinition>;
  Definition: TOptionDefinition;
  Text: string;
begin
  Writeln('Usage : OpenApiDelphiGen [options]');
  Writeln('');
  Writeln('Options:');
  Sorted := TList<TOptionDefinition>.Create;
  try
    Sorted.AddRange(FDefinitions);
    Sorted.Sort(TComparer<TOptionDefinition>.Construct(
      function(const A, B: TOptionDefinition): Integer
      begin
        Result := CompareText(A.LongName, B.LongName);
      end));
    for Definition in Sorted do
    begin
      Text := ' -' + Definition.LongName;
      if Definition.ShortName <> '' then
        Text := Text + '|-' + Definition.ShortName;
      if not Definition.IsFlag then
        Text := Text + ':<' + Definition.ValueName + '>';
      if Definition.Required then
        Text := Text + ' (required)';
      Writeln(Text.PadRight(35), Definition.Description);
    end;
  finally
    Sorted.Free;
  end;
  Writeln('');
  Writeln('Examples:');
  Writeln('  OpenApiDelphiGen -i:swagger.json -o:out -n:MyApi -m:MultipleClientsFromFirstTagAndOperationId');
  Writeln('  OpenApiDelphiGen -s:settings.json          (generate the targets of a settings file)');
  Writeln('  OpenApiDelphiGen -s:settings.json -check   (compare without writing; exit code 0 identical, 1 differences, 2 error)');
  Writeln('  OpenApiDelphiGen -s:settings.json -bootstrap:edited.json [-target:V3] [-apply]   (one-off: names and response fragment from a hand-edited swagger)');
  Writeln('  OpenApiDelphiGen -i:swagger.json -init:settings.json [-o:src] [-n:MyApi] [-m:mode] [-target:V1]   (create a settings file from a swagger)');
  Writeln('  OpenApiDelphiGen -s:settings.json -complete [-target:V3] [-apply]   (default names of the endpoints still unnamed in the settings, for review)');
end;

{ Enregistrement des options du generateur }

function ParseEnum(const Value: string): TServiceSolvingMode;
var
  Index: Integer;
begin
  Index := GetEnumValue(TypeInfo(TServiceSolvingMode), Value);
  if Index < 0 then
    raise Exception.CreateFmt('Invalid Enum Value : %s', [Value]);
  Result := TServiceSolvingMode(Index);
end;

function ParseArguments(const Args: TArray<string>; GenOptions: TGeneratorOptions;
  Options: TBuilderOptions): Boolean;
var
  Parser: TCommandLineParser;
begin
  Parser := TCommandLineParser.Create;
  try
    Parser.Add('input', 'i', 'input', 'OpenApi document to import (file or URL)', True,
      procedure(Value: string)
      begin
        GenOptions.InputDocument := Value;
      end);

    Parser.Add('output', 'o', 'output', 'Output folder for client files', True,
      procedure(Value: string)
      begin
        GenOptions.OutputFolder := Value;
      end);

    Parser.Add('name', 'n', 'name', 'Client name used for output files', False,
      procedure(Value: string)
      begin
        Options.ClientName := Value;
        GenOptions.NameGiven := True;
      end);

    Parser.Add('url', 'u', 'url', 'Default URL of the OpenApi document', False,
      procedure(Value: string)
      begin
        Options.DocumentUrl := Value;
      end);

    Parser.Add('mode', 'm', 'mode',
      'Options: SingleClientFromOperationId, MultipleClientsFromFirstTagAndOperationId, MultipleClientsFromXDataOperationId',
      False,
      procedure(Value: string)
      begin
        Options.ServiceOptions.SolvingMode := ParseEnum(Value);
        GenOptions.ModeGiven := True;
      end);

    Parser.Add('config', 'c', 'config', 'File containing configuration in JSON format', False,
      procedure(Value: string)
      begin
        LoadOptionsFromJson(TFile.ReadAllText(Value, TEncoding.UTF8), Options);
      end);

    Parser.Add('settings', 's', 'file', 'Settings file (JSON) describing the targets to generate; replaces -i -o -n -u -m -c', False,
      procedure(Value: string)
      begin
        GenOptions.SettingsFile := Value;
      end);
    Parser.Add('init', '', 'file', 'Create a settings file from the swagger -i: every importable endpoint listed, interface GUIDs generated (-o: output folder, default src; -n, -m, -u and -target optional)', False,
      procedure(Value: string)
      begin
        GenOptions.InitFile := Value;
      end);
    Parser.AddFlag('check', 'With -s: compare the generated files with the files on disk, write nothing',
      procedure(Value: string)
      begin
        GenOptions.CheckOnly := True;
      end);
    Parser.Add('bootstrap', '', 'file', 'With -s: compare the target with a hand-edited swagger and propose names, response routing and fragment (report only without -apply)', False,
      procedure(Value: string)
      begin
        GenOptions.BootstrapFile := Value;
      end);
    Parser.AddFlag('complete', 'With -s: propose the default names (service, method, parameters) missing from the target endpoints (report only without -apply)',
      procedure(Value: string)
      begin
        GenOptions.Complete := True;
      end);
    Parser.Add('target', '', 'name', 'With -bootstrap or -complete: target to process (default: the only target); with -init: name of the new target', False,
      procedure(Value: string)
      begin
        GenOptions.TargetName := Value;
      end);
    Parser.AddFlag('apply', 'With -bootstrap or -complete: write the missing keys into the settings file (and the fragment)',
      procedure(Value: string)
      begin
        GenOptions.Apply := True;
      end);
    Parser.SetRequiredUnless('input', 'settings');
    Parser.SetRequiredUnless('output', 'settings,init');
    Parser.SetIncompatible('settings', ['input', 'output', 'name', 'url', 'mode', 'config']);
    Parser.SetIncompatible('init', ['settings', 'check', 'bootstrap', 'complete', 'apply', 'config']);

    Result := Parser.Parse(Args);
    GenOptions.HelpRequested := Parser.HelpRequested;
    if Result and GenOptions.CheckOnly and (GenOptions.SettingsFile = '') then
    begin
      Writeln('Invalid command line :');
      Writeln('Option [check] requires option [settings]');
      Result := False;
    end;
    if Result and GenOptions.Complete and (GenOptions.BootstrapFile <> '') then
    begin
      Writeln('Invalid command line :');
      Writeln('Options [bootstrap] and [complete] exclude each other');
      Result := False;
    end;
    if Result and (GenOptions.InitFile = '') and ((GenOptions.BootstrapFile <> '') or GenOptions.Complete or GenOptions.Apply or (GenOptions.TargetName <> '')) then
      if (GenOptions.SettingsFile = '') or ((GenOptions.BootstrapFile = '') and not GenOptions.Complete) or GenOptions.CheckOnly then
      begin
        Writeln('Invalid command line :');
        Writeln('Options [bootstrap] or [complete], [target] and [apply] go together, need option [settings] and exclude [check]');
        Result := False;
      end;
  finally
    Parser.Free;
  end;
end;

function ParseCommandLine(GenOptions: TGeneratorOptions; Options: TBuilderOptions): Boolean;
var
  Args: TArray<string>;
  I: Integer;
begin
  SetLength(Args, ParamCount);
  for I := 1 to ParamCount do
    Args[I - 1] := ParamStr(I);
  Result := ParseArguments(Args, GenOptions, Options);
end;

end.
