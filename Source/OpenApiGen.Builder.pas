unit OpenApiGen.Builder;

interface

uses
  Generics.Collections, SysUtils, Classes, StrUtils,
  OpenApiGen.Logging,
  OpenApiGen.CodeDom,
  OpenApiGen.Options,
  OpenApiGen.Metadata;

type
  EOpenApiImportException = class(Exception)
  end;

  TMethodCreatedProc = reference to procedure(Method: TCodeMemberMethod; Parent: TCodeTypeDeclaration);
  TTypeCreatedProc = reference to procedure(CodeType: TCodeTypeDeclaration);
  TPropCreatedProc = reference to procedure(Prop: TCodeMemberProperty; Field: TCodeMemberField; Parent: TCodeTypeDeclaration);

  TOpenApiImporter = class
  private
    FClientUnit: TCodeUnit;
    FDtoUnit: TCodeUnit;
    FJsonUnit: TCodeUnit;
    FLogger: ILogger;
    FOnMethodCreated: TMethodCreatedProc;
    FOnPropCreated: TPropCreatedProc;
    FOnTypeCreated: TTypeCreatedProc;
    FOnServiceInterfaceCreated: TTypeCreatedProc;
    FOnServiceClassCreated: TTypeCreatedProc;
    FOptions: TBuilderOptions;
    FMetaClient: TMetaClient;
    FOwnsOptions: Boolean;
    FStrict: Boolean;

    FRestServiceType: TCodeTypeDeclaration;
    FJsonConverterType: TCodeTypeDeclaration;

    function RestServiceType: TCodeTypeDeclaration;
    function JsonConverterType: TCodeTypeDeclaration;

    procedure GenerateClient;
    procedure AddUsedUnits(CodeUnit: TCodeUnit; const Names: TArray<string>);
    procedure GenerateConfig;
    procedure GenerateServiceInterfaceMethod(CodeMethod: TCodeMemberMethod; MetaMethod: TMetaMethod);
    procedure GenerateServiceClassMethod(CodeMethod: TCodeMemberMethod; MetaMethod: TMetaMethod; const IgnoreStatuses: TArray<Integer>);
    procedure GenerateSplitClassMethod(ServiceClass: TCodeTypeDeclaration; CodeMethod: TCodeMemberMethod; MetaMethod: TMetaMethod);
    procedure GenerateSplitMerge(ServiceClass: TCodeTypeDeclaration; const MergeName: string; MetaMethod: TMetaMethod);
    function UniqueLocal(MetaMethod: TMetaMethod; const Base: string): string;
    function GenerateMethodParam(CodeMethod: TCodeMemberMethod; MetaParam: TMetaParam): TCodeParameterDeclaration;
    function GenerateDTOClass(ObjType: TObjectMetaType): TCodeTypeDeclaration;
    procedure GenerateDTOProperty(CodeType: TCodeTypeDeclaration; Prop: TMetaProperty);
    procedure GenerateDTOSerialization(ObjType: TObjectMetaType);
    procedure GenerateDTODeserialization(ObjType: TObjectMetaType);
    function GenerateArrayType(ArrType: TArrayMetaType): TCodeTypeAliasDeclaration;
    procedure GenerateArraySerialization(ArrType: TArrayMetaType);
    procedure GenerateArrayDeserialization(ArrType: TArrayMetaType);
    procedure GenerateCheckError(ServiceClass: TCodeTypeDeclaration; const ServiceName: string);
    procedure GenerateClientConfigMembers(CodeType: TCodeTypeDeclaration);
    function GenerateDictionaryType(Dict: TDictionaryMetaType): TCodeTypeDeclaration;
    procedure GenerateDictionarySerialization(Dict: TDictionaryMetaType);
    procedure GenerateDictionaryDeserialization(Dict: TDictionaryMetaType);
    function GenerateListType(ListType: TListMetaType): TCodeTypeDeclaration;
    procedure GenerateListSerialization(ListType: TListMetaType);
    procedure GenerateListDeserialization(ListType: TListMetaType);
    procedure GenerateService(Service: TMetaService);
    function GenerateServiceInterface(MetaService: TMetaService): TCodeTypeDeclaration;
    function GenerateServiceClass(const TypeName, InterfaceName: string): TCodeTypeDeclaration;
    procedure GenerateXmlComments(Comments: TList<TCodeComment>; const Tag, Value: string);

    procedure RecreateCodeUnits;
    procedure DestroyCodeUnits;
    function HttpMethodToAttribute(const Method: string): string;
  strict protected
    function CleanId(const S: string): string; virtual;
    procedure DoMethodCreated(Method: TCodeMemberMethod; Parent: TCodeTypeDeclaration);
    procedure DoTypeCreated(CodeType: TCodeTypeDeclaration);
    procedure DoServiceInterfaceCreated(CodeType: TCodeTypeDeclaration);
    procedure DoServiceClassCreated(CodeType: TCodeTypeDeclaration);
    procedure DoPropCreated(Prop: TCodeMemberProperty; Field: TCodeMemberField; Parent: TCodeTypeDeclaration);
  public
    constructor Create(Options: TBuilderOptions; AOwnsOptions: Boolean = False); reintroduce;
    destructor Destroy; override;
    procedure Build(AMetaClient: TMetaClient);
    function CodeUnits: TArray<TCodeUnit>;
    property Options: TBuilderOptions read FOptions;
    /// <summary>Metadonnees de la derniere construction (jalon M10 : le mini projet de test s'en sert).</summary>
    property MetaClient: TMetaClient read FMetaClient;
    /// <summary>Mode parametrage : un GUID d'interface absent ou invalide est une erreur (E-GUID).</summary>
    property Strict: Boolean read FStrict write FStrict;

    property OnMethodCreated: TMethodCreatedProc read FOnMethodCreated write FOnMethodCreated;
    property OnPropCreated: TPropCreatedProc read FOnPropCreated write FOnPropCreated;
    property OnTypeCreated: TTypeCreatedProc read FOnTypeCreated write FOnTypeCreated;
    property OnServiceInterfaceCreated: TTypeCreatedProc read FOnServiceInterfaceCreated write FOnServiceInterfaceCreated;
    property OnServiceClassCreated: TTypeCreatedProc read FOnServiceClassCreated write FOnServiceClassCreated;
  end;

const
  HeaderContentType = 'Content-Type';
  HeaderAccept = 'Accept';

implementation

const
  cFromJsonValue = 'FromJsonValue';
  cJsonValue = 'TJSONValue';

function UnitNameOrDefault(const Custom, Fallback: string): string;
begin
  if Custom <> '' then
    Result := Custom
  else
    Result := Fallback;
end;

{ TOpenApiImporter }

procedure TOpenApiImporter.Build(AMetaClient: TMetaClient);
var
  MetaType: IMetaType;
  Service: TMetaService;
begin
  FMetaClient := AMetaClient;

  // Generate code units
  RecreateCodeUnits;
  if Options.XDataService then
  begin
    FClientUnit.UseUnit('System.Generics.Collections');
    FClientUnit.UseUnit('System.SysUtils');
    FClientUnit.UseUnit('System.Classes');
    FClientUnit.UseUnit('Bcl.Json.Attributes');
    FClientUnit.UseUnit('Bcl.Types.Nullable');
    FClientUnit.UseUnit('XData.Service.Common');
  end
  else
  begin
    FDtoUnit.UseUnit('Generics.Collections');
    FDtoUnit.UseUnit('SysUtils'); // Because of TBytes
    FDtoUnit.Directives.Add(TCodeSnippetDirective.Create('{$IFDEF FPC}{$MODE Delphi}{$ENDIF}'));

    FJsonUnit.UseUnit('OpenApiJson');
    FJsonUnit.UseUnit(FDtoUnit.Name);

    FClientUnit.UseUnit('SysUtils');
    FClientUnit.UseUnit('OpenApiRest');
    FClientUnit.UseUnit('OpenApiUtils');
    FClientUnit.UseUnit(FJsonUnit.Name);
    FClientUnit.UseUnit(FDtoUnit.Name);
  end;

  // Generate code from meta information
  for MetaType in FMetaClient.MetaTypes do
  begin
    // Create specific types. Maybe move such code to the meta type itself.
    if MetaType is TObjectMetaType then
      GenerateDTOClass(MetaType as TObjectMetaType)
    else
    if MetaType is TArrayMetaType then
      GenerateArrayType(MetaType as TArrayMetaType)
    else
    if MetaType is TListMetaType then
      GenerateListType(MetaType as TListMetaType)
    else
    if MetaType is TDictionaryMetaType then
      GenerateDictionaryType(MetaType as TDictionaryMetaType);
  end;

  // Generate services
  for Service in FMetaClient.Services do
    GenerateService(Service);

  // Generate config
  GenerateConfig;

  // Generate client
  GenerateClient;

  // Unites ajoutees par le parametrage (M5), apres celles du generateur
  AddUsedUnits(FClientUnit, Options.UsedUnits.Client);
  AddUsedUnits(FDtoUnit, Options.UsedUnits.Model);
  AddUsedUnits(FJsonUnit, Options.UsedUnits.Json);
end;

procedure TOpenApiImporter.AddUsedUnits(CodeUnit: TCodeUnit; const Names: TArray<string>);
var
  Name, Existing: string;
  Found: Boolean;
