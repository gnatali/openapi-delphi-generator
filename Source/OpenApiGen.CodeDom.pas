unit OpenApiGen.CodeDom;

{ Modele objet de code Delphi (unites, types, membres, instructions).
  Remplace Bcl.Code.MetaClasses de TMS BIZ: seules les constructions utilisees
  par le generateur sont implementees. }

interface

uses
  System.SysUtils, System.Generics.Collections;

type
  TMemberVisibility = (mvPrivate, mvProtected, mvPublic, mvPublished);

  TMethodDirective = (mdOverride, mdVirtual, mdReintroduce, mdOverload, mdAbstract);
  TMethodDirectives = set of TMethodDirective;

  TParameterModifier = (pmNone, pmConst, pmVar, pmOut);

  TCommentStyle = (csLine, csDocumentation);

  TMethodKind = (mkProcedure, mkFunction, mkConstructor, mkDestructor);

  { Divers }

  TCodeComment = class
  private
    FText: string;
    FStyle: TCommentStyle;
  public
    constructor Create(const AText: string; AStyle: TCommentStyle = csLine);
    property Text: string read FText write FText;
    property Style: TCommentStyle read FStyle write FStyle;
  end;

  TCodeTypeReference = class
  private
    FBaseType: string;
  public
    constructor Create(const ABaseType: string = '');
    property BaseType: string read FBaseType write FBaseType;
  end;

  TCodeAttributeDeclaration = class
  private
    FName: string;
    FArguments: TList<string>;
  public
    constructor Create(const AName: string);
    destructor Destroy; override;
    /// <summary>Ajoute un argument tel quel (deja formate en code Delphi).</summary>
    procedure AddRawArgument(const Value: string);
    property Name: string read FName write FName;
    property Arguments: TList<string> read FArguments;
  end;

  { Expressions et instructions }

  TCodeExpression = class
  end;

  TCodeSnippetExpression = class(TCodeExpression)
  private
    FText: string;
  public
    constructor Create(const AText: string);
    property Text: string read FText write FText;
  end;

  TCodeStatement = class
  end;

  TCodeStatements = class(TObjectList<TCodeStatement>)
  public
    constructor Create;
    procedure AddSnippet(const Text: string);
    procedure AddSnippetFmt(const Fmt: string; const Args: array of const);
  end;

  TCodeSnippetStatement = class(TCodeStatement)
  private
    FText: string;
  public
    constructor Create(const AText: string);
    property Text: string read FText write FText;
  end;

  TCodeForStatement = class(TCodeStatement)
  private
    FVarName: string;
    FInitialExpression: TCodeExpression;
    FFinalExpression: TCodeExpression;
    FInCollection: string;
    FStatements: TCodeStatements;
    procedure SetInitialExpression(const Value: TCodeExpression);
    procedure SetFinalExpression(const Value: TCodeExpression);
  public
    constructor Create;
    destructor Destroy; override;
    property VarName: string read FVarName write FVarName;
    property InitialExpression: TCodeExpression read FInitialExpression write SetInitialExpression;
    property FinalExpression: TCodeExpression read FFinalExpression write SetFinalExpression;
    /// <summary>Si renseigne : boucle "for VarName in InCollection do" (les expressions initiale et finale sont ignorees).</summary>
    property InCollection: string read FInCollection write FInCollection;
    property Statements: TCodeStatements read FStatements;
  end;

  TCodeConditionStatement = class(TCodeStatement)
  private
    FCondition: TCodeExpression;
    FTrueStatements: TCodeStatements;
    procedure SetCondition(const Value: TCodeExpression);
  public
    constructor Create;
    destructor Destroy; override;
    property Condition: TCodeExpression read FCondition write SetCondition;
    property TrueStatements: TCodeStatements read FTrueStatements;
  end;

  TCodeTryExceptStatement = class(TCodeStatement)
  private
    FStatements: TCodeStatements;
    FExceptStatements: TCodeStatements;
  public
    constructor Create;
    destructor Destroy; override;
    property Statements: TCodeStatements read FStatements;
    property ExceptStatements: TCodeStatements read FExceptStatements;
  end;

  TCodeTryFinallyStatement = class(TCodeStatement)
  private
    FStatements: TCodeStatements;
    FFinallyStatements: TCodeStatements;
  public
    constructor Create;
    destructor Destroy; override;
    property Statements: TCodeStatements read FStatements;
    property FinallyStatements: TCodeStatements read FFinallyStatements;
  end;

  { Membres }

  TCodeParameterDeclaration = class
  private
    FName: string;
    FTypeRef: TCodeTypeReference;
    FModifier: TParameterModifier;
    FCustomAttributes: TObjectList<TCodeAttributeDeclaration>;
  public
    constructor Create(const AName, ATypeName: string);
    destructor Destroy; override;
    function AddAttribute(const AName: string): TCodeAttributeDeclaration;
    property Name: string read FName write FName;
    property TypeRef: TCodeTypeReference read FTypeRef;
    property Modifier: TParameterModifier read FModifier write FModifier;
    property CustomAttributes: TObjectList<TCodeAttributeDeclaration> read FCustomAttributes;
  end;

  TCodeTypeMember = class
  private
    FName: string;
    FVisibility: TMemberVisibility;
    FComments: TObjectList<TCodeComment>;
    FCustomAttributes: TObjectList<TCodeAttributeDeclaration>;
  public
    constructor Create;
    destructor Destroy; override;
    function AddAttribute(const AName: string): TCodeAttributeDeclaration;
    property Name: string read FName write FName;
    property Visibility: TMemberVisibility read FVisibility write FVisibility;
    property Comments: TObjectList<TCodeComment> read FComments;
    property CustomAttributes: TObjectList<TCodeAttributeDeclaration> read FCustomAttributes;
  end;

  TCodeMemberField = class(TCodeTypeMember)
  private
    FTypeName: string;
  public
    property TypeName: string read FTypeName write FTypeName;
  end;

  TCodeMemberProperty = class(TCodeTypeMember)
  private
    FTypeName: string;
    FGetter: string;
    FSetter: string;
  public
    property TypeName: string read FTypeName write FTypeName;
    property Getter: string read FGetter write FGetter;
    property Setter: string read FSetter write FSetter;
  end;

  TCodeVariableDeclaration = class
  private
    FName: string;
    FTypeName: string;
  public
    constructor Create(const AName, ATypeName: string);
    property Name: string read FName;
    property TypeName: string read FTypeName;
  end;

  TCodeMemberMethod = class(TCodeTypeMember)
  private
    FKind: TMethodKind;
    FParameters: TObjectList<TCodeParameterDeclaration>;
    FReturnType: TCodeTypeReference;
    FStatements: TCodeStatements;
    FVariables: TObjectList<TCodeVariableDeclaration>;
    FDirectives: TMethodDirectives;
    procedure SetReturnType(const Value: TCodeTypeReference);
  public
    constructor Create;
    destructor Destroy; override;
    function AddParameter(const AName, ATypeName: string): TCodeParameterDeclaration;
    procedure DeclareVar(const AName, ATypeName: string);
    function IndexOfVar(const AName: string): Integer;
    procedure AddSnippet(const Text: string);
    procedure AddSnippetFmt(const Fmt: string; const Args: array of const);
    property Kind: TMethodKind read FKind write FKind;
    property Parameters: TObjectList<TCodeParameterDeclaration> read FParameters;
    /// <summary>Type de retour; un BaseType vide designe une procedure.</summary>
    property ReturnType: TCodeTypeReference read FReturnType write SetReturnType;
    property Statements: TCodeStatements read FStatements;
    property Variables: TObjectList<TCodeVariableDeclaration> read FVariables;
    property Directives: TMethodDirectives read FDirectives write FDirectives;
  end;

  { Types et unites }

  TCodeTypeDeclaration = class
  private
    FName: string;
    FIsClass: Boolean;
    FIsInterface: Boolean;
    FBaseType: TCodeTypeReference;
    FInterfaceTypes: TObjectList<TCodeTypeReference>;
    FMembers: TObjectList<TCodeTypeMember>;
    FComments: TObjectList<TCodeComment>;
    FCustomAttributes: TObjectList<TCodeAttributeDeclaration>;
    FInterfaceGuid: TGUID;
    procedure SetBaseType(const Value: TCodeTypeReference);
    function FindMethodOfKind(AKind: TMethodKind): TCodeMemberMethod;
    function CountLeadingConstructionMembers: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    function AddAttribute(const AName: string): TCodeAttributeDeclaration;
    function AddProcedure(const AName: string; AVisibility: TMemberVisibility = mvPublic): TCodeMemberMethod;
    function AddFunction(const AName, AReturnType: string; AVisibility: TMemberVisibility = mvPublic): TCodeMemberMethod;
    function AddConstructor(AVisibility: TMemberVisibility = mvPublic): TCodeMemberMethod;
    function AddField(const AName, ATypeName: string; AVisibility: TMemberVisibility = mvPublic): TCodeMemberField;
    function AddProperty(const AName, ATypeName, AGetter, ASetter: string;
      AVisibility: TMemberVisibility = mvPublic): TCodeMemberProperty;
    /// <summary>Constructeur "Create" par defaut (cree au besoin, avec "inherited").</summary>
    function DefaultCreate: TCodeMemberMethod;
    /// <summary>Destructeur "Destroy" par defaut (cree au besoin, avec "inherited").</summary>
    function DefaultDestroy: TCodeMemberMethod;
    property Name: string read FName write FName;
    property IsClass: Boolean read FIsClass write FIsClass;
    property IsInterface: Boolean read FIsInterface write FIsInterface;
    property BaseType: TCodeTypeReference read FBaseType write SetBaseType;
    property InterfaceTypes: TObjectList<TCodeTypeReference> read FInterfaceTypes;
    property Members: TObjectList<TCodeTypeMember> read FMembers;
    property Comments: TObjectList<TCodeComment> read FComments;
    property CustomAttributes: TObjectList<TCodeAttributeDeclaration> read FCustomAttributes;
    property InterfaceGuid: TGUID read FInterfaceGuid write FInterfaceGuid;
  end;

  TCodeTypeAliasDeclaration = class
  private
    FName: string;
    FTypeRef: TCodeTypeReference;
  public
    constructor Create(const AName: string; ATypeRef: TCodeTypeReference);
    destructor Destroy; override;
    property Name: string read FName write FName;
    property TypeRef: TCodeTypeReference read FTypeRef;
  end;

  TCodeDirective = class
  end;

  TCodeSnippetDirective = class(TCodeDirective)
  private
    FText: string;
  public
    constructor Create(const AText: string);
    property Text: string read FText write FText;
  end;

  TCodeUnit = class
  private
    FName: string;
    FUsedUnits: TList<string>;
    FDirectives: TObjectList<TCodeDirective>;
    FTypes: TObjectList<TCodeTypeDeclaration>;
    FAliases: TObjectList<TCodeTypeAliasDeclaration>;
  public
    constructor Create;
    destructor Destroy; override;
    procedure UseUnit(const AName: string);
    function FindType(const AName: string): TCodeTypeDeclaration;
    function FindAlias(const AName: string): TCodeTypeAliasDeclaration;
    property Name: string read FName write FName;
    property UsedUnits: TList<string> read FUsedUnits;
    property Directives: TObjectList<TCodeDirective> read FDirectives;
    property _Types: TObjectList<TCodeTypeDeclaration> read FTypes;
    property Aliases: TObjectList<TCodeTypeAliasDeclaration> read FAliases;
  end;

