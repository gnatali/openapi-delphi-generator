unit DemoXDataClient;

interface

uses
  System.Generics.Collections, 
  System.SysUtils, 
  System.Classes, 
  Bcl.Json.Attributes, 
  Bcl.Types.Nullable, 
  XData.Service.Common;

type
  TDemoXDataConfig = class;
  TDemoXDataClient = class;
  
  [ServiceContract]
  [Route('')]
  IGreetingService = interface(IInvokable)
    ['{5B0F1A10-0009-4C2A-9D11-A1B2C3D4E509}']
    [HttpPost]
    [Route('/IGreetingService/SayHello')]
    function SayHello([FromBody] Body: TSayHelloInput): TSayHelloOutput;
    [HttpGet]
    [Route('/IGreetingService/Count')]
    function Count: TCountOutput;
  end;
  
  [ServiceContract]
  [Route('')]
  IOrderService = interface(IInvokable)
    ['{5B0F1A10-000A-4C2A-9D11-A1B2C3D4E50A}']
    [HttpPost]
    [Route('/IOrderService/Create')]
    function Create([FromBody] Body: TOrderDto): TOrderDto;
    [HttpGet]
    [Route('/IOrderService/List')]
    function List([FromQuery] Page: Integer): TListOutput;
  end;
  
  TDemoXDataConfig = class(TCustomRestConfig)
  public
    constructor Create;
  end;
  
  IDemoXDataClient = interface(IRestClient)
    function Greeting: IGreetingService;
    function Order: IOrderService;
  end;
  
  TDemoXDataClient = class(TCustomRestClient, IDemoXDataClient)
  public
    function Greeting: IGreetingService;
    function Order: IOrderService;
    constructor Create;
  end;
  
implementation

{ TDemoXDataConfig }

constructor TDemoXDataConfig.Create;
begin
  inherited Create;
  BaseUrl := 'https://demo.example.test/tms/xdata/';
end;

{ TDemoXDataClient }

function TDemoXDataClient.Greeting: IGreetingService;
begin
  Result := TGreetingService.Create(Config);
end;

function TDemoXDataClient.Order: IOrderService;
begin
  Result := TOrderService.Create(Config);
end;

constructor TDemoXDataClient.Create;
begin
  inherited Create(TDemoXDataConfig.Create);
end;

end.