begin
  for Name in Names do
  begin
    if (Trim(Name) = '') or SameText(Trim(Name), CodeUnit.Name) then
      Continue;
    Found := False;
    for Existing in CodeUnit.UsedUnits do
      if SameText(Existing, Trim(Name)) then
        Found := True;
    if not Found then
      CodeUnit.UseUnit(Trim(Name));
  end;
end;

procedure TOpenApiImporter.GenerateService(Service: TMetaService);
var
  ParentIntf: TCodeTypeDeclaration;
  ParentClass: TCodeTypeDeclaration;
  MetaMethod: TMetaMethod;
  RttiMethod: TCodeMemberMethod;
begin
  if not Service.HasMethods then Exit;

  ParentIntf := GenerateServiceInterface(Service);
  if not Options.XDataService then
  begin
    ParentClass := GenerateServiceClass(Service.ServiceClass, Service.InterfaceName);
    GenerateCheckError(ParentClass, Service.ServiceName);
  end
  else
    ParentClass := nil;

  for MetaMethod in Service.Methods do
  begin
    if MetaMethod.Ignore then Continue;
    
    RttiMethod := ParentIntf.AddProcedure(MetaMethod.CodeName, mvPublic);
    GenerateServiceInterfaceMethod(RttiMethod, MetaMethod);
    DoMethodCreated(RttiMethod, ParentIntf);

    // Create method in implementation class
    if ParentClass <> nil then
    begin
      RttiMethod := ParentClass.AddProcedure(MetaMethod.CodeName, mvPublic);
      if MetaMethod.UrlSplit <> nil then
        GenerateSplitClassMethod(ParentClass, RttiMethod, MetaMethod)
      else
        GenerateServiceClassMethod(RttiMethod, MetaMethod, nil);
      DoMethodCreated(RttiMethod, ParentClass);
    end;
  end;
end;

// CheckError d'un service (M8b, D30) : texte par statut, texte par defaut, exception declaree ; contrat de
// constructeur fixe (message, Response.ContentAsString, Response). Sans entree, le CheckError du runtime reste.
procedure TOpenApiImporter.GenerateCheckError(ServiceClass: TCodeTypeDeclaration; const ServiceName: string);
var
  Entry: TCheckErrorEntry;
  Method: TCodeMemberMethod;
  Cond, Inner: TCodeConditionStatement;
  Codes: TArray<Integer>;
  Code: Integer;
  Text: string;
begin
  if not Options.CheckErrors.TryGet(ServiceName, Entry) then
    Exit;
  Method := ServiceClass.AddProcedure('CheckError', mvProtected);
  Method.AddParameter('Response', 'IRestResponse');
  Method.Directives := [mdOverride];

  Cond := TCodeConditionStatement.Create;
  Method.Statements.Add(Cond);
  Cond.Condition := TCodeSnippetExpression.Create('(Response.StatusCode < 200) or (Response.StatusCode >= 300)');

  Codes := Entry.Statuses.Keys.ToArray;
  TArray.Sort<Integer>(Codes);
  for Code in Codes do
  begin
    Inner := TCodeConditionStatement.Create;
    Cond.TrueStatements.Add(Inner);
    Inner.Condition := TCodeSnippetExpression.Create(Format('Response.StatusCode = %d', [Code]));
    Inner.TrueStatements.AddSnippetFmt('raise %s.Create(%s, Response.ContentAsString, Response)',
      [Entry.ExceptionClass, QuotedStr(Entry.Statuses[Code])]);
  end;
  Text := Entry.DefaultText;
  if Text = '' then
    Text := 'Request failed';
  Cond.TrueStatements.AddSnippetFmt('raise %s.Create(%s, Response.ContentAsString, Response)',
    [Entry.ExceptionClass, QuotedStr(Text)]);

  if Entry.ExceptionUnit <> '' then
    AddUsedUnits(FClientUnit, [Entry.ExceptionUnit]);
end;

procedure TOpenApiImporter.GenerateServiceClassMethod(CodeMethod: TCodeMemberMethod; MetaMethod: TMetaMethod;
  const IgnoreStatuses: TArray<Integer>);
const
  cIndex = 'I';
var
  Param: TMetaParam;
  Statements: TCodeStatements;
  Countable: ICountableMetaType;
  ForStatement: TCodeForStatement;
  ParamValue, IgnoreCondition: string;
  IgnoreCode: Integer;
  IgnoreCond: TCodeConditionStatement;
begin
  // Method declaration
  for Param in MetaMethod.Params do
    GenerateMethodParam(CodeMethod, Param);
  if MetaMethod.ReturnType <> nil then
    CodeMethod.ReturnType.BaseType := MetaMethod.ReturnType.TypeName;

  // Statement context
  Statements := CodeMethod.Statements;

  // Build request
  CodeMethod.DeclareVar('Request', 'IRestRequest');
  Statements.AddSnippetFmt('Request := CreateRequest(''%s'', ''%s'')', [MetaMethod.UrlPath, MetaMethod.HttpMethod]);

  // Add parameters to request
  for Param in MetaMethod.Params do
    case Param.Location of
      TParamLocation.plQuery:
        begin
          if Param.ParamType.QueryInterface(ICountableMetaType, Countable) = S_OK then
          begin
            if CodeMethod.IndexOfVar(cIndex) = -1 then
              CodeMethod.DeclareVar(cIndex, 'Integer');
            ForStatement := TCodeForStatement.Create;
            Statements.Add(ForStatement);
            ForStatement.VarName := cIndex;
            ForStatement.InitialExpression := TCodeSnippetExpression.Create('0');
            ForStatement.FinalExpression := TCodeSnippetExpression.Create(Format('Length(%s) - 1', [Param.CodeName]));
            ParamValue := Countable.GetItemType.CodeToParam(Format('%s[%s]', [Param.CodeName, cIndex]));
            ForStatement.Statements.AddSnippetFmt('Request.AddQueryParam(''%s'', %s)', [Param.RestName, ParamValue]);
          end
          else
          begin
            ParamValue := Param.ParamType.CodeToParam(Param.CodeName);
            Statements.AddSnippetFmt('Request.AddQueryParam(''%s'', %s)', [Param.RestName, ParamValue]);
          end;
        end;
      TParamLocation.plUrl:
        begin
          ParamValue := Param.ParamType.CodeToParam(Param.CodeName);
          Statements.AddSnippetFmt('Request.AddUrlParam(''%s'', %s)', [Param.RestName, ParamValue]);
        end;
      TParamLocation.plHeader:
        begin
          ParamValue := Param.ParamType.CodeToParam(Param.CodeName);
          Statements.AddSnippetFmt('Request.AddHeader(''%s'', %s)', [Param.RestName, ParamValue]);
        end;
      TParamLocation.plBody:
        begin
          Statements.AddSnippetFmt('Request.AddBody(Converter.%s(%s))', [Param.ParamType.ToJsonFunctionName, Param.CodeName]);
        end;
      TParamLocation.plForm:
        Statements.AddSnippetFmt('raise Exception.Create(''Form param ''''%s'''' not supported'')', [Param.CodeName]);
    end;

  // Add mime types
  if MetaMethod.Consumes <> '' then
    Statements.AddSnippetFmt('Request.AddHeader(''%s'', ''%s'')', [HeaderContentType, MetaMethod.Consumes]);
  if MetaMethod.Produces <> '' then
    Statements.AddSnippetFmt('Request.AddHeader(''%s'', ''%s'')', [HeaderAccept, MetaMethod.Produces]);

  // read response
  CodeMethod.DeclareVar('Response', 'IRestResponse');
  Statements.AddSnippet('Response := ExecuteRequest(Request)');
  // Statuts ignores (decoupage d'URL, M8c) : aucun resultat pour ce lot, sans erreur
  if Length(IgnoreStatuses) > 0 then
  begin
    IgnoreCondition := '';
    for IgnoreCode in IgnoreStatuses do
    begin
      if IgnoreCondition <> '' then
        IgnoreCondition := IgnoreCondition + ' or ';
      IgnoreCondition := IgnoreCondition + Format('(Response.StatusCode = %d)', [IgnoreCode]);
    end;
    IgnoreCond := TCodeConditionStatement.Create;
    Statements.Add(IgnoreCond);
    IgnoreCond.Condition := TCodeSnippetExpression.Create(IgnoreCondition);
    if MetaMethod.ReturnType <> nil then
      IgnoreCond.TrueStatements.AddSnippet('Result := nil');
    IgnoreCond.TrueStatements.AddSnippet('Exit');
  end;
  Statements.AddSnippet('CheckError(Response)');
  if MetaMethod.ReturnType <> nil then
  begin
    if MetaMethod.ReturnType.IsBinary then
      Statements.AddSnippet('Result := Response.ContentAsBytes')
    else
      Statements.AddSnippetFmt('Result := Converter.%s(Response.ContentAsString)', [MetaMethod.ReturnType.FromJsonFunctionName]);
  end;
end;

// Nom de variable locale qui ne heurte ni un parametre de la methode ni un identifiant du corps.
function TOpenApiImporter.UniqueLocal(MetaMethod: TMetaMethod; const Base: string): string;
var
  Again: Boolean;
  Param: TMetaParam;