implementation

{ TCodeComment }

constructor TCodeComment.Create(const AText: string; AStyle: TCommentStyle);
begin
  inherited Create;
  FText := AText;
  FStyle := AStyle;
end;

{ TCodeTypeReference }

constructor TCodeTypeReference.Create(const ABaseType: string);
begin
  inherited Create;
  FBaseType := ABaseType;
end;

{ TCodeAttributeDeclaration }

constructor TCodeAttributeDeclaration.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
  FArguments := TList<string>.Create;
end;

destructor TCodeAttributeDeclaration.Destroy;
begin
  FArguments.Free;
  inherited;
end;

procedure TCodeAttributeDeclaration.AddRawArgument(const Value: string);
begin
  FArguments.Add(Value);
end;

{ TCodeSnippetExpression }

constructor TCodeSnippetExpression.Create(const AText: string);
begin
  inherited Create;
  FText := AText;
end;

{ TCodeStatements }

constructor TCodeStatements.Create;
begin
  inherited Create(True);
end;

procedure TCodeStatements.AddSnippet(const Text: string);
begin
  Add(TCodeSnippetStatement.Create(Text));
end;

procedure TCodeStatements.AddSnippetFmt(const Fmt: string; const Args: array of const);
begin
  Add(TCodeSnippetStatement.Create(Format(Fmt, Args)));
