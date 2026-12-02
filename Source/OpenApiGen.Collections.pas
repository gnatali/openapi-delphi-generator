unit OpenApiGen.Collections;

{ Collections minimales utilisees par le generateur (remplace Bcl.Collections de TMS BIZ). }

interface

uses
  System.SysUtils, System.Generics.Collections;

type
  /// <summary>Dictionnaire de cles texte qui conserve l'ordre d'insertion.</summary>
  TOrderedMap<T> = class
  strict private
    FItems: TList<TPair<string, T>>;
    FIndex: TDictionary<string, Integer>;
    procedure RebuildIndex;
  strict protected
    procedure FreeValue(const Value: T); virtual;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const Key: string; const Value: T);
    procedure Delete(Index: Integer);
    procedure Clear;
    function Count: Integer;
    function ContainsKey(const Key: string): Boolean;
    function TryGetValue(const Key: string; out Value: T): Boolean;
    function GetKey(Index: Integer): string;
    function GetValue(Index: Integer): T;
    function GetEnumerator: TList<TPair<string, T>>.TEnumerator;
    property Keys[Index: Integer]: string read GetKey;
    property Values[Index: Integer]: T read GetValue;
  end;

  /// <summary>Dictionnaire ordonne qui possede (libere) ses valeurs objet.</summary>
  TOrderedObjectMap<T: class> = class(TOrderedMap<T>)
  strict protected
    procedure FreeValue(const Value: T); override;
  end;

implementation

{ TOrderedMap<T> }

constructor TOrderedMap<T>.Create;
begin
  inherited Create;
  FItems := TList<TPair<string, T>>.Create;
  FIndex := TDictionary<string, Integer>.Create;
end;

destructor TOrderedMap<T>.Destroy;
begin
  Clear;
  FIndex.Free;
  FItems.Free;
  inherited;
end;

procedure TOrderedMap<T>.FreeValue(const Value: T);
begin
  // Rien a liberer par defaut
end;

procedure TOrderedMap<T>.Add(const Key: string; const Value: T);
var
  Existing: Integer;
begin
  // Une cle dupliquee remplace la valeur precedente en gardant sa position
  if FIndex.TryGetValue(Key, Existing) then
  begin
    FreeValue(FItems[Existing].Value);
    FItems[Existing] := TPair<string, T>.Create(Key, Value);
  end
  else
  begin
    FItems.Add(TPair<string, T>.Create(Key, Value));
    FIndex.Add(Key, FItems.Count - 1);
  end;
end;

procedure TOrderedMap<T>.Delete(Index: Integer);
begin
  FreeValue(FItems[Index].Value);
  FItems.Delete(Index);
  RebuildIndex;
end;

procedure TOrderedMap<T>.Clear;
var
  I: Integer;
begin
  for I := 0 to FItems.Count - 1 do
    FreeValue(FItems[I].Value);
  FItems.Clear;
  FIndex.Clear;
end;

function TOrderedMap<T>.Count: Integer;
begin
  Result := FItems.Count;
end;

function TOrderedMap<T>.ContainsKey(const Key: string): Boolean;
begin
  Result := FIndex.ContainsKey(Key);
end;

function TOrderedMap<T>.TryGetValue(const Key: string; out Value: T): Boolean;
var
  Idx: Integer;
begin
  Result := FIndex.TryGetValue(Key, Idx);
  if Result then
    Value := FItems[Idx].Value
  else
    Value := Default(T);
end;

function TOrderedMap<T>.GetKey(Index: Integer): string;
begin
  Result := FItems[Index].Key;
end;

function TOrderedMap<T>.GetValue(Index: Integer): T;
begin
  Result := FItems[Index].Value;
end;

function TOrderedMap<T>.GetEnumerator: TList<TPair<string, T>>.TEnumerator;
begin
  Result := FItems.GetEnumerator;
end;

procedure TOrderedMap<T>.RebuildIndex;
var
  I: Integer;
begin
  FIndex.Clear;
  for I := 0 to FItems.Count - 1 do
    FIndex.Add(FItems[I].Key, I);
end;

{ TOrderedObjectMap<T> }

procedure TOrderedObjectMap<T>.FreeValue(const Value: T);
begin
  Value.Free;
end;

end.
