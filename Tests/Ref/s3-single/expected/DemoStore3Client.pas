unit DemoStore3Client;

interface

uses
  SysUtils, 
  OpenApiRest, 
  OpenApiUtils, 
  DemoStore3Json, 
  DemoStore3Dtos;

type
  TRestService = class;
  TService = class;
  TDemoStore3Config = class;
  TDemoStore3Client = class;
  
  TRestService = class(TCustomRestService)
  protected
    function CreateConverter: TCustomJsonConverter; override;
    function Converter: TJsonConverter;
  end;
  
  IService = interface(IInvokable)
    ['{5B0F1A10-0008-4C2A-9D11-A1B2C3D4E508}']
    /// <summary>
    /// Modifie un animal
    /// </summary>
    function UpdatePet(Body: TPet): TPet;
    /// <summary>
    /// Ajoute un animal
    /// </summary>
    function AddPet(Body: TPet): TPet;
    /// <summary>
    /// Recherche par statut
    /// </summary>
    function FindPetsByStatus(Status: stringArray; Limit: Integer): TPetList;
    /// <summary>
    /// Lit un animal
    /// </summary>
    function GetPetById(PetId: Int64): TPet;
    /// <summary>
    /// Supprime un animal
    /// </summary>
    procedure DeletePet(PetId: Int64; ApiKey: string);
    /// <summary>
    /// Passe une commande
    /// </summary>
    function PlaceOrder(Body: TOrder): TOrder;
    /// <summary>
    /// Lit une commande
    /// </summary>
    function GetOrderById(OrderId: Int64): TOrder;
    /// <summary>
    /// Annule une commande
    /// </summary>
    procedure DeleteOrder(OrderId: Int64);
    /// <summary>
    /// Cree un utilisateur
    /// </summary>
    procedure CreateUser(Body: TUser);
    /// <summary>
    /// Ouvre une session
    /// </summary>
    function LoginUser(Username: string; Password: string): string;
    /// <summary>
    /// Lit un utilisateur
    /// </summary>
    function GetUserByName(Username: string): TUser;
    /// <summary>
    /// Modifie un utilisateur
    /// </summary>
    procedure UpdateUser(Username: string; Body: TUser);
  end;
  
  TService = class(TRestService, IService)
  public
    function UpdatePet(Body: TPet): TPet;
    function AddPet(Body: TPet): TPet;
    function FindPetsByStatus(Status: stringArray; Limit: Integer): TPetList;
    function GetPetById(PetId: Int64): TPet;
    procedure DeletePet(PetId: Int64; ApiKey: string);
    function PlaceOrder(Body: TOrder): TOrder;
    function GetOrderById(OrderId: Int64): TOrder;
    procedure DeleteOrder(OrderId: Int64);
    procedure CreateUser(Body: TUser);
    function LoginUser(Username: string; Password: string): string;
    function GetUserByName(Username: string): TUser;
    procedure UpdateUser(Username: string; Body: TUser);
  end;
  
  TDemoStore3Config = class(TCustomRestConfig)
  public
    constructor Create;
  end;
  
  IDemoStore3Client = interface(IRestClient)
    function : IService;
  end;
  
  TDemoStore3Client = class(TCustomRestClient, IDemoStore3Client)
  public
    function : IService;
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

{ TService }

function TService.UpdatePet(Body: TPet): TPet;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/pet', 'PUT');
  Request.AddBody(Converter.TPetToJson(Body));
  Request.AddHeader('Content-Type', 'application/json');
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.TPetFromJson(Response.ContentAsString);
end;

function TService.AddPet(Body: TPet): TPet;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/pet', 'POST');
  Request.AddBody(Converter.TPetToJson(Body));
  Request.AddHeader('Content-Type', 'application/json');
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.TPetFromJson(Response.ContentAsString);
end;

function TService.FindPetsByStatus(Status: stringArray; Limit: Integer): TPetList;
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
  Result := Converter.TPetListFromJson(Response.ContentAsString);
end;

function TService.GetPetById(PetId: Int64): TPet;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/pet/{petId}', 'GET');
  Request.AddUrlParam('petId', IntToStr(PetId));
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.TPetFromJson(Response.ContentAsString);
end;

procedure TService.DeletePet(PetId: Int64; ApiKey: string);
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/pet/{petId}', 'DELETE');
  Request.AddUrlParam('petId', IntToStr(PetId));
  Request.AddHeader('api_key', ApiKey);
  Response := ExecuteRequest(Request);
  CheckError(Response);
end;

function TService.PlaceOrder(Body: TOrder): TOrder;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/store/order', 'POST');
  Request.AddBody(Converter.TOrderToJson(Body));
  Request.AddHeader('Content-Type', 'application/json');
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.TOrderFromJson(Response.ContentAsString);
end;

function TService.GetOrderById(OrderId: Int64): TOrder;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/store/order/{orderId}', 'GET');
  Request.AddUrlParam('orderId', IntToStr(OrderId));
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.TOrderFromJson(Response.ContentAsString);
end;

procedure TService.DeleteOrder(OrderId: Int64);
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/store/order/{orderId}', 'DELETE');
  Request.AddUrlParam('orderId', IntToStr(OrderId));
  Response := ExecuteRequest(Request);
  CheckError(Response);
end;

procedure TService.CreateUser(Body: TUser);
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/user', 'POST');
  Request.AddBody(Converter.TUserToJson(Body));
  Request.AddHeader('Content-Type', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
end;

function TService.LoginUser(Username: string; Password: string): string;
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

function TService.GetUserByName(Username: string): TUser;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/user/{username}', 'GET');
  Request.AddUrlParam('username', Username);
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.TUserFromJson(Response.ContentAsString);
end;

procedure TService.UpdateUser(Username: string; Body: TUser);
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/user/{username}', 'PUT');
  Request.AddUrlParam('username', Username);
  Request.AddBody(Converter.TUserToJson(Body));
  Request.AddHeader('Content-Type', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
end;

{ TDemoStore3Config }

constructor TDemoStore3Config.Create;
begin
  inherited Create;
  BaseUrl := 'https://demo.example.test/api/v3/';
end;

{ TDemoStore3Client }

function TDemoStore3Client.: IService;
begin
  Result := TService.Create(Config);
end;

constructor TDemoStore3Client.Create;
begin
  inherited Create(TDemoStore3Config.Create);
end;

end.
