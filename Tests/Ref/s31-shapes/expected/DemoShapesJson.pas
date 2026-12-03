unit DemoShapesJson;

interface

uses
  OpenApiJson, 
  DemoShapesDtos, 
  Generics.Collections;

type
  TJsonConverter = class;
  
  TJsonConverter = class(TCustomJsonConverter)
  public
    function TOwnerToJsonValue(Source: TOwner): TJSONValue;
    function TOwnerToJson(Source: TOwner): string;
    function TOwnerFromJsonValue(Source: TJSONValue): TOwner;
    function TOwnerFromJson(Source: string): TOwner;
    function TStructureToJsonValue(Source: TStructure): TJSONValue;
    function TStructureToJson(Source: TStructure): string;
    function TStructureFromJsonValue(Source: TJSONValue): TStructure;
    function TStructureFromJson(Source: string): TStructure;
    function TFinishToJsonValue(Source: TFinish): TJSONValue;
    function TFinishToJson(Source: TFinish): string;
    function TFinishFromJsonValue(Source: TJSONValue): TFinish;
    function TFinishFromJson(Source: string): TFinish;
    function TBuildingFloorsItemItemToJsonValue(Source: TBuildingFloorsItemItem): TJSONValue;
    function TBuildingFloorsItemItemToJson(Source: TBuildingFloorsItemItem): string;
    function TBuildingFloorsItemItemFromJsonValue(Source: TJSONValue): TBuildingFloorsItemItem;
    function TBuildingFloorsItemItemFromJson(Source: string): TBuildingFloorsItemItem;
    function TBuildingFloorsItemItemListToJsonValue(Source: TBuildingFloorsItemItemList): TJSONValue;
    function TBuildingFloorsItemItemListToJson(Source: TBuildingFloorsItemItemList): string;
    function TBuildingFloorsItemItemListFromJsonValue(Source: TJSONValue): TBuildingFloorsItemItemList;
    function TBuildingFloorsItemItemListFromJson(Source: string): TBuildingFloorsItemItemList;
    function TBuildingFloorsItemItemListListToJsonValue(Source: TBuildingFloorsItemItemListList): TJSONValue;
    function TBuildingFloorsItemItemListListToJson(Source: TBuildingFloorsItemItemListList): string;
    function TBuildingFloorsItemItemListListFromJsonValue(Source: TJSONValue): TBuildingFloorsItemItemListList;
    function TBuildingFloorsItemItemListListFromJson(Source: string): TBuildingFloorsItemItemListList;
    function TBuildingPricesToJsonValue(Source: TBuildingPrices): TJSONValue;
    function TBuildingPricesToJson(Source: TBuildingPrices): string;
    function TBuildingPricesFromJsonValue(Source: TJSONValue): TBuildingPrices;
    function TBuildingPricesFromJson(Source: string): TBuildingPrices;
    function TBuildingLabelsToJsonValue(Source: TBuildingLabels): TJSONValue;
    function TBuildingLabelsToJson(Source: TBuildingLabels): string;
    function TBuildingLabelsFromJsonValue(Source: TJSONValue): TBuildingLabels;
    function TBuildingLabelsFromJson(Source: string): TBuildingLabels;
    function TRoomToJsonValue(Source: TRoom): TJSONValue;
    function TRoomToJson(Source: TRoom): string;
    function TRoomFromJsonValue(Source: TJSONValue): TRoom;
    function TRoomFromJson(Source: string): TRoom;
    function TBuildingRoomsToJsonValue(Source: TBuildingRooms): TJSONValue;
    function TBuildingRoomsToJson(Source: TBuildingRooms): string;
    function TBuildingRoomsFromJsonValue(Source: TJSONValue): TBuildingRooms;
    function TBuildingRoomsFromJson(Source: string): TBuildingRooms;
    function TRoomListToJsonValue(Source: TRoomList): TJSONValue;
    function TRoomListToJson(Source: TRoomList): string;
    function TRoomListFromJsonValue(Source: TJSONValue): TRoomList;
    function TRoomListFromJson(Source: string): TRoomList;
    function TBuildingZonesToJsonValue(Source: TBuildingZones): TJSONValue;
    function TBuildingZonesToJson(Source: TBuildingZones): string;
    function TBuildingZonesFromJsonValue(Source: TJSONValue): TBuildingZones;
    function TBuildingZonesFromJson(Source: string): TBuildingZones;
    function TBuildingToJsonValue(Source: TBuilding): TJSONValue;
    function TBuildingToJson(Source: TBuilding): string;
    function TBuildingFromJsonValue(Source: TJSONValue): TBuilding;
    function TBuildingFromJson(Source: string): TBuilding;
    function TEstimateRequestCountsToJsonValue(Source: TEstimateRequestCounts): TJSONValue;
    function TEstimateRequestCountsToJson(Source: TEstimateRequestCounts): string;
    function TEstimateRequestCountsFromJsonValue(Source: TJSONValue): TEstimateRequestCounts;
    function TEstimateRequestCountsFromJson(Source: string): TEstimateRequestCounts;
    function TEstimateRequestToJsonValue(Source: TEstimateRequest): TJSONValue;
    function TEstimateRequestToJson(Source: TEstimateRequest): string;
    function TEstimateRequestFromJsonValue(Source: TJSONValue): TEstimateRequest;
    function TEstimateRequestFromJson(Source: string): TEstimateRequest;
    function TEstimateBuildingOutputToJsonValue(Source: TEstimateBuildingOutput): TJSONValue;
    function TEstimateBuildingOutputToJson(Source: TEstimateBuildingOutput): string;
    function TEstimateBuildingOutputFromJsonValue(Source: TJSONValue): TEstimateBuildingOutput;
    function TEstimateBuildingOutputFromJson(Source: string): TEstimateBuildingOutput;
  end;
  
