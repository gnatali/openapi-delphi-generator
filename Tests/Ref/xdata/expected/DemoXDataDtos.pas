unit DemoXDataDtos;

interface

type
  TLineDto = class;
  TLineDtoList = class;
  TOrderDto = class;
  TSayHelloInput = class;
  TSayHelloOutput = class;
  TCountOutput = class;
  TOrderDtoList = class;
  TListOutput = class;
  
  TLineDto = class
  private
    [JsonProperty('sku')]
    FSku: Nullable<string>;
    [JsonProperty('quantity')]
    FQuantity: Nullable<Integer>;
    [JsonProperty('price')]
    FPrice: Nullable<Double>;
  public
    property Sku: Nullable<string> read FSku write FSku;
    property Quantity: Nullable<Integer> read FQuantity write FQuantity;
    property Price: Nullable<Double> read FPrice write FPrice;
  end;
  
  TLineDtoList = class(TObjectList<TLineDto>)
  end;
  
  TOrderDto = class
  private
    [JsonProperty('id')]
    FId: Int64;
    [JsonProperty('customer')]
    FCustomer: Nullable<string>;
    [JsonProperty('created')]
    FCreated: Nullable<TDateTime>;
    [JsonManaged]
    [JsonProperty('lines')]
    FLines: TLineDtoList;
    procedure SetLines(const Value: TLineDtoList);
  public
    destructor Destroy; override;
    property Id: Int64 read FId write FId;
    property Customer: Nullable<string> read FCustomer write FCustomer;
    property Created: Nullable<TDateTime> read FCreated write FCreated;
    property Lines: TLineDtoList read FLines write SetLines;
  end;
  
  TSayHelloInput = class
  private
    [JsonProperty('name')]
    FName: string;
  public
    property Name: string read FName write FName;
  end;
  
  TSayHelloOutput = class
  private
    [JsonProperty('value')]
    FValue: Nullable<string>;
  public
    property Value: Nullable<string> read FValue write FValue;
  end;
  
  TCountOutput = class
  private
    [JsonProperty('value')]
    FValue: Nullable<Integer>;
  public
    property Value: Nullable<Integer> read FValue write FValue;
  end;
  
  TOrderDtoList = class(TObjectList<TOrderDto>)
  end;
  
  TListOutput = class
  private
    [JsonManaged]
    [JsonProperty('value')]
    FValue: TOrderDtoList;
    procedure SetValue(const Value: TOrderDtoList);
  public
    destructor Destroy; override;
    property Value: TOrderDtoList read FValue write SetValue;
  end;
  
implementation

{ TOrderDto }

destructor TOrderDto.Destroy;
begin
  FLines.Free;
  inherited;
end;

procedure TOrderDto.SetLines(const Value: TLineDtoList);
begin
  if Value <> FLines then
  begin
    FLines.Free;
    FLines := Value;
  end;
end;

{ TListOutput }

destructor TListOutput.Destroy;
begin
  FValue.Free;
  inherited;
end;

procedure TListOutput.SetValue(const Value: TOrderDtoList);
begin
  if Value <> FValue then
  begin
    FValue.Free;
    FValue := Value;
  end;
end;

end.
