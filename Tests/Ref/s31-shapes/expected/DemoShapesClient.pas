unit DemoShapesClient;

interface

uses
  SysUtils, 
  OpenApiRest, 
  OpenApiUtils, 
  DemoShapesJson, 
  DemoShapesDtos;

type
  TRestService = class;
  TBuildingService = class;
  TDemoShapesConfig = class;
  TDemoShapesClient = class;
  
  TRestService = class(TCustomRestService)
  protected
    function CreateConverter: TCustomJsonConverter; override;
    function Converter: TJsonConverter;
  end;
  
  IBuildingService = interface(IInvokable)
    ['{5B0F1A10-0008-4C2A-9D11-A1B2C3D4E508}']
    /// <summary>
    /// Returns a building with its floors, prices and rooms.
    /// </summary>
    function GetBuilding(Id: Integer): TBuilding;
    function EstimateBuilding(Body: TEstimateRequest): TEstimateBuildingOutput;
  end;
  
  TBuildingService = class(TRestService, IBuildingService)
  public
    function GetBuilding(Id: Integer): TBuilding;
    function EstimateBuilding(Body: TEstimateRequest): TEstimateBuildingOutput;
  end;
  
  TDemoShapesConfig = class(TCustomRestConfig)
  public
    constructor Create;
  end;
  
  IDemoShapesClient = interface(IRestClient)
    function Building: IBuildingService;
  end;
  
  TDemoShapesClient = class(TCustomRestClient, IDemoShapesClient)
  public
    function Building: IBuildingService;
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

{ TBuildingService }

function TBuildingService.GetBuilding(Id: Integer): TBuilding;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/buildings/{id}', 'GET');
  Request.AddUrlParam('id', IntToStr(Id));
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.TBuildingFromJson(Response.ContentAsString);
end;

function TBuildingService.EstimateBuilding(Body: TEstimateRequest): TEstimateBuildingOutput;
var
  Request: IRestRequest;
  Response: IRestResponse;
begin
  Request := CreateRequest('/buildings/estimate', 'POST');
  Request.AddBody(Converter.TEstimateRequestToJson(Body));
  Request.AddHeader('Content-Type', 'application/json');
  Request.AddHeader('Accept', 'application/json');
  Response := ExecuteRequest(Request);
  CheckError(Response);
  Result := Converter.TEstimateBuildingOutputFromJson(Response.ContentAsString);
end;

{ TDemoShapesConfig }

constructor TDemoShapesConfig.Create;
begin
  inherited Create;
  BaseUrl := 'https://shapes.example.com/api/';
end;

{ TDemoShapesClient }

function TDemoShapesClient.Building: IBuildingService;
begin
  Result := TBuildingService.Create(Config);
end;

constructor TDemoShapesClient.Create;
begin
  inherited Create(TDemoShapesConfig.Create);
end;

end.
