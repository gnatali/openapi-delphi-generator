unit OpenApiGui.Prefs;

(* Preferences de OpenApiDelphiGenGui, sans VCL : fichiers recents, taille et position de la fenetre, dernier
  dossier. Elles sont dans le registre (HKCU\Software\OpenApiDelphiGen\Gui), pas dans un fichier : l'outil
  n'ecrit de fichier que par ses commandes (OpenApiGen.Project, OpenApiGen.SettingsEditor). *)

interface

uses
  System.Types;

const
  MaxRecentFiles = 8;

/// <summary>Place FileName en tete de la liste (sans doublon, comparaison sans casse), au plus Max elements.</summary>
function PushRecent(const List: TArray<string>; const FileName: string; Max: Integer = MaxRecentFiles): TArray<string>;

/// <summary>Retire FileName de la liste.</summary>
function RemoveRecent(const List: TArray<string>; const FileName: string): TArray<string>;

/// <summary>Le rectangle de fenetre enregistre ramene dans la zone de travail : jamais plus grand qu'elle (ni plus petit
/// que 640 x 480 si elle le permet), et assez dedans pour que la barre de titre reste atteignable.</summary>
function FitWindow(const Saved, WorkArea: TRect): TRect;

type
  TGuiPrefs = class
  public
    class function RecentFiles: TArray<string>;
    class procedure SetRecentFiles(const List: TArray<string>);
    class function ReadInt(const Name: string; Default: Integer): Integer;
    class procedure WriteInt(const Name: string; Value: Integer);
    class function ReadStr(const Name, Default: string): string;
    class procedure WriteStr(const Name, Value: string);
  end;

implementation

uses
  System.SysUtils, System.Win.Registry, Winapi.Windows;

const
  KeyPath = 'Software\OpenApiDelphiGen\Gui';

function PushRecent(const List: TArray<string>; const FileName: string; Max: Integer): TArray<string>;
var
  Item: string;
begin
  Result := nil;
  if FileName = '' then
    Exit(List);
  SetLength(Result, 1);
  Result[0] := FileName;
  for Item in List do
    if (not SameText(Item, FileName)) and (Length(Result) < Max) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Item;
    end;
end;

function RemoveRecent(const List: TArray<string>; const FileName: string): TArray<string>;
var
  Item: string;
begin
  Result := nil;
  for Item in List do
    if not SameText(Item, FileName) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Item;
    end;
end;

function FitWindow(const Saved, WorkArea: TRect): TRect;
var
  W, H: Integer;
begin
  W := Saved.Width;
  H := Saved.Height;
  if W < 640 then
    W := 640;
  if H < 480 then
    H := 480;
  if W > WorkArea.Width then
    W := WorkArea.Width;
  if H > WorkArea.Height then
    H := WorkArea.Height;
  Result.Left := Saved.Left;
  Result.Top := Saved.Top;
  if Result.Left + W > WorkArea.Right then
    Result.Left := WorkArea.Right - W;
  if Result.Left < WorkArea.Left then
    Result.Left := WorkArea.Left;
  if Result.Top + H > WorkArea.Bottom then
    Result.Top := WorkArea.Bottom - H;
  if Result.Top < WorkArea.Top then
    Result.Top := WorkArea.Top;
  Result.Right := Result.Left + W;
  Result.Bottom := Result.Top + H;
end;

{ TGuiPrefs }

class function TGuiPrefs.ReadInt(const Name: string; Default: Integer): Integer;
var
  Reg: TRegistry;
begin
  Result := Default;
  Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKeyReadOnly(KeyPath) and Reg.ValueExists(Name) then
      try
        Result := Reg.ReadInteger(Name);
      except
        Result := Default;
      end;
  finally
    Reg.Free;
  end;
end;

class procedure TGuiPrefs.WriteInt(const Name: string; Value: Integer);
var
  Reg: TRegistry;
begin
  Reg := TRegistry.Create;
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKey(KeyPath, True) then
      Reg.WriteInteger(Name, Value);
  finally
    Reg.Free;
  end;
end;

class function TGuiPrefs.ReadStr(const Name, Default: string): string;
var
  Reg: TRegistry;
begin
  Result := Default;
  Reg := TRegistry.Create(KEY_READ);
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKeyReadOnly(KeyPath) and Reg.ValueExists(Name) then
      try
        Result := Reg.ReadString(Name);
      except
        Result := Default;
      end;
  finally
    Reg.Free;
  end;
end;

class procedure TGuiPrefs.WriteStr(const Name, Value: string);
var
  Reg: TRegistry;
begin
  Reg := TRegistry.Create;
  try
    Reg.RootKey := HKEY_CURRENT_USER;
    if Reg.OpenKey(KeyPath, True) then
      Reg.WriteString(Name, Value);
  finally
    Reg.Free;
  end;
end;

class function TGuiPrefs.RecentFiles: TArray<string>;
var
  Text: string;
begin
  Text := ReadStr('Recent', '');
  if Text = '' then
    Result := nil
  else
    Result := Text.Split([#9]);
end;

class procedure TGuiPrefs.SetRecentFiles(const List: TArray<string>);
begin
  WriteStr('Recent', string.Join(#9, List));
end;

end.