begin
  Result := Base;
  repeat
    Again := SameText(Result, 'Result') or SameText(Result, 'Request') or SameText(Result, 'Response');
    for Param in MetaMethod.Params do
      if SameText(Param.CodeName, Result) then
        Again := True;
    if Again then
      Result := Result + '_';
  until not Again;
end;

// Fusion d'un lot dans le resultat (M8c, D31) : le premier lot qui porte la propriete devient le resultat. Liste :
// les elements sont deplaces puis le conteneur du lot est libere ; dictionnaire : la premiere valeur d'une cle gagne,
// les suivantes sont liberees avec le lot.
procedure TOpenApiImporter.GenerateSplitMerge(ServiceClass: TCodeTypeDeclaration; const MergeName: string; MetaMethod: TMetaMethod);
var
  Split: TMetaUrlSplit;
  Method: TCodeMemberMethod;
  Cond: TCodeConditionStatement;
  ForStatement: TCodeForStatement;
  TargetParam: TCodeParameterDeclaration;
  ReturnName, PropName: string;
  Dict: TDictionaryMetaType;
begin
  Split := MetaMethod.UrlSplit;
  ReturnName := MetaMethod.ReturnType.TypeName;
  PropName := Split.Prop.PropName;
  Method := ServiceClass.AddProcedure(MergeName, mvPrivate);
  TargetParam := Method.AddParameter('Target', ReturnName);
  TargetParam.Modifier := pmVar;
  Method.AddParameter('Part', ReturnName);

  Cond := TCodeConditionStatement.Create;
  Method.Statements.Add(Cond);
  Cond.Condition := TCodeSnippetExpression.Create('Part = nil');
  Cond.TrueStatements.AddSnippet('Exit');

  Cond := TCodeConditionStatement.Create;
  Method.Statements.Add(Cond);
  Cond.Condition := TCodeSnippetExpression.Create('Target = nil');
  Cond.TrueStatements.AddSnippet('Target := Part');
  Cond.TrueStatements.AddSnippet('Exit');

  Cond := TCodeConditionStatement.Create;
  Method.Statements.Add(Cond);
  Cond.Condition := TCodeSnippetExpression.Create(Format('Part.%s = nil', [PropName]));
  Cond.TrueStatements.AddSnippet('Part.Free');
  Cond.TrueStatements.AddSnippet('Exit');

  Cond := TCodeConditionStatement.Create;
  Method.Statements.Add(Cond);
  Cond.Condition := TCodeSnippetExpression.Create(Format('Target.%s = nil', [PropName]));
  Cond.TrueStatements.AddSnippet('Target.Free');
  Cond.TrueStatements.AddSnippet('Target := Part');
  Cond.TrueStatements.AddSnippet('Exit');

  if Split.IsDictionary then
  begin
    Dict := Split.Prop.PropType as TDictionaryMetaType;
    Method.DeclareVar('Key', Dict.KeyType.TypeName);
    ForStatement := TCodeForStatement.Create;
    Method.Statements.Add(ForStatement);
    ForStatement.VarName := 'Key';
    ForStatement.InCollection := Format('Part.%s.Keys.ToArray', [PropName]);
    Cond := TCodeConditionStatement.Create;
    ForStatement.Statements.Add(Cond);
    Cond.Condition := TCodeSnippetExpression.Create(Format('not Target.%s.ContainsKey(Key)', [PropName]));
    Cond.TrueStatements.AddSnippetFmt('Target.%s.Add(Key, Part.%s.ExtractPair(Key).Value)', [PropName, PropName]);
  end
  else
  begin
    if Split.Prop.PropType is TObjectListMetaType then
      Method.AddSnippetFmt('Part.%s.OwnsObjects := False', [PropName]);
    Method.AddSnippetFmt('Target.%s.AddRange(Part.%s)', [PropName, PropName]);
  end;
  Method.AddSnippet('Part.Free');
end;

// Methode a decoupage d'URL (M8c, D31) : la methode publique repartit le parametre tableau en lots dont l'URL encodee
// ne depasse pas MaxUrlLength, execute chaque lot par une methode privee <Nom>Batch et fusionne les reponses par
// <Nom>Merge. Un lot dont le statut est ignore ne donne aucun resultat.
procedure TOpenApiImporter.GenerateSplitClassMethod(ServiceClass: TCodeTypeDeclaration; CodeMethod: TCodeMemberMethod;
  MetaMethod: TMetaMethod);
var
  Split: TMetaUrlSplit;
  Countable: ICountableMetaType;
  Helper: TCodeMemberMethod;
  Param: TMetaParam;
  ForStatement: TCodeForStatement;
  ValueCond, FlushCond, LastCond: TCodeConditionStatement;
  Guard: TCodeTryExceptStatement;
  BatchName, MergeName, Args, StartExpr, VarI, VarBatch, VarUsed, VarStart, VarSize, VarValue, CallText, ItemRef: string;
