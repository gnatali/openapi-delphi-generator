unit DemoShapesDtos;

{$IFDEF FPC}{$MODE Delphi}{$ENDIF}

interface

uses
  Generics.Collections, 
  SysUtils;

type
  TOwner = class;
  TStructure = class;
  TFinish = class;
  TBuildingFloorsItemItem = class;
  TBuildingFloorsItemItemList = class;
  TBuildingFloorsItemItemListList = class;
  TBuildingPrices = class;
  TBuildingLabels = class;
  TRoom = class;
  TBuildingRooms = class;
  TRoomList = class;
  TBuildingZones = class;
  TBuilding = class;
  TEstimateRequestCounts = class;
  TEstimateRequest = class;
  TEstimateBuildingOutput = class;
  
  TOwner = class
  private
    FName: string;
    FNameHasValue: Boolean;
    procedure SetName(const Value: string);
  public
    property Name: string read FName write SetName;
    property NameHasValue: Boolean read FNameHasValue write FNameHasValue;
  end;
  
  TStructure = class
  private
    FArea: Double;
    FHeight: Integer;
    FMaterial: string;
    FMaterialHasValue: Boolean;
    procedure SetMaterial(const Value: string);
  public
    property Area: Double read FArea write FArea;
    property Height: Integer read FHeight write FHeight;
    property Material: string read FMaterial write SetMaterial;
    property MaterialHasValue: Boolean read FMaterialHasValue write FMaterialHasValue;
  end;
  
  TFinish = class
  private
    FArea: Integer;
    FColor: string;
    FColorHasValue: Boolean;
    FMaterial: string;
    FMaterialHasValue: Boolean;
    procedure SetColor(const Value: string);
    procedure SetMaterial(const Value: string);
  public
    property Area: Integer read FArea write FArea;
    property Color: string read FColor write SetColor;
    property ColorHasValue: Boolean read FColorHasValue write FColorHasValue;
    property Material: string read FMaterial write SetMaterial;
    property MaterialHasValue: Boolean read FMaterialHasValue write FMaterialHasValue;
  end;
  
  TBuildingFloorsItemItem = class
  private
    FArea: Double;
    FHeight: Integer;
    FHeightHasValue: Boolean;
    FMaterial: string;
    FMaterialHasValue: Boolean;
    FColor: string;
    FColorHasValue: Boolean;
    procedure SetHeight(const Value: Integer);
    procedure SetMaterial(const Value: string);
    procedure SetColor(const Value: string);
  public
    property Area: Double read FArea write FArea;
    property Height: Integer read FHeight write SetHeight;
    property HeightHasValue: Boolean read FHeightHasValue write FHeightHasValue;
    property Material: string read FMaterial write SetMaterial;
    property MaterialHasValue: Boolean read FMaterialHasValue write FMaterialHasValue;
    property Color: string read FColor write SetColor;
    property ColorHasValue: Boolean read FColorHasValue write FColorHasValue;
  end;
  
  TBuildingFloorsItemItemList = class(TObjectList<TBuildingFloorsItemItem>)
  end;
  
  TBuildingFloorsItemItemListList = class(TObjectList<TBuildingFloorsItemItemList>)
  end;
  
  TBuildingPrices = class(TDictionary<string, Double>)
  end;
  
  TBuildingLabels = class(TDictionary<string, string>)
  end;
  
  TRoom = class
  private
    FName: string;
    FNameHasValue: Boolean;
    FSurface: Double;
    FSurfaceHasValue: Boolean;
    procedure SetName(const Value: string);
    procedure SetSurface(const Value: Double);
  public
    property Name: string read FName write SetName;
    property NameHasValue: Boolean read FNameHasValue write FNameHasValue;
    property Surface: Double read FSurface write SetSurface;
    property SurfaceHasValue: Boolean read FSurfaceHasValue write FSurfaceHasValue;
  end;
  
  TBuildingRooms = class(TObjectDictionary<string, TRoom>)
  public
    constructor Create;
  end;
  
  TRoomList = class(TObjectList<TRoom>)
  end;
  
  TBuildingZones = class(TObjectDictionary<string, TRoomList>)
  public
    constructor Create;
  end;
  
  TBuilding = class
  private
    FName: string;
    FComment: string;
    FCommentHasValue: Boolean;
    FOwner: TOwner;
    FFloors: TBuildingFloorsItemItemListList;
    FPrices: TBuildingPrices;
    FLabels: TBuildingLabels;
    FRooms: TBuildingRooms;
    FZones: TBuildingZones;
    procedure SetComment(const Value: string);
    procedure SetOwner(const Value: TOwner);
    procedure SetFloors(const Value: TBuildingFloorsItemItemListList);
    procedure SetPrices(const Value: TBuildingPrices);
    procedure SetLabels(const Value: TBuildingLabels);
    procedure SetRooms(const Value: TBuildingRooms);
    procedure SetZones(const Value: TBuildingZones);
  public
    constructor Create;
    destructor Destroy; override;
    property Name: string read FName write FName;
    property Comment: string read FComment write SetComment;
    property CommentHasValue: Boolean read FCommentHasValue write FCommentHasValue;
    property Owner: TOwner read FOwner write SetOwner;
    property Floors: TBuildingFloorsItemItemListList read FFloors write SetFloors;
    property Prices: TBuildingPrices read FPrices write SetPrices;
    property Labels: TBuildingLabels read FLabels write SetLabels;
    property Rooms: TBuildingRooms read FRooms write SetRooms;
    property Zones: TBuildingZones read FZones write SetZones;
  end;
  
  TEstimateRequestCounts = class(TDictionary<string, Integer>)
  end;
  
  TEstimateRequest = class
  private
    FBuilding: TBuilding;
    FCounts: TEstimateRequestCounts;
    procedure SetBuilding(const Value: TBuilding);
    procedure SetCounts(const Value: TEstimateRequestCounts);
  public
    destructor Destroy; override;
    property Building: TBuilding read FBuilding write SetBuilding;
    property Counts: TEstimateRequestCounts read FCounts write SetCounts;
  end;
  
  TEstimateBuildingOutput = class(TDictionary<string, Double>)
  end;
  
