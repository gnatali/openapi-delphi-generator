unit OpenApiGen.SettingsEditor;

(* Edition d'un fichier de parametrage sans le reecrire (decision D35). Sans dependance VCL : l'interface
  OpenApiDelphiGenGui et les tests utilisent la meme unite.

  Principe : le fichier est lu en JSON, jamais converti en objets metier. Seule la valeur
  targets[i].endpoints est modifiee ; toute autre cle, y compris les cles qu'une version plus recente
  du format ou un jalon ulterieur ajoute (response, urlSplit...), est ecrite telle quelle. Une entree
  d'endpoint qui garde sa cle garde aussi ses sous-objets inconnus. Un fichier dont la version depasse
  celle que ce programme connait est refuse (E-VERSION) : l'enregistrer risquerait de perdre des donnees. *)

interface

uses
  System.SysUtils, System.JSON,
  OpenApiGen.Logging;

type
  TEndpointChoice = record
    /// <summary>"endpoints": "all".</summary>
    All: Boolean;
    /// <summary>Cles normalisees (D13), dans l'ordre du fichier. Vide si All.</summary>
    Keys: TArray<string>;
  end;

/// <summary>Texte d'une valeur JSON dans la forme des fichiers ecrits par l'outil : deux espaces, ordre des cles,
/// sans echapper "/" ni les accents.</summary>
function FormatJson(Value: TJSONValue): string;

/// <summary>Ecrit une valeur JSON : UTF-8 sans BOM, fins de ligne CRLF.</summary>
procedure WriteJsonFile(const FileName: string; Value: TJSONValue);

type
  TSettingsEditor = class
  strict private
    FRoot: TJSONObject;
    function TargetObject(Index: Integer): TJSONObject;
    function EndpointArray(Index: Integer): TJSONArray;
    procedure Parse(const Text: string; out Root: TJSONObject);
  public
    destructor Destroy; override;
    /// <summary>Remplace le contenu. Leve EGeneratorError (E-PARAM-ILLISIBLE, E-VERSION) et ne change
    /// rien en cas d'erreur. La forme stricte (cles connues, types) se verifie avec Validate.</summary>
    procedure LoadFromText(const Text: string);
    procedure LoadFromFile(const FileName: string);
    /// <summary>Le document, indente (deux espaces), cles dans l'ordre d'origine.</summary>
    function Text: string;
    procedure SaveToFile(const FileName: string);
    /// <summary>Verification complete (celle de -s). False et Msg renseigne en cas d'erreur.</summary>
    function Validate(const BaseDir: string; out Msg: TLogMessage): Boolean;

    function Loaded: Boolean;
    function SwaggerFile: string;
    function TargetCount: Integer;
    function TargetName(Index: Integer): string;
    function GetEndpoints(Index: Integer): TEndpointChoice;
    /// <summary>L'entree de cette cle porte-t-elle autre chose que "key" (response, urlSplit...) ?</summary>
    function EntryHasExtraData(Index: Integer; const Key: string): Boolean;
    /// <summary>Cles de la cible qui seraient retirees avec leurs donnees annexes si l'on passait a Choice.</summary>
    function KeysLosingData(Index: Integer; const Choice: TEndpointChoice): TArray<string>;
    /// <summary>Remplace la selection de la cible. Les entrees dont la cle reste cochee sont conservees
    /// telles quelles (donnees annexes comprises), les nouvelles sont ajoutees a la fin.</summary>
    procedure SetEndpoints(Index: Integer; const Choice: TEndpointChoice);
    /// <summary>names.Table.Name = Value si la cle est absente (jamais d'ecrasement). Rend True si ecrit.</summary>
    function SetNameIfAbsent(Index: Integer; const Table, Name, Value: string): Boolean;
    /// <summary>Valeur texte dans l'entree d'endpoint (chemin ["params", "x"], ["response", "schema"]...), si absente.</summary>
    function SetEndpointValueIfAbsent(Index: Integer; const Key: string; const Path: array of string;
      const Value: string): Boolean;
    /// <summary>Ajoute Value a la liste de chaines ListName de la cible (creee au besoin) si elle n'y est pas.</summary>
    function AddToListIfAbsent(Index: Integer; const ListName, Value: string): Boolean;
  end;

implementation

uses
  System.Classes, System.IOUtils, System.Generics.Collections,
  OpenApiGen.EndpointKeys,
  OpenApiGen.Settings;

{ TSettingsEditor }

destructor TSettingsEditor.Destroy;
begin
  FRoot.Free;
  inherited;
end;

procedure TSettingsEditor.Parse(const Text: string; out Root: TJSONObject);
var
  Value: TJSONValue;
  VersionValue: TJSONValue;
  Found: Integer;
begin
  Root := nil;
  try
    Value :=TJSONObject.ParseJSONValue(Text.TrimLeft([#$FEFF]), True, True);
  except
    on E: Exception do
      raise EGeneratorError.Create('E-PARAM-ILLISIBLE', 'The settings file is not valid JSON: ' + E.Message);
  end;
  if not (Value is TJSONObject) then
  begin
    Value.Free;
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE', 'The settings file must contain a JSON object', '', '$');
  end;
  VersionValue := TJSONObject(Value).GetValue('version');
  if (VersionValue is TJSONNumber) and (TJSONNumber(VersionValue).AsInt > SettingsVersion) then
  begin
    Found := TJSONNumber(VersionValue).AsInt;
    Value.Free;
    raise EGeneratorError.Create('E-VERSION',
      Format('Settings version %d is newer than the version this program reads (%d): it will not be edited',
        [Found, SettingsVersion]), '', 'version');
  end;
  Root := TJSONObject(Value);
end;

procedure TSettingsEditor.LoadFromText(const Text: string);
var
  NewRoot: TJSONObject;
begin
  Parse(Text, NewRoot);
  FRoot.Free;
  FRoot := NewRoot;
end;

procedure TSettingsEditor.LoadFromFile(const FileName: string);
var
  Content: string;
begin
  try
    Content := TFile.ReadAllText(FileName, TEncoding.UTF8);
  except
    on E: Exception do
      raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('Cannot read the settings file "%s": %s', [FileName, E.Message]));
  end;
  LoadFromText(Content);
end;

function QuoteString(const S: string): string;
var
  Builder: TStringBuilder;
  C: Char;
begin
  // pas d'echappement de "/" ni des caracteres non ASCII (System.JSON le fait : fichier illisible)
  Builder := TStringBuilder.Create;
  try
    Builder.Append('"');
    for C in S do
      case C of
        '"': Builder.Append('\"');
        '\': Builder.Append('\\');
        #8: Builder.Append('\b');
        #9: Builder.Append('\t');
        #10: Builder.Append('\n');
        #12: Builder.Append('\f');
        #13: Builder.Append('\r');
      else
        if C < ' ' then
          Builder.Append('\u').Append(IntToHex(Ord(C), 4))
        else
          Builder.Append(C);
      end;
    Builder.Append('"');
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

procedure WriteValue(Value: TJSONValue; Depth: Integer; Builder: TStringBuilder);
var
  I: Integer;
  Pad: string;
begin
  Pad := StringOfChar(' ', (Depth + 1) * 2);
  if Value is TJSONObject then
  begin
    if TJSONObject(Value).Count = 0 then
      Builder.Append('{}')
    else
    begin
      Builder.Append('{').Append(#10);
      for I := 0 to TJSONObject(Value).Count - 1 do
      begin
        Builder.Append(Pad).Append(QuoteString(TJSONObject(Value).Pairs[I].JsonString.Value)).Append(': ');
        WriteValue(TJSONObject(Value).Pairs[I].JsonValue, Depth + 1, Builder);
        if I < TJSONObject(Value).Count - 1 then
          Builder.Append(',');
        Builder.Append(#10);
      end;
      Builder.Append(StringOfChar(' ', Depth * 2)).Append('}');
    end;
  end
  else if Value is TJSONArray then
  begin
    if TJSONArray(Value).Count = 0 then
      Builder.Append('[]')
    else
    begin
      Builder.Append('[').Append(#10);
      for I := 0 to TJSONArray(Value).Count - 1 do
      begin
        Builder.Append(Pad);
        WriteValue(TJSONArray(Value).Items[I], Depth + 1, Builder);
        if I < TJSONArray(Value).Count - 1 then
          Builder.Append(',');
        Builder.Append(#10);
      end;
      Builder.Append(StringOfChar(' ', Depth * 2)).Append(']');
    end;
  end
  else if (Value is TJSONString) and not (Value is TJSONNumber) then // TJSONNumber derive de TJSONString
    Builder.Append(QuoteString(TJSONString(Value).Value))
  else
    // nombres, true, false, null : ToJSON ne contient aucun caractere a echapper
    Builder.Append(Value.ToJSON);
end;

function FormatJson(Value: TJSONValue): string;
var
  Builder: TStringBuilder;
begin
  if Value = nil then
    Exit('');
  Builder := TStringBuilder.Create;
  try
    WriteValue(Value, 0, Builder);
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

procedure WriteJsonFile(const FileName: string; Value: TJSONValue);
begin
  // UTF-8 sans BOM, fins de ligne CRLF
  TFile.WriteAllBytes(FileName,
    TEncoding.UTF8.GetBytes(FormatJson(Value).Replace(#13#10, #10).Replace(#10, #13#10) + #13#10));
end;

function TSettingsEditor.Text: string;
begin
  Result := FormatJson(FRoot);
end;

procedure TSettingsEditor.SaveToFile(const FileName: string);
begin
  WriteJsonFile(FileName, FRoot);
end;

function TSettingsEditor.Validate(const BaseDir: string; out Msg: TLogMessage): Boolean;
var
  Settings: TSettings;
begin
  Msg := Default(TLogMessage);
  Result := True;
  try
    Settings := ParseSettings(Text, BaseDir);
    Settings.Free;
  except
    on E: EGeneratorError do
    begin
      Result := False;
      Msg := MakeLogMessage(llError, E.Message);
      Msg.Code := E.Code;
      Msg.EndpointKey := E.EndpointKey;
      Msg.JsonPath := E.JsonPath;
    end;
    on E: Exception do
    begin
      Result := False;
      Msg := MakeLogMessage(llError, E.Message);
    end;
  end;
end;

function TSettingsEditor.Loaded: Boolean;
begin
  Result := FRoot <> nil;
end;

function TSettingsEditor.SwaggerFile: string;
var
  Value: TJSONValue;
begin
  Result := '';
  if FRoot = nil then
    Exit;
  Value := FRoot.GetValue('swagger');
  if Value is TJSONString then
    Result := TJSONString(Value).Value;
end;

function TSettingsEditor.TargetCount: Integer;
var
  Value: TJSONValue;
begin
  Result := 0;
  if FRoot = nil then
    Exit;
  Value := FRoot.GetValue('targets');
  if Value is TJSONArray then
    Result := TJSONArray(Value).Count;
end;

function TSettingsEditor.TargetObject(Index: Integer): TJSONObject;
var
  Items: TJSONValue;
begin
  Result := nil;
  if FRoot = nil then
    Exit;
  Items := FRoot.GetValue('targets');
  if (Items is TJSONArray) and (Index >= 0) and (Index < TJSONArray(Items).Count) and
    (TJSONArray(Items).Items[Index] is TJSONObject) then
    Result := TJSONObject(TJSONArray(Items).Items[Index]);
end;

function TSettingsEditor.TargetName(Index: Integer): string;
var
  Obj: TJSONObject;
  Value: TJSONValue;
begin
  Result := Format('targets[%d]', [Index]);
  Obj := TargetObject(Index);
  if Obj = nil then
    Exit;
  Value := Obj.GetValue('name');
  if (Value is TJSONString) and (TJSONString(Value).Value <> '') then
    Result := TJSONString(Value).Value;
end;

function TSettingsEditor.EndpointArray(Index: Integer): TJSONArray;
var
  Obj: TJSONObject;
begin
  Result := nil;
  Obj := TargetObject(Index);
  if (Obj <> nil) and (Obj.GetValue('endpoints') is TJSONArray) then
    Result := TJSONArray(Obj.GetValue('endpoints'));
end;

function EntryKey(Entry: TJSONValue): string;
var
  Raw: TJSONValue;
begin
  Result := '';
  if not (Entry is TJSONObject) then
    Exit;
  Raw := TJSONObject(Entry).GetValue('key');
  if not (Raw is TJSONString) then
    Exit;
  if not TryNormalizeKey(TJSONString(Raw).Value, Result) then
    Result := TJSONString(Raw).Value;
end;

/// <summary>Remplace la valeur de "endpoints" a sa place dans la cible (ou l'ajoute a la fin). Prend Value.</summary>
procedure ReplaceEndpointsValue(Obj: TJSONObject; Value: TJSONValue);
var
  I: Integer;
begin
  for I := 0 to Obj.Count - 1 do
    if Obj.Pairs[I].JsonString.Value = 'endpoints' then
    begin
      Obj.Pairs[I].JsonValue := Value;
      Exit;
    end;
  Obj.AddPair('endpoints', Value);
end;

function TSettingsEditor.GetEndpoints(Index: Integer): TEndpointChoice;
var
  Obj: TJSONObject;
  Items: TJSONArray;
  I: Integer;
begin
  Result := Default(TEndpointChoice);
  Obj := TargetObject(Index);
  if Obj = nil then
    Exit;
  if (Obj.GetValue('endpoints') is TJSONString) and (TJSONString(Obj.GetValue('endpoints')).Value = 'all') then
  begin
    Result.All := True;
    Exit;
  end;
  Items := EndpointArray(Index);
  if Items = nil then
    Exit;
  SetLength(Result.Keys, Items.Count);
  for I := 0 to Items.Count - 1 do
    Result.Keys[I] := EntryKey(Items.Items[I]);
end;

function TSettingsEditor.EntryHasExtraData(Index: Integer; const Key: string): Boolean;
var
  Items: TJSONArray;
  I: Integer;
begin
  Result := False;
  Items := EndpointArray(Index);
  if Items = nil then
    Exit;
  for I := 0 to Items.Count - 1 do
    if (EntryKey(Items.Items[I]) = Key) and (Items.Items[I] is TJSONObject) and (TJSONObject(Items.Items[I]).Count > 1) then
      Exit(True);
end;

function TSettingsEditor.KeysLosingData(Index: Integer; const Choice: TEndpointChoice): TArray<string>;
var
  Current: TEndpointChoice;
  Kept: TDictionary<string, Boolean>;
  List: TList<string>;
  Key: string;
begin
  Current := GetEndpoints(Index);
  List := TList<string>.Create;
  Kept := TDictionary<string, Boolean>.Create;
  try
    for Key in Choice.Keys do
      Kept.AddOrSetValue(Key, True);
    if not Choice.All then
      for Key in Current.Keys do
        if (not Kept.ContainsKey(Key)) and EntryHasExtraData(Index, Key) then
          List.Add(Key);
    Result := List.ToArray;
  finally
    Kept.Free;
    List.Free;
  end;
end;

procedure TSettingsEditor.SetEndpoints(Index: Integer; const Choice: TEndpointChoice);
var
  Obj: TJSONObject;
  Old: TJSONArray;
  NewItems: TJSONArray;
  Wanted: TDictionary<string, Boolean>;
  Placed: TDictionary<string, Boolean>;
  I: Integer;
  Key: string;
  Fresh: TJSONObject;
begin
  Obj := TargetObject(Index);
  if Obj = nil then
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('Target %d does not exist', [Index]), '', Format('targets[%d]', [Index]));

  if Choice.All then
  begin
    // deja "all" : on ne touche a rien (pas de reecriture)
    if not GetEndpoints(Index).All then
      ReplaceEndpointsValue(Obj, TJSONString.Create('all'));
    Exit;
  end;

  Old := EndpointArray(Index);
  Wanted := TDictionary<string, Boolean>.Create;
  Placed := TDictionary<string, Boolean>.Create;
  NewItems := TJSONArray.Create;
  try
    for Key in Choice.Keys do
      Wanted.AddOrSetValue(Key, True);

    // entrees existantes encore cochees, dans leur ordre, intactes
    if Old <> nil then
      for I := 0 to Old.Count - 1 do
      begin
        Key := EntryKey(Old.Items[I]);
        if Wanted.ContainsKey(Key) and (not Placed.ContainsKey(Key)) then
        begin
          NewItems.AddElement(TJSONObject(Old.Items[I].Clone));
          Placed.Add(Key, True);
        end;
      end;
    // nouvelles entrees, dans l'ordre demande
    for Key in Choice.Keys do
      if not Placed.ContainsKey(Key) then
      begin
        Fresh := TJSONObject.Create;
        Fresh.AddPair('key', Key);
        NewItems.AddElement(Fresh);
        Placed.Add(Key, True);
      end;

    // liste identique a l'existante : rien a ecrire
    if (Old <> nil) and (Old.ToJSON = NewItems.ToJSON) then
      Exit;

    // la position de la cle "endpoints" dans la cible est conservee
    if Old <> nil then
    begin
      // tableau existant : remplace en place
      while Old.Count > 0 do
        Old.Remove(0).Free;
      while NewItems.Count > 0 do
        Old.AddElement(NewItems.Remove(0));
    end
    else
    begin
      ReplaceEndpointsValue(Obj, NewItems);
      NewItems := nil;
    end;
  finally
    NewItems.Free;
    Placed.Free;
    Wanted.Free;
  end;
end;

// Sous-objet de Parent nomme Name ; cree s'il est absent, erreur s'il existe et n'est pas un objet
function ChildObject(Parent: TJSONObject; const Name, Path: string): TJSONObject;
var
  Value: TJSONValue;
begin
  Value := Parent.GetValue(Name);
  if Value = nil then
  begin
    Result := TJSONObject.Create;
    Parent.AddPair(Name, Result);
  end
  else if Value is TJSONObject then
    Result := TJSONObject(Value)
  else
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('"%s" must be a JSON object', [Path]), '', Path);
end;

function TSettingsEditor.SetNameIfAbsent(Index: Integer; const Table, Name, Value: string): Boolean;
var
  Target, Names, Section: TJSONObject;
begin
  Target := TargetObject(Index);
  if Target = nil then
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('Target %d does not exist', [Index]), '', Format('targets[%d]', [Index]));
  Names := ChildObject(Target, 'names', Format('targets[%d].names', [Index]));
  Section := ChildObject(Names, Table, Format('targets[%d].names.%s', [Index, Table]));
  Result := Section.GetValue(Name) = nil;
  if Result then
    Section.AddPair(Name, Value);
end;

function TSettingsEditor.SetEndpointValueIfAbsent(Index: Integer; const Key: string; const Path: array of string;
  const Value: string): Boolean;
var
  Items: TJSONArray;
  I, J: Integer;
  Obj: TJSONObject;
  Where: string;
begin
  Items := EndpointArray(Index);
  if (Items = nil) or (Length(Path) = 0) then
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('Target %d has no endpoint list', [Index]), Key, Format('targets[%d].endpoints', [Index]));
  for I := 0 to Items.Count - 1 do
    if (EntryKey(Items.Items[I]) = Key) and (Items.Items[I] is TJSONObject) then
    begin
      Obj := TJSONObject(Items.Items[I]);
      Where := Format('targets[%d].endpoints[%d]', [Index, I]);
      for J := 0 to High(Path) - 1 do
      begin
        Where := Where + '.' + Path[J];
        Obj := ChildObject(Obj, Path[J], Where);
      end;
      Result := Obj.GetValue(Path[High(Path)]) = nil;
      if Result then
        Obj.AddPair(Path[High(Path)], Value);
      Exit;
    end;
  raise EGeneratorError.Create('E-ENDPOINT-DISPARU', 'The endpoint is not in the target', Key, Format('targets[%d].endpoints', [Index]));
end;

function TSettingsEditor.AddToListIfAbsent(Index: Integer; const ListName, Value: string): Boolean;
var
  Target: TJSONObject;
  Raw: TJSONValue;
  List: TJSONArray;
  I: Integer;
begin
  Target := TargetObject(Index);
  if Target = nil then
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('Target %d does not exist', [Index]), '', Format('targets[%d]', [Index]));
  Raw := Target.GetValue(ListName);
  if Raw = nil then
  begin
    List := TJSONArray.Create;
    Target.AddPair(ListName, List);
  end
  else if Raw is TJSONArray then
    List := TJSONArray(Raw)
  else
    raise EGeneratorError.Create('E-PARAM-ILLISIBLE', Format('"%s" must be an array', [ListName]), '', Format('targets[%d].%s', [Index, ListName]));
  for I := 0 to List.Count - 1 do
    if (List.Items[I] is TJSONString) and (TJSONString(List.Items[I]).Value = Value) then
      Exit(False);
  List.Add(Value);
  Result := True;
end;

end.
