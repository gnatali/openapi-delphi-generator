unit OpenApiGen.DelphiWriter;

{ Generation du code source Delphi a partir du modele objet de code
  (remplace Bcl.Code.DelphiGenerator de TMS BIZ). Le format de sortie reprend
  a l'identique celui de la bibliotheque d'origine. }

interface

uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.Generics.Defaults,
  OpenApiGen.CodeDom, OpenApiGen.TypeOrder;

type
  TDelphiCodeGenerator = class
  strict private
    FOutput: TStringBuilder;
    FForwardDeclarations: Boolean;
    procedure Line(Indent: Integer; const S: string);
    procedure WriteComments(Comments: TObjectList<TCodeComment>; Indent: Integer);
    procedure WriteAttributes(Attrs: TObjectList<TCodeAttributeDeclaration>; Indent: Integer);
    function AttributeText(Attr: TCodeAttributeDeclaration): string;
    function MethodHeading(Method: TCodeMemberMethod; const OwnerName: string; IsDeclaration: Boolean): string;
    function ParametersText(Method: TCodeMemberMethod): string;
    procedure WriteStatements(Stmts: TCodeStatements; Indent: Integer);
    procedure WriteStatement(Stmt: TCodeStatement; Indent: Integer);
    procedure WriteBlock(Stmts: TCodeStatements; Indent: Integer);
    procedure WriteMember(Member: TCodeTypeMember; Indent: Integer);
    procedure WriteTypeDeclaration(CodeType: TCodeTypeDeclaration);
    procedure WriteClassMembers(CodeType: TCodeTypeDeclaration);
    procedure WriteMethodImplementation(CodeType: TCodeTypeDeclaration; Method: TCodeMemberMethod);
    function HasImplementation(CodeType: TCodeTypeDeclaration): Boolean;
    function HeritageText(CodeType: TCodeTypeDeclaration): string;
    function ExpressionText(Expr: TCodeExpression): string;
    function MethodIsFunction(Method: TCodeMemberMethod): Boolean;
  public
    constructor Create;
    /// <summary>Vrai (defaut) : une declaration anticipee par classe, ordre des types inchange. Faux (D33) : types
    /// ordonnes dependances d'abord, declaration anticipee seulement pour les cycles.</summary>
    property ForwardDeclarations: Boolean read FForwardDeclarations write FForwardDeclarations;
    function GenerateCodeFromUnit(CodeUnit: TCodeUnit): string;
    /// <summary>Indique si le nom est un mot reserve du langage (comparaison insensible a la casse).</summary>
    class function IsReservedWord(const Name: string): Boolean; static;
  end;

implementation

const
  CRLF = #13#10;

  ReservedWords: array[0..71] of string = (
    'and', 'array', 'as', 'asm', 'at', 'automated', 'begin', 'case', 'class', 'const', 'constructor',
    'destructor', 'dispinterface', 'div', 'do', 'downto', 'else', 'end', 'except', 'exports', 'file',
    'finalization', 'finally', 'for', 'function', 'goto', 'if', 'implementation', 'in', 'inherited',
    'initialization', 'inline', 'interface', 'is', 'label', 'library', 'mod', 'nil', 'not', 'object',
    'of', 'on', 'or', 'out', 'packed', 'private', 'procedure', 'program', 'property', 'protected',
    'public', 'published', 'raise', 'record', 'repeat', 'resourcestring', 'set', 'shl', 'shr', 'string',
    'then', 'threadvar', 'to', 'try', 'type', 'unit', 'until', 'uses', 'var', 'while', 'with', 'xor'
  );

var
  GReserved: TDictionary<string, Boolean>;

class function TDelphiCodeGenerator.IsReservedWord(const Name: string): Boolean;
var
  W: string;
begin
  if GReserved = nil then
  begin
    GReserved := TDictionary<string, Boolean>.Create;
    for W in ReservedWords do
      GReserved.AddOrSetValue(W, True);
  end;
  Result := GReserved.ContainsKey(LowerCase(Name));
