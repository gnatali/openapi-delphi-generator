unit DemoOptionsClient;

interface

uses
  SysUtils, 
  OpenApiRest, 
  OpenApiUtils, 
  DemoOptionsJson, 
  DemoOptionsDtos;

type
  TRestService = class;
  TPetApi = class;
  TStoreApi = class;
  TUserApi = class;
  TDemoOptionsConfig = class;
  TDemoOptionsClient = class;
  
  TRestService = class(TCustomRestService)
  protected
    function CreateConverter: TCustomJsonConverter; override;
    function Converter: TJsonConverter;
  end;
  
  IPetApi = interface(IInvokable)
    ['{5B0F1A10-000B-4C2A-9D11-A1B2C3D4E50B}']
    function UpdatePet(Body: Animal): Animal;
    function AddPet(Body: Animal): Animal;
    function FindPetsByStatus(Status: stringArray; Limit: Int64): AnimalList;
    function GetAnimal(AnimalId: Int64): Animal;
    procedure DeletePet(AnimalId: Int64; ApiKey: string);
  end;
  
  TPetApi = class(TRestService, IPetApi)
  public
    function UpdatePet(Body: Animal): Animal;
    function AddPet(Body: Animal): Animal;
    function FindPetsByStatus(Status: stringArray; Limit: Int64): AnimalList;
    function GetAnimal(AnimalId: Int64): Animal;
    procedure DeletePet(AnimalId: Int64; ApiKey: string);
  end;
  
  IStoreApi = interface(IInvokable)
    ['{5B0F1A10-000C-4C2A-9D11-A1B2C3D4E50C}']
    function PlaceOrder(Body: TOrderDto): TOrderDto;
    function GetOrderById(OrderId: Int64): TOrderDto;
  end;
  
  TStoreApi = class(TRestService, IStoreApi)
  public
    function PlaceOrder(Body: TOrderDto): TOrderDto;
    function GetOrderById(OrderId: Int64): TOrderDto;
  end;
  
  IUserApi = interface(IInvokable)
    ['{5B0F1A10-000D-4C2A-9D11-A1B2C3D4E50D}']
    function LoginUser(Username: string; Password: string): string;
    function GetUserByName(Username: string): TUserDto;
    procedure UpdateUser(Username: string; Body: TUserDto);
  end;
  
  TUserApi = class(TRestService, IUserApi)
  public
    function LoginUser(Username: string; Password: string): string;
    function GetUserByName(Username: string): TUserDto;
    procedure UpdateUser(Username: string; Body: TUserDto);
  end;
  
  TDemoOptionsConfig = class(TCustomRestConfig)
  public
    constructor Create;
  end;
  
  IDemoOptionsClient = interface(IRestClient)
    function Pet: IPetApi;
    function Store: IStoreApi;
    function User: IUserApi;
  end;
  
  TDemoOptionsClient = class(TCustomRestClient, IDemoOptionsClient)
  public
    function Pet: IPetApi;
    function Store: IStoreApi;
    function User: IUserApi;
    constructor Create;
  end;
  
implementation

{ TRestService }

function TRestService.CreateConverter: TCustomJsonConverter;
begin
  Result := TJsonConverter.Create;
end;

function TRestService.Converter: TJsonConverter;
begin
  Result := TJsonConverter(inherited Converter);
end;

{ TPetApi }

function TPetApi.UpdatePet(Body: Animal): Animal;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/pet', 'PUT');
  Request.AddBody(Converter.AnimalToJson(Body));
  Request.AddHeader('Content-Type', 'application/json');
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.AnimalFromJson(Response.ContentAsString);
end;

function TPetApi.AddPet(Body: Animal): Animal;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/pet', 'POST');
  Request.AddBody(Converter.AnimalToJson(Body));
  Request.AddHeader('Content-Type', 'application/json');
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.AnimalFromJson(Response.ContentAsString);
end;

function TPetApi.FindPetsByStatus(Status: stringArray; Limit: Int64): AnimalList;
var
  Request: IRestRequest;
  I: Integer;
  Response: IRestResponse;
begin
  Request := CreateRequest('/pet/findByStatus', 'GET');
  for I := 0 to Length(Status) - 1 do
    Request.AddQueryParam('status', Status[I]);
  Request.AddQueryParam('limit', IntToStr(Limit));
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.AnimalListFromJson(Response.ContentAsString);
end;

function TPetApi.GetAnimal(AnimalId: Int64): Animal;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/pet/{petId}', 'GET');
  Request.AddUrlParam('petId', IntToStr(AnimalId));
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.AnimalFromJson(Response.ContentAsString);
end;

procedure TPetApi.DeletePet(AnimalId: Int64; ApiKey: string);
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/pet/{petId}', 'DELETE');
  Request.AddUrlParam('petId', IntToStr(AnimalId));
  Request.AddHeader('api_key', ApiKey);
  Response := ExecuteRequest(Request);
  CheckError(Response);
end;

{ TStoreApi }

function TStoreApi.PlaceOrder(Body: TOrderDto): TOrderDto;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/store/order', 'POST');
  Request.AddBody(Converter.TOrderDtoToJson(Body));
  Request.AddHeader('Content-Type', 'application/json');
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.TOrderDtoFromJson(Response.ContentAsString);
end;

function TStoreApi.GetOrderById(OrderId: Int64): TOrderDto;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/store/order/{orderId}', 'GET');
  Request.AddUrlParam('orderId', IntToStr(OrderId));
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.TOrderDtoFromJson(Response.ContentAsString);
end;

{ TUserApi }

function TUserApi.LoginUser(Username: string; Password: string): string;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/user/login', 'GET');
  Request.AddQueryParam('username', Username);
  Request.AddQueryParam('password', Password);
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.stringFromJson(Response.ContentAsString);
end;

function TUserApi.GetUserByName(Username: string): TUserDto;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/user/{username}', 'GET');
  Request.AddUrlParam('username', Username);
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.TUserDtoFromJson(Response.ContentAsString);
end;

procedure TUserApi.UpdateUser(Username: string; Body: TUserDto);
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/user/{username}', 'PUT');
  Request.AddUrlParam('username', Username);
  Request.AddBody(Converter.TUserDtoToJson(Body));
  Request.AddHeader('Content-Type', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
end;

{ TDemoOptionsConfig }

constructor TDemoOptionsConfig.Create;
begin
  inherited Create;
  BaseUrl := 'https://demo.example.test/api/v3/';
end;

{ TDemoOptionsClient }

function TDemoOptionsClient.Pet: IPetApi;
begin
  Result := TPetApi.Create(Config);
end;

function TDemoOptionsClient.Store: IStoreApi;
begin
  Result := TStoreApi.Create(Config);
end;

function TDemoOptionsClient.User: IUserApi;
begin
  Result := TUserApi.Create(Config);
end;

constructor TDemoOptionsClient.Create;
begin
  inherited Create(TDemoOptionsConfig.Create);
end;

end.