implementation

{ TJsonConverter }

function TJsonConverter.TOwnerToJsonValue(Source: TOwner): TJSONValue;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    if Source.NameHasValue then
      Json.ObjAddProp(Result, 'name', Self.stringToJsonValue(Source.Name));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TOwnerToJson(Source: TOwner): string;
var
  JValue: TJSONValue;
begin
  JValue := TOwnerToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TOwnerFromJsonValue(Source: TJSONValue): TOwner;
var
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TOwner.Create;
  try
    if Json.ObjContains(Source, 'name', JValue) then
      Result.Name := Self.stringFromJsonValue(JValue);
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TOwnerFromJson(Source: string): TOwner;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TOwnerFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TStructureToJsonValue(Source: TStructure): TJSONValue;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    Json.ObjAddProp(Result, 'area', Self.DoubleToJsonValue(Source.Area));
    Json.ObjAddProp(Result, 'height', Self.IntegerToJsonValue(Source.Height));
    if Source.MaterialHasValue then
      Json.ObjAddProp(Result, 'material', Self.stringToJsonValue(Source.Material));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TStructureToJson(Source: TStructure): string;
var
  JValue: TJSONValue;
begin
  JValue := TStructureToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TStructureFromJsonValue(Source: TJSONValue): TStructure;
var
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TStructure.Create;
  try
    if Json.ObjContains(Source, 'area', JValue) then
      Result.Area := Self.DoubleFromJsonValue(JValue);
    if Json.ObjContains(Source, 'height', JValue) then
      Result.Height := Self.IntegerFromJsonValue(JValue);
    if Json.ObjContains(Source, 'material', JValue) then
      Result.Material := Self.stringFromJsonValue(JValue);
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TStructureFromJson(Source: string): TStructure;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TStructureFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TFinishToJsonValue(Source: TFinish): TJSONValue;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    Json.ObjAddProp(Result, 'area', Self.IntegerToJsonValue(Source.Area));
    if Source.ColorHasValue then
      Json.ObjAddProp(Result, 'color', Self.stringToJsonValue(Source.Color));
    if Source.MaterialHasValue then
      Json.ObjAddProp(Result, 'material', Self.stringToJsonValue(Source.Material));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TFinishToJson(Source: TFinish): string;