end;

{ TCodeSnippetStatement }

constructor TCodeSnippetStatement.Create(const AText: string);
begin
  inherited Create;
  FText := AText;
end;

{ TCodeForStatement }

constructor TCodeForStatement.Create;
begin
  inherited Create;
  FStatements := TCodeStatements.Create;
end;

destructor TCodeForStatement.Destroy;
begin
  FStatements.Free;
  FFinalExpression.Free;
  FInitialExpression.Free;
  inherited;
end;

procedure TCodeForStatement.SetInitialExpression(const Value: TCodeExpression);
begin
  if Value <> FInitialExpression then
  begin
    FInitialExpression.Free;
    FInitialExpression := Value;
  end;
end;

procedure TCodeForStatement.SetFinalExpression(const Value: TCodeExpression);
begin
  if Value <> FFinalExpression then
  begin
    FFinalExpression.Free;
    FFinalExpression := Value;
  end;
end;

{ TCodeConditionStatement }

constructor TCodeConditionStatement.Create;
begin
  inherited Create;
  FTrueStatements := TCodeStatements.Create;
end;

destructor TCodeConditionStatement.Destroy;
begin
  FTrueStatements.Free;
  FCondition.Free;
  inherited;
end;

procedure TCodeConditionStatement.SetCondition(const Value: TCodeExpression);
begin
  if Value <> FCondition then
  begin
    FCondition.Free;
    FCondition := Value;
  end;