end;

function SplitLines(const Text: string): TArray<string>;
var
  S: string;
begin
  S := StringReplace(Text, #13#10, #10, [rfReplaceAll]);
  S := StringReplace(S, #13, #10, [rfReplaceAll]);
  // Comme TStringList.Text: un saut de ligne final ne cree pas de ligne vide supplementaire
  if S.EndsWith(#10) then
    S := S.Substring(0, S.Length - 1);
  Result := S.Split([#10]);
end;

{ TDelphiCodeGenerator }

procedure TDelphiCodeGenerator.Line(Indent: Integer; const S: string);
begin
  FOutput.Append(StringOfChar(' ', Indent)).Append(S).Append(CRLF);
end;

procedure TDelphiCodeGenerator.WriteComments(Comments: TObjectList<TCodeComment>; Indent: Integer);
var
  Comment: TCodeComment;
  Text: string;
  Prefix: string;
begin
  for Comment in Comments do
  begin
    if Comment.Style = csDocumentation then
      Prefix := '/// '
    else
      Prefix := '// ';
    for Text in SplitLines(Comment.Text) do
      Line(Indent, Prefix + Text);
  end;
end;

function TDelphiCodeGenerator.AttributeText(Attr: TCodeAttributeDeclaration): string;
var
  I: Integer;
begin
  Result := '[' + Attr.Name;
  if Attr.Arguments.Count > 0 then
  begin
    Result := Result + '(';
    for I := 0 to Attr.Arguments.Count - 1 do
    begin
      if I > 0 then
        Result := Result + ', ';
      Result := Result + Attr.Arguments[I];
    end;
    Result := Result + ')';
  end;
  Result := Result + ']';
end;

procedure TDelphiCodeGenerator.WriteAttributes(Attrs: TObjectList<TCodeAttributeDeclaration>; Indent: Integer);
var
  Attr: TCodeAttributeDeclaration;
begin
  for Attr in Attrs do
    Line(Indent, AttributeText(Attr));
end;

function TDelphiCodeGenerator.MethodIsFunction(Method: TCodeMemberMethod): Boolean;
begin
  Result := not (Method.Kind in [mkConstructor, mkDestructor]) and (Method.ReturnType.BaseType <> '');
end;

function TDelphiCodeGenerator.ParametersText(Method: TCodeMemberMethod): string;
var
  I: Integer;
  Param: TCodeParameterDeclaration;
  Attr: TCodeAttributeDeclaration;
  Part: string;
begin
  Result := '';
  for I := 0 to Method.Parameters.Count - 1 do
  begin
    Param := Method.Parameters[I];
    Part := '';
    for Attr in Param.CustomAttributes do
      Part := Part + AttributeText(Attr) + ' ';
    case Param.Modifier of
      pmConst: Part := Part + 'const ';
      pmVar: Part := Part + 'var ';
      pmOut: Part := Part + 'out ';
    end;
    Part := Part + Param.Name + ': ' + Param.TypeRef.BaseType;
    if I > 0 then
      Result := Result + '; ';
    Result := Result + Part;
  end;
  if Result <> '' then
    Result := '(' + Result + ')';
end;

function TDelphiCodeGenerator.MethodHeading(Method: TCodeMemberMethod; const OwnerName: string;
  IsDeclaration: Boolean): string;
var
  Keyword: string;
begin
  case Method.Kind of
    mkConstructor: Keyword := 'constructor';
    mkDestructor: Keyword := 'destructor';
  else
    if MethodIsFunction(Method) then
      Keyword := 'function'
    else
      Keyword := 'procedure';
  end;

  Result := Keyword + ' ';
  if OwnerName <> '' then
    Result := Result + OwnerName + '.';
  Result := Result + Method.Name;
  Result := Result + ParametersText(Method);
  if MethodIsFunction(Method) then
    Result := Result + ': ' + Method.ReturnType.BaseType;
  Result := Result + ';';

  if IsDeclaration then
  begin
    if mdVirtual in Method.Directives then
      Result := Result + ' virtual;';
    if mdOverride in Method.Directives then
      Result := Result + ' override;';
    if mdReintroduce in Method.Directives then
      Result := Result + ' reintroduce;';
    if mdOverload in Method.Directives then
      Result := Result + ' overload;';
    if mdAbstract in Method.Directives then
      Result := Result + ' abstract;';
  end;
end;

function TDelphiCodeGenerator.ExpressionText(Expr: TCodeExpression): string;
begin
  if Expr is TCodeSnippetExpression then
    Result := TCodeSnippetExpression(Expr).Text
  else
    Result := '';
end;

procedure TDelphiCodeGenerator.WriteBlock(Stmts: TCodeStatements; Indent: Integer);
begin
  // Une seule instruction: pas de begin/end
  if Stmts.Count = 1 then
    WriteStatement(Stmts[0], Indent + 2)
  else
  begin
    Line(Indent, 'begin');
    WriteStatements(Stmts, Indent + 2);
    Line(Indent, 'end;');
  end;
end;

procedure TDelphiCodeGenerator.WriteStatements(Stmts: TCodeStatements; Indent: Integer);
var
  Stmt: TCodeStatement;
begin
  for Stmt in Stmts do
    WriteStatement(Stmt, Indent);
end;

procedure TDelphiCodeGenerator.WriteStatement(Stmt: TCodeStatement; Indent: Integer);
var
  ForStmt: TCodeForStatement;
  CondStmt: TCodeConditionStatement;
  ExceptStmt: TCodeTryExceptStatement;
  FinallyStmt: TCodeTryFinallyStatement;
begin
  if Stmt is TCodeSnippetStatement then
    Line(Indent, TCodeSnippetStatement(Stmt).Text + ';')
  else
  if Stmt is TCodeForStatement then
  begin
    ForStmt := TCodeForStatement(Stmt);
    if ForStmt.InCollection <> '' then
      Line(Indent, Format('for %s in %s do', [ForStmt.VarName, ForStmt.InCollection]))
    else
      Line(Indent, Format('for %s := %s to %s do',
        [ForStmt.VarName, ExpressionText(ForStmt.InitialExpression), ExpressionText(ForStmt.FinalExpression)]));
    WriteBlock(ForStmt.Statements, Indent);
  end
  else
  if Stmt is TCodeConditionStatement then
  begin
    CondStmt := TCodeConditionStatement(Stmt);
    Line(Indent, 'if ' + ExpressionText(CondStmt.Condition) + ' then');
    WriteBlock(CondStmt.TrueStatements, Indent);
  end
  else
  if Stmt is TCodeTryExceptStatement then
  begin
    ExceptStmt := TCodeTryExceptStatement(Stmt);
    Line(Indent, 'try');
    WriteStatements(ExceptStmt.Statements, Indent + 2);
    Line(Indent, 'except');
    WriteStatements(ExceptStmt.ExceptStatements, Indent + 2);
    Line(Indent, 'end;');
  end
  else
  if Stmt is TCodeTryFinallyStatement then
  begin
    FinallyStmt := TCodeTryFinallyStatement(Stmt);
    Line(Indent, 'try');
    WriteStatements(FinallyStmt.Statements, Indent + 2);
    Line(Indent, 'finally');
    WriteStatements(FinallyStmt.FinallyStatements, Indent + 2);
    Line(Indent, 'end;');
  end
  else
    raise Exception.CreateFmt('Unsupported statement type: %s', [Stmt.ClassName]);
end;

procedure TDelphiCodeGenerator.WriteMember(Member: TCodeTypeMember; Indent: Integer);
var
  Prop: TCodeMemberProperty;
  Text: string;
begin
  WriteComments(Member.Comments, Indent);
  WriteAttributes(Member.CustomAttributes, Indent);
  if Member is TCodeMemberField then
    Line(Indent, Member.Name + ': ' + TCodeMemberField(Member).TypeName + ';')
  else
  if Member is TCodeMemberMethod then
    Line(Indent, MethodHeading(TCodeMemberMethod(Member), '', True))
  else
  if Member is TCodeMemberProperty then
  begin
    Prop := TCodeMemberProperty(Member);
    Text := 'property ' + Prop.Name + ': ' + Prop.TypeName;
    if Prop.Getter <> '' then
      Text := Text + ' read ' + Prop.Getter;
    if Prop.Setter <> '' then
      Text := Text + ' write ' + Prop.Setter;
    Line(Indent, Text + ';');
  end;
end;

function TDelphiCodeGenerator.HeritageText(CodeType: TCodeTypeDeclaration): string;
var
  Parts: TList<string>;
  Intf: TCodeTypeReference;
  I: Integer;
begin
  Parts := TList<string>.Create;
  try
    if CodeType.BaseType.BaseType <> '' then
      Parts.Add(CodeType.BaseType.BaseType);
    for Intf in CodeType.InterfaceTypes do
      Parts.Add(Intf.BaseType);
    Result := '';
    for I := 0 to Parts.Count - 1 do
    begin
      if I > 0 then
        Result := Result + ', ';
      Result := Result + Parts[I];
    end;
    if Result <> '' then
      Result := '(' + Result + ')';
  finally
    Parts.Free;
  end;
end;

procedure TDelphiCodeGenerator.WriteClassMembers(CodeType: TCodeTypeDeclaration);
const
  SectionNames: array[TMemberVisibility] of string = ('private', 'protected', 'public', 'published');
var
  Visibility: TMemberVisibility;
  Member: TCodeTypeMember;
  Started: Boolean;
  Pass: Integer;
begin
  for Visibility := Low(TMemberVisibility) to High(TMemberVisibility) do
  begin
    Started := False;
    // Dans une section: champs, puis methodes, puis proprietes
    for Pass := 0 to 2 do
      for Member in CodeType.Members do
      begin
        if Member.Visibility <> Visibility then Continue;
        if ((Pass = 0) and not (Member is TCodeMemberField)) or
           ((Pass = 1) and not (Member is TCodeMemberMethod)) or
           ((Pass = 2) and not (Member is TCodeMemberProperty)) then
          Continue;
        if not Started then
        begin
          Line(2, SectionNames[Visibility]);
          Started := True;
        end;
        WriteMember(Member, 4);
      end;
  end;
end;

procedure TDelphiCodeGenerator.WriteTypeDeclaration(CodeType: TCodeTypeDeclaration);
var
  Member: TCodeTypeMember;
begin
  WriteComments(CodeType.Comments, 2);
  WriteAttributes(CodeType.CustomAttributes, 2);

  if CodeType.IsInterface then
  begin
    Line(2, CodeType.Name + ' = interface' + HeritageText(CodeType));
    if not IsEqualGUID(CodeType.InterfaceGuid, TGUID.Empty) then
      Line(4, '[''' + GUIDToString(CodeType.InterfaceGuid) + ''']');
    for Member in CodeType.Members do
      WriteMember(Member, 4);
  end
  else
  begin
    Line(2, CodeType.Name + ' = class' + HeritageText(CodeType));
    WriteClassMembers(CodeType);
  end;
  Line(2, 'end;');
  Line(2, '');
end;

function TDelphiCodeGenerator.HasImplementation(CodeType: TCodeTypeDeclaration): Boolean;
var
  Member: TCodeTypeMember;
begin
  Result := False;
  if CodeType.IsInterface then Exit;
  for Member in CodeType.Members do
    if Member is TCodeMemberMethod then
      Exit(True);
end;

procedure TDelphiCodeGenerator.WriteMethodImplementation(CodeType: TCodeTypeDeclaration; Method: TCodeMemberMethod);
var
  Variable: TCodeVariableDeclaration;
begin
  Line(0, MethodHeading(Method, CodeType.Name, False));
  if Method.Variables.Count > 0 then
  begin
    Line(0, 'var');
    for Variable in Method.Variables do
      Line(2, Variable.Name + ': ' + Variable.TypeName + ';');
  end;
  Line(0, 'begin');
  WriteStatements(Method.Statements, 2);
  Line(0, 'end;');
  Line(0, '');
end;

constructor TDelphiCodeGenerator.Create;
begin
  inherited Create;
  FForwardDeclarations := True;
end;

function TDelphiCodeGenerator.GenerateCodeFromUnit(CodeUnit: TCodeUnit): string;
var
  Directive: TCodeDirective;
  Alias: TCodeTypeAliasDeclaration;
  CodeType: TCodeTypeDeclaration;
  Member: TCodeTypeMember;
  I: Integer;
  HasForwards: Boolean;
  Order: TTypeOrder;
begin
  if FForwardDeclarations then
  begin
    // Format historique : ordre d'origine, une declaration anticipee par classe
    SetLength(Order.Types, CodeUnit._Types.Count);
    SetLength(Order.NeedsForward, CodeUnit._Types.Count);
    for I := 0 to CodeUnit._Types.Count - 1 do
    begin
      Order.Types[I] := CodeUnit._Types[I];
      Order.NeedsForward[I] := CodeUnit._Types[I].IsClass and not CodeUnit._Types[I].IsInterface;
    end;
  end
  else
    Order := OrderTypes(CodeUnit);
  FOutput := TStringBuilder.Create;
  try
    Line(0, 'unit ' + CodeUnit.Name + ';');
    Line(0, '');

    for Directive in CodeUnit.Directives do
      if Directive is TCodeSnippetDirective then
      begin
        Line(0, TCodeSnippetDirective(Directive).Text);
        Line(0, '');
      end;

    Line(0, 'interface');
    Line(0, '');

    if CodeUnit.UsedUnits.Count > 0 then
    begin
      Line(0, 'uses');
      for I := 0 to CodeUnit.UsedUnits.Count - 1 do
        if I < CodeUnit.UsedUnits.Count - 1 then
          Line(2, CodeUnit.UsedUnits[I] + ', ')
        else
          Line(2, CodeUnit.UsedUnits[I] + ';');
      Line(0, '');
    end;

    if (CodeUnit.Aliases.Count > 0) or (CodeUnit._Types.Count > 0) then
    begin
      Line(0, 'type');

      if CodeUnit.Aliases.Count > 0 then
      begin
        for Alias in CodeUnit.Aliases do
          Line(2, Alias.Name + ' = ' + Alias.TypeRef.BaseType + ';');
        Line(2, '');
      end;

      // Declarations anticipees des classes
      HasForwards := False;
      for I := 0 to High(Order.Types) do
        if Order.NeedsForward[I] then
        begin
          if Order.Types[I].IsInterface then
            Line(2, Order.Types[I].Name + ' = interface;')
          else
            Line(2, Order.Types[I].Name + ' = class;');
          HasForwards := True;
        end;
      if HasForwards then
        Line(2, '');

      for CodeType in Order.Types do
        WriteTypeDeclaration(CodeType);
    end;

    Line(0, 'implementation');
    Line(0, '');

    for CodeType in Order.Types do
      if HasImplementation(CodeType) then
      begin
        Line(0, '{ ' + CodeType.Name + ' }');
        Line(0, '');
        for Member in CodeType.Members do
          if Member is TCodeMemberMethod then
            WriteMethodImplementation(CodeType, TCodeMemberMethod(Member));
      end;

    Line(0, 'end.');
    Result := FOutput.ToString;
  finally
    FreeAndNil(FOutput);
  end;
end;

initialization

finalization
  GReserved.Free;

end.
