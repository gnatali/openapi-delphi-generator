unit DemoOptionsDtos;

{$IFDEF FPC}{$MODE Delphi}{$ENDIF}

interface

uses
  Generics.Collections, 
  SysUtils;

type
  stringArray = array of string;
  
  TCategoryDto = class;
  TTagDto = class;
  stringList = class;
  TTagDtoList = class;
  Animal = class;
  TOrderDto = class;
  TUserAddressDto = class;
  TUserDto = class;
  AnimalList = class;
  
  TCategoryDto = class
  private
    FId: Int64;
    FIdHasValue: Boolean;
    FName: string;
    FNameHasValue: Boolean;
    procedure SetId(const Value: Int64);
    procedure SetName(const Value: string);
  public
    property Id: Int64 read FId write SetId;
    property IdHasValue: Boolean read FIdHasValue write FIdHasValue;
    property Name: string read FName write SetName;
    property NameHasValue: Boolean read FNameHasValue write FNameHasValue;
  end;
  
  TTagDto = class
  private
    FId: Int64;
    FIdHasValue: Boolean;
    FName: string;
    FNameHasValue: Boolean;
    procedure SetId(const Value: Int64);
    procedure SetName(const Value: string);
  public
    property Id: Int64 read FId write SetId;
    property IdHasValue: Boolean read FIdHasValue write FIdHasValue;
    property Name: string read FName write SetName;
    property NameHasValue: Boolean read FNameHasValue write FNameHasValue;
  end;
  
  stringList = class(TList<string>)
  end;
  
  TTagDtoList = class(TObjectList<TTagDto>)
  end;
  
  Animal = class
  private
    FId: Int64;
    FIdHasValue: Boolean;
    FCategory: TCategoryDto;
    FName: string;
    FPhotoUrls: stringList;
    FTags: TTagDtoList;
    FWeight: Double;
    FWeightHasValue: Boolean;
    FBirthDate: TDate;
    FBirthDateHasValue: Boolean;
    FNickname: string;
    FNicknameHasValue: Boolean;
    FStatus: string;
    FStatusHasValue: Boolean;
    procedure SetId(const Value: Int64);
    procedure SetCategory(const Value: TCategoryDto);
    procedure SetPhotos(const Value: stringList);
    procedure SetTags(const Value: TTagDtoList);
    procedure SetWeight(const Value: Double);
    procedure SetBirthDate(const Value: TDate);
    procedure SetNickname(const Value: string);
    procedure SetStatus(const Value: string);
  public
    constructor Create;
    destructor Destroy; override;
    property Id: Int64 read FId write SetId;
    property IdHasValue: Boolean read FIdHasValue write FIdHasValue;
    property Category: TCategoryDto read FCategory write SetCategory;
    property Name: string read FName write FName;
    property Photos: stringList read FPhotoUrls write SetPhotos;
    property Tags: TTagDtoList read FTags write SetTags;
    property Weight: Double read FWeight write SetWeight;
    property WeightHasValue: Boolean read FWeightHasValue write FWeightHasValue;
    property BirthDate: TDate read FBirthDate write SetBirthDate;
    property BirthDateHasValue: Boolean read FBirthDateHasValue write FBirthDateHasValue;
    property Nickname: string read FNickname write SetNickname;
    property NicknameHasValue: Boolean read FNicknameHasValue write FNicknameHasValue;
    property Status: string read FStatus write SetStatus;
    property StatusHasValue: Boolean read FStatusHasValue write FStatusHasValue;
  end;
  
  TOrderDto = class
  private
    FId: Int64;
    FIdHasValue: Boolean;
    FPetId: Int64;
    FPetIdHasValue: Boolean;
    FQuantity: Int64;
    FQuantityHasValue: Boolean;
    FShipDate: TDateTime;
    FShipDateHasValue: Boolean;
    FStatus: string;
    FStatusHasValue: Boolean;
    FComplete: Boolean;
    FCompleteHasValue: Boolean;
    procedure SetId(const Value: Int64);
    procedure SetPetId(const Value: Int64);
    procedure SetQuantity(const Value: Int64);
    procedure SetShipDate(const Value: TDateTime);
    procedure SetStatus(const Value: string);
    procedure SetComplete(const Value: Boolean);
  public
    property Id: Int64 read FId write SetId;
    property IdHasValue: Boolean read FIdHasValue write FIdHasValue;
    property PetId: Int64 read FPetId write SetPetId;
    property PetIdHasValue: Boolean read FPetIdHasValue write FPetIdHasValue;
    property Quantity: Int64 read FQuantity write SetQuantity;
    property QuantityHasValue: Boolean read FQuantityHasValue write FQuantityHasValue;
    property ShipDate: TDateTime read FShipDate write SetShipDate;
    property ShipDateHasValue: Boolean read FShipDateHasValue write FShipDateHasValue;
    property Status: string read FStatus write SetStatus;
    property StatusHasValue: Boolean read FStatusHasValue write FStatusHasValue;
    property Complete: Boolean read FComplete write SetComplete;
    property CompleteHasValue: Boolean read FCompleteHasValue write FCompleteHasValue;
  end;
  
  TUserAddressDto = class
  private
    FStreet: string;
    FStreetHasValue: Boolean;
    FCity: string;
    FCityHasValue: Boolean;
    procedure SetStreet(const Value: string);
    procedure SetCity(const Value: string);
  public
    property Street: string read FStreet write SetStreet;
    property StreetHasValue: Boolean read FStreetHasValue write FStreetHasValue;
    property City: string read FCity write SetCity;
    property CityHasValue: Boolean read FCityHasValue write FCityHasValue;
  end;
  
  TUserDto = class
  private
    FId: Int64;
    FIdHasValue: Boolean;
    FUsername: string;
    FUsernameHasValue: Boolean;
    FEmail: string;
    FEmailHasValue: Boolean;
    FUserStatus: Int64;
    FUserStatusHasValue: Boolean;
    FAddress: TUserAddressDto;
    procedure SetId(const Value: Int64);
    procedure SetUsername(const Value: string);
    procedure SetEmail(const Value: string);
    procedure SetUserStatus(const Value: Int64);
    procedure SetAddress(const Value: TUserAddressDto);
  public
    destructor Destroy; override;
    property Id: Int64 read FId write SetId;
    property IdHasValue: Boolean read FIdHasValue write FIdHasValue;
    property Username: string read FUsername write SetUsername;
    property UsernameHasValue: Boolean read FUsernameHasValue write FUsernameHasValue;
    property Email: string read FEmail write SetEmail;
    property EmailHasValue: Boolean read FEmailHasValue write FEmailHasValue;
    property UserStatus: Int64 read FUserStatus write SetUserStatus;
    property UserStatusHasValue: Boolean read FUserStatusHasValue write FUserStatusHasValue;
    property Address: TUserAddressDto read FAddress write SetAddress;
  end;
  
  AnimalList = class(TObjectList<Animal>)
  end;
  
