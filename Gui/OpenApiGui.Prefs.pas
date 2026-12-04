unit OpenApiGui.Prefs;

(* Preferences de OpenApiDelphiGenGui, sans VCL : fichiers recents, taille et position de la fenetre, dernier
  dossier. Elles sont dans le registre (HKCU\Software\OpenApiDelphiGen\Gui), pas dans un fichier : l'outil
  n'ecrit de fichier que par ses commandes (OpenApiGen.Project, OpenApiGen.SettingsEditor). *)

interface

const
  MaxRecentFiles = 8;

/// <summary>Place FileName en tete de la liste (sans doublon, comparaison sans casse), au plus Max elements.</summary>
function PushRecent(const List: TArray<string>; const FileName: string; Max: Integer = MaxRecentFiles): TArray<string>;

/// <summary>Retire FileName de la liste.</summary>
function RemoveRecent(const List: TArray<string>; const FileName: string): TArray<string>;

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
