unit DemoOptionsJson;

interface

uses
  OpenApiJson, 
  DemoOptionsDtos;

type
  TJsonConverter = class;
  
  TJsonConverter = class(TCustomJsonConverter)
  public
    function TCategoryDtoToJsonValue(Source: TCategoryDto): TJSONValue;
    function TCategoryDtoToJson(Source: TCategoryDto): string;
    function TCategoryDtoFromJsonValue(Source: TJSONValue): TCategoryDto;
    function TCategoryDtoFromJson(Source: string): TCategoryDto;
    function TTagDtoToJsonValue(Source: TTagDto): TJSONValue;
    function TTagDtoToJson(Source: TTagDto): string;
    function TTagDtoFromJsonValue(Source: TJSONValue): TTagDto;
    function TTagDtoFromJson(Source: string): TTagDto;
    function stringListToJsonValue(Source: stringList): TJSONValue;
    function stringListToJson(Source: stringList): string;
    function stringListFromJsonValue(Source: TJSONValue): stringList;
    function stringListFromJson(Source: string): stringList;
    function TTagDtoListToJsonValue(Source: TTagDtoList): TJSONValue;
    function TTagDtoListToJson(Source: TTagDtoList): string;
    function TTagDtoListFromJsonValue(Source: TJSONValue): TTagDtoList;
    function TTagDtoListFromJson(Source: string): TTagDtoList;
    function AnimalToJsonValue(Source: Animal): TJSONValue;
    function AnimalToJson(Source: Animal): string;
    function AnimalFromJsonValue(Source: TJSONValue): Animal;
    function AnimalFromJson(Source: string): Animal;
    function TOrderDtoToJsonValue(Source: TOrderDto): TJSONValue;
    function TOrderDtoToJson(Source: TOrderDto): string;
    function TOrderDtoFromJsonValue(Source: TJSONValue): TOrderDto;
    function TOrderDtoFromJson(Source: string): TOrderDto;
    function TUserAddressDtoToJsonValue(Source: TUserAddressDto): TJSONValue;
    function TUserAddressDtoToJson(Source: TUserAddressDto): string;
    function TUserAddressDtoFromJsonValue(Source: TJSONValue): TUserAddressDto;
    function TUserAddressDtoFromJson(Source: string): TUserAddressDto;
    function TUserDtoToJsonValue(Source: TUserDto): TJSONValue;
    function TUserDtoToJson(Source: TUserDto): string;
    function TUserDtoFromJsonValue(Source: TJSONValue): TUserDto;
    function TUserDtoFromJson(Source: string): TUserDto;
    function stringArrayToJsonValue(Source: stringArray): TJSONValue;
    function stringArrayToJson(Source: stringArray): string;
    function stringArrayFromJsonValue(Source: TJSONValue): stringArray;
    function stringArrayFromJson(Source: string): stringArray;
    function AnimalListToJsonValue(Source: AnimalList): TJSONValue;
    function AnimalListToJson(Source: AnimalList): string;
    function AnimalListFromJsonValue(Source: TJSONValue): AnimalList;
    function AnimalListFromJson(Source: string): AnimalList;
  end;
  
implementation

{ TJsonConverter }

function TJsonConverter.TCategoryDtoToJsonValue(Source: TCategoryDto): TJSONValue;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    if Source.IdHasValue then
      Json.ObjAddProp(Result, 'id', Self.Int64ToJsonValue(Source.Id));
    if Source.NameHasValue then
      Json.ObjAddProp(Result, 'name', Self.stringToJsonValue(Source.Name));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TCategoryDtoToJson(Source: TCategoryDto): string;
var
  JValue: TJSONValue;
begin
  JValue := TCategoryDtoToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TCategoryDtoFromJsonValue(Source: TJSONValue): TCategoryDto;