var
  JValue: TJSONValue;
begin
  JValue := TFinishToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TFinishFromJsonValue(Source: TJSONValue): TFinish;
var
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TFinish.Create;
  try
    if Json.ObjContains(Source, 'area', JValue) then
      Result.Area := Self.IntegerFromJsonValue(JValue);
    if Json.ObjContains(Source, 'color', JValue) then
      Result.Color := Self.stringFromJsonValue(JValue);
    if Json.ObjContains(Source, 'material', JValue) then
      Result.Material := Self.stringFromJsonValue(JValue);
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TFinishFromJson(Source: string): TFinish;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TFinishFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingFloorsItemItemToJsonValue(Source: TBuildingFloorsItemItem): TJSONValue;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    Json.ObjAddProp(Result, 'area', Self.DoubleToJsonValue(Source.Area));
    if Source.HeightHasValue then
      Json.ObjAddProp(Result, 'height', Self.IntegerToJsonValue(Source.Height));
    if Source.MaterialHasValue then
      Json.ObjAddProp(Result, 'material', Self.stringToJsonValue(Source.Material));
    if Source.ColorHasValue then
      Json.ObjAddProp(Result, 'color', Self.stringToJsonValue(Source.Color));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingFloorsItemItemToJson(Source: TBuildingFloorsItemItem): string;
var
  JValue: TJSONValue;
begin
  JValue := TBuildingFloorsItemItemToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingFloorsItemItemFromJsonValue(Source: TJSONValue): TBuildingFloorsItemItem;
var
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TBuildingFloorsItemItem.Create;
  try
    if Json.ObjContains(Source, 'area', JValue) then
      Result.Area := Self.DoubleFromJsonValue(JValue);
    if Json.ObjContains(Source, 'height', JValue) then
      Result.Height := Self.IntegerFromJsonValue(JValue);
    if Json.ObjContains(Source, 'material', JValue) then
      Result.Material := Self.stringFromJsonValue(JValue);
    if Json.ObjContains(Source, 'color', JValue) then
      Result.Color := Self.stringFromJsonValue(JValue);
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingFloorsItemItemFromJson(Source: string): TBuildingFloorsItemItem;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TBuildingFloorsItemItemFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingFloorsItemItemListToJsonValue(Source: TBuildingFloorsItemItemList): TJSONValue;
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
      Json.ArrayAdd(Result, Self.TBuildingFloorsItemItemToJsonValue(Source[Index]));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingFloorsItemItemListToJson(Source: TBuildingFloorsItemItemList): string;
var
  JValue: TJSONValue;
begin
  JValue := TBuildingFloorsItemItemListToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingFloorsItemItemListFromJsonValue(Source: TJSONValue): TBuildingFloorsItemItemList;
var
  Index: Integer;
