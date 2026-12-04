unit GridTests;

{ Tests de la conversion texte <-> lignes de grille de l'interface (OpenApiGui.Grids), sans VCL. }

interface

procedure RunGridTests;

implementation

uses
  System.SysUtils,
  OpenApiGui.Grids,
  TestSupport;

function Row(const Name, Value: string): TGridRow;
begin
  Result.Name := Name;
  Result.Value := Value;
end;

procedure TestRows;
var
  Rows: TArray<TGridRow>;
begin
  Rows := TextToRows('a=1' + sLineBreak + ' b = two words ' + sLineBreak + sLineBreak + 'c' + sLineBreak + 'd=x=y');
  Check(Length(Rows) = 4, 'grille : les lignes vides sont ignorees');
  Check((Rows[0].Name = 'a') and (Rows[0].Value = '1'), 'grille : nom et valeur');
  Check((Rows[1].Name = 'b') and (Rows[1].Value = 'two words'), 'grille : espaces retires autour du nom et de la valeur');
  Check((Rows[2].Name = 'c') and (Rows[2].Value = ''), 'grille : une ligne sans "=" n''a que le nom');
  Check((Rows[3].Name = 'd') and (Rows[3].Value = 'x=y'), 'grille : le nom s''arrete au premier "="');
  Check(Length(TextToRows('')) = 0, 'grille : texte vide');
  Check(Length(TextToRows(#13#10 + '  ' + #13#10)) = 0, 'grille : lignes blanches seulement');
end;

procedure TestText;
begin
  Check(RowsToText([Row('a', '1'), Row('', ''), Row(' b ', ' 2 ')]) = 'a=1' + sLineBreak + 'b=2', 'texte : ligne vide ignoree, valeurs nettoyees');
  Check(RowsToText(nil) = '', 'texte : aucune ligne');
  Check(RowsToText([Row('only', '')]) = 'only=', 'texte : un nom sans valeur reste visible (l''editeur dira ce qui manque)');
  Check(RowsToText(TextToRows('a=1' + sLineBreak + 'b=2')) = 'a=1' + sLineBreak + 'b=2', 'texte : aller-retour');
end;

procedure TestRemaining;
var
  Left: TArray<string>;
begin
  Left := RemainingNames(['x', 'y', 'x', '', 'z'], [Row('y', '1')]);
  Check((Length(Left) = 2) and (Left[0] = 'x') and (Left[1] = 'z'), 'propositions : sans doublon, sans les noms deja presents');
  Check(Length(RemainingNames(nil, nil)) = 0, 'propositions : aucune');
end;

procedure RunGridTests;
begin
  TestRows;
  TestText;
  TestRemaining;
end;

end.