var
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TCategoryDto.Create;
  try
    if Json.ObjContains(Source, 'id', JValue) then
      Result.Id := Self.Int64FromJsonValue(JValue);
    if Json.ObjContains(Source, 'name', JValue) then
      Result.Name := Self.stringFromJsonValue(JValue);
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TCategoryDtoFromJson(Source: string): TCategoryDto;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TCategoryDtoFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TTagDtoToJsonValue(Source: TTagDto): TJSONValue;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    if Source.IdHasValue then
      Json.ObjAddProp(Result, 'id', Self.Int64ToJsonValue(Source.Id));
    if Source.NameHasValue then
      Json.ObjAddProp(Result, 'name', Self.stringToJsonValue(Source.Name));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TTagDtoToJson(Source: TTagDto): string;
var
  JValue: TJSONValue;
begin
  JValue := TTagDtoToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TTagDtoFromJsonValue(Source: TJSONValue): TTagDto;
var
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TTagDto.Create;
  try
    if Json.ObjContains(Source, 'id', JValue) then
      Result.Id := Self.Int64FromJsonValue(JValue);
    if Json.ObjContains(Source, 'name', JValue) then
      Result.Name := Self.stringFromJsonValue(JValue);
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TTagDtoFromJson(Source: string): TTagDto;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TTagDtoFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.stringListToJsonValue(Source: stringList): TJSONValue;
var
  Index: Integer;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateArray;
  try
    for Index := 0 to Source.Count - 1 do
      Json.ArrayAdd(Result, Self.stringToJsonValue(Source[Index]));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.stringListToJson(Source: stringList): string;
var
  JValue: TJSONValue;
begin
  JValue := stringListToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.stringListFromJsonValue(Source: TJSONValue): stringList;
var
  Index: Integer;