begin
  Split := MetaMethod.UrlSplit;
  BatchName := MetaMethod.CodeName + 'Batch';
  MergeName := MetaMethod.CodeName + 'Merge';

  Helper := ServiceClass.AddProcedure(BatchName, mvPrivate);
  GenerateServiceClassMethod(Helper, MetaMethod, Split.Statuses);
  Helper.Comments.Clear; // la documentation des parametres reste sur la methode publique
  GenerateSplitMerge(ServiceClass, MergeName, MetaMethod);

  // Methode publique : meme signature que celle de l'interface
  for Param in MetaMethod.Params do
    GenerateMethodParam(CodeMethod, Param);
  CodeMethod.ReturnType.BaseType := MetaMethod.ReturnType.TypeName;

  VarI := UniqueLocal(MetaMethod, 'I');
  VarBatch := UniqueLocal(MetaMethod, 'Batch');
  VarUsed := UniqueLocal(MetaMethod, 'Used');
  VarStart := UniqueLocal(MetaMethod, 'Start');
  VarSize := UniqueLocal(MetaMethod, 'Size');
  VarValue := UniqueLocal(MetaMethod, 'Value');
  CodeMethod.DeclareVar(VarI, 'Integer');
  CodeMethod.DeclareVar(VarBatch, Split.Param.ParamType.TypeName);
  CodeMethod.DeclareVar(VarStart, 'Integer');
  CodeMethod.DeclareVar(VarUsed, 'Integer');
  CodeMethod.DeclareVar(VarSize, 'Integer');
  CodeMethod.DeclareVar(VarValue, 'string');

  // Arguments d'un lot : les memes parametres, le tableau remplace par le lot courant
  Args := '';
  StartExpr := Format('UrlBaseLength(%s)', [QuotedStr(MetaMethod.UrlPath)]);
  for Param in MetaMethod.Params do
  begin
    if Args <> '' then
      Args := Args + ', ';
    if Param = Split.Param then
      Args := Args + VarBatch
    else
    begin
      Args := Args + Param.CodeName;
      // Les autres parametres de requete comptent dans la longueur de base
      if Param.Location = TParamLocation.plQuery then
        StartExpr := StartExpr + Format(' + EncodedQueryLength(%s, %s)', [QuotedStr(Param.RestName), Param.ParamType.CodeToParam(Param.CodeName)]);
    end;
  end;
  CallText := Format('%s(Result, %s(%s))', [MergeName, BatchName, Args]);

  Split.Param.ParamType.QueryInterface(ICountableMetaType, Countable);
  ItemRef := Format('%s[%s]', [Split.Param.CodeName, VarI]);

  CodeMethod.AddSnippet('Result := nil');
  // Une erreur d'un lot libere ce qui est deja fusionne
  Guard := TCodeTryExceptStatement.Create;
  CodeMethod.Statements.Add(Guard);
  Guard.ExceptStatements.AddSnippet('Result.Free');
  Guard.ExceptStatements.AddSnippet('raise');
  Guard.Statements.AddSnippetFmt('%s := %s', [VarStart, StartExpr]);
  Guard.Statements.AddSnippetFmt('%s := %s', [VarUsed, VarStart]);
  Guard.Statements.AddSnippetFmt('SetLength(%s, 0)', [VarBatch]);

  ForStatement := TCodeForStatement.Create;
  Guard.Statements.Add(ForStatement);
  ForStatement.VarName := VarI;
  ForStatement.InitialExpression := TCodeSnippetExpression.Create('0');
  ForStatement.FinalExpression := TCodeSnippetExpression.Create(Format('Length(%s) - 1', [Split.Param.CodeName]));
  ForStatement.Statements.AddSnippetFmt('%s := %s', [VarValue, Countable.GetItemType.CodeToParam(ItemRef)]);
  ValueCond := TCodeConditionStatement.Create;
  ForStatement.Statements.Add(ValueCond);
  ValueCond.Condition := TCodeSnippetExpression.Create(Format('%s <> ''''', [VarValue]));
  ValueCond.TrueStatements.AddSnippetFmt('%s := EncodedQueryLength(%s, %s)', [VarSize, QuotedStr(Split.Param.RestName), VarValue]);
  FlushCond := TCodeConditionStatement.Create;
  ValueCond.TrueStatements.Add(FlushCond);
  FlushCond.Condition := TCodeSnippetExpression.Create(
    Format('(Length(%s) > 0) and (%s + %s > %d)', [VarBatch, VarUsed, VarSize, Split.MaxLength]));
  FlushCond.TrueStatements.AddSnippet(CallText);
  FlushCond.TrueStatements.AddSnippetFmt('SetLength(%s, 0)', [VarBatch]);
  FlushCond.TrueStatements.AddSnippetFmt('%s := %s', [VarUsed, VarStart]);
  ValueCond.TrueStatements.AddSnippetFmt('SetLength(%s, Length(%s) + 1)', [VarBatch, VarBatch]);
  ValueCond.TrueStatements.AddSnippetFmt('%s[High(%s)] := %s', [VarBatch, VarBatch, ItemRef]);
  ValueCond.TrueStatements.AddSnippetFmt('Inc(%s, %s)', [VarUsed, VarSize]);

  LastCond := TCodeConditionStatement.Create;
  Guard.Statements.Add(LastCond);
  LastCond.Condition := TCodeSnippetExpression.Create(Format('Length(%s) > 0', [VarBatch]));
  LastCond.TrueStatements.AddSnippet(CallText);
end;

procedure TOpenApiImporter.GenerateServiceInterfaceMethod(CodeMethod: TCodeMemberMethod; MetaMethod: TMetaMethod);
var
  RouteAttr: TCodeAttributeDeclaration;
  Param: TMetaParam;
  CodeParam: TCodeParameterDeclaration;
  Attr: string;
begin
  if Options.XDataService then
  begin
    // Add XData attributes
    CodeMethod.AddAttribute(HttpMethodToAttribute(MetaMethod.HttpMethod));
    RouteAttr := TCodeAttributeDeclaration.Create('Route');
    CodeMethod.CustomAttributes.Add(RouteAttr);
    RouteAttr.AddRawArgument(QuotedStr(MetaMethod.UrlPath));
  end;

  if Options.ServiceOptions.AddXmlDoc then
    GenerateXmlComments(CodeMethod.Comments, 'summary', MetaMethod.Summary);

  for Param in MetaMethod.Params do
  begin
    CodeParam := GenerateMethodParam(CodeMethod, Param);
    if Options.XDataService then
    begin
      case Param.Location of
        TParamLocation.plQuery:
          Attr := 'FromQuery';
        TParamLocation.plUrl:
          Attr := 'FromPath';
        TParamLocation.plBody:
          Attr := 'FromBody';
        TParamLocation.plForm:
          Attr := 'FromBody';
      end;
      CodeParam.AddAttribute(Attr);
    end;
  end;

  if MetaMethod.ReturnType <> nil then
    CodeMethod.ReturnType.BaseType := MetaMethod.ReturnType.TypeName;

  if Options.ServiceOptions.AddXmlDoc then
    GenerateXmlComments(CodeMethod.Comments, 'remarks', MetaMethod.Remarks);
end;

function TOpenApiImporter.CleanId(const S: string): string;
begin
  if StartsStr('&', S) then
    Result := Copy(S, 2)
  else
    Result := S;
end;

function TOpenApiImporter.CodeUnits: TArray<TCodeUnit>;
begin
  SetLength(Result, 3);
  Result[0] := FClientUnit;
  Result[1] := FJsonUnit;
  Result[2] := FDtoUnit;
end;

constructor TOpenApiImporter.Create(Options: TBuilderOptions; AOwnsOptions: Boolean = False);
begin
  inherited Create;
  FOptions := Options;
  FOwnsOptions := AOwnsOptions;
  FLogger := GetLogger;
end;

procedure TOpenApiImporter.GenerateArrayDeserialization(ArrType: TArrayMetaType);
var
  Method: TCodeMemberMethod;
  ForStatement: TCodeForStatement;
  TypeCondition: TCodeConditionStatement;
  TryFinally: TCodeTryFinallyStatement;
begin
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := ArrType.FromJsonValueFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create(ArrType.TypeName);
  Method.AddParameter('Source', cJsonValue);

  // check for type
  TypeCondition := TCodeConditionStatement.Create;
  Method.Statements.Add(TypeCondition);
  TypeCondition.Condition := TCodeSnippetExpression.Create('not Json.IsArray(Source)');
  TypeCondition.TrueStatements.AddSnippet('SetLength(Result, 0)');
  TypeCondition.TrueStatements.AddSnippet('Exit');

  // Initiliaze the array and then loop to fill it
  Method.DeclareVar('Index', 'Integer');
  Method.AddSnippet('SetLength(Result, Json.ArrayLength(Source))');
  ForStatement := TCodeForStatement.Create;
  Method.Statements.Add(ForStatement);

  ForStatement.VarName := 'Index';
  ForStatement.InitialExpression := TCodeSnippetExpression.Create('0');
  ForStatement.FinalExpression := TCodeSnippetExpression.Create('Json.ArrayLength(Source) - 1');
  ForStatement.Statements.AddSnippetFmt('Result[Index] := Self.%s(Json.ArrayGet(Source, Index))',
    [ArrType.ItemType.FromJsonValueFunctionName]);

  // Create the method to convert the string to list
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := ArrType.FromJsonFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create(ArrType.TypeName);
  Method.AddParameter('Source', 'string');

  // create the instance, protected with try finally
  Method.DeclareVar('JValue', cJsonValue);
  Method.AddSnippet('JValue := JsonToJsonValue(Source)');
  TryFinally := TCodeTryFinallyStatement.Create;
  Method.Statements.Add(TryFinally);
  TryFinally.Statements.AddSnippetFmt('Result := %s(JValue)', [ArrType.FromJsonValueFunctionName]);
  TryFinally.FinallyStatements.AddSnippet('JValue.Free');
end;

procedure TOpenApiImporter.GenerateArraySerialization(ArrType: TArrayMetaType);
var
  Method: TCodeMemberMethod;
  ForStatement: TCodeForStatement;
  TryExcept: TCodeTryExceptStatement;
  TryFinally: TCodeTryFinallyStatement;
begin
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := ArrType.ToJsonValueFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create(cJsonValue);
  Method.AddParameter('Source', ArrType.TypeName);

  Method.DeclareVar('Index', 'Integer');
  Method.AddSnippet('Result := Json.CreateArray');

  TryExcept := TCodeTryExceptStatement.Create;
  Method.Statements.Add(TryExcept);
  TryExcept.ExceptStatements.AddSnippet('Result.Free');
  TryExcept.ExceptStatements.AddSnippet('raise');

  ForStatement := TCodeForStatement.Create;
  TryExcept.Statements.Add(ForStatement);

  ForStatement.VarName := 'Index';
  ForStatement.InitialExpression := TCodeSnippetExpression.Create('0');
  ForStatement.FinalExpression := TCodeSnippetExpression.Create('Length(Source) - 1');
  ForStatement.Statements.AddSnippetFmt('Json.ArrayAdd(Result, Self.%s(Source[Index]))', [ArrType.ItemType.ToJsonValueFunctionName]);

  // Create the method to convert the List to string
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := ArrType.ToJsonFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create('string');
  Method.AddParameter('Source', ArrType.TypeName);

  // create the instance, protected with try except
  Method.DeclareVar('JValue', cJsonValue);
  Method.AddSnippetFmt('JValue := %s(Source)', [ArrType.ToJsonValueFunctionName]);
  TryFinally := TCodeTryFinallyStatement.Create;
  Method.Statements.Add(TryFinally);

  TryFinally.Statements.AddSnippet('Result := JsonValueToJson(JValue)');
  TryFinally.FinallyStatements.AddSnippet('JValue.Free');
end;

function TOpenApiImporter.GenerateArrayType(ArrType: TArrayMetaType): TCodeTypeAliasDeclaration;
var
  CodeType: TCodeTypeAliasDeclaration;
  ArrayType, Ignored: string;
begin
  Result := FDtoUnit.FindAlias(ArrType.TypeName);
  if Result <> nil then Exit;

  // Type tableau declare a la main dans une unite citee par uses.model (externalTypes) : pas d'alias, mais les
  // convertisseurs JSON restent generes
  if Options.DtoOptions.ExternalTypes.TryMap(ArrType.TypeName, Ignored) then
  begin
    if not Options.XDataService then
    begin
      GenerateArraySerialization(ArrType);
      GenerateArrayDeserialization(ArrType);
    end;
    Exit;
  end;

  if Options.XDataService then
    ArrayType := Format('TArray<%s>', [ArrType.ItemType.TypeName])
  else
    ArrayType := Format('array of %s', [ArrType.ItemType.TypeName]);
  CodeType := TCodeTypeAliasDeclaration.Create(ArrType.TypeName, TCodeTypeReference.Create(ArrayType));
  FDtoUnit.Aliases.Add(CodeType);
  Result := CodeType;

  // Implement JSON serialization
  if not Options.XDataService then
  begin
    GenerateArraySerialization(ArrType);
    GenerateArrayDeserialization(ArrType);
  end;

//  DoTypeCreated(CodeType);
end;

procedure TOpenApiImporter.GenerateClient;
var
  CodeType: TCodeTypeDeclaration;
  Service: TMetaService;
  CodeMethod: TCodeMemberMethod;
  GuidStr: string;
begin
  // Generate client interface
  CodeType := TCodeTypeDeclaration.Create;
  FClientUnit._Types.Add(CodeType);
  CodeType.Name := FMetaClient.InterfaceName;
  CodeType.IsInterface := True;
  CodeType.BaseType := TCodeTypeReference.Create('IRestClient');
  // GUID du client (M5) : seulement s'il est donne (InterfaceGuids, indexe par le nom final de l'interface) ;
  // sans entree, rien n'est emis et la sortie historique est inchangee
  if Options.ServiceOptions.InterfaceGuids.TryGetValue(FMetaClient.InterfaceName, GuidStr) then
  begin
    try
      CodeType.InterfaceGuid := StringToGuid(GuidStr);
    except
      if FStrict then
        raise EGeneratorError.Create('E-GUID', Format('Invalid GUID "%s" for interface %s', [GuidStr, FMetaClient.InterfaceName]));
    end;
  end;
  for Service in FMetaClient.Services do
    if FClientUnit.FindType(Service.InterfaceName) <> nil then
    begin
      CodeMethod := CodeType.AddFunction(Service.ServiceName, Service.InterfaceName, mvPublic);
      if Options.ServiceOptions.AddXmlDoc then
        GenerateXmlComments(CodeMethod.Comments, 'summary', Service.Description);
    end;
  // IsValide (clientConfig.isValide) est aussi dans l'interface : les appelants tiennent le client par elle
  if Options.ClientConfig.Active and Options.ClientConfig.IsValide then
    CodeType.AddFunction('IsValide', 'Boolean', mvPublic);

  // Generate client class
  CodeType := TCodeTypeDeclaration.Create;
  FClientUnit._Types.Add(CodeType);
  CodeType.Name := FMetaClient.ClientClass;
  CodeType.IsClass := True;
  CodeType.BaseType := TCodeTypeReference.Create('TCustomRestClient');
  CodeType.InterfaceTypes.Add(TCodeTypeReference.Create(FMetaClient.InterfaceName));

  for Service in FMetaClient.Services do
    if FClientUnit.FindType(Service.InterfaceName) <> nil then
    begin
      CodeMethod := CodeType.AddFunction(Service.ServiceName, Service.InterfaceName, mvPublic);
      CodeMethod.AddSnippetFmt('Result := %s.Create(Config)', [Service.ServiceClass]);
    end;

  if Options.ClientConfig.Active then
    GenerateClientConfigMembers(CodeType)
  else
    CodeType.AddConstructor
      .AddSnippetFmt('inherited Create(%s.Create)', [FMetaClient.ConfigClass]);
end;

// Classe de configuration ecrite a la main (M8a) : le constructeur du client prend les parametres declares et les
// passe, avec les litteraux, au constructeur de la classe ; IsValide en option
procedure TOpenApiImporter.GenerateClientConfigMembers(CodeType: TCodeTypeDeclaration);
var
  Cfg: TClientConfigOptions;
  Ctor: TCodeMemberMethod;
  Param: TClientConfigParam;
  Arg: TClientConfigArg;
  Args: string;
begin
  Cfg := Options.ClientConfig;
  Args := '';
  for Arg in Cfg.Args do
  begin
    if Args <> '' then
      Args := Args + ', ';
    if Arg.IsParam then
      Args := Args + Arg.Value
    else
      Args := Args + QuotedStr(Arg.Value);
  end;
  if Cfg.IsValide then
    CodeType.AddFunction('IsValide', 'Boolean', mvPublic).AddSnippet('Result := Config.BaseUrl <> ''''');
  Ctor := CodeType.AddConstructor;
  for Param in Cfg.Params do
    Ctor.AddParameter(Param.Name, Param.TypeName).Modifier := pmConst;
  Ctor.AddSnippetFmt('inherited Create(%s.Create(%s))', [Cfg.ConfigClass, Args]);
  if Cfg.ConfigUnit <> '' then
    AddUsedUnits(FClientUnit, [Cfg.ConfigUnit]);
end;

procedure TOpenApiImporter.GenerateXmlComments(Comments: TList<TCodeComment>; const Tag, Value: string);
begin
  if Value = '' then Exit;

  Comments.Add(TCodeComment.Create(Format('<%s>', [Tag]), TCommentStyle.csDocumentation));
  Comments.Add(TCodeComment.Create(Value, TCommentStyle.csDocumentation));
  Comments.Add(TCodeComment.Create(Format('</%s>', [Tag]), TCommentStyle.csDocumentation));
end;

procedure TOpenApiImporter.GenerateConfig;
var
  CodeType: TCodeTypeDeclaration;
  Method: TCodeMemberMethod;
begin
  // Classe de configuration ecrite a la main : rien a generer (M8a)
  if Options.ClientConfig.Active then
    Exit;
  // Generate config implementation
  CodeType := TCodeTypeDeclaration.Create;
  FClientUnit._Types.Add(CodeType);
  CodeType.Name := FMetaClient.ConfigClass;
  CodeType.IsClass := True;
  CodeType.BaseType := TCodeTypeReference.Create('TCustomRestConfig');

  Method := CodeType.AddConstructor;
  Method.AddSnippet('inherited Create');
  Method.AddSnippetFmt('BaseUrl := ''%s''', [FMetaClient.BaseUrl]);
end;

function TOpenApiImporter.GenerateDTOClass(ObjType: TObjectMetaType): TCodeTypeDeclaration;
var
  CodeType: TCodeTypeDeclaration;
  Prop: TMetaProperty;
begin
  Result := FDtoUnit.FindType(ObjType.TypeName);
  if Result <> nil then Exit;

  CodeType := TCodeTypeDeclaration.Create;
  FDtoUnit._Types.Add(CodeType);
  CodeType.Name := ObjType.TypeName;
  CodeType.IsClass := True;
  if Options.DtoOptions.AddXmlDoc then
    GenerateXmlComments(CodeType.Comments, 'summary', ObjType.Description);

  // Declare fields and properties
  for Prop in ObjType.Props do
    GenerateDTOProperty(CodeType, Prop);

  // Implement JSON serialization
  if not Options.XDataService then
  begin
    GenerateDTOSerialization(ObjType);
    GenerateDTODeserialization(ObjType);
  end;

  DoTypeCreated(CodeType);
  Result := CodeType;
end;

procedure TOpenApiImporter.GenerateDTODeserialization(ObjType: TObjectMetaType);
var
  Prop: TMetaProperty;
  Method: TCodeMemberMethod;
  TryExcept: TCodeTryExceptStatement;
  Condition: TCodeConditionStatement;
  Statements: TCodeStatements;
  TryFinally: TCodeTryFinallyStatement;
  TypeCondition: TCodeConditionStatement;
begin
  // Declare method to convert the TJSONValue to DTO
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := ObjType.FromJsonValueFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create(ObjType.TypeName);
  Method.AddParameter('Source', cJsonValue);

  // check for type
  TypeCondition := TCodeConditionStatement.Create;
  Method.Statements.Add(TypeCondition);
  TypeCondition.Condition := TCodeSnippetExpression.Create('not Json.IsObject(Source)');
  TypeCondition.TrueStatements.AddSnippet('Result := nil');
  TypeCondition.TrueStatements.AddSnippet('Exit');

  // create the instance, protected with try except
  Method.AddSnippetFmt('Result := %s.Create', [ObjType.TypeName]);
  TryExcept := TCodeTryExceptStatement.Create;
  Method.Statements.Add(TryExcept);
  TryExcept.ExceptStatements.AddSnippet('Result.Free');
  TryExcept.ExceptStatements.AddSnippet('raise');

  // Add code to load each property
  if ObjType.Props.Count > 0 then
    Method.DeclareVar('JValue', cJsonValue);
  for Prop in ObjType.Props do
  begin
    Statements := TryExcept.Statements;

    Condition := TCodeConditionStatement.Create;
    Statements.Add(Condition);
    Condition.Condition := TCodeSnippetExpression.Create(
      Format('Json.ObjContains(Source, ''%s'', JValue)', [Prop.RestName]));
    Statements := Condition.TrueStatements;
    Statements.AddSnippetFmt('Result.%s := Self.%s(JValue)',
      [Prop.PropName, Prop.PropType.FromJsonValueFunctionName]);
  end;

  // Create the method to convert the string to DTO
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := ObjType.FromJsonFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create(ObjType.TypeName);
  Method.AddParameter('Source', 'string');

  // create the instance, protected with try finally
  Method.DeclareVar('JValue', cJsonValue);
  Method.AddSnippet('JValue := JsonToJsonValue(Source)');
  TryFinally := TCodeTryFinallyStatement.Create;
  Method.Statements.Add(TryFinally);
  TryFinally.Statements.AddSnippetFmt('Result := %s(JValue)', [ObjType.FromJsonValueFunctionName]);
  TryFinally.FinallyStatements.AddSnippet('JValue.Free');
end;

procedure TOpenApiImporter.GenerateListDeserialization(ListType: TListMetaType);
var
  Method: TCodeMemberMethod;
  ForStatement: TCodeForStatement;
  TryExcept: TCodeTryExceptStatement;
  TypeCondition: TCodeConditionStatement;
  TryFinally: TCodeTryFinallyStatement;
begin
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := ListType.FromJsonValueFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create(ListType.TypeName);
  Method.AddParameter('Source', cJsonValue);

  // check for type
  TypeCondition := TCodeConditionStatement.Create;
  Method.Statements.Add(TypeCondition);
  TypeCondition.Condition := TCodeSnippetExpression.Create('not Json.IsArray(Source)');
  TypeCondition.TrueStatements.AddSnippet('Result := nil');
  TypeCondition.TrueStatements.AddSnippet('Exit');

  // create the instance, protected with try except
  Method.DeclareVar('Index', 'Integer');
  Method.AddSnippetFmt('Result := %s.Create', [ListType.TypeName]);
  TryExcept := TCodeTryExceptStatement.Create;
  Method.Statements.Add(TryExcept);
  TryExcept.ExceptStatements.AddSnippet('Result.Free');
  TryExcept.ExceptStatements.AddSnippet('raise');

  ForStatement := TCodeForStatement.Create;
  TryExcept.Statements.Add(ForStatement);

  ForStatement.VarName := 'Index';
  ForStatement.InitialExpression := TCodeSnippetExpression.Create('0');
  ForStatement.FinalExpression := TCodeSnippetExpression.Create('Json.ArrayLength(Source) - 1');
  ForStatement.Statements.AddSnippetFmt('Result.Add(Self.%s(Json.ArrayGet(Source, Index)))',
    [ListType.ItemType.FromJsonValueFunctionName]);

  // Create the method to convert the string to list
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := ListType.FromJsonFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create(ListType.TypeName);
  Method.AddParameter('Source', 'string');

  // create the instance, protected with try finally
  Method.DeclareVar('JValue', cJsonValue);
  Method.AddSnippet('JValue := JsonToJsonValue(Source)');
  TryFinally := TCodeTryFinallyStatement.Create;
  Method.Statements.Add(TryFinally);
  TryFinally.Statements.AddSnippetFmt('Result := %s(JValue)', [ListType.FromJsonValueFunctionName]);
  TryFinally.FinallyStatements.AddSnippet('JValue.Free');
end;

procedure TOpenApiImporter.GenerateListSerialization(ListType: TListMetaType);
var
  Method: TCodeMemberMethod;
  ForStatement: TCodeForStatement;
  TryExcept: TCodeTryExceptStatement;
  NullCondition: TCodeConditionStatement;
  TryFinally: TCodeTryFinallyStatement;
begin
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := ListType.ToJsonValueFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create(cJsonValue);
  Method.AddParameter('Source', ListType.TypeName);

  // check for nil
  NullCondition := TCodeConditionStatement.Create;
  Method.Statements.Add(NullCondition);
  NullCondition.Condition := TCodeSnippetExpression.Create('not Assigned(Source)');
  NullCondition.TrueStatements.AddSnippet('Result := Json.CreateNull');
  NullCondition.TrueStatements.AddSnippet('Exit');

  // create the instance, protected with try except
  Method.DeclareVar('Index', 'Integer');
  Method.AddSnippet('Result := Json.CreateArray');
  TryExcept := TCodeTryExceptStatement.Create;
  Method.Statements.Add(TryExcept);
  TryExcept.ExceptStatements.AddSnippet('Result.Free');
  TryExcept.ExceptStatements.AddSnippet('raise');

  ForStatement := TCodeForStatement.Create;
  TryExcept.Statements.Add(ForStatement);

  ForStatement.VarName := 'Index';
  ForStatement.InitialExpression := TCodeSnippetExpression.Create('0');
  ForStatement.FinalExpression := TCodeSnippetExpression.Create('Source.Count - 1');
  ForStatement.Statements.AddSnippetFmt('Json.ArrayAdd(Result, Self.%s(Source[Index]))', [ListType.ItemType.ToJsonValueFunctionName]);

  // Create the method to convert the List to string
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := ListType.ToJsonFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create('string');
  Method.AddParameter('Source', ListType.TypeName);

  // create the instance, protected with try except
  Method.DeclareVar('JValue', cJsonValue);
  Method.AddSnippetFmt('JValue := %s(Source)', [ListType.ToJsonValueFunctionName]);
  TryFinally := TCodeTryFinallyStatement.Create;
  Method.Statements.Add(TryFinally);

  TryFinally.Statements.AddSnippet('Result := JsonValueToJson(JValue)');
  TryFinally.FinallyStatements.AddSnippet('JValue.Free');
end;

// Cle JSON (toujours une chaine) a partir de la cle du dictionnaire, et inversement
function DictionaryKeyToJson(Dict: TDictionaryMetaType): string;
begin
  if Dict.KeyType is TIntegerMetaType then
    Result := 'IntToStr(Key)'
  else
    Result := 'Key';
end;

function DictionaryKeyFromJson(Dict: TDictionaryMetaType): string;
begin
  if Dict.KeyType is TIntegerMetaType then
    Result := 'StrToInt(Key)'
  else
    Result := 'Key';
end;

procedure TOpenApiImporter.GenerateDictionarySerialization(Dict: TDictionaryMetaType);
var
  Method: TCodeMemberMethod;
  ForStatement: TCodeForStatement;
  TryExcept: TCodeTryExceptStatement;
  NullCondition: TCodeConditionStatement;
  TryFinally: TCodeTryFinallyStatement;
begin
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := Dict.ToJsonValueFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create(cJsonValue);
  Method.AddParameter('Source', Dict.TypeName);

  NullCondition := TCodeConditionStatement.Create;
  Method.Statements.Add(NullCondition);
  NullCondition.Condition := TCodeSnippetExpression.Create('not Assigned(Source)');
  NullCondition.TrueStatements.AddSnippet('Result := Json.CreateNull');
  NullCondition.TrueStatements.AddSnippet('Exit');

  Method.DeclareVar('Key', Dict.KeyType.TypeName);
  Method.AddSnippet('Result := Json.CreateObject');
  TryExcept := TCodeTryExceptStatement.Create;
  Method.Statements.Add(TryExcept);
  TryExcept.ExceptStatements.AddSnippet('Result.Free');
  TryExcept.ExceptStatements.AddSnippet('raise');

  ForStatement := TCodeForStatement.Create;
  TryExcept.Statements.Add(ForStatement);
  ForStatement.VarName := 'Key';
  ForStatement.InCollection := 'Source.Keys';
  ForStatement.Statements.AddSnippetFmt('Json.ObjAddProp(Result, %s, Self.%s(Source[Key]))',
    [DictionaryKeyToJson(Dict), Dict.ItemType.ToJsonValueFunctionName]);

  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := Dict.ToJsonFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create('string');
  Method.AddParameter('Source', Dict.TypeName);

  Method.DeclareVar('JValue', cJsonValue);
  Method.AddSnippetFmt('JValue := %s(Source)', [Dict.ToJsonValueFunctionName]);
  TryFinally := TCodeTryFinallyStatement.Create;
  Method.Statements.Add(TryFinally);
  TryFinally.Statements.AddSnippet('Result := JsonValueToJson(JValue)');
  TryFinally.FinallyStatements.AddSnippet('JValue.Free');
end;

procedure TOpenApiImporter.GenerateDictionaryDeserialization(Dict: TDictionaryMetaType);
var
  Method: TCodeMemberMethod;
  ForStatement: TCodeForStatement;
  Contains: TCodeConditionStatement;
  TryExcept: TCodeTryExceptStatement;
  TypeCondition: TCodeConditionStatement;
  TryFinally: TCodeTryFinallyStatement;
begin
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := Dict.FromJsonValueFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create(Dict.TypeName);
  Method.AddParameter('Source', cJsonValue);

  TypeCondition := TCodeConditionStatement.Create;
  Method.Statements.Add(TypeCondition);
  TypeCondition.Condition := TCodeSnippetExpression.Create('not Json.IsObject(Source)');
  TypeCondition.TrueStatements.AddSnippet('Result := nil');
  TypeCondition.TrueStatements.AddSnippet('Exit');

  Method.DeclareVar('Key', 'string');
  Method.DeclareVar('JValue', cJsonValue);
  Method.AddSnippetFmt('Result := %s.Create', [Dict.TypeName]);
  TryExcept := TCodeTryExceptStatement.Create;
  Method.Statements.Add(TryExcept);
  TryExcept.ExceptStatements.AddSnippet('Result.Free');
  TryExcept.ExceptStatements.AddSnippet('raise');

  ForStatement := TCodeForStatement.Create;
  TryExcept.Statements.Add(ForStatement);
  ForStatement.VarName := 'Key';
  ForStatement.InCollection := 'Json.ObjKeys(Source)';
  Contains := TCodeConditionStatement.Create;
  ForStatement.Statements.Add(Contains);
  Contains.Condition := TCodeSnippetExpression.Create('Json.ObjContains(Source, Key, JValue)');
  Contains.TrueStatements.AddSnippetFmt('Result.AddOrSetValue(%s, Self.%s(JValue))',
    [DictionaryKeyFromJson(Dict), Dict.ItemType.FromJsonValueFunctionName]);

  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := Dict.FromJsonFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create(Dict.TypeName);
  Method.AddParameter('Source', 'string');

  Method.DeclareVar('JValue', cJsonValue);
  Method.AddSnippet('JValue := JsonToJsonValue(Source)');
  TryFinally := TCodeTryFinallyStatement.Create;
  Method.Statements.Add(TryFinally);
  TryFinally.Statements.AddSnippetFmt('Result := %s(JValue)', [Dict.FromJsonValueFunctionName]);
  TryFinally.FinallyStatements.AddSnippet('JValue.Free');
end;

// Dictionnaire : classe nommee derivee de TDictionary (valeurs simples) ou TObjectDictionary (valeurs gerees, avec un
// constructeur qui prend la propriete des valeurs) ; JSON : un objet dont les cles sont les cles du dictionnaire
function TOpenApiImporter.GenerateDictionaryType(Dict: TDictionaryMetaType): TCodeTypeDeclaration;
var
  CodeType: TCodeTypeDeclaration;
  BaseType: string;
begin
  Result := FDtoUnit.FindType(Dict.TypeName);
  if Result <> nil then Exit;

  if Dict.OwnsValues then
    BaseType := Format('TObjectDictionary<%s, %s>', [Dict.KeyType.TypeName, Dict.ItemType.TypeName])
  else
    BaseType := Format('TDictionary<%s, %s>', [Dict.KeyType.TypeName, Dict.ItemType.TypeName]);

  CodeType := TCodeTypeDeclaration.Create;
  FDtoUnit._Types.Add(CodeType);
  CodeType.Name := Dict.TypeName;
  CodeType.BaseType := TCodeTypeReference.Create(BaseType);
  CodeType.IsClass := True;
  if Dict.OwnsValues then
    CodeType.AddConstructor.AddSnippet('inherited Create([doOwnsValues])');

  FJsonUnit.UseUnit('Generics.Collections');
  if Dict.KeyType is TIntegerMetaType then
    FJsonUnit.UseUnit('SysUtils');
  GenerateDictionarySerialization(Dict);
  GenerateDictionaryDeserialization(Dict);

  DoTypeCreated(CodeType);
  Result := CodeType;
end;

function TOpenApiImporter.GenerateListType(ListType: TListMetaType): TCodeTypeDeclaration;
var
  CodeType: TCodeTypeDeclaration;
  BaseType, Ignored: string;
begin
  Result := FDtoUnit.FindType(ListType.TypeName);
  if Result <> nil then Exit;

  // Classe de liste declaree a la main dans une unite citee par uses.model (externalTypes, par exemple
  // stringList = TStringList) : pas de classe, mais les convertisseurs JSON restent generes
  if Options.DtoOptions.ExternalTypes.TryMap(ListType.TypeName, Ignored) then
  begin
    if not Options.XDataService then
    begin
      GenerateListSerialization(ListType);
      GenerateListDeserialization(ListType);
    end;
    Exit;
  end;

//  if XDataService then
  if True then
  begin
    if ListType is TObjectListMetaType then
      BaseType := Format('TObjectList<%s>', [ListType.ItemType.TypeName])
    else
      BaseType := Format('TList<%s>', [ListType.ItemType.TypeName]);
  end
  else
    if ListType is TObjectListMetaType then
      BaseType := 'TObjectList'
    else
      BaseType := 'TList';

  CodeType := TCodeTypeDeclaration.Create;
  FDtoUnit._Types.Add(CodeType);
  CodeType.Name := ListType.TypeName;
  CodeType.BaseType := TCodeTypeReference.Create(BaseType);
  CodeType.IsClass := True;

  // Implement JSON serialization
  if not Options.XDataService then
  begin
    GenerateListSerialization(ListType);
    GenerateListDeserialization(ListType);
  end;

  DoTypeCreated(CodeType);

  Result := CodeType;
end;

procedure TOpenApiImporter.GenerateDTOProperty(CodeType: TCodeTypeDeclaration; Prop: TMetaProperty);
const
  cBoolean = 'Boolean';
var
  CodeProp: TCodeMemberProperty;
  CodeField: TCodeMemberField;
  GetterName, SetterName: string;
  SetterProc: TCodeMemberMethod;
  CodeCondition: TCodeConditionStatement;
begin
  GetterName := Prop.FieldName;
  SetterName := Prop.FieldName;

  // Define property setters and helper functions
  if Prop.PropType.IsManaged then
  begin
    // Add code related to memory management and object creation
    if Prop.Required then
      CodeType.DefaultCreate.Statements.AddSnippetFmt('%s := %s.Create', [Prop.FieldName, Prop.PropType.TypeName]);
    CodeType.DefaultDestroy.Statements.Insert(0, TCodeSnippetStatement.Create(Format('%s.Free', [Prop.FieldName])));

    SetterName := 'Set' + CleanId(Prop.PropName);
    SetterProc := CodeType.AddProcedure(SetterName, mvPrivate);
    SetterProc.AddParameter('Value', Prop.PropType.TypeName).Modifier := pmConst;

    CodeCondition := TCodeConditionStatement.Create;
    SetterProc.Statements.Add(CodeCondition);
    CodeCondition.Condition := TCodeSnippetExpression.Create(Format('Value <> %s', [Prop.FieldName]));
    CodeCondition.TrueStatements.AddSnippetFmt('%s.Free', [Prop.FieldName]);
    CodeCondition.TrueStatements.AddSnippetFmt('%s := Value', [Prop.FieldName]);
  end
  else
  if not Prop.Required and not Options.XDataService then
  begin
    SetterName := 'Set' + CleanId(Prop.PropName);
    SetterProc := CodeType.AddProcedure(SetterName, mvPrivate);
    SetterProc.AddParameter('Value', Prop.PropType.TypeName).Modifier := pmConst;

    SetterProc.Statements.AddSnippetFmt('%s := Value', [Prop.FieldName]);
    SetterProc.Statements.AddSnippetFmt('%s := True', [Prop.HasValueFieldName]);
  end;

  // Create property and field
  CodeField := CodeType.AddField(Prop.FieldName, Prop.PropType.TypeName, mvPrivate);
  CodeProp := CodeType.AddProperty(Prop.PropName, Prop.PropType.TypeName, GetterName, SetterName, mvPublic);
  if Prop.IsNullable and not Options.XDataService then
  begin
    // Create IsNull field/prop
    CodeType.AddField(Prop.HasValueFieldName, cBoolean, mvPrivate);
    CodeType.AddProperty(Prop.HasValuePropName, cBoolean, Prop.HasValueFieldName, Prop.HasValueFieldName, mvPublic);
  end;

  // Add XData attributes
  if Options.XDataService then
  begin
    if Prop.PropType.IsManaged then
      CodeField.AddAttribute('JsonManaged');
    CodeField.AddAttribute('JsonProperty').AddRawArgument(QuotedStr(Prop.RestName));
  end;

  if Options.DtoOptions.AddXmlDoc then
    GenerateXmlComments(CodeProp.Comments, 'summary', Prop.Description);

  DoPropCreated(CodeProp, CodeField, CodeType);
end;

procedure TOpenApiImporter.GenerateDTOSerialization(ObjType: TObjectMetaType);
var
  Prop: TMetaProperty;
  Method: TCodeMemberMethod;
  TryExcept: TCodeTryExceptStatement;
  Condition: TCodeConditionStatement;
  Statements: TCodeStatements;
  TryFinally: TCodeTryFinallyStatement;
  NullCondition: TCodeConditionStatement;
begin
  // Declare method to convert the DTO to TJSONValue
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := ObjType.ToJsonValueFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create(cJsonValue);
  Method.AddParameter('Source', ObjType.TypeName);

  // check for nil
  NullCondition := TCodeConditionStatement.Create;
  Method.Statements.Add(NullCondition);
  NullCondition.Condition := TCodeSnippetExpression.Create('not Assigned(Source)');
  NullCondition.TrueStatements.AddSnippet('Result := Json.CreateNull');
  NullCondition.TrueStatements.AddSnippet('Exit');

  // create the instance, protected with try except
  Method.AddSnippet('Result := Json.CreateObject');
  TryExcept := TCodeTryExceptStatement.Create;
  Method.Statements.Add(TryExcept);
  TryExcept.ExceptStatements.AddSnippet('Result.Free');
  TryExcept.ExceptStatements.AddSnippet('raise');

  // Add code to load each property
  for Prop in ObjType.Props do
  begin
    Statements := TryExcept.Statements;
    if Prop.IsNullable then
    begin
      Condition := TCodeConditionStatement.Create;
      Statements.Add(Condition);
      Condition.Condition := TCodeSnippetExpression.Create(Format('Source.%s', [Prop.HasValuePropName]));
      Statements := Condition.TrueStatements;
    end
    else
    if not Prop.Required and Prop.PropType.IsManaged then
    begin
      Condition := TCodeConditionStatement.Create;
      Statements.Add(Condition);
      Condition.Condition := TCodeSnippetExpression.Create(Format('Assigned(Source.%s)', [Prop.PropName]));
      Statements := Condition.TrueStatements;
    end;
    Statements.AddSnippetFmt('Json.ObjAddProp(Result, ''%s'', Self.%s(Source.%s))',
      [Prop.RestName, Prop.PropType.ToJsonValueFunctionName, Prop.PropName]);
  end;

  // Create the method to convert the DTO to string
  Method := TCodeMemberMethod.Create;
  JsonConverterType.Members.Add(Method);
  Method.Name := ObjType.ToJsonFunctionName;
  Method.Visibility := mvPublic;
  Method.ReturnType := TCodeTypeReference.Create('string');
  Method.AddParameter('Source', ObjType.TypeName);

  // create the instance, protected with try except
  Method.DeclareVar('JValue', cJsonValue);
  Method.AddSnippetFmt('JValue := %s(Source)', [ObjType.ToJsonValueFunctionName]);
  TryFinally := TCodeTryFinallyStatement.Create;
  Method.Statements.Add(TryFinally);

  TryFinally.Statements.AddSnippet('Result := JsonValueToJson(JValue)');
  TryFinally.FinallyStatements.AddSnippet('JValue.Free');
end;

destructor TOpenApiImporter.Destroy;
begin
  if FOwnsOptions then
    FOptions.Free;
  DestroyCodeUnits;
  inherited;
end;

procedure TOpenApiImporter.DestroyCodeUnits;
begin
  FreeAndNil(FClientUnit);
  FreeAndNil(FDtoUnit);
  FreeAndNil(FJsonUnit);
end;

function TOpenApiImporter.GenerateServiceClass(const TypeName, InterfaceName: string): TCodeTypeDeclaration;
var
  Service: TCodeTypeDeclaration;
begin
  Service := FClientUnit.FindType(TypeName);
  if Service <> nil then Exit(Service);

  Service := TCodeTypeDeclaration.Create;
  FClientUnit._Types.Add(Service);
  Service.IsClass := True;
  Service.BaseType.BaseType := RestServiceType.Name;
  Service.InterfaceTypes.Add(TCodeTypeReference.Create(InterfaceName));
  Service.Name := TypeName;

  DoServiceClassCreated(Service);

  Result := Service;
end;

function TOpenApiImporter.GenerateServiceInterface(MetaService: TMetaService): TCodeTypeDeclaration;
var
  Service: TCodeTypeDeclaration;
  RouteAttr: TCodeAttributeDeclaration;
  GuidStr: string;
begin
  Service := FClientUnit.FindType(MetaService.InterfaceName);
  if Service <> nil then Exit(Service);

  if Options.ServiceOptions.RecordNames and (Options.ServiceOptions.RecordedInterfaces.IndexOf(MetaService.InterfaceName) < 0) then
    Options.ServiceOptions.RecordedInterfaces.Add(MetaService.InterfaceName);
  Service := TCodeTypeDeclaration.Create;
  FClientUnit._Types.Add(Service);
  Service.IsInterface := True;
  Service.BaseType.BaseType := 'IInvokable';
  Service.Name := MetaService.InterfaceName;
  Service.InterfaceGuid := TGUID.NewGuid;
  if Options.ServiceOptions.InterfaceGuids.TryGetValue(MetaService.InterfaceName, GuidStr) then
  begin
    try
      Service.InterfaceGuid := StringToGuid(GuidStr);
    except
      // Mode parametrage : un GUID invalide est une erreur ; mode historique : GUID aleatoire
      if FStrict then
        raise EGeneratorError.Create('E-GUID', Format('Invalid GUID "%s" for interface %s', [GuidStr, MetaService.InterfaceName]));
    end;
  end
  else
  if FStrict then
    raise EGeneratorError.Create('E-GUID', Format('No GUID given for interface %s', [MetaService.InterfaceName]));
  if Options.ServiceOptions.AddXmlDoc then
    GenerateXmlComments(Service.Comments, 'summary', MetaService.Description);

  if Options.XDataService then
  begin
    // Add service contract
    Service.AddAttribute('ServiceContract');

    // Add route attribute
    RouteAttr := TCodeAttributeDeclaration.Create('Route');
    Service.CustomAttributes.Add(RouteAttr);
    RouteAttr.AddRawArgument(QuotedStr(''));
  end;

  DoServiceInterfaceCreated(Service);

  Result := Service;
end;

procedure TOpenApiImporter.DoServiceClassCreated(CodeType: TCodeTypeDeclaration);
begin
  if Assigned(FOnServiceClassCreated) then
    FOnServiceClassCreated(CodeType);
end;

procedure TOpenApiImporter.DoServiceInterfaceCreated(CodeType: TCodeTypeDeclaration);
begin
  if Assigned(FOnServiceInterfaceCreated) then
    FOnServiceInterfaceCreated(CodeType);
end;

procedure TOpenApiImporter.DoMethodCreated(Method: TCodeMemberMethod; Parent: TCodeTypeDeclaration);
begin
  if Assigned(FOnMethodCreated) then
    FOnMethodCreated(Method, Parent);
end;

procedure TOpenApiImporter.DoPropCreated(Prop: TCodeMemberProperty; Field: TCodeMemberField; Parent: TCodeTypeDeclaration);
begin
  if Assigned(FOnPropCreated) then
    FOnPropCreated(Prop, Field, Parent);
end;

procedure TOpenApiImporter.DoTypeCreated(CodeType: TCodeTypeDeclaration);
begin
  if Assigned(FOnTypeCreated) then
    FOnTypeCreated(CodeType);
end;

function TOpenApiImporter.HttpMethodToAttribute(const Method: string): string;
begin
  if Method = 'GET' then
    Result := 'HttpGet'
  else
  if Method = 'PUT' then
    Result := 'HttpPut'
  else
  if Method = 'POST' then
    Result := 'HttpPost'
  else
  if Method = 'DELETE' then
    Result := 'HttpDelete'
  else
  if Method = 'PATCH' then
    Result := 'HttpPatch'
  else
    raise EOpenApiImportException.CreateFmt('Unsupported HTTP method: %s', [Method]);
end;

function TOpenApiImporter.JsonConverterType: TCodeTypeDeclaration;
var
  Converter: TCodeTypeDeclaration;
  ConverterMethod: TCodeMemberMethod;
  ConverterName: string;
begin
  if FJsonConverterType = nil then
  begin
    // nom du convertisseur : TJsonConverter sauf classes.jsonConverter du parametrage
    ConverterName := Options.ClassNames.JsonConverter;
    Converter := FJsonUnit.FindType(ConverterName);
    if Converter = nil then
    begin
      Converter := TCodeTypeDeclaration.Create;
      FJsonUnit._Types.Add(Converter);
      Converter.IsClass := True;
      Converter.BaseType := TCodeTypeReference.Create('TCustomJsonConverter');
      Converter.Name := ConverterName;

      // Register the converter methods in the rest service class
      ConverterMethod := RestServiceType.AddFunction('CreateConverter', 'TCustomJsonConverter', mvProtected);
      ConverterMethod.AddSnippetFmt('Result := %s.Create', [ConverterName]);
      ConverterMethod.Directives := [mdOverride];
      RestServiceType.AddFunction('Converter', ConverterName, mvProtected)
        .AddSnippetFmt('Result := %s(inherited Converter)', [ConverterName]);
    end;
    FJsonConverterType := Converter;
  end;

  Result := FJsonConverterType;
end;

function TOpenApiImporter.GenerateMethodParam(CodeMethod: TCodeMemberMethod; MetaParam: TMetaParam): TCodeParameterDeclaration;
begin
  Result := CodeMethod.AddParameter(MetaParam.CodeName, MetaParam.ParamType.TypeName);

  if MetaParam.Description <> '' then
  begin
    CodeMethod.Comments.Add(TCodeComment.Create(Format('<param name="%s">', [MetaParam.CodeName]), TCommentStyle.csDocumentation));
    CodeMethod.Comments.Add(TCodeComment.Create(MetaParam.Description, TCommentStyle.csDocumentation));
    CodeMethod.Comments.Add(TCodeComment.Create('</param>', TCommentStyle.csDocumentation));
  end;
end;

procedure TOpenApiImporter.RecreateCodeUnits;
begin
  DestroyCodeUnits;
  FClientUnit := TCodeUnit.Create;
  FClientUnit.Name := UnitNameOrDefault(Options.UnitNames.ClientUnit, Options.ClientName + 'Client');

  FDtoUnit := TCodeUnit.Create;
  FDtoUnit.Name := UnitNameOrDefault(Options.UnitNames.ModelUnit, Options.ClientName + 'Dtos');

  FJsonUnit := TCodeUnit.Create;
  FJsonUnit.Name := UnitNameOrDefault(Options.UnitNames.JsonUnit, Options.ClientName + 'Json');
end;

function TOpenApiImporter.RestServiceType: TCodeTypeDeclaration;
var
  CodeType: TCodeTypeDeclaration;
begin
  if FRestServiceType = nil then
  begin
    // nom et ancetre de la classe des services : TRestService et TCustomRestService sauf classes du parametrage
    // (un ancetre ecrit a la main redefinit par exemple CheckError pour tous les services)
    CodeType := TCodeTypeDeclaration.Create;
    FClientUnit._Types.Add(CodeType);
    CodeType.Name := Options.ClassNames.RestService;
    CodeType.IsClass := True;
    CodeType.BaseType := TCodeTypeReference.Create(Options.ClassNames.RestServiceBase);
    if Options.ClassNames.RestServiceUnit <> '' then
      AddUsedUnits(FClientUnit, [Options.ClassNames.RestServiceUnit]);
    FRestServiceType := CodeType;
  end;
  Result := FRestServiceType;
end;

end.
