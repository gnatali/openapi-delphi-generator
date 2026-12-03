unit OpenApiGen.TypeOrder;

(* Ordre des types d'une unite et declarations anticipees (decision D33, jalon M5).

  Sans declarations anticipees systematiques, un type doit etre declare apres ceux qu'il utilise :
  les types sont ordonnes en post-ordre (dependances avant dependants, ordre d'origine conserve quand
  il convient deja). Un cycle ne peut pas etre ordonne : le type vers lequel revient l'arete du cycle
  garde une declaration anticipee (Nom = class;). Une reference d'un type a lui-meme n'est pas un cycle.

  Les dependances sont lues dans les noms de types de la section interface : ancetre, interfaces
  implementees, champs, proprietes, parametres et resultats des methodes. *)

interface

uses
  System.SysUtils,
  OpenApiGen.CodeDom;

type
  TTypeOrder = record
    /// <summary>Les types de l'unite, dependances d'abord.</summary>
    Types: TArray<TCodeTypeDeclaration>;
    /// <summary>Pour chaque type de Types : une declaration anticipee est necessaire (cycle).</summary>
    NeedsForward: TArray<Boolean>;
  end;

function OrderTypes(CodeUnit: TCodeUnit): TTypeOrder;

implementation

uses
  System.Generics.Collections;

procedure CollectIdentifiers(const TypeName: string; Known: TDictionary<string, Integer>; Deps: TList<Integer>);
var
  I, Start: Integer;
  Name: string;
  Index: Integer;
begin
  I := 1;
  while I <= Length(TypeName) do
  begin
    if CharInSet(TypeName[I], ['A'..'Z', 'a'..'z', '_']) then
    begin
      Start := I;
      while (I <= Length(TypeName)) and CharInSet(TypeName[I], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
        Inc(I);
      Name := Copy(TypeName, Start, I - Start);
      if Known.TryGetValue(LowerCase(Name), Index) and (not Deps.Contains(Index)) then
        Deps.Add(Index);
    end
    else
      Inc(I);
  end;
end;

procedure TypeDependencies(CodeType: TCodeTypeDeclaration; Known: TDictionary<string, Integer>; Deps: TList<Integer>);
var
  Member: TCodeTypeMember;
  Param: TCodeParameterDeclaration;
  Ref: TCodeTypeReference;
begin
  if CodeType.BaseType <> nil then
    CollectIdentifiers(CodeType.BaseType.BaseType, Known, Deps);
  for Ref in CodeType.InterfaceTypes do
    CollectIdentifiers(Ref.BaseType, Known, Deps);
  for Member in CodeType.Members do
  begin
    if Member is TCodeMemberField then
      CollectIdentifiers(TCodeMemberField(Member).TypeName, Known, Deps)
    else if Member is TCodeMemberProperty then
      CollectIdentifiers(TCodeMemberProperty(Member).TypeName, Known, Deps)
    else if Member is TCodeMemberMethod then
    begin
      if TCodeMemberMethod(Member).ReturnType <> nil then
        CollectIdentifiers(TCodeMemberMethod(Member).ReturnType.BaseType, Known, Deps);
      for Param in TCodeMemberMethod(Member).Parameters do
        CollectIdentifiers(Param.TypeRef.BaseType, Known, Deps);
    end;
  end;
end;

function OrderTypes(CodeUnit: TCodeUnit): TTypeOrder;
var
  Count, I: Integer;
  Known: TDictionary<string, Integer>;
  Deps: TObjectList<TList<Integer>>;
  State: TArray<Integer>; // 0 = non visite, 1 = en cours, 2 = termine
  Forward: TArray<Boolean>;
  Order: TList<Integer>;

  procedure Visit(Index: Integer);
  var
    Dep: Integer;
  begin
    State[Index] := 1;
    for Dep in Deps[Index] do
    begin
      if Dep = Index then
        Continue;
      if State[Dep] = 0 then
        Visit(Dep)
      else if State[Dep] = 1 then
        Forward[Dep] := True; // l'arete revient vers un type encore en cours de declaration : cycle
    end;
    State[Index] := 2;
    Order.Add(Index);
  end;

begin
  Count := CodeUnit._Types.Count;
  Known := TDictionary<string, Integer>.Create;
  Deps := TObjectList<TList<Integer>>.Create(True);
  Order := TList<Integer>.Create;
  try
    for I := 0 to Count - 1 do
      Known.AddOrSetValue(LowerCase(CodeUnit._Types[I].Name), I);
    for I := 0 to Count - 1 do
    begin
      Deps.Add(TList<Integer>.Create);
      TypeDependencies(CodeUnit._Types[I], Known, Deps[I]);
    end;
    SetLength(State, Count);
    SetLength(Forward, Count);
    for I := 0 to Count - 1 do
      if State[I] = 0 then
        Visit(I);

    SetLength(Result.Types, Count);
    SetLength(Result.NeedsForward, Count);
    for I := 0 to Count - 1 do
    begin
      Result.Types[I] := CodeUnit._Types[Order[I]];
      Result.NeedsForward[I] := Forward[Order[I]];
    end;
  finally
    Order.Free;
    Deps.Free;
    Known.Free;
  end;
end;

end.