begin
  if not Json.IsArray(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := stringList.Create;
  try
    for Index := 0 to Json.ArrayLength(Source) - 1 do
      Result.Add(Self.stringFromJsonValue(Json.ArrayGet(Source, Index)));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.stringListFromJson(Source: string): stringList;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := stringListFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TTagDtoListToJsonValue(Source: TTagDtoList): TJSONValue;
var
  Index: Integer;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateArray;
  try
    for Index := 0 to Source.Count - 1 do
      Json.ArrayAdd(Result, Self.TTagDtoToJsonValue(Source[Index]));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TTagDtoListToJson(Source: TTagDtoList): string;
var
  JValue: TJSONValue;
begin
  JValue := TTagDtoListToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TTagDtoListFromJsonValue(Source: TJSONValue): TTagDtoList;
var
  Index: Integer;
begin
  if not Json.IsArray(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TTagDtoList.Create;
  try
    for Index := 0 to Json.ArrayLength(Source) - 1 do
      Result.Add(Self.TTagDtoFromJsonValue(Json.ArrayGet(Source, Index)));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TTagDtoListFromJson(Source: string): TTagDtoList;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TTagDtoListFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.AnimalToJsonValue(Source: Animal): TJSONValue;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    if Source.IdHasValue then
      Json.ObjAddProp(Result, 'id', Self.Int64ToJsonValue(Source.Id));
    if Assigned(Source.Category) then
      Json.ObjAddProp(Result, 'category', Self.TCategoryDtoToJsonValue(Source.Category));
    Json.ObjAddProp(Result, 'name', Self.stringToJsonValue(Source.Name));
    Json.ObjAddProp(Result, 'photoUrls', Self.stringListToJsonValue(Source.Photos));
    if Assigned(Source.Tags) then
      Json.ObjAddProp(Result, 'tags', Self.TTagDtoListToJsonValue(Source.Tags));
    if Source.WeightHasValue then
      Json.ObjAddProp(Result, 'weight', Self.DoubleToJsonValue(Source.Weight));
    if Source.BirthDateHasValue then
      Json.ObjAddProp(Result, 'birthDate', Self.TDateToJsonValue(Source.BirthDate));
    if Source.NicknameHasValue then
      Json.ObjAddProp(Result, 'nickname', Self.stringToJsonValue(Source.Nickname));
    if Source.StatusHasValue then
      Json.ObjAddProp(Result, 'status', Self.stringToJsonValue(Source.Status));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.AnimalToJson(Source: Animal): string;
var
  JValue: TJSONValue;
begin
  JValue := AnimalToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.AnimalFromJsonValue(Source: TJSONValue): Animal;
var
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := Animal.Create;
  try
    if Json.ObjContains(Source, 'id', JValue) then
      Result.Id := Self.Int64FromJsonValue(JValue);
    if Json.ObjContains(Source, 'category', JValue) then
      Result.Category := Self.TCategoryDtoFromJsonValue(JValue);
    if Json.ObjContains(Source, 'name', JValue) then
      Result.Name := Self.stringFromJsonValue(JValue);
    if Json.ObjContains(Source, 'photoUrls', JValue) then
      Result.Photos := Self.stringListFromJsonValue(JValue);
    if Json.ObjContains(Source, 'tags', JValue) then
      Result.Tags := Self.TTagDtoListFromJsonValue(JValue);
    if Json.ObjContains(Source, 'weight', JValue) then
      Result.Weight := Self.DoubleFromJsonValue(JValue);
    if Json.ObjContains(Source, 'birthDate', JValue) then
      Result.BirthDate := Self.TDateFromJsonValue(JValue);
    if Json.ObjContains(Source, 'nickname', JValue) then
      Result.Nickname := Self.stringFromJsonValue(JValue);
    if Json.ObjContains(Source, 'status', JValue) then
      Result.Status := Self.stringFromJsonValue(JValue);
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.AnimalFromJson(Source: string): Animal;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := AnimalFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TOrderDtoToJsonValue(Source: TOrderDto): TJSONValue;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    if Source.IdHasValue then
      Json.ObjAddProp(Result, 'id', Self.Int64ToJsonValue(Source.Id));
    if Source.PetIdHasValue then
      Json.ObjAddProp(Result, 'petId', Self.Int64ToJsonValue(Source.PetId));
    if Source.QuantityHasValue then
      Json.ObjAddProp(Result, 'quantity', Self.Int64ToJsonValue(Source.Quantity));
    if Source.ShipDateHasValue then
      Json.ObjAddProp(Result, 'shipDate', Self.TDateTimeToJsonValue(Source.ShipDate));
    if Source.StatusHasValue then
      Json.ObjAddProp(Result, 'status', Self.stringToJsonValue(Source.Status));
    if Source.CompleteHasValue then
      Json.ObjAddProp(Result, 'complete', Self.BooleanToJsonValue(Source.Complete));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TOrderDtoToJson(Source: TOrderDto): string;
var
  JValue: TJSONValue;
begin
  JValue := TOrderDtoToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TOrderDtoFromJsonValue(Source: TJSONValue): TOrderDto;
var
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TOrderDto.Create;
  try
    if Json.ObjContains(Source, 'id', JValue) then
      Result.Id := Self.Int64FromJsonValue(JValue);
    if Json.ObjContains(Source, 'petId', JValue) then
      Result.PetId := Self.Int64FromJsonValue(JValue);
    if Json.ObjContains(Source, 'quantity', JValue) then
      Result.Quantity := Self.Int64FromJsonValue(JValue);
    if Json.ObjContains(Source, 'shipDate', JValue) then
      Result.ShipDate := Self.TDateTimeFromJsonValue(JValue);
    if Json.ObjContains(Source, 'status', JValue) then
      Result.Status := Self.stringFromJsonValue(JValue);
    if Json.ObjContains(Source, 'complete', JValue) then
      Result.Complete := Self.BooleanFromJsonValue(JValue);
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TOrderDtoFromJson(Source: string): TOrderDto;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TOrderDtoFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TUserAddressDtoToJsonValue(Source: TUserAddressDto): TJSONValue;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    if Source.StreetHasValue then
      Json.ObjAddProp(Result, 'street', Self.stringToJsonValue(Source.Street));
    if Source.CityHasValue then
      Json.ObjAddProp(Result, 'city', Self.stringToJsonValue(Source.City));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TUserAddressDtoToJson(Source: TUserAddressDto): string;
var
  JValue: TJSONValue;
begin
  JValue := TUserAddressDtoToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TUserAddressDtoFromJsonValue(Source: TJSONValue): TUserAddressDto;
var
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TUserAddressDto.Create;
  try
    if Json.ObjContains(Source, 'street', JValue) then
      Result.Street := Self.stringFromJsonValue(JValue);
    if Json.ObjContains(Source, 'city', JValue) then
      Result.City := Self.stringFromJsonValue(JValue);
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TUserAddressDtoFromJson(Source: string): TUserAddressDto;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TUserAddressDtoFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TUserDtoToJsonValue(Source: TUserDto): TJSONValue;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    if Source.IdHasValue then
      Json.ObjAddProp(Result, 'id', Self.Int64ToJsonValue(Source.Id));
    if Source.UsernameHasValue then
      Json.ObjAddProp(Result, 'username', Self.stringToJsonValue(Source.Username));
    if Source.EmailHasValue then
      Json.ObjAddProp(Result, 'email', Self.stringToJsonValue(Source.Email));
    if Source.UserStatusHasValue then
      Json.ObjAddProp(Result, 'userStatus', Self.Int64ToJsonValue(Source.UserStatus));
    if Assigned(Source.Address) then
      Json.ObjAddProp(Result, 'address', Self.TUserAddressDtoToJsonValue(Source.Address));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TUserDtoToJson(Source: TUserDto): string;
var
  JValue: TJSONValue;
begin
  JValue := TUserDtoToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TUserDtoFromJsonValue(Source: TJSONValue): TUserDto;
var
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TUserDto.Create;
  try
    if Json.ObjContains(Source, 'id', JValue) then
      Result.Id := Self.Int64FromJsonValue(JValue);
    if Json.ObjContains(Source, 'username', JValue) then
      Result.Username := Self.stringFromJsonValue(JValue);
    if Json.ObjContains(Source, 'email', JValue) then
      Result.Email := Self.stringFromJsonValue(JValue);
    if Json.ObjContains(Source, 'userStatus', JValue) then
      Result.UserStatus := Self.Int64FromJsonValue(JValue);
    if Json.ObjContains(Source, 'address', JValue) then
      Result.Address := Self.TUserAddressDtoFromJsonValue(JValue);
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TUserDtoFromJson(Source: string): TUserDto;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TUserDtoFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.stringArrayToJsonValue(Source: stringArray): TJSONValue;
var
  Index: Integer;
begin
  Result := Json.CreateArray;
  try
    for Index := 0 to Length(Source) - 1 do
      Json.ArrayAdd(Result, Self.stringToJsonValue(Source[Index]));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.stringArrayToJson(Source: stringArray): string;
var
  JValue: TJSONValue;
begin
  JValue := stringArrayToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.stringArrayFromJsonValue(Source: TJSONValue): stringArray;
var
  Index: Integer;
begin
  if not Json.IsArray(Source) then
  begin
    SetLength(Result, 0);
    Exit;
  end;
  SetLength(Result, Json.ArrayLength(Source));
  for Index := 0 to Json.ArrayLength(Source) - 1 do
    Result[Index] := Self.stringFromJsonValue(Json.ArrayGet(Source, Index));
end;

function TJsonConverter.stringArrayFromJson(Source: string): stringArray;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := stringArrayFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.AnimalListToJsonValue(Source: AnimalList): TJSONValue;
var
  Index: Integer;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateArray;
  try
    for Index := 0 to Source.Count - 1 do
      Json.ArrayAdd(Result, Self.AnimalToJsonValue(Source[Index]));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.AnimalListToJson(Source: AnimalList): string;
var
  JValue: TJSONValue;
begin
  JValue := AnimalListToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.AnimalListFromJsonValue(Source: TJSONValue): AnimalList;
var
  Index: Integer;
begin
  if not Json.IsArray(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := AnimalList.Create;
  try
    for Index := 0 to Json.ArrayLength(Source) - 1 do
      Result.Add(Self.AnimalFromJsonValue(Json.ArrayGet(Source, Index)));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.AnimalListFromJson(Source: string): AnimalList;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := AnimalListFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

end.