implementation

{ TOwner }

procedure TOwner.SetName(const Value: string);
begin
  FName := Value;
  FNameHasValue := True;
end;

{ TStructure }

procedure TStructure.SetMaterial(const Value: string);
begin
  FMaterial := Value;
  FMaterialHasValue := True;
end;

{ TFinish }

procedure TFinish.SetColor(const Value: string);
begin
  FColor := Value;
  FColorHasValue := True;
end;

procedure TFinish.SetMaterial(const Value: string);
begin
  FMaterial := Value;
  FMaterialHasValue := True;
end;

{ TBuildingFloorsItemItem }

procedure TBuildingFloorsItemItem.SetHeight(const Value: Integer);
begin
  FHeight := Value;
  FHeightHasValue := True;
end;

procedure TBuildingFloorsItemItem.SetMaterial(const Value: string);
begin
  FMaterial := Value;
  FMaterialHasValue := True;
end;

procedure TBuildingFloorsItemItem.SetColor(const Value: string);
begin
  FColor := Value;
  FColorHasValue := True;
end;

{ TRoom }

procedure TRoom.SetName(const Value: string);
begin
  FName := Value;
  FNameHasValue := True;
end;

procedure TRoom.SetSurface(const Value: Double);
begin
  FSurface := Value;
  FSurfaceHasValue := True;
end;

{ TBuildingRooms }

constructor TBuildingRooms.Create;
begin
  inherited Create([doOwnsValues]);
end;

{ TBuildingZones }

constructor TBuildingZones.Create;
begin
  inherited Create([doOwnsValues]);
end;

{ TBuilding }

constructor TBuilding.Create;
begin
  inherited;
  FFloors := TBuildingFloorsItemItemListList.Create;
end;

destructor TBuilding.Destroy;
begin
  FZones.Free;
  FRooms.Free;
  FLabels.Free;
  FPrices.Free;
  FFloors.Free;
  FOwner.Free;
  inherited;
end;

procedure TBuilding.SetComment(const Value: string);
begin
  FComment := Value;
  FCommentHasValue := True;
end;

procedure TBuilding.SetOwner(const Value: TOwner);
begin
  if Value <> FOwner then
  begin
    FOwner.Free;
    FOwner := Value;
  end;
end;

procedure TBuilding.SetFloors(const Value: TBuildingFloorsItemItemListList);
begin
  if Value <> FFloors then
  begin
    FFloors.Free;
    FFloors := Value;
  end;
end;

procedure TBuilding.SetPrices(const Value: TBuildingPrices);
begin
  if Value <> FPrices then
  begin
    FPrices.Free;
    FPrices := Value;
  end;
end;

procedure TBuilding.SetLabels(const Value: TBuildingLabels);
begin
  if Value <> FLabels then
  begin
    FLabels.Free;
    FLabels := Value;
  end;
end;

procedure TBuilding.SetRooms(const Value: TBuildingRooms);
begin
  if Value <> FRooms then
  begin
    FRooms.Free;
    FRooms := Value;
  end;
end;

procedure TBuilding.SetZones(const Value: TBuildingZones);
begin
  if Value <> FZones then
  begin
    FZones.Free;
    FZones := Value;
  end;
end;

{ TEstimateRequest }

destructor TEstimateRequest.Destroy;
begin
  FCounts.Free;
  FBuilding.Free;
  inherited;
end;

procedure TEstimateRequest.SetBuilding(const Value: TBuilding);
begin
  if Value <> FBuilding then
  begin
    FBuilding.Free;
    FBuilding := Value;
  end;
end;

procedure TEstimateRequest.SetCounts(const Value: TEstimateRequestCounts);
begin
  if Value <> FCounts then
  begin
    FCounts.Free;
    FCounts := Value;
  end;
end;

end.