end;

{ TCodeTryExceptStatement }

constructor TCodeTryExceptStatement.Create;
begin
  inherited Create;
  FStatements := TCodeStatements.Create;
  FExceptStatements := TCodeStatements.Create;
end;

destructor TCodeTryExceptStatement.Destroy;
begin
  FExceptStatements.Free;
  FStatements.Free;
  inherited;
end;

{ TCodeTryFinallyStatement }

constructor TCodeTryFinallyStatement.Create;
begin
  inherited Create;
  FStatements := TCodeStatements.Create;
  FFinallyStatements := TCodeStatements.Create;
end;

destructor TCodeTryFinallyStatement.Destroy;
begin
  FFinallyStatements.Free;
  FStatements.Free;
  inherited;
end;

{ TCodeParameterDeclaration }

constructor TCodeParameterDeclaration.Create(const AName, ATypeName: string);
begin
  inherited Create;
  FName := AName;
  FTypeRef := TCodeTypeReference.Create(ATypeName);
  FCustomAttributes := TObjectList<TCodeAttributeDeclaration>.Create(True);
end;

destructor TCodeParameterDeclaration.Destroy;
begin
  FCustomAttributes.Free;
  FTypeRef.Free;
  inherited;
end;

function TCodeParameterDeclaration.AddAttribute(const AName: string): TCodeAttributeDeclaration;
begin
  Result := TCodeAttributeDeclaration.Create(AName);
  FCustomAttributes.Add(Result);
end;

{ TCodeTypeMember }

constructor TCodeTypeMember.Create;
begin
  inherited Create;
  FComments := TObjectList<TCodeComment>.Create(True);
  FCustomAttributes := TObjectList<TCodeAttributeDeclaration>.Create(True);
  FVisibility := mvPublic;
end;

destructor TCodeTypeMember.Destroy;
begin
  FCustomAttributes.Free;
  FComments.Free;
  inherited;
end;

function TCodeTypeMember.AddAttribute(const AName: string): TCodeAttributeDeclaration;
begin
  Result := TCodeAttributeDeclaration.Create(AName);
  FCustomAttributes.Add(Result);
end;

{ TCodeVariableDeclaration }

