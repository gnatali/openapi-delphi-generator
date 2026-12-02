unit OpenApiGen.Config;

{ Chargement des options du generateur depuis un fichier de configuration JSON
  (remplace Bcl.Json.Deserializer de TMS BIZ). Les proprietes de TBuilderOptions
  sont renseignees par RTTI: toute nouvelle option publique est donc prise en
  compte automatiquement. }

interface

uses
  System.SysUtils, System.Classes, System.TypInfo, System.Rtti, System.JSON,
  System.Generics.Collections,
  OpenApiGen.Options;

/// <summary>Applique le JSON de configuration sur les options (les membres inconnus sont refuses).</summary>
procedure LoadOptionsFromJson(const Json: string; Options: TBuilderOptions);

implementation

type
  EConfigException = class(Exception)
  end;

procedure ApplyObject(Target: TObject; Source: TJSONObject); forward;

function JsonText(Value: TJSONValue): string;
begin
  if Value is TJSONString then
    Result := TJSONString(Value).Value
  else
    Result := Value.ToString;
end;

procedure ApplyMapping(Target: TStringMapping; Source: TJSONObject; const PropName: string);
var
  I: Integer;
  Pair: TJSONPair;
begin
  for I := 0 to Source.Count - 1 do
  begin
    Pair := Source.Pairs[I];
    if not (Pair.JsonValue is TJSONString) then
      raise EConfigException.CreateFmt('Property "%s": value of "%s" must be a string', [PropName, Pair.JsonString.Value]);
    Target.AddOrSetValue(Pair.JsonString.Value, TJSONString(Pair.JsonValue).Value);
  end;
end;

procedure ApplyValue(Target: TObject; Prop: TRttiProperty; Value: TJSONValue);
var
  PropType: TRttiType;
  Obj: TObject;
  Arr: TJSONArray;
  Items: TArray<string>;
  I, EnumValue: Integer;
  Text: string;
begin
  // Une valeur null laisse la valeur par defaut
  if Value is TJSONNull then
    Exit;

  PropType := Prop.PropertyType;
  case PropType.TypeKind of
    tkClass:
      begin
        Obj := Prop.GetValue(Target).AsObject;
        if Obj = nil then
          raise EConfigException.CreateFmt('Property "%s" cannot be set', [Prop.Name]);
        if not (Value is TJSONObject) then
          raise EConfigException.CreateFmt('Property "%s" expects a JSON object', [Prop.Name]);
        if Obj is TStringMapping then
          ApplyMapping(TStringMapping(Obj), TJSONObject(Value), Prop.Name)
        else
          ApplyObject(Obj, TJSONObject(Value));
      end;

    tkDynArray:
      begin
        if not (Value is TJSONArray) then
          raise EConfigException.CreateFmt('Property "%s" expects a JSON array', [Prop.Name]);
        if PropType.Handle <> TypeInfo(TArray<string>) then
          raise EConfigException.CreateFmt('Property "%s": unsupported array type', [Prop.Name]);
        Arr := TJSONArray(Value);
        SetLength(Items, Arr.Count);
        for I := 0 to Arr.Count - 1 do
          Items[I] := JsonText(Arr.Items[I]);
        Prop.SetValue(Target, TValue.From<TArray<string>>(Items));
      end;

    tkUString, tkString, tkLString, tkWString:
      begin
        if (Value is TJSONObject) or (Value is TJSONArray) then
          raise EConfigException.CreateFmt('Property "%s" expects a string', [Prop.Name]);
        Prop.SetValue(Target, JsonText(Value));
      end;

    tkEnumeration:
      begin
        if PropType.Handle = TypeInfo(Boolean) then
        begin
          if Value is TJSONBool then
            Prop.SetValue(Target, TJSONBool(Value).AsBoolean)
          else
            raise EConfigException.CreateFmt('Property "%s" expects true or false', [Prop.Name]);
        end
        else
        begin
          Text := JsonText(Value);
          EnumValue := GetEnumValue(PropType.Handle, Text);
          if EnumValue < 0 then
            raise EConfigException.CreateFmt('Invalid Enum Value : %s', [Text]);
          Prop.SetValue(Target, TValue.FromOrdinal(PropType.Handle, EnumValue));
        end;
      end;

    tkInteger, tkInt64:
      begin
        if not (Value is TJSONNumber) then
          raise EConfigException.CreateFmt('Property "%s" expects a number', [Prop.Name]);
        Prop.SetValue(Target, TValue.From<Int64>(TJSONNumber(Value).AsInt64).Cast(PropType.Handle));
      end;
  else
    raise EConfigException.CreateFmt('Property "%s": unsupported type', [Prop.Name]);
  end;
end;

procedure ApplyObject(Target: TObject; Source: TJSONObject);
var
  Context: TRttiContext;
  RttiType: TRttiType;
  Prop, Found: TRttiProperty;
  I: Integer;
  Pair: TJSONPair;
begin
  Context := TRttiContext.Create;
  try
    RttiType := Context.GetType(Target.ClassType);
    for I := 0 to Source.Count - 1 do
    begin
      Pair := Source.Pairs[I];
      Found := nil;
      for Prop in RttiType.GetProperties do
        if SameText(Prop.Name, Pair.JsonString.Value) then
        begin
          Found := Prop;
          Break;
        end;
      if (Found = nil) or not Found.IsReadable then
        raise EConfigException.CreateFmt('Property "%s" does not refer to a known property in type "%s"',
          [Pair.JsonString.Value, Target.QualifiedClassName]);
      ApplyValue(Target, Found, Pair.JsonValue);
    end;
  finally
    Context.Free;
  end;
end;

procedure LoadOptionsFromJson(const Json: string; Options: TBuilderOptions);
var
  Root: TJSONValue;
begin
  Root := TJSONObject.ParseJSONValue(Json, True, True);
  try
    if not (Root is TJSONObject) then
      raise EConfigException.Create('The configuration must be a JSON object');
    ApplyObject(Options, TJSONObject(Root));
  finally
    Root.Free;
  end;
end;

end.
