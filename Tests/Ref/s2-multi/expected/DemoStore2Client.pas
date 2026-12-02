unit DemoStore2Client;

interface

uses
  SysUtils, 
  OpenApiRest, 
  OpenApiUtils, 
  DemoStore2Json, 
  DemoStore2Dtos;

type
  TRestService = class;
  TPetService = class;
  TStoreService = class;
  TUserService = class;
  TDemoStore2Config = class;
  TDemoStore2Client = class;
  
  TRestService = class(TCustomRestService)
  protected
    function CreateConverter: TCustomJsonConverter; override;
    function Converter: TJsonConverter;
  end;
  
  /// <summary>
  /// Gestion des animaux
  /// </summary>
  IPetService = interface(IInvokable)
    ['{5B0F1A10-0001-4C2A-9D11-A1B2C3D4E501}']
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
    /// <remarks>
    /// Plusieurs statuts possibles, separes par des virgules.
    /// </remarks>
    function FindPetsByStatus(Status: stringArray; Limit: Integer): TPetList;
    /// <summary>
    /// Lit un animal
    /// </summary>
    function GetPetById(PetId: Int64): TPet;
    /// <summary>
    /// Supprime un animal
    /// </summary>
    procedure DeletePet(ApiKey: string; PetId: Int64);
  end;
  
  TPetService = class(TRestService, IPetService)
  public
    function UpdatePet(Body: TPet): TPet;
    function AddPet(Body: TPet): TPet;
    function FindPetsByStatus(Status: stringArray; Limit: Integer): TPetList;
    function GetPetById(PetId: Int64): TPet;
    procedure DeletePet(ApiKey: string; PetId: Int64);
  end;
  
  /// <summary>
  /// Commandes
  /// </summary>
  IStoreService = interface(IInvokable)
    ['{5B0F1A10-0002-4C2A-9D11-A1B2C3D4E502}']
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
  end;
  
  TStoreService = class(TRestService, IStoreService)
  public
    function PlaceOrder(Body: TOrder): TOrder;
    function GetOrderById(OrderId: Int64): TOrder;
    procedure DeleteOrder(OrderId: Int64);
  end;
  
  /// <summary>
  /// Utilisateurs
  /// </summary>
  IUserService = interface(IInvokable)
    ['{5B0F1A10-0003-4C2A-9D11-A1B2C3D4E503}']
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
  
  TUserService = class(TRestService, IUserService)
  public
    procedure CreateUser(Body: TUser);
    function LoginUser(Username: string; Password: string): string;
    function GetUserByName(Username: string): TUser;
    procedure UpdateUser(Username: string; Body: TUser);
  end;
  
  TDemoStore2Config = class(TCustomRestConfig)
  public
    constructor Create;
  end;
  
  IDemoStore2Client = interface(IRestClient)
    /// <summary>
    /// Gestion des animaux
    /// </summary>
    function Pet: IPetService;
    /// <summary>
    /// Commandes
    /// </summary>
    function Store: IStoreService;
    /// <summary>
    /// Utilisateurs
    /// </summary>
    function User: IUserService;
  end;
  
  TDemoStore2Client = class(TCustomRestClient, IDemoStore2Client)
  public
    function Pet: IPetService;
    function Store: IStoreService;
    function User: IUserService;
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

{ TPetService }

function TPetService.UpdatePet(Body: TPet): TPet;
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

function TPetService.AddPet(Body: TPet): TPet;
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

function TPetService.FindPetsByStatus(Status: stringArray; Limit: Integer): TPetList;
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

function TPetService.GetPetById(PetId: Int64): TPet;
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

procedure TPetService.DeletePet(ApiKey: string; PetId: Int64);
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/pet/{petId}', 'DELETE');
  Request.AddHeader('api_key', ApiKey);
  Request.AddUrlParam('petId', IntToStr(PetId));
  Response := ExecuteRequest(Request);
  CheckError(Response);
end;

{ TStoreService }

function TStoreService.PlaceOrder(Body: TOrder): TOrder;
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

function TStoreService.GetOrderById(OrderId: Int64): TOrder;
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

procedure TStoreService.DeleteOrder(OrderId: Int64);
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/store/order/{orderId}', 'DELETE');
  Request.AddUrlParam('orderId', IntToStr(OrderId));
  Response := ExecuteRequest(Request);
  CheckError(Response);
end;

{ TUserService }

procedure TUserService.CreateUser(Body: TUser);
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

function TUserService.LoginUser(Username: string; Password: string): string;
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

function TUserService.GetUserByName(Username: string): TUser;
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

procedure TUserService.UpdateUser(Username: string; Body: TUser);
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

{ TDemoStore2Config }

constructor TDemoStore2Config.Create;
begin
  inherited Create;
  BaseUrl := 'https://demo.example.test/v2';
end;

{ TDemoStore2Client }

function TDemoStore2Client.Pet: IPetService;
begin
  Result := TPetService.Create(Config);
end;

function TDemoStore2Client.Store: IStoreService;
begin
  Result := TStoreService.Create(Config);
end;

function TDemoStore2Client.User: IUserService;
begin
  Result := TUserService.Create(Config);
end;

constructor TDemoStore2Client.Create;
begin
  inherited Create(TDemoStore2Config.Create);
end;

end.
