unit OpenApiGen.TestProject;

{ Mini projet de test (jalon M10, decisions D11 et D34).

  Produit, pour une cible qui declare testProject, un petit programme VCL qui appelle les endpoints generes :
  * <Nom>Calls.pas : table d'appels, REGENERE a chaque generation et seul compare par -check ; une entree par methode
    (cle d'endpoint, squelette JSON des parametres, appel reel, aller-retour JSON sans serveur) et la creation du client ;
  * <Nom>.dpr, <Nom>.dproj, <Nom>Main.pas, <Nom>Main.dfm : gabarits ecrits une seule fois, jamais regeneres ni
    compares (on peut les modifier). Le .dfm ne porte que le minimum de la fiche (titre, taille, position, police) :
    les controles sont construits en code, a 96 dpi, puis mis a l'echelle de l'ecran. Les donnees saisies vivent dans testdata\<cle>.json a cote de l'executable, jamais ecrasees par le
    generateur ; la cle d'API est saisie a l'ouverture et n'est jamais ecrite.

  Aucune ecriture ici : le texte est rendu en memoire (OpenApiGen.Output l'encode, OpenApiGen.Project l'ecrit). }

interface

uses
  System.SysUtils,
  OpenApiGen.Options,
  OpenApiGen.Metadata;

type
  TTestProjectFile = record
    /// <summary>Chemin relatif au dossier du projet de test.</summary>
    FileName: string;
    Text: string;
    /// <summary>Ecrit seulement s'il n'existe pas ; ignore par -check.</summary>
    CreateOnly: Boolean;
  end;

/// <summary>Nom du projet de test : testProject.name ou le nom du client suivi de Test.</summary>
function TestProjectName(Options: TBuilderOptions): string;

/// <summary>Fichiers du mini projet. Leve EGeneratorError (E-PARAM-ILLISIBLE) si le parametrage de testProject est
/// inutilisable : saveur XData, nom invalide, arguments du constructeur en nombre different de clientConfig.</summary>
function RenderTestProject(Options: TBuilderOptions; Client: TMetaClient;
  const ClientUnit, JsonUnit, ModelUnit: string): TArray<TTestProjectFile>;

/// <summary>Squelette JSON d'un type (valeurs neutres, objets developpes sur deux niveaux).</summary>
function JsonSkeleton(AType: IMetaType): string;

/// <summary>Nom du fichier de donnees d'un endpoint (sans dossier) : la cle sans caracteres interdits, plus .json.</summary>
function TestDataFileName(const Key: string): string;

implementation

uses
  System.Classes, System.Generics.Collections,
  OpenApiGen.Logging;

const
  cCrLf = #13#10;
  cMaxDepth = 2;

function TestProjectName(Options: TBuilderOptions): string;
begin
  Result := Options.TestProject.Name;
  if Result = '' then
    Result := Options.ClientName + 'Test';
end;

function TestDataFileName(const Key: string): string;
var
  I: Integer;
begin
  Result := Key;
  for I := 1 to Length(Result) do
    if CharInSet(Result[I], ['\', '/', ':', '*', '?', '"', '<', '>', '|', '{', '}', ' ']) or (Ord(Result[I]) < 32) then
      Result[I] := '_';
  Result := Result + '.json';
end;

// Litteral Pascal ASCII : les caracteres hors ASCII sont ecrits #nnn, l'apostrophe doublee
function PasLiteral(const Text: string): string;
var
  I, Count: Integer;
  InQuote: Boolean;
begin
  Result := '';
  InQuote := False;
  Count := 0;
  for I := 1 to Length(Text) do
    if (Ord(Text[I]) >= 32) and (Ord(Text[I]) < 127) then
    begin
      // le compilateur refuse un litteral de plus de 255 caracteres : on le coupe en morceaux
      if InQuote and (Count >= 200) then
      begin
        Result := Result + ''' +' + #13#10 + '    ';
        InQuote := False;
        Count := 0;
      end;
      if not InQuote then
      begin
        Result := Result + '''';
        InQuote := True;
      end;
      Inc(Count);
      if Text[I] = '''' then
        Result := Result + ''''''
      else
        Result := Result + Text[I];
    end
    else
    begin
      if InQuote then
      begin
        Result := Result + '''';
        InQuote := False;
      end;
      Result := Result + '#' + IntToStr(Ord(Text[I]));
    end;
  if InQuote then
    Result := Result + '''';
  if Result = '' then
    Result := '''''';
end;

{ Squelette JSON }

function SkeletonOf(AType: IMetaType; Depth: Integer; Visiting: TList<string>): string;
var
  ObjType: TObjectMetaType;
  Prop: TMetaProperty;
  Items: string;
begin
  if AType = nil then
    Exit('null');
  if AType is TNullableMetaType then
    Exit(SkeletonOf((AType as TNullableMetaType).WrappedType, Depth, Visiting));
  if AType is TBooleanMetaType then
    Exit('false');
  if (AType is TIntegerMetaType) or (AType is TDoubleMetaType) then
    Exit('0');
  if (AType is TStringMetaType) or (AType is TDateTimeMetaType) or (AType is TBytesMetaType) or (AType is TBinaryMetaType) then
    Exit('""');
  if (AType is TListMetaType) or (AType is TArrayMetaType) then
    Exit('[]');
  if AType is TDictionaryMetaType then
    Exit('{}');
  if AType is TObjectMetaType then
  begin
    ObjType := AType as TObjectMetaType;
    if (Depth >= cMaxDepth) or (Visiting.IndexOf(ObjType.TypeName) >= 0) then
      Exit('{}');
    Visiting.Add(ObjType.TypeName);
    try
      Items := '';
      for Prop in ObjType.Props do
      begin
        if Items <> '' then
          Items := Items + ',';
        Items := Items + '"' + Prop.RestName + '":' + SkeletonOf(Prop.PropType, Depth + 1, Visiting);
      end;
    finally
      Visiting.Delete(Visiting.Count - 1);
    end;
    Exit('{' + Items + '}');
  end;
  Result := 'null';
end;

function JsonSkeleton(AType: IMetaType): string;
var
  Visiting: TList<string>;
begin
  Visiting := TList<string>.Create;
  try
    Result := SkeletonOf(AType, 0, Visiting);
  finally
    Visiting.Free;
  end;
end;

{ Unite des appels }

function MethodKey(Method: TMetaMethod): string;
begin
  Result := UpperCase(Method.HttpMethod) + ' ' + Method.UrlPath;
end;

function CallTemplate(Method: TMetaMethod): string;
var
  Param: TMetaParam;
begin
  Result := '';
  for Param in Method.Params do
  begin
    if Result <> '' then
      Result := Result + ',';
    Result := Result + '"' + Param.CodeName + '":' + JsonSkeleton(Param.ParamType);
  end;
  if Method.ReturnType <> nil then
  begin
    if Result <> '' then
      Result := Result + ',';
    Result := Result + '"Response":' + JsonSkeleton(Method.ReturnType);
  end;
  Result := '{' + Result + '}';
end;

// Valeurs par defaut des arguments du constructeur du client quand testProject.constructorArgs est absent
function DefaultArg(const TypeName: string): string;
begin
  if SameText(TypeName, 'string') or SameText(TypeName, 'UnicodeString') or SameText(TypeName, 'AnsiString') then
    Result := ''''''
  else
  if SameText(TypeName, 'Boolean') then
    Result := 'False'
  else
  if SameText(TypeName, 'Integer') or SameText(TypeName, 'Int64') or SameText(TypeName, 'Cardinal') or
    SameText(TypeName, 'Word') or SameText(TypeName, 'Double') or SameText(TypeName, 'Extended') then
    Result := '0'
  else
    Result := 'nil';
end;

// UsesApiKey : un argument cite $apiKey, donc la cle part par le constructeur et non par le jeton porteur
function ClientArgs(Options: TBuilderOptions; out UsesApiKey: Boolean): string;
var
  I: Integer;
  Item: string;
  Cfg: TClientConfigOptions;
  TestOptions: TTestProjectOptions;
begin
  Result := '';
  UsesApiKey := False;
  Cfg := Options.ClientConfig;
  TestOptions := Options.TestProject;
  if (not Cfg.Active) or (Length(Cfg.Params) = 0) then
  begin
    if Length(TestOptions.ConstructorArgs) > 0 then
      raise EGeneratorError.Create('E-PARAM-ILLISIBLE',
        '"testProject.constructorArgs" needs "clientConfig.constructorParams"', '', 'testProject.constructorArgs');
    Exit;
  end;
  if (Length(TestOptions.ConstructorArgs) > 0) and (Length(TestOptions.ConstructorArgs) <> Length(Cfg.Params)) then
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE',
      Format('"testProject.constructorArgs" has %d entries, "clientConfig.constructorParams" has %d',
        [Length(TestOptions.ConstructorArgs), Length(Cfg.Params)]), '', 'testProject.constructorArgs');
  for I := 0 to High(Cfg.Params) do
  begin
    if I > 0 then
      Result := Result + ', ';
    if Length(TestOptions.ConstructorArgs) > 0 then
    begin
      // $baseUrl et $apiKey designent les champs de la fiche de test (parametres de CreateTestClient)
      Item := TestOptions.ConstructorArgs[I];
      if Pos('$apiKey', Item) > 0 then
        UsesApiKey := True;
      Item := StringReplace(StringReplace(Item, '$baseUrl', 'BaseUrl', [rfReplaceAll]), '$apiKey', 'ApiKey', [rfReplaceAll]);
      Result := Result + Item;
    end
    else
      Result := Result + DefaultArg(Cfg.Params[I].TypeName);
  end;
  Result := '(' + Result + ')';
end;

procedure Line(SB: TStringBuilder; const Text: string = '');
begin
  SB.Append(Text);
  SB.Append(cCrLf);
end;

procedure EmitRun(SB: TStringBuilder; Index: Integer; const ClientType, ConverterType: string; Service: TMetaService;
  Method: TMetaMethod);
var
  I: Integer;
  Args, Call: string;
begin
  Line(SB, Format('function Run%d(const Client: %s; const Input: TJSONObject): string;', [Index, ClientType]));
  Line(SB, 'var');
  Line(SB, '  Converter: ' + ConverterType + ';');
  if Method.Params.Count > 0 then
    Line(SB, '  V: TJSONValue;');
  for I := 0 to Method.Params.Count - 1 do
    Line(SB, Format('  P%d: %s;', [I, Method.Params[I].ParamType.TypeName]));
  if Method.ReturnType <> nil then
    Line(SB, Format('  R: %s;', [Method.ReturnType.TypeName]));
  Line(SB, 'begin');
  Line(SB, '  Result := '''';');
  Line(SB, '  Converter := ' + ConverterType + '.Create;');
  Line(SB, '  try');
  for I := 0 to Method.Params.Count - 1 do
    Line(SB, Format('    P%d := Default(%s);', [I, Method.Params[I].ParamType.TypeName]));
  Line(SB, '    try');
  Args := '';
  for I := 0 to Method.Params.Count - 1 do
  begin
    Line(SB, Format('      V := Input.GetValue(%s);', [PasLiteral(Method.Params[I].CodeName)]));
    Line(SB, '      if V <> nil then');
    Line(SB, Format('        P%d := Converter.%s(V);', [I, Method.Params[I].ParamType.FromJsonValueFunctionName]));
    if I > 0 then
      Args := Args + ', ';
    Args := Args + 'P' + IntToStr(I);
  end;
  if Args <> '' then
    Args := '(' + Args + ')';
  Call := Format('Client.%s.%s%s', [Service.ServiceName, Method.CodeName, Args]);
  if Method.ReturnType <> nil then
  begin
    Line(SB, '      R := ' + Call + ';');
    if Method.ReturnType.IsManaged then
    begin
      Line(SB, '      try');
      Line(SB, Format('        Result := Converter.%s(R);', [Method.ReturnType.ToJsonFunctionName]));
      Line(SB, '      finally');
      Line(SB, '        R.Free;');
      Line(SB, '      end;');
    end
    else
      Line(SB, Format('      Result := Converter.%s(R);', [Method.ReturnType.ToJsonFunctionName]));
  end
  else
    Line(SB, '      ' + Call + ';');
  Line(SB, '    finally');
  // les parametres geres (objets, listes, dictionnaires) sont liberes quoi qu'il arrive
  for I := 0 to Method.Params.Count - 1 do
    if Method.Params[I].ParamType.IsManaged then
      Line(SB, Format('      P%d.Free;', [I]));
  Line(SB, '    end;');
  Line(SB, '  finally');
  Line(SB, '    Converter.Free;');
  Line(SB, '  end;');
  Line(SB, 'end;');
  Line(SB);
end;

procedure EmitRoundTripPart(SB: TStringBuilder; const VarName, JsonName: string; AType: IMetaType);
begin
  Line(SB, Format('      V := Input.GetValue(%s);', [PasLiteral(JsonName)]));
  Line(SB, '      if V <> nil then');
  Line(SB, '      begin');
  Line(SB, Format('        %s := Converter.%s(V);', [VarName, AType.FromJsonValueFunctionName]));
  if AType.IsManaged then
  begin
    Line(SB, '        try');
    Line(SB, Format('          Output.AddPair(%s, ParseJsonText(Converter.%s(%s)));', [PasLiteral(JsonName),
      AType.ToJsonFunctionName, VarName]));
    Line(SB, '        finally');
    Line(SB, Format('          %s.Free;', [VarName]));
    Line(SB, '        end;');
  end
  else
    Line(SB, Format('        Output.AddPair(%s, ParseJsonText(Converter.%s(%s)));', [PasLiteral(JsonName),
      AType.ToJsonFunctionName, VarName]));
  Line(SB, '      end;');
end;

procedure EmitRoundTrip(SB: TStringBuilder; Index: Integer; const ConverterType: string; Method: TMetaMethod);
var
  I: Integer;
begin
  Line(SB, Format('function RoundTrip%d(const Input: TJSONObject): string;', [Index]));
  Line(SB, 'var');
  Line(SB, '  Converter: ' + ConverterType + ';');
  Line(SB, '  Output: TJSONObject;');
  if (Method.Params.Count > 0) or (Method.ReturnType <> nil) then
    Line(SB, '  V: TJSONValue;');
  for I := 0 to Method.Params.Count - 1 do
    Line(SB, Format('  P%d: %s;', [I, Method.Params[I].ParamType.TypeName]));
  if Method.ReturnType <> nil then
    Line(SB, Format('  R: %s;', [Method.ReturnType.TypeName]));
  Line(SB, 'begin');
  Line(SB, '  Converter := ' + ConverterType + '.Create;');
  Line(SB, '  try');
  Line(SB, '    Output := TJSONObject.Create;');
  Line(SB, '    try');
  for I := 0 to Method.Params.Count - 1 do
    EmitRoundTripPart(SB, 'P' + IntToStr(I), Method.Params[I].CodeName, Method.Params[I].ParamType);
  if Method.ReturnType <> nil then
    EmitRoundTripPart(SB, 'R', 'Response', Method.ReturnType);
  Line(SB, '      Result := Output.Format(2);');
  Line(SB, '    finally');
  Line(SB, '      Output.Free;');
  Line(SB, '    end;');
  Line(SB, '  finally');
  Line(SB, '    Converter.Free;');
  Line(SB, '  end;');
  Line(SB, 'end;');
  Line(SB);
end;

// Unites de uses.client, uses.model et uses.json, sans doublon ni les trois unites generees
function ExtraUnits(Options: TBuilderOptions; const ClientUnit, JsonUnit, ModelUnit: string): TArray<string>;
var
  List: TList<string>;

  procedure AddAll(const Items: TArray<string>);
  var
    Name: string;
  begin
    for Name in Items do
      if (not SameText(Name, ClientUnit)) and (not SameText(Name, JsonUnit)) and (not SameText(Name, ModelUnit)) and
        (List.IndexOf(Name) < 0) then
        List.Add(Name);
  end;

begin
  List := TList<string>.Create;
  try
    AddAll(Options.UsedUnits.Client);
    AddAll(Options.UsedUnits.Model);
    AddAll(Options.UsedUnits.Json);
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function RenderCalls(Options: TBuilderOptions; Client: TMetaClient; const Name, ClientUnit, JsonUnit, ModelUnit: string): string;
var
  SB: TStringBuilder;
  Service: TMetaService;
  Method: TMetaMethod;
  Index: Integer;
  BaseUrl, Args, Text, Item: string;
  UsesApiKey: Boolean;
  Entries: TStringList;
begin
  SB := TStringBuilder.Create;
  Entries := TStringList.Create;
  try
    BaseUrl := Options.TestProject.BaseUrl;
    if BaseUrl = '' then
      BaseUrl := Client.BaseUrl;
    Args := ClientArgs(Options, UsesApiKey);

    Line(SB, 'unit ' + Name + 'Calls;');
    Line(SB);
    Line(SB, '{ Table des appels du mini projet de test : ecrite par le generateur, ne pas modifier (regeneree ; -check la compare). }');
    Line(SB);
    Line(SB, 'interface');
    Line(SB);
    Line(SB, 'uses');
    Line(SB, '  System.SysUtils, System.JSON,');
    Line(SB, '  ' + ClientUnit + ',');
    Line(SB, '  ' + JsonUnit + ',');
    // les unites ecrites a la main que la sortie cite (types externes, D45) : leurs types sont dans les signatures
    for Item in ExtraUnits(Options, ClientUnit, JsonUnit, ModelUnit) do
      Line(SB, '  ' + Item + ',');
    Line(SB, '  ' + ModelUnit + ';');
    Line(SB);
    Line(SB, 'type');
    Line(SB, '  TRunProc = function(const Client: ' + Client.InterfaceName + '; const Input: TJSONObject): string;');
    Line(SB, '  TRoundTripProc = function(const Input: TJSONObject): string;');
    Line(SB);
    Line(SB, '  /// <summary>Un endpoint genere : cle, squelette JSON des parametres (et de Response), appel et aller-retour JSON.</summary>');
    Line(SB, '  TTestCall = record');
    Line(SB, '    Key: string;');
    Line(SB, '    DataFile: string;');
    Line(SB, '    Service: string;');
    Line(SB, '    Method: string;');
    Line(SB, '    Template: string;');
    Line(SB, '    Run: TRunProc;');
    Line(SB, '    RoundTrip: TRoundTripProc;');
    Line(SB, '  end;');
    Line(SB);
    Line(SB, 'const');
    Line(SB, '  cDefaultBaseUrl = ' + PasLiteral(BaseUrl) + ';');
    Line(SB);
    Line(SB, '/// <summary>Les appels, dans l''ordre des services et des methodes generes.</summary>');
    Line(SB, 'function TestCalls: TArray<TTestCall>;');
    Line(SB);
    Line(SB, '/// <summary>Cree le client ; BaseUrl est affectee si elle est renseignee, ApiKey est le jeton porteur sauf si le constructeur la recoit ($apiKey).</summary>');
    Line(SB, 'function CreateTestClient(const BaseUrl, ApiKey: string): ' + Client.InterfaceName + ';');
    Line(SB);
    Line(SB, 'implementation');
    Line(SB);
    Line(SB, 'function ParseJsonText(const Text: string): TJSONValue;');
    Line(SB, 'begin');
    Line(SB, '  Result := TJSONObject.ParseJSONValue(Text);');
    Line(SB, '  if Result = nil then');
    Line(SB, '    Result := TJSONNull.Create;');
    Line(SB, 'end;');
    Line(SB);

    Index := 0;
    for Service in Client.Services do
      if Service.HasMethods then
        for Method in Service.Methods do
          if not Method.Ignore then
          begin
            Inc(Index);
            Line(SB, '// ' + Service.ServiceName + '.' + Method.CodeName + ' : ' + MethodKey(Method));
            EmitRun(SB, Index, Client.InterfaceName, Options.ClassNames.JsonConverter, Service, Method);
            EmitRoundTrip(SB, Index, Options.ClassNames.JsonConverter, Method);
            Entries.Add(Format('  Result[%d].Key := %s;' + cCrLf + '  Result[%d].DataFile := %s;' + cCrLf +
              '  Result[%d].Service := %s;' + cCrLf + '  Result[%d].Method := %s;' + cCrLf +
              '  Result[%d].Template := %s;' + cCrLf + '  Result[%d].Run := Run%d;' + cCrLf +
              '  Result[%d].RoundTrip := RoundTrip%d;',
              [Index - 1, PasLiteral(MethodKey(Method)), Index - 1, PasLiteral(TestDataFileName(MethodKey(Method))),
               Index - 1, PasLiteral(Service.ServiceName), Index - 1, PasLiteral(Method.CodeName),
               Index - 1, PasLiteral(CallTemplate(Method)), Index - 1, Index, Index - 1, Index]));
          end;
    Line(SB, 'function TestCalls: TArray<TTestCall>;');
    Line(SB, 'begin');
    Line(SB, Format('  SetLength(Result, %d);', [Index]));
    for Text in Entries do
      Line(SB, Text);
    Line(SB, 'end;');
    Line(SB);
    Line(SB, 'function CreateTestClient(const BaseUrl, ApiKey: string): ' + Client.InterfaceName + ';');
    Line(SB, 'begin');
    Line(SB, '  Result := ' + Client.ClientClass + '.Create' + Args + ';');
    Line(SB, '  if BaseUrl <> '''' then');
    Line(SB, '    Result.Config.BaseUrl := BaseUrl;');
    if not UsesApiKey then
    begin
      Line(SB, '  if ApiKey <> '''' then');
      Line(SB, '    Result.Config.AccessToken := ApiKey;');
    end;
    Line(SB, 'end;');
    Line(SB);
    Line(SB, 'end.');
    Result := SB.ToString;
  finally
    Entries.Free;
    SB.Free;
  end;
end;

{ Gabarits (ecrits une fois) }

function Template(const Lines: array of string; const Name: string): string;
var
  SB: TStringBuilder;
  Item: string;
begin
  SB := TStringBuilder.Create;
  try
    for Item in Lines do
      Line(SB, StringReplace(StringReplace(Item, '~', '''', [rfReplaceAll]), '%NAME%', Name, [rfReplaceAll]));
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function RenderDpr(const Name: string): string;
begin
  Result := Template([
    'program %NAME%;',
    '',
    '{ Mini projet de test (genere une fois par OpenApiDelphiGen, a modifier librement : il n''est jamais regenere). }',
    '',
    'uses',
    '  Vcl.Forms,',
    '  %NAME%Calls in ~%NAME%Calls.pas~,',
    '  %NAME%Main in ~%NAME%Main.pas~ {MainForm};',
    '',
    '{$R *.res}',
    '',
    'begin',
    '{$IFDEF DEBUG}',
    '  ReportMemoryLeaksOnShutdown := True;',
    '{$ENDIF}',
    '  Application.Initialize;',
    '  Application.MainFormOnTaskbar := True;',
    '  Application.Title := ~%NAME%~;',
    '  Application.CreateForm(TMainForm, MainForm);',
    '  Application.Run;',
    'end.'], Name);
end;

// .dproj aligne sur un projet VCL vierge de Delphi 11 (ProjectVersion 19.5 ; un IDE plus recent le met a jour) :
// groupes par configuration et par plateforme (Win32), icone, manifeste, informations de version, DPI par moniteur,
// imports UserTools et deployproj. Seuls changent l'exe a cote du projet (testdata\ y est lu) et le chemin de
// recherche des unites ; la liste des paquets (DCC_UsePackage), propre a chaque installation, n'est pas ecrite.
function RenderDproj(const Name, SearchPath: string): string;
begin
  Result := Template([
    '<Project xmlns="http://schemas.microsoft.com/developer/msbuild/2003">',
    '    <PropertyGroup>',
    '        <ProjectGuid>%GUID%</ProjectGuid>',
    '        <ProjectVersion>19.5</ProjectVersion>',
    '        <FrameworkType>VCL</FrameworkType>',
    '        <Base>True</Base>',
    '        <Config Condition="~$(Config)~==~~">Debug</Config>',
    '        <Platform Condition="~$(Platform)~==~~">Win32</Platform>',
    '        <TargetedPlatforms>1</TargetedPlatforms>',
    '        <AppType>Application</AppType>',
    '        <MainSource>%NAME%.dpr</MainSource>',
    '    </PropertyGroup>',
    '    <PropertyGroup Condition="~$(Config)~==~Base~ or ~$(Base)~!=~~">',
    '        <Base>true</Base>',
    '    </PropertyGroup>',
    '    <PropertyGroup Condition="(~$(Platform)~==~Win32~ and ~$(Base)~==~true~) or ~$(Base_Win32)~!=~~">',
    '        <Base_Win32>true</Base_Win32>',
    '        <CfgParent>Base</CfgParent>',
    '        <Base>true</Base>',
    '    </PropertyGroup>',
    '    <PropertyGroup Condition="~$(Config)~==~Debug~ or ~$(Cfg_1)~!=~~">',
    '        <Cfg_1>true</Cfg_1>',
    '        <CfgParent>Base</CfgParent>',
    '        <Base>true</Base>',
    '    </PropertyGroup>',
    '    <PropertyGroup Condition="(~$(Platform)~==~Win32~ and ~$(Cfg_1)~==~true~) or ~$(Cfg_1_Win32)~!=~~">',
    '        <Cfg_1_Win32>true</Cfg_1_Win32>',
    '        <CfgParent>Cfg_1</CfgParent>',
    '        <Cfg_1>true</Cfg_1>',
    '        <Base>true</Base>',
    '    </PropertyGroup>',
    '    <PropertyGroup Condition="~$(Config)~==~Release~ or ~$(Cfg_2)~!=~~">',
    '        <Cfg_2>true</Cfg_2>',
    '        <CfgParent>Base</CfgParent>',
    '        <Base>true</Base>',
    '    </PropertyGroup>',
    '    <PropertyGroup Condition="(~$(Platform)~==~Win32~ and ~$(Cfg_2)~==~true~) or ~$(Cfg_2_Win32)~!=~~">',
    '        <Cfg_2_Win32>true</Cfg_2_Win32>',
    '        <CfgParent>Cfg_2</CfgParent>',
    '        <Cfg_2>true</Cfg_2>',
    '        <Base>true</Base>',
    '    </PropertyGroup>',
    '    <PropertyGroup Condition="~$(Base)~!=~~">',
    '        <DCC_DcuOutput>.\$(Platform)\$(Config)</DCC_DcuOutput>',
    '        <DCC_ExeOutput>.\</DCC_ExeOutput>',
    '        <DCC_UnitSearchPath>%SEARCH%$(DCC_UnitSearchPath)</DCC_UnitSearchPath>',
    '        <DCC_E>false</DCC_E>',
    '        <DCC_N>false</DCC_N>',
    '        <DCC_S>false</DCC_S>',
    '        <DCC_F>false</DCC_F>',
    '        <DCC_K>false</DCC_K>',
    '        <DCC_Namespace>System;Xml;Data;Datasnap;Web;Soap;Vcl;Vcl.Imaging;Vcl.Touch;Vcl.Samples;Vcl.Shell;$(DCC_Namespace)</DCC_Namespace>',
    '        <Icon_MainIcon>$(BDS)\bin\delphi_PROJECTICON.ico</Icon_MainIcon>',
    '        <UWP_DelphiLogo44>$(BDS)\bin\Artwork\Windows\UWP\delphi_UwpDefault_44.png</UWP_DelphiLogo44>',
    '        <UWP_DelphiLogo150>$(BDS)\bin\Artwork\Windows\UWP\delphi_UwpDefault_150.png</UWP_DelphiLogo150>',
    '        <SanitizedProjectName>%NAME%</SanitizedProjectName>',
    '    </PropertyGroup>',
    '    <PropertyGroup Condition="~$(Base_Win32)~!=~~">',
    '        <DCC_Namespace>Winapi;System.Win;Data.Win;Datasnap.Win;Web.Win;Soap.Win;Xml.Win;Bde;$(DCC_Namespace)</DCC_Namespace>',
    '        <BT_BuildType>Debug</BT_BuildType>',
    '        <VerInfo_IncludeVerInfo>true</VerInfo_IncludeVerInfo>',
    '        <VerInfo_Keys>CompanyName=;FileDescription=$(MSBuildProjectName);FileVersion=1.0.0.0;InternalName=;LegalCopyright=;' +
      'LegalTrademarks=;OriginalFilename=;ProgramID=com.embarcadero.$(MSBuildProjectName);ProductName=$(MSBuildProjectName);ProductVersion=1.0.0.0;Comments=</VerInfo_Keys>',
    '        <VerInfo_Locale>1033</VerInfo_Locale>',
    '        <Manifest_File>$(BDS)\bin\default_app.manifest</Manifest_File>',
    '    </PropertyGroup>',
    '    <PropertyGroup Condition="~$(Cfg_1)~!=~~">',
    '        <DCC_Define>DEBUG;$(DCC_Define)</DCC_Define>',
    '        <DCC_DebugDCUs>true</DCC_DebugDCUs>',
    '        <DCC_Optimize>false</DCC_Optimize>',
    '        <DCC_GenerateStackFrames>true</DCC_GenerateStackFrames>',
    '        <DCC_DebugInfoInExe>true</DCC_DebugInfoInExe>',
    '        <DCC_RemoteDebug>true</DCC_RemoteDebug>',
    '        <DCC_IntegerOverflowCheck>true</DCC_IntegerOverflowCheck>',
    '        <DCC_RangeChecking>true</DCC_RangeChecking>',
    '    </PropertyGroup>',
    '    <PropertyGroup Condition="~$(Cfg_1_Win32)~!=~~">',
    '        <DCC_RemoteDebug>false</DCC_RemoteDebug>',
    '        <AppDPIAwarenessMode>PerMonitorV2</AppDPIAwarenessMode>',
    '    </PropertyGroup>',
    '    <PropertyGroup Condition="~$(Cfg_2)~!=~~">',
    '        <DCC_LocalDebugSymbols>false</DCC_LocalDebugSymbols>',
    '        <DCC_Define>RELEASE;$(DCC_Define)</DCC_Define>',
    '        <DCC_SymbolReferenceInfo>0</DCC_SymbolReferenceInfo>',
    '        <DCC_DebugInformation>0</DCC_DebugInformation>',
    '    </PropertyGroup>',
    '    <PropertyGroup Condition="~$(Cfg_2_Win32)~!=~~">',
    '        <AppDPIAwarenessMode>PerMonitorV2</AppDPIAwarenessMode>',
    '    </PropertyGroup>',
    '    <ItemGroup>',
    '        <DelphiCompile Include="$(MainSource)">',
    '            <MainSource>MainSource</MainSource>',
    '        </DelphiCompile>',
    '        <DCCReference Include="%NAME%Calls.pas"/>',
    '        <DCCReference Include="%NAME%Main.pas">',
    '            <Form>MainForm</Form>',
    '            <FormType>dfm</FormType>',
    '        </DCCReference>',
    '        <BuildConfiguration Include="Base">',
    '            <Key>Base</Key>',
    '        </BuildConfiguration>',
    '        <BuildConfiguration Include="Debug">',
    '            <Key>Cfg_1</Key>',
    '            <CfgParent>Base</CfgParent>',
    '        </BuildConfiguration>',
    '        <BuildConfiguration Include="Release">',
    '            <Key>Cfg_2</Key>',
    '            <CfgParent>Base</CfgParent>',
    '        </BuildConfiguration>',
    '    </ItemGroup>',
    '    <ProjectExtensions>',
    '        <Borland.Personality>Delphi.Personality.12</Borland.Personality>',
    '        <Borland.ProjectType>Application</Borland.ProjectType>',
    '        <BorlandProject>',
    '            <Delphi.Personality>',
    '                <Source>',
    '                    <Source Name="MainSource">%NAME%.dpr</Source>',
    '                </Source>',
    '            </Delphi.Personality>',
    '            <Platforms>',
    '                <Platform value="Win32">True</Platform>',
    '                <Platform value="Win64">False</Platform>',
    '            </Platforms>',
    '        </BorlandProject>',
    '        <ProjectFileVersion>12</ProjectFileVersion>',
    '    </ProjectExtensions>',
    '    <Import Project="$(BDS)\Bin\CodeGear.Delphi.Targets" Condition="Exists(~$(BDS)\Bin\CodeGear.Delphi.Targets~)"/>',
    '    <Import Project="$(APPDATA)\Embarcadero\$(BDSAPPDATABASEDIR)\$(PRODUCTVERSION)\UserTools.proj" Condition="Exists(~$(APPDATA)\Embarcadero\$(BDSAPPDATABASEDIR)\$(PRODUCTVERSION)\UserTools.proj~)"/>',
    '    <Import Project="$(MSBuildProjectName).deployproj" Condition="Exists(~$(MSBuildProjectName).deployproj~)"/>',
    '</Project>'], Name);
  Result := StringReplace(Result, '%SEARCH%', SearchPath, []);
end;

function RenderMain(const Name: string): string;
begin
  Result := Template([
    'unit %NAME%Main;',
    '',
    '{ Mini projet de test (genere une fois par OpenApiDelphiGen, a modifier librement : il n''est jamais regenere).',
    '  Choisir un appel, saisir ou completer le JSON des parametres, puis Call (requete reelle) ou JSON round trip',
    '  (JSON -> objets -> JSON, sans serveur). Les donnees saisies sont enregistrees dans testdata\<cle>.json a cote',
    '  de l''executable ; la cle d''API n''est jamais ecrite. }',
    '',
    'interface',
    '',
    'uses',
    '  System.SysUtils, System.Classes, System.JSON, System.IOUtils,',
    '  Vcl.Controls, Vcl.Forms, Vcl.StdCtrls, Vcl.ExtCtrls, Vcl.Graphics,',
    '  %NAME%Calls;',
    '',
    'type',
    '  TMainForm = class(TForm)',
    '  private',
    '    FCalls: TArray<TTestCall>;',
    '    FBaseUrl: TEdit;',
    '    FApiKey: TEdit;',
    '    FList: TListBox;',
    '    FInput: TMemo;',
    '    FOutput: TMemo;',
    '    FStatus: TLabel;',
    '    procedure BuildControls;',
    '    function Current: Integer;',
    '    function DataFile(Index: Integer): string;',
    '    function ParseInput(out Obj: TJSONObject): Boolean;',
    '    procedure ListClick(Sender: TObject);',
    '    procedure CallClick(Sender: TObject);',
    '    procedure RoundTripClick(Sender: TObject);',
    '    procedure SaveClick(Sender: TObject);',
    '    procedure TemplateClick(Sender: TObject);',
    '    procedure ShowOutput(const Text: string; IsError: Boolean);',
    '    procedure LoadInput;',
    '  public',
    '    constructor Create(AOwner: TComponent); override;',
    '  end;',
    '',
    'var',
    '  MainForm: TMainForm;',
    '',
    'implementation',
    '',
    '{$R *.dfm}',
    '',
    'function PrettyJson(const Text: string): string;',
    'var',
    '  Value: TJSONValue;',
    'begin',
    '  Value := TJSONObject.ParseJSONValue(Text);',
    '  if Value = nil then',
    '    Exit(Text);',
    '  try',
    '    Result := Value.Format(2);',
    '  finally',
    '    Value.Free;',
    '  end;',
    'end;',
    '',
    'constructor TMainForm.Create(AOwner: TComponent);',
    'begin',
    '  // le .dfm porte le titre, la position et la police ; les controles sont construits en code, a 96 dpi,',
    '  // puis la fiche est mise a l''echelle de l''ecran',
    '  inherited Create(AOwner);',
    '  Font.PixelsPerInch := 96;',
    '  Font.Name := ~Segoe UI~;',
    '  Font.Size := 9;',
    '  PixelsPerInch := 96;',
    '  ClientWidth := 1100;',
    '  ClientHeight := 680;',
    '  FCalls := TestCalls;',
    '  BuildControls;',
    '  if Screen.PixelsPerInch <> 96 then',
    '    ScaleForPPI(Screen.PixelsPerInch);',
    '  if FList.Count > 0 then',
    '  begin',
    '    FList.ItemIndex := 0;',
    '    LoadInput;',
    '  end;',
    '  ActiveControl := FApiKey;',
    'end;',
    '',
    'procedure TMainForm.BuildControls;',
    'var',
    '  TopPanel, Right: TPanel;',
    '  Buttons: TPanel;',
    '  Caption_: TLabel;',
    '  I: Integer;',
    '  Splitter: TSplitter;',
    '',
    '  function AddButton(const Text: string; Handler: TNotifyEvent; Left: Integer): TButton;',
    '  begin',
    '    Result := TButton.Create(Self);',
    '    Result.Parent := Buttons;',
    '    Result.Caption := Text;',
    '    Result.SetBounds(Left, 6, 130, 26);',
    '    Result.OnClick := Handler;',
    '  end;',
    '',
    'begin',
    '  TopPanel := TPanel.Create(Self);',
    '  TopPanel.Parent := Self;',
    '  TopPanel.Align := alTop;',
    '  TopPanel.Height := 40;',
    '  TopPanel.BevelOuter := bvNone;',
    '  Caption_ := TLabel.Create(Self);',
    '  Caption_.Parent := TopPanel;',
    '  Caption_.SetBounds(8, 13, 60, 15);',
    '  Caption_.Caption := ~Base URL~;',
    '  FBaseUrl := TEdit.Create(Self);',
    '  FBaseUrl.Parent := TopPanel;',
    '  FBaseUrl.SetBounds(72, 9, 520, 23);',
    '  FBaseUrl.Text := cDefaultBaseUrl;',
    '  Caption_ := TLabel.Create(Self);',
    '  Caption_.Parent := TopPanel;',
    '  Caption_.SetBounds(608, 13, 60, 15);',
    '  Caption_.Caption := ~API key~;',
    '  FApiKey := TEdit.Create(Self);',
    '  FApiKey.Parent := TopPanel;',
    '  FApiKey.SetBounds(668, 9, 420, 23);',
    '  FApiKey.PasswordChar := ~*~;',
    '  FApiKey.TextHint := ~typed here, never written to disk~;',
    '',
    '  FList := TListBox.Create(Self);',
    '  FList.Parent := Self;',
    '  FList.Align := alLeft;',
    '  FList.Width := 380;',
    '  for I := 0 to High(FCalls) do',
    '    FList.Items.Add(FCalls[I].Service + ~.~ + FCalls[I].Method + ~   ~ + FCalls[I].Key);',
    '  FList.OnClick := ListClick;',
    '  Splitter := TSplitter.Create(Self);',
    '  Splitter.Parent := Self;',
    '  Splitter.Align := alLeft;',
    '  Splitter.Left := FList.Width;',
    '',
    '  Right := TPanel.Create(Self);',
    '  Right.Parent := Self;',
    '  Right.Align := alClient;',
    '  Right.BevelOuter := bvNone;',
    '  Buttons := TPanel.Create(Self);',
    '  Buttons.Parent := Right;',
    '  Buttons.Align := alTop;',
    '  Buttons.Height := 38;',
    '  Buttons.BevelOuter := bvNone;',
    '  AddButton(~Call~, CallClick, 6);',
    '  AddButton(~JSON round trip~, RoundTripClick, 142);',
    '  AddButton(~Save input~, SaveClick, 278);',
    '  AddButton(~Reset to template~, TemplateClick, 414);',
    '  FStatus := TLabel.Create(Self);',
    '  FStatus.Parent := Buttons;',
    '  FStatus.SetBounds(560, 12, 500, 15);',
    '  FInput := TMemo.Create(Self);',
    '  FInput.Parent := Right;',
    '  FInput.Align := alTop;',
    '  FInput.Height := 260;',
    '  FInput.ScrollBars := ssBoth;',
    '  FInput.Font.Name := ~Consolas~;',
    '  Splitter := TSplitter.Create(Self);',
    '  Splitter.Parent := Right;',
    '  Splitter.Align := alTop;',
    '  Splitter.Top := FInput.Height;',
    '  FOutput := TMemo.Create(Self);',
    '  FOutput.Parent := Right;',
    '  FOutput.Align := alClient;',
    '  FOutput.ReadOnly := True;',
    '  FOutput.ScrollBars := ssBoth;',
    '  FOutput.Font.Name := ~Consolas~;',
    'end;',
    '',
    'function TMainForm.Current: Integer;',
    'begin',
    '  Result := FList.ItemIndex;',
    'end;',
    '',
    '// Les donnees sont a cote de l''executable : testdata\<cle>.json',
    'function TMainForm.DataFile(Index: Integer): string;',
    'begin',
    '  Result := TPath.Combine(TPath.Combine(ExtractFilePath(ParamStr(0)), ~testdata~), FCalls[Index].DataFile);',
    'end;',
    '',
    'procedure TMainForm.ShowOutput(const Text: string; IsError: Boolean);',
    'begin',
    '  FOutput.Text := Text;',
    '  if IsError then',
    '    FStatus.Font.Color := clRed',
    '  else',
    '    FStatus.Font.Color := clWindowText;',
    'end;',
    '',
    'procedure TMainForm.LoadInput;',
    'var',
    '  FileName: string;',
    'begin',
    '  if Current < 0 then',
    '    Exit;',
    '  FileName := DataFile(Current);',
    '  if TFile.Exists(FileName) then',
    '  begin',
    '    FInput.Text := TFile.ReadAllText(FileName, TEncoding.UTF8);',
    '    FStatus.Caption := ~loaded ~ + FileName;',
    '  end',
    '  else',
    '  begin',
    '    FInput.Text := PrettyJson(FCalls[Current].Template);',
    '    FStatus.Caption := ~template (no saved data)~;',
    '  end;',
    '  FOutput.Clear;',
    '  FStatus.Font.Color := clWindowText;',
    'end;',
    '',
    'function TMainForm.ParseInput(out Obj: TJSONObject): Boolean;',
    'var',
    '  Value: TJSONValue;',
    'begin',
    '  Obj := nil;',
    '  Value := TJSONObject.ParseJSONValue(FInput.Text);',
    '  if Value is TJSONObject then',
    '  begin',
    '    Obj := TJSONObject(Value);',
    '    Exit(True);',
    '  end;',
    '  Value.Free;',
    '  FStatus.Caption := ~the input is not a JSON object~;',
    '  FStatus.Font.Color := clRed;',
    '  Result := False;',
    'end;',
    '',
    'procedure TMainForm.ListClick(Sender: TObject);',
    'begin',
    '  LoadInput;',
    'end;',
    '',
    'procedure TMainForm.TemplateClick(Sender: TObject);',
    'begin',
    '  if Current >= 0 then',
    '    FInput.Text := PrettyJson(FCalls[Current].Template);',
    'end;',
    '',
    'procedure TMainForm.SaveClick(Sender: TObject);',
    'var',
    '  FileName: string;',
    '  Obj: TJSONObject;',
    'begin',
    '  if (Current < 0) or not ParseInput(Obj) then',
    '    Exit;',
    '  Obj.Free;',
    '  FileName := DataFile(Current);',
    '  TDirectory.CreateDirectory(ExtractFilePath(FileName));',
    '  TFile.WriteAllText(FileName, FInput.Text, TEncoding.UTF8);',
    '  FStatus.Caption := ~saved ~ + FileName;',
    '  FStatus.Font.Color := clWindowText;',
    'end;',
    '',
    'procedure TMainForm.CallClick(Sender: TObject);',
    'var',
    '  Obj: TJSONObject;',
    '  Started: Cardinal;',
    'begin',
    '  if (Current < 0) or not ParseInput(Obj) then',
    '    Exit;',
    '  try',
    '    Screen.Cursor := crHourGlass;',
    '    try',
    '      Started := TThread.GetTickCount;',
    '      try',
    '        ShowOutput(PrettyJson(FCalls[Current].Run(CreateTestClient(FBaseUrl.Text, FApiKey.Text), Obj)), False);',
    '        FStatus.Caption := Format(~done in %d ms~, [TThread.GetTickCount - Started]);',
    '        FStatus.Font.Color := clWindowText;',
    '      except',
    '        on E: Exception do',
    '        begin',
    '          ShowOutput(E.ClassName + ~: ~ + E.Message, True);',
    '          FStatus.Caption := ~failed~;',
    '        end;',
    '      end;',
    '    finally',
    '      Screen.Cursor := crDefault;',
    '    end;',
    '  finally',
    '    Obj.Free;',
    '  end;',
    'end;',
    '',
    'procedure TMainForm.RoundTripClick(Sender: TObject);',
    'var',
    '  Obj: TJSONObject;',
    'begin',
    '  if (Current < 0) or not ParseInput(Obj) then',
    '    Exit;',
    '  try',
    '    try',
    '      ShowOutput(FCalls[Current].RoundTrip(Obj), False);',
    '      FStatus.Caption := ~round trip done (no request sent)~;',
    '      FStatus.Font.Color := clWindowText;',
    '    except',
    '      on E: Exception do',
    '      begin',
    '        ShowOutput(E.ClassName + ~: ~ + E.Message, True);',
    '        FStatus.Caption := ~failed~;',
    '      end;',
    '    end;',
    '  finally',
    '    Obj.Free;',
    '  end;',
    'end;',
    '',
    'end.'], Name);
end;

// .dfm minimal de la fiche principale (texte) : titre, taille, position et police ; les controles sont construits
// en code par <Nom>Main.pas
function RenderDfm(const Name: string): string;
begin
  Result := Template([
    'object MainForm: TMainForm',
    '  Left = 0',
    '  Top = 0',
    '  Caption = ~%NAME%~',
    '  ClientHeight = 680',
    '  ClientWidth = 1100',
    '  Color = clBtnFace',
    '  Font.Charset = DEFAULT_CHARSET',
    '  Font.Color = clWindowText',
    '  Font.Height = -12',
    '  Font.Name = ~Segoe UI~',
    '  Font.Style = []',
    '  Position = poScreenCenter',
    '  TextHeight = 15',
    'end'], Name);
end;

function SearchPathText(Options: TBuilderOptions): string;
var
  Item: string;
begin
  Result := '';
  if Options.TestProject.UnitsDir <> '' then
    Result := Options.TestProject.UnitsDir + ';';
  for Item in Options.TestProject.SearchPath do
    Result := Result + StringReplace(Item, '/', '\', [rfReplaceAll]) + ';';
end;

function ProjectGuid(const Name: string): string;
var
  I: Integer;
  H: UInt64;
  Hex: string;
begin
  // GUID stable derive du nom : le .dproj est ecrit une fois, mais deux projets ne partagent pas le meme
  H := 2166136261;
  for I := 1 to Length(Name) do
    H := ((H xor UInt64(Ord(Name[I]))) * 16777619) and $FFFFFFFF;
  Hex := IntToHex(Int64(H), 8);
  Result := '{' + Hex + '-0000-4000-8000-' + Hex + '0000}';
end;

function RenderTestProject(Options: TBuilderOptions; Client: TMetaClient;
  const ClientUnit, JsonUnit, ModelUnit: string): TArray<TTestProjectFile>;
var
  Name: string;
begin
  if Options.XDataService then
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE', '"testProject" is not supported with the XData flavour', '', 'testProject');
  Name := TestProjectName(Options);
  if not IsValidIdent(Name) then
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('"%s" is not a valid project name', [Name]), '', 'testProject.name');

  SetLength(Result, 5);
  Result[0].FileName := Name + 'Calls.pas';
  Result[0].Text := RenderCalls(Options, Client, Name, ClientUnit, JsonUnit, ModelUnit);
  Result[0].CreateOnly := False;
  Result[1].FileName := Name + '.dpr';
  Result[1].Text := RenderDpr(Name);
  Result[1].CreateOnly := True;
  Result[2].FileName := Name + '.dproj';
  Result[2].Text := StringReplace(RenderDproj(Name, SearchPathText(Options)), '%GUID%', ProjectGuid(Name), []);
  Result[2].CreateOnly := True;
  Result[3].FileName := Name + 'Main.pas';
  Result[3].Text := RenderMain(Name);
  Result[3].CreateOnly := True;
  Result[4].FileName := Name + 'Main.dfm';
  Result[4].Text := RenderDfm(Name);
  Result[4].CreateOnly := True;
end;

end.