constructor TCodeVariableDeclaration.Create(const AName, ATypeName: string);
begin
  inherited Create;
  FName := AName;
  FTypeName := ATypeName;
end;

{ TCodeMemberMethod }

constructor TCodeMemberMethod.Create;
begin
  inherited Create;
  FKind := mkProcedure;
  FParameters := TObjectList<TCodeParameterDeclaration>.Create(True);
  FReturnType := TCodeTypeReference.Create;
  FStatements := TCodeStatements.Create;
  FVariables := TObjectList<TCodeVariableDeclaration>.Create(True);
end;

destructor TCodeMemberMethod.Destroy;
begin
  FVariables.Free;
  FStatements.Free;
  FReturnType.Free;
  FParameters.Free;
  inherited;
end;

procedure TCodeMemberMethod.SetReturnType(const Value: TCodeTypeReference);
begin
  if Value <> FReturnType then
  begin
    FReturnType.Free;
    FReturnType := Value;
  end;
end;

function TCodeMemberMethod.AddParameter(const AName, ATypeName: string): TCodeParameterDeclaration;
begin
  Result := TCodeParameterDeclaration.Create(AName, ATypeName);
  FParameters.Add(Result);
end;

procedure TCodeMemberMethod.DeclareVar(const AName, ATypeName: string);
begin
  FVariables.Add(TCodeVariableDeclaration.Create(AName, ATypeName));
end;