begin
  if not Json.IsArray(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TBuildingFloorsItemItemList.Create;
  try
    for Index := 0 to Json.ArrayLength(Source) - 1 do
      Result.Add(Self.TBuildingFloorsItemItemFromJsonValue(Json.ArrayGet(Source, Index)));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingFloorsItemItemListFromJson(Source: string): TBuildingFloorsItemItemList;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TBuildingFloorsItemItemListFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingFloorsItemItemListListToJsonValue(Source: TBuildingFloorsItemItemListList): TJSONValue;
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
      Json.ArrayAdd(Result, Self.TBuildingFloorsItemItemListToJsonValue(Source[Index]));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingFloorsItemItemListListToJson(Source: TBuildingFloorsItemItemListList): string;
var
  JValue: TJSONValue;
begin
  JValue := TBuildingFloorsItemItemListListToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingFloorsItemItemListListFromJsonValue(Source: TJSONValue): TBuildingFloorsItemItemListList;
var
  Index: Integer;
begin
  if not Json.IsArray(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TBuildingFloorsItemItemListList.Create;
  try
    for Index := 0 to Json.ArrayLength(Source) - 1 do
      Result.Add(Self.TBuildingFloorsItemItemListFromJsonValue(Json.ArrayGet(Source, Index)));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingFloorsItemItemListListFromJson(Source: string): TBuildingFloorsItemItemListList;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TBuildingFloorsItemItemListListFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingPricesToJsonValue(Source: TBuildingPrices): TJSONValue;
var
  Key: string;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    for Key in Source.Keys do
      Json.ObjAddProp(Result, Key, Self.DoubleToJsonValue(Source[Key]));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingPricesToJson(Source: TBuildingPrices): string;
var
  JValue: TJSONValue;
begin
  JValue := TBuildingPricesToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingPricesFromJsonValue(Source: TJSONValue): TBuildingPrices;
var
  Key: string;
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TBuildingPrices.Create;
  try
    for Key in Json.ObjKeys(Source) do
      if Json.ObjContains(Source, Key, JValue) then
        Result.AddOrSetValue(Key, Self.DoubleFromJsonValue(JValue));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingPricesFromJson(Source: string): TBuildingPrices;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TBuildingPricesFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingLabelsToJsonValue(Source: TBuildingLabels): TJSONValue;
var
  Key: string;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    for Key in Source.Keys do
      Json.ObjAddProp(Result, Key, Self.stringToJsonValue(Source[Key]));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingLabelsToJson(Source: TBuildingLabels): string;
var
  JValue: TJSONValue;
begin
  JValue := TBuildingLabelsToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingLabelsFromJsonValue(Source: TJSONValue): TBuildingLabels;
var
  Key: string;
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TBuildingLabels.Create;
  try
    for Key in Json.ObjKeys(Source) do
      if Json.ObjContains(Source, Key, JValue) then
        Result.AddOrSetValue(Key, Self.stringFromJsonValue(JValue));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingLabelsFromJson(Source: string): TBuildingLabels;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TBuildingLabelsFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TRoomToJsonValue(Source: TRoom): TJSONValue;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    if Source.NameHasValue then
      Json.ObjAddProp(Result, 'name', Self.stringToJsonValue(Source.Name));
    if Source.SurfaceHasValue then
      Json.ObjAddProp(Result, 'surface', Self.DoubleToJsonValue(Source.Surface));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TRoomToJson(Source: TRoom): string;
var
  JValue: TJSONValue;
begin
  JValue := TRoomToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TRoomFromJsonValue(Source: TJSONValue): TRoom;
var
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TRoom.Create;
  try
    if Json.ObjContains(Source, 'name', JValue) then
      Result.Name := Self.stringFromJsonValue(JValue);
    if Json.ObjContains(Source, 'surface', JValue) then
      Result.Surface := Self.DoubleFromJsonValue(JValue);
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TRoomFromJson(Source: string): TRoom;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TRoomFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingRoomsToJsonValue(Source: TBuildingRooms): TJSONValue;
var
  Key: string;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    for Key in Source.Keys do
      Json.ObjAddProp(Result, Key, Self.TRoomToJsonValue(Source[Key]));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingRoomsToJson(Source: TBuildingRooms): string;
var
  JValue: TJSONValue;
begin
  JValue := TBuildingRoomsToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingRoomsFromJsonValue(Source: TJSONValue): TBuildingRooms;
var
  Key: string;
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TBuildingRooms.Create;
  try
    for Key in Json.ObjKeys(Source) do
      if Json.ObjContains(Source, Key, JValue) then
        Result.AddOrSetValue(Key, Self.TRoomFromJsonValue(JValue));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingRoomsFromJson(Source: string): TBuildingRooms;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TBuildingRoomsFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TRoomListToJsonValue(Source: TRoomList): TJSONValue;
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
      Json.ArrayAdd(Result, Self.TRoomToJsonValue(Source[Index]));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TRoomListToJson(Source: TRoomList): string;
var
  JValue: TJSONValue;
begin
  JValue := TRoomListToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TRoomListFromJsonValue(Source: TJSONValue): TRoomList;
var
  Index: Integer;
begin
  if not Json.IsArray(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TRoomList.Create;
  try
    for Index := 0 to Json.ArrayLength(Source) - 1 do
      Result.Add(Self.TRoomFromJsonValue(Json.ArrayGet(Source, Index)));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TRoomListFromJson(Source: string): TRoomList;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TRoomListFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingZonesToJsonValue(Source: TBuildingZones): TJSONValue;
var
  Key: string;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    for Key in Source.Keys do
      Json.ObjAddProp(Result, Key, Self.TRoomListToJsonValue(Source[Key]));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingZonesToJson(Source: TBuildingZones): string;
var
  JValue: TJSONValue;
begin
  JValue := TBuildingZonesToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingZonesFromJsonValue(Source: TJSONValue): TBuildingZones;
var
  Key: string;
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TBuildingZones.Create;
  try
    for Key in Json.ObjKeys(Source) do
      if Json.ObjContains(Source, Key, JValue) then
        Result.AddOrSetValue(Key, Self.TRoomListFromJsonValue(JValue));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingZonesFromJson(Source: string): TBuildingZones;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TBuildingZonesFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingToJsonValue(Source: TBuilding): TJSONValue;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    Json.ObjAddProp(Result, 'name', Self.stringToJsonValue(Source.Name));
    if Source.CommentHasValue then
      Json.ObjAddProp(Result, 'comment', Self.stringToJsonValue(Source.Comment));
    if Assigned(Source.Owner) then
      Json.ObjAddProp(Result, 'owner', Self.TOwnerToJsonValue(Source.Owner));
    Json.ObjAddProp(Result, 'floors', Self.TBuildingFloorsItemItemListListToJsonValue(Source.Floors));
    if Assigned(Source.Prices) then
      Json.ObjAddProp(Result, 'prices', Self.TBuildingPricesToJsonValue(Source.Prices));
    if Assigned(Source.Labels) then
      Json.ObjAddProp(Result, 'labels', Self.TBuildingLabelsToJsonValue(Source.Labels));
    if Assigned(Source.Rooms) then
      Json.ObjAddProp(Result, 'rooms', Self.TBuildingRoomsToJsonValue(Source.Rooms));
    if Assigned(Source.Zones) then
      Json.ObjAddProp(Result, 'zones', Self.TBuildingZonesToJsonValue(Source.Zones));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingToJson(Source: TBuilding): string;
var
  JValue: TJSONValue;
begin
  JValue := TBuildingToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TBuildingFromJsonValue(Source: TJSONValue): TBuilding;
var
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TBuilding.Create;
  try
    if Json.ObjContains(Source, 'name', JValue) then
      Result.Name := Self.stringFromJsonValue(JValue);
    if Json.ObjContains(Source, 'comment', JValue) then
      Result.Comment := Self.stringFromJsonValue(JValue);
    if Json.ObjContains(Source, 'owner', JValue) then
      Result.Owner := Self.TOwnerFromJsonValue(JValue);
    if Json.ObjContains(Source, 'floors', JValue) then
      Result.Floors := Self.TBuildingFloorsItemItemListListFromJsonValue(JValue);
    if Json.ObjContains(Source, 'prices', JValue) then
      Result.Prices := Self.TBuildingPricesFromJsonValue(JValue);
    if Json.ObjContains(Source, 'labels', JValue) then
      Result.Labels := Self.TBuildingLabelsFromJsonValue(JValue);
    if Json.ObjContains(Source, 'rooms', JValue) then
      Result.Rooms := Self.TBuildingRoomsFromJsonValue(JValue);
    if Json.ObjContains(Source, 'zones', JValue) then
      Result.Zones := Self.TBuildingZonesFromJsonValue(JValue);
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TBuildingFromJson(Source: string): TBuilding;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TBuildingFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TEstimateRequestCountsToJsonValue(Source: TEstimateRequestCounts): TJSONValue;
var
  Key: string;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    for Key in Source.Keys do
      Json.ObjAddProp(Result, Key, Self.IntegerToJsonValue(Source[Key]));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TEstimateRequestCountsToJson(Source: TEstimateRequestCounts): string;
var
  JValue: TJSONValue;
begin
  JValue := TEstimateRequestCountsToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TEstimateRequestCountsFromJsonValue(Source: TJSONValue): TEstimateRequestCounts;
var
  Key: string;
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TEstimateRequestCounts.Create;
  try
    for Key in Json.ObjKeys(Source) do
      if Json.ObjContains(Source, Key, JValue) then
        Result.AddOrSetValue(Key, Self.IntegerFromJsonValue(JValue));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TEstimateRequestCountsFromJson(Source: string): TEstimateRequestCounts;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TEstimateRequestCountsFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TEstimateRequestToJsonValue(Source: TEstimateRequest): TJSONValue;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    if Assigned(Source.Building) then
      Json.ObjAddProp(Result, 'building', Self.TBuildingToJsonValue(Source.Building));
    if Assigned(Source.Counts) then
      Json.ObjAddProp(Result, 'counts', Self.TEstimateRequestCountsToJsonValue(Source.Counts));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TEstimateRequestToJson(Source: TEstimateRequest): string;
var
  JValue: TJSONValue;
begin
  JValue := TEstimateRequestToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TEstimateRequestFromJsonValue(Source: TJSONValue): TEstimateRequest;
var
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TEstimateRequest.Create;
  try
    if Json.ObjContains(Source, 'building', JValue) then
      Result.Building := Self.TBuildingFromJsonValue(JValue);
    if Json.ObjContains(Source, 'counts', JValue) then
      Result.Counts := Self.TEstimateRequestCountsFromJsonValue(JValue);
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TEstimateRequestFromJson(Source: string): TEstimateRequest;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TEstimateRequestFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TEstimateBuildingOutputToJsonValue(Source: TEstimateBuildingOutput): TJSONValue;
var
  Key: string;
begin
  if not Assigned(Source) then
  begin
    Result := Json.CreateNull;
    Exit;
  end;
  Result := Json.CreateObject;
  try
    for Key in Source.Keys do
      Json.ObjAddProp(Result, Key, Self.DoubleToJsonValue(Source[Key]));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TEstimateBuildingOutputToJson(Source: TEstimateBuildingOutput): string;
var
  JValue: TJSONValue;
begin
  JValue := TEstimateBuildingOutputToJsonValue(Source);
  try
    Result := JsonValueToJson(JValue);
  finally
    JValue.Free;
  end;
end;

function TJsonConverter.TEstimateBuildingOutputFromJsonValue(Source: TJSONValue): TEstimateBuildingOutput;
var
  Key: string;
  JValue: TJSONValue;
begin
  if not Json.IsObject(Source) then
  begin
    Result := nil;
    Exit;
  end;
  Result := TEstimateBuildingOutput.Create;
  try
    for Key in Json.ObjKeys(Source) do
      if Json.ObjContains(Source, Key, JValue) then
        Result.AddOrSetValue(Key, Self.DoubleFromJsonValue(JValue));
  except
    Result.Free;
    raise;
  end;
end;

function TJsonConverter.TEstimateBuildingOutputFromJson(Source: string): TEstimateBuildingOutput;
var
  JValue: TJSONValue;
begin
  JValue := JsonToJsonValue(Source);
  try
    Result := TEstimateBuildingOutputFromJsonValue(JValue);
  finally
    JValue.Free;
  end;
end;

end.