implementation

{ TCategoryDto }

procedure TCategoryDto.SetId(const Value: Int64);
begin
  FId := Value;
  FIdHasValue := True;
end;

procedure TCategoryDto.SetName(const Value: string);
begin
  FName := Value;
  FNameHasValue := True;
end;

{ TTagDto }

procedure TTagDto.SetId(const Value: Int64);
begin
  FId := Value;
  FIdHasValue := True;
end;

procedure TTagDto.SetName(const Value: string);
begin
  FName := Value;
  FNameHasValue := True;
end;

{ Animal }

constructor Animal.Create;
begin
  inherited;
  FPhotoUrls := stringList.Create;
end;

destructor Animal.Destroy;
begin
  FTags.Free;
  FPhotoUrls.Free;
  FCategory.Free;
  inherited;
end;

procedure Animal.SetId(const Value: Int64);
begin
  FId := Value;
  FIdHasValue := True;
end;

procedure Animal.SetCategory(const Value: TCategoryDto);
begin
  if Value <> FCategory then
  begin
    FCategory.Free;
    FCategory := Value;
  end;
end;

procedure Animal.SetPhotos(const Value: stringList);
begin
  if Value <> FPhotoUrls then
  begin
    FPhotoUrls.Free;
    FPhotoUrls := Value;
  end;
end;

procedure Animal.SetTags(const Value: TTagDtoList);
begin
  if Value <> FTags then
  begin
    FTags.Free;
    FTags := Value;
  end;
end;

procedure Animal.SetWeight(const Value: Double);
begin
  FWeight := Value;
  FWeightHasValue := True;
end;

procedure Animal.SetBirthDate(const Value: TDate);
begin
  FBirthDate := Value;
  FBirthDateHasValue := True;
end;

procedure Animal.SetNickname(const Value: string);
begin
  FNickname := Value;
  FNicknameHasValue := True;
end;

procedure Animal.SetStatus(const Value: string);
begin
  FStatus := Value;
  FStatusHasValue := True;
end;

{ TOrderDto }

procedure TOrderDto.SetId(const Value: Int64);
begin
  FId := Value;
  FIdHasValue := True;
end;

procedure TOrderDto.SetPetId(const Value: Int64);
begin
  FPetId := Value;
  FPetIdHasValue := True;
end;

procedure TOrderDto.SetQuantity(const Value: Int64);
begin
  FQuantity := Value;
  FQuantityHasValue := True;
end;

procedure TOrderDto.SetShipDate(const Value: TDateTime);
begin
  FShipDate := Value;
  FShipDateHasValue := True;
end;

procedure TOrderDto.SetStatus(const Value: string);
begin
  FStatus := Value;
  FStatusHasValue := True;
end;

procedure TOrderDto.SetComplete(const Value: Boolean);
begin
  FComplete := Value;
  FCompleteHasValue := True;
end;

{ TUserAddressDto }

procedure TUserAddressDto.SetStreet(const Value: string);
begin
  FStreet := Value;
  FStreetHasValue := True;
end;

procedure TUserAddressDto.SetCity(const Value: string);
begin
  FCity := Value;
  FCityHasValue := True;
end;

{ TUserDto }

destructor TUserDto.Destroy;
begin
  FAddress.Free;
  inherited;
end;

procedure TUserDto.SetId(const Value: Int64);
begin
  FId := Value;
  FIdHasValue := True;
end;

procedure TUserDto.SetUsername(const Value: string);
begin
  FUsername := Value;
  FUsernameHasValue := True;
end;

procedure TUserDto.SetEmail(const Value: string);
begin
  FEmail := Value;
  FEmailHasValue := True;
end;

procedure TUserDto.SetUserStatus(const Value: Int64);
begin
  FUserStatus := Value;
  FUserStatusHasValue := True;
end;

procedure TUserDto.SetAddress(const Value: TUserAddressDto);
begin
  if Value <> FAddress then
  begin
    FAddress.Free;
    FAddress := Value;
  end;
end;

end.