function TCodeMemberMethod.IndexOfVar(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to FVariables.Count - 1 do
    if SameText(FVariables[I].Name, AName) then
      Exit(I);
  Result := -1;
end;

procedure TCodeMemberMethod.AddSnippet(const Text: string);
begin
  FStatements.AddSnippet(Text);
end;

procedure TCodeMemberMethod.AddSnippetFmt(const Fmt: string; const Args: array of const);
begin
  FStatements.AddSnippetFmt(Fmt, Args);
end;

{ TCodeTypeDeclaration }

constructor TCodeTypeDeclaration.Create;
begin
  inherited Create;
  FBaseType := TCodeTypeReference.Create;
  FInterfaceTypes := TObjectList<TCodeTypeReference>.Create(True);
  FMembers := TObjectList<TCodeTypeMember>.Create(True);
  FComments := TObjectList<TCodeComment>.Create(True);
  FCustomAttributes := TObjectList<TCodeAttributeDeclaration>.Create(True);
  FInterfaceGuid := TGUID.Empty;
end;

destructor TCodeTypeDeclaration.Destroy;
begin
  FCustomAttributes.Free;
  FComments.Free;
  FMembers.Free;
  FInterfaceTypes.Free;
  FBaseType.Free;
  inherited;
end;

procedure TCodeTypeDeclaration.SetBaseType(const Value: TCodeTypeReference);
begin
  if Value <> FBaseType then
  begin
    FBaseType.Free;
    FBaseType := Value;
  end;
end;

function TCodeTypeDeclaration.AddAttribute(const AName: string): TCodeAttributeDeclaration;
begin
  Result := TCodeAttributeDeclaration.Create(AName);
  FCustomAttributes.Add(Result);
end;

function TCodeTypeDeclaration.AddProcedure(const AName: string; AVisibility: TMemberVisibility): TCodeMemberMethod;
begin
  Result := TCodeMemberMethod.Create;
  Result.Name := AName;
  Result.Visibility := AVisibility;
  FMembers.Add(Result);
end;

function TCodeTypeDeclaration.AddFunction(const AName, AReturnType: string; AVisibility: TMemberVisibility): TCodeMemberMethod;
begin
  Result := AddProcedure(AName, AVisibility);
  Result.ReturnType.BaseType := AReturnType;
  Result.Kind := mkFunction;
end;

function TCodeTypeDeclaration.AddConstructor(AVisibility: TMemberVisibility): TCodeMemberMethod;
begin
  Result := AddProcedure('Create', AVisibility);
  Result.Kind := mkConstructor;
end;

function TCodeTypeDeclaration.AddField(const AName, ATypeName: string; AVisibility: TMemberVisibility): TCodeMemberField;
begin
  Result := TCodeMemberField.Create;
  Result.Name := AName;
  Result.TypeName := ATypeName;
  Result.Visibility := AVisibility;
  FMembers.Add(Result);
end;

function TCodeTypeDeclaration.AddProperty(const AName, ATypeName, AGetter, ASetter: string;
  AVisibility: TMemberVisibility): TCodeMemberProperty;
begin
  Result := TCodeMemberProperty.Create;
  Result.Name := AName;
  Result.TypeName := ATypeName;
  Result.Getter := AGetter;
  Result.Setter := ASetter;
  Result.Visibility := AVisibility;
  FMembers.Add(Result);
end;

function TCodeTypeDeclaration.FindMethodOfKind(AKind: TMethodKind): TCodeMemberMethod;
var
  Member: TCodeTypeMember;
begin
  for Member in FMembers do
    if (Member is TCodeMemberMethod) and (TCodeMemberMethod(Member).Kind = AKind) then
      Exit(TCodeMemberMethod(Member));
  Result := nil;
end;

// Les constructeurs et destructeurs par defaut sont places en tete des membres
function TCodeTypeDeclaration.CountLeadingConstructionMembers: Integer;
begin
  Result := 0;
  while (Result < FMembers.Count) and (FMembers[Result] is TCodeMemberMethod) and
    (TCodeMemberMethod(FMembers[Result]).Kind in [mkConstructor, mkDestructor]) do
    Inc(Result);
end;

function TCodeTypeDeclaration.DefaultCreate: TCodeMemberMethod;
begin
  Result := FindMethodOfKind(mkConstructor);
  if Result = nil then
  begin
    Result := TCodeMemberMethod.Create;
    Result.Name := 'Create';
    Result.Kind := mkConstructor;
    Result.Visibility := mvPublic;
    Result.AddSnippet('inherited');
    FMembers.Insert(0, Result);
  end;
end;

function TCodeTypeDeclaration.DefaultDestroy: TCodeMemberMethod;
begin
  Result := FindMethodOfKind(mkDestructor);
  if Result = nil then
  begin
    Result := TCodeMemberMethod.Create;
    Result.Name := 'Destroy';
    Result.Kind := mkDestructor;
    Result.Visibility := mvPublic;
    Result.Directives := [mdOverride];
    Result.AddSnippet('inherited');
    FMembers.Insert(CountLeadingConstructionMembers, Result);
  end;
end;

{ TCodeTypeAliasDeclaration }

constructor TCodeTypeAliasDeclaration.Create(const AName: string; ATypeRef: TCodeTypeReference);
begin
  inherited Create;
  FName := AName;
  FTypeRef := ATypeRef;
end;

destructor TCodeTypeAliasDeclaration.Destroy;
begin
  FTypeRef.Free;
  inherited;
end;

{ TCodeSnippetDirective }

constructor TCodeSnippetDirective.Create(const AText: string);
begin
  inherited Create;
  FText := AText;
end;

{ TCodeUnit }

constructor TCodeUnit.Create;
begin
  inherited Create;
  FUsedUnits := TList<string>.Create;
  FDirectives := TObjectList<TCodeDirective>.Create(True);
  FTypes := TObjectList<TCodeTypeDeclaration>.Create(True);
  FAliases := TObjectList<TCodeTypeAliasDeclaration>.Create(True);
end;

destructor TCodeUnit.Destroy;
begin
  FAliases.Free;
  FTypes.Free;
  FDirectives.Free;
  FUsedUnits.Free;
  inherited;
end;

procedure TCodeUnit.UseUnit(const AName: string);
begin
  if not FUsedUnits.Contains(AName) then
    FUsedUnits.Add(AName);
end;

function TCodeUnit.FindType(const AName: string): TCodeTypeDeclaration;
var
  CodeType: TCodeTypeDeclaration;
begin
  for CodeType in FTypes do
    if SameText(CodeType.Name, AName) then
      Exit(CodeType);
  Result := nil;
end;

function TCodeUnit.FindAlias(const AName: string): TCodeTypeAliasDeclaration;
var
  Alias: TCodeTypeAliasDeclaration;
begin
  for Alias in FAliases do
    if SameText(Alias.Name, AName) then
      Exit(Alias);
  Result := nil;
end;

end.
