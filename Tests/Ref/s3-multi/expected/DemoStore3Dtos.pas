unit DemoStore3Dtos;

{$IFDEF FPC}{$MODE Delphi}{$ENDIF}

interface

uses
  Generics.Collections, 
  SysUtils;

type
  stringArray = array of string;
  
  TCategory = class;
  TTag = class;
  stringList = class;
  TTagList = class;
  TPet = class;
  TOrder = class;
  TUserAddress = class;
  TUser = class;
  TPetList = class;
  
  TCategory = class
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
  
  TTag = class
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
  
  TTagList = class(TObjectList<TTag>)
  end;
  
  TPet = class
  private
    FId: Int64;
    FIdHasValue: Boolean;
    FCategory: TCategory;
    FName: string;
    FPhotoUrls: stringList;
    FTags: TTagList;
    FWeight: Double;
    FWeightHasValue: Boolean;
    FBirthDate: TDate;
    FBirthDateHasValue: Boolean;
    FNickname: string;
    FNicknameHasValue: Boolean;
    FStatus: string;
    FStatusHasValue: Boolean;
    procedure SetId(const Value: Int64);
    procedure SetCategory(const Value: TCategory);
    procedure SetPhotoUrls(const Value: stringList);
    procedure SetTags(const Value: TTagList);
    procedure SetWeight(const Value: Double);
    procedure SetBirthDate(const Value: TDate);
    procedure SetNickname(const Value: string);
    procedure SetStatus(const Value: string);
  public
    constructor Create;
    destructor Destroy; override;
    property Id: Int64 read FId write SetId;
    property IdHasValue: Boolean read FIdHasValue write FIdHasValue;
    property Category: TCategory read FCategory write SetCategory;
    /// <summary>
    /// Nom de l'animal
    /// </summary>
    property Name: string read FName write FName;
    property PhotoUrls: stringList read FPhotoUrls write SetPhotoUrls;
    property Tags: TTagList read FTags write SetTags;
    property Weight: Double read FWeight write SetWeight;
    property WeightHasValue: Boolean read FWeightHasValue write FWeightHasValue;
    property BirthDate: TDate read FBirthDate write SetBirthDate;
    property BirthDateHasValue: Boolean read FBirthDateHasValue write FBirthDateHasValue;
    property Nickname: string read FNickname write SetNickname;
    property NicknameHasValue: Boolean read FNicknameHasValue write FNicknameHasValue;
    /// <summary>
    /// Statut dans la boutique
    /// </summary>
    property Status: string read FStatus write SetStatus;
    property StatusHasValue: Boolean read FStatusHasValue write FStatusHasValue;
  end;
  
  TOrder = class
  private
    FId: Int64;
    FIdHasValue: Boolean;
    FPetId: Int64;
    FPetIdHasValue: Boolean;
    FQuantity: Integer;
    FQuantityHasValue: Boolean;
    FShipDate: TDateTime;
    FShipDateHasValue: Boolean;
    FStatus: string;
    FStatusHasValue: Boolean;
    FComplete: Boolean;
    FCompleteHasValue: Boolean;
    FTotal: Double;
    FTotalHasValue: Boolean;
    procedure SetId(const Value: Int64);
    procedure SetPetId(const Value: Int64);
    procedure SetQuantity(const Value: Integer);
    procedure SetShipDate(const Value: TDateTime);
    procedure SetStatus(const Value: string);
    procedure SetComplete(const Value: Boolean);
    procedure SetTotal(const Value: Double);
  public
    property Id: Int64 read FId write SetId;
    property IdHasValue: Boolean read FIdHasValue write FIdHasValue;
    property PetId: Int64 read FPetId write SetPetId;
    property PetIdHasValue: Boolean read FPetIdHasValue write FPetIdHasValue;
    property Quantity: Integer read FQuantity write SetQuantity;
    property QuantityHasValue: Boolean read FQuantityHasValue write FQuantityHasValue;
    property ShipDate: TDateTime read FShipDate write SetShipDate;
    property ShipDateHasValue: Boolean read FShipDateHasValue write FShipDateHasValue;
    property Status: string read FStatus write SetStatus;
    property StatusHasValue: Boolean read FStatusHasValue write FStatusHasValue;
    property Complete: Boolean read FComplete write SetComplete;
    property CompleteHasValue: Boolean read FCompleteHasValue write FCompleteHasValue;
    property Total: Double read FTotal write SetTotal;
    property TotalHasValue: Boolean read FTotalHasValue write FTotalHasValue;
  end;
  
  TUserAddress = class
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
  
  TUser = class
  private
    FId: Int64;
    FIdHasValue: Boolean;
    FUsername: string;
    FUsernameHasValue: Boolean;
    FEmail: string;
    FEmailHasValue: Boolean;
    FPassword: string;
    FPasswordHasValue: Boolean;
    FUserStatus: Integer;
    FUserStatusHasValue: Boolean;
    FAddress: TUserAddress;
    procedure SetId(const Value: Int64);
    procedure SetUsername(const Value: string);
    procedure SetEmail(const Value: string);
    procedure SetPassword(const Value: string);
    procedure SetUserStatus(const Value: Integer);
    procedure SetAddress(const Value: TUserAddress);
  public
    destructor Destroy; override;
    property Id: Int64 read FId write SetId;
    property IdHasValue: Boolean read FIdHasValue write FIdHasValue;
    property Username: string read FUsername write SetUsername;
    property UsernameHasValue: Boolean read FUsernameHasValue write FUsernameHasValue;
    property Email: string read FEmail write SetEmail;
    property EmailHasValue: Boolean read FEmailHasValue write FEmailHasValue;
    property Password: string read FPassword write SetPassword;
    property PasswordHasValue: Boolean read FPasswordHasValue write FPasswordHasValue;
    property UserStatus: Integer read FUserStatus write SetUserStatus;
    property UserStatusHasValue: Boolean read FUserStatusHasValue write FUserStatusHasValue;
    property Address: TUserAddress read FAddress write SetAddress;
  end;
  
  TPetList = class(TObjectList<TPet>)
  end;
  
