unit OpenApiGui.Grids;

(* Conversion entre le texte « nom=valeur, une ligne par entree » (forme des champs tables, tableaux de paires et
  tableaux a cle de OpenApiGui.Sections) et les lignes d'une grille a deux colonnes, sans VCL. La fiche edite ces
  champs par une grille ; la session continue de recevoir et de rendre le texte. *)

interface

type
  TGridRow = record
    Name, Value: string;
  end;

/// <summary>Une ligne par entree du texte ; le nom s'arrete au premier "=" (une ligne sans "=" n'a que le nom).</summary>
function TextToRows(const Text: string): TArray<TGridRow>;

/// <summary>Le texte "nom=valeur" des lignes ; une ligne dont le nom et la valeur sont vides est ignoree.</summary>
function RowsToText(const Rows: TArray<TGridRow>): string;

/// <summary>Les propositions qui ne sont pas deja un nom de la grille, dans l'ordre donne, sans doublon.</summary>
function RemainingNames(const Candidates: TArray<string>; const Rows: TArray<TGridRow>): TArray<string>;

implementation

uses
  System.SysUtils, System.Generics.Collections;

function TextToRows(const Text: string): TArray<TGridRow>;
var
  Lines: TArray<string>;
  List: TList<TGridRow>;
  Line: string;
  Row: TGridRow;
  P: Integer;
begin
  List := TList<TGridRow>.Create;
  try
    Lines := Text.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
    for Line in Lines do
    begin
      if Line.Trim = '' then
        Continue;
      P := Pos('=', Line);
      if P = 0 then
      begin
        Row.Name := Line.Trim;
        Row.Value := '';
      end
      else
      begin
        Row.Name := Line.Substring(0, P - 1).Trim;
        Row.Value := Line.Substring(P).Trim;
      end;
      List.Add(Row);
    end;
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function RowsToText(const Rows: TArray<TGridRow>): string;
var
  Row: TGridRow;
begin
  Result := '';
  for Row in Rows do
  begin
    if (Row.Name.Trim = '') and (Row.Value.Trim = '') then
      Continue;
    if Result <> '' then
      Result := Result + sLineBreak;
    Result := Result + Row.Name.Trim + '=' + Row.Value.Trim;
  end;
end;

function RemainingNames(const Candidates: TArray<string>; const Rows: TArray<TGridRow>): TArray<string>;
var
  Used: TDictionary<string, Boolean>;
  List: TList<string>;
  Row: TGridRow;
  Name: string;
begin
  Used := TDictionary<string, Boolean>.Create;
  List := TList<string>.Create;
  try
    for Row in Rows do
      Used.AddOrSetValue(Row.Name, True);
    for Name in Candidates do
      if (Name <> '') and (not Used.ContainsKey(Name)) then
      begin
        Used.Add(Name, True);
        List.Add(Name);
      end;
    Result := List.ToArray;
  finally
    List.Free;
    Used.Free;
  end;
end;

end.