implementation

{ TCategory }

procedure TCategory.SetId(const Value: Int64);
begin
  FId := Value;
  FIdHasValue := True;
end;

procedure TCategory.SetName(const Value: string);
begin
  FName := Value;
  FNameHasValue := True;
end;

{ TTag }

procedure TTag.SetId(const Value: Int64);
begin
  FId := Value;
  FIdHasValue := True;
end;

procedure TTag.SetName(const Value: string);
begin
  FName := Value;
  FNameHasValue := True;
end;

{ TPet }

constructor TPet.Create;
begin
  inherited;
  FPhotoUrls := stringList.Create;
end;

destructor TPet.Destroy;
begin
  FTags.Free;
  FPhotoUrls.Free;
  FCategory.Free;
  inherited;
end;

procedure TPet.SetId(const Value: Int64);
begin
  FId := Value;
  FIdHasValue := True;
end;

procedure TPet.SetCategory(const Value: TCategory);
begin
  if Value <> FCategory then
  begin
    FCategory.Free;
    FCategory := Value;
  end;
end;

procedure TPet.SetPhotoUrls(const Value: stringList);
begin
  if Value <> FPhotoUrls then
  begin
    FPhotoUrls.Free;
    FPhotoUrls := Value;
  end;
end;

procedure TPet.SetTags(const Value: TTagList);
begin
  if Value <> FTags then
  begin
    FTags.Free;
    FTags := Value;
  end;
end;

procedure TPet.SetWeight(const Value: Double);
begin
  FWeight := Value;
  FWeightHasValue := True;
end;

procedure TPet.SetBirthDate(const Value: TDate);
begin
  FBirthDate := Value;
  FBirthDateHasValue := True;
end;

procedure TPet.SetNickname(const Value: string);
begin
  FNickname := Value;
  FNicknameHasValue := True;
end;

procedure TPet.SetStatus(const Value: string);
begin
  FStatus := Value;
  FStatusHasValue := True;
end;

{ TOrder }

procedure TOrder.SetId(const Value: Int64);
begin
  FId := Value;
  FIdHasValue := True;
end;

procedure TOrder.SetPetId(const Value: Int64);
begin
  FPetId := Value;
  FPetIdHasValue := True;
end;

procedure TOrder.SetQuantity(const Value: Integer);
begin
  FQuantity := Value;
  FQuantityHasValue := True;
end;

procedure TOrder.SetShipDate(const Value: TDateTime);
begin
  FShipDate := Value;
  FShipDateHasValue := True;
end;

procedure TOrder.SetStatus(const Value: string);
begin
  FStatus := Value;
  FStatusHasValue := True;
end;

procedure TOrder.SetComplete(const Value: Boolean);
begin
  FComplete := Value;
  FCompleteHasValue := True;
end;

procedure TOrder.SetTotal(const Value: Double);
begin
  FTotal := Value;
  FTotalHasValue := True;
end;

{ TUserAddress }

procedure TUserAddress.SetStreet(const Value: string);
begin
  FStreet := Value;
  FStreetHasValue := True;
end;

procedure TUserAddress.SetCity(const Value: string);
begin
  FCity := Value;
  FCityHasValue := True;
end;

{ TUser }

destructor TUser.Destroy;
begin
  FAddress.Free;
  inherited;
end;

procedure TUser.SetId(const Value: Int64);
begin
  FId := Value;
  FIdHasValue := True;
end;

procedure TUser.SetUsername(const Value: string);
begin
  FUsername := Value;
  FUsernameHasValue := True;
end;

procedure TUser.SetEmail(const Value: string);
begin
  FEmail := Value;
  FEmailHasValue := True;
end;

procedure TUser.SetPassword(const Value: string);
begin
  FPassword := Value;
  FPasswordHasValue := True;
end;

procedure TUser.SetUserStatus(const Value: Integer);
begin
  FUserStatus := Value;
  FUserStatusHasValue := True;
end;

procedure TUser.SetAddress(const Value: TUserAddress);
begin
  if Value <> FAddress then
  begin
    FAddress.Free;
    FAddress := Value;
  end;
end;

end.
