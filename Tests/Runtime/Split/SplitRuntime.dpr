{ Verifie a l'execution le decoupage d'URL (M8c) du client genere par Run-SplitRuntime.ps1 : requetes simulees,
  lots, fusion de liste et de dictionnaire, statut ignore, absence de fuite. }

program SplitRuntime;

{$APPTYPE CONSOLE}

uses
  SysUtils, Classes, Generics.Collections, OpenApiRest, OpenApiUtils, SplitClient, SplitDtos, SplitJson;

type
  TFakeResponse = class(TInterfacedObject, IRestResponse)
  private
    FStatus: Integer;
    FContent: string;
  public
    constructor Create(AStatus: Integer; const AContent: string);
    function StatusCode: Integer;
    function ContentAsString: string;
    function ContentAsBytes: TBytes;
    function GetHeader(const Name: string): string;
  end;

  TFakeRequest = class(TInterfacedObject, IRestRequest)
  private
    FUrl: string;
    FCodes: TStringList;
    FQueryLength: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    procedure SetUrl(const Url: string);
    procedure SetMethod(const Method: string);
    procedure SetLogger(ALogger: IRestLogger);
    procedure AddQueryParam(const Name, Value: string);
    procedure AddUrlParam(const Name, Value: string);
    procedure AddHeader(const Name, Value: string);
    procedure AddBody(const Value: string);
    function Execute: IRestResponse;
  end;

  TFakeFactory = class(TInterfacedObject, IRestRequestFactory)
    function CreateRequest: IRestRequest;
  end;

var
  Calls: Integer;
  MaxUrl: Integer;
  Failures: Integer;

procedure Check(Condition: Boolean; const Text: string);
begin
  if Condition then
    Writeln('[OK]    ', Text)
  else
  begin
    Inc(Failures);
    Writeln('[ECHEC] ', Text);
  end;
end;

{ TFakeResponse }

constructor TFakeResponse.Create(AStatus: Integer; const AContent: string);
begin
  inherited Create;
  FStatus := AStatus;
  FContent := AContent;
end;

function TFakeResponse.ContentAsBytes: TBytes;
begin
  Result := TEncoding.UTF8.GetBytes(FContent);
end;

function TFakeResponse.ContentAsString: string;
begin
  Result := FContent;
end;

function TFakeResponse.GetHeader(const Name: string): string;
begin
  Result := '';
end;

function TFakeResponse.StatusCode: Integer;
begin
  Result := FStatus;
end;

{ TFakeRequest }

constructor TFakeRequest.Create;
begin
  inherited Create;
  FCodes := TStringList.Create;
end;

destructor TFakeRequest.Destroy;
begin
  FCodes.Free;
  inherited;
end;

procedure TFakeRequest.AddBody(const Value: string);
begin
end;

procedure TFakeRequest.AddHeader(const Name, Value: string);
begin
end;

procedure TFakeRequest.AddQueryParam(const Name, Value: string);
begin
  Inc(FQueryLength, EncodedQueryLength(Name, Value));
  if Name = 'codes' then
    FCodes.Add(Value);
end;

procedure TFakeRequest.AddUrlParam(const Name, Value: string);
begin
end;

function TFakeRequest.Execute: IRestResponse;
var
  Code, Json: string;
  First: Boolean;
begin
  Inc(Calls);
  if Length(FUrl) + 1 + FQueryLength > MaxUrl then
    Check(False, 'URL trop longue : ' + IntToStr(Length(FUrl) + 1 + FQueryLength));
  if FCodes.IndexOf('none') >= 0 then
  begin
    Result := TFakeResponse.Create(404, '');
    Exit;
  end;
  if FUrl.EndsWith('/detail') then
  begin
    Json := '{"Message":[';
    First := True;
    for Code in FCodes do
    begin
      if not First then
        Json := Json + ',';
      First := False;
      Json := Json + '{"code":"' + Code + '","label":"L' + Code + '"}';
    end;
    Json := Json + ']}';
  end
  else
  begin
    Json := '{"Message":{';
    First := True;
    for Code in FCodes do
    begin
      if not First then
        Json := Json + ',';
      First := False;
      Json := Json + '"' + Code + '":[{"code":"' + Code + '"}]';
    end;
    // une cle presente dans chaque lot : seule la premiere valeur est conservee
    Json := Json + ',"shared":[{"code":"s' + IntToStr(Calls) + '"}]}}';
  end;
  Result := TFakeResponse.Create(200, Json);
end;

procedure TFakeRequest.SetLogger(ALogger: IRestLogger);
begin
end;

procedure TFakeRequest.SetMethod(const Method: string);
begin
end;

procedure TFakeRequest.SetUrl(const Url: string);
begin
  FUrl := Url;
end;

{ TFakeFactory }

function TFakeFactory.CreateRequest: IRestRequest;
begin
  Result := TFakeRequest.Create;
end;

var
  Client: ISplitClient;
  Codes: stringArray;
  I: Integer;
  Detail: TDetail;
  Names: TNames;
begin
  ReportMemoryLeaksOnShutdown := True;
  MaxUrl := 300;
  Client := TSplitClient.Create;
  Client.Config.RequestFactory := TFakeFactory.Create;

  SetLength(Codes, 41);
  for I := 0 to 39 do
    Codes[I] := Format('CODE-%.4d', [I]);
  Codes[40] := '';

  Calls := 0;
  Detail := Client.Items.Detail(Codes, 'cat');
  Check(Calls > 1, 'detail : plusieurs lots (' + IntToStr(Calls) + ')');
  Check((Detail <> nil) and (Detail.Message.Count = 40), 'detail : 40 elements fusionnes, valeur vide ignoree');
  if Detail <> nil then
  begin
    Check(Detail.Message[0].Code = 'CODE-0000', 'detail : ordre conserve (premier)');
    Check(Detail.Message[39].Code = 'CODE-0039', 'detail : ordre conserve (dernier)');
  end;
  Detail.Free;

  // Un lot en 404 est ignore
  Codes[10] := 'none';
  Detail := Client.Items.Detail(Codes, 'cat');
  Check((Detail <> nil) and (Detail.Message.Count < 40) and (Detail.Message.Count > 0), 'detail : un lot en 404 est ignore');
  Detail.Free;

  // Tous les lots en 404 : aucun resultat
  SetLength(Codes, 1);
  Codes[0] := 'none';
  Detail := Client.Items.Detail(Codes, 'cat');
  Check(Detail = nil, 'detail : aucun resultat quand tout est ignore');

  // Aucun code : aucune requete
  SetLength(Codes, 0);
  Calls := 0;
  Detail := Client.Items.Detail(Codes, 'cat');
  Check((Detail = nil) and (Calls = 0), 'detail : tableau vide, aucune requete');

  // Dictionnaire
  SetLength(Codes, 40);
  for I := 0 to 39 do
    Codes[I] := Format('CODE-%.4d', [I]);
  Calls := 0;
  Names := Client.Items.Names(Codes);
  Check((Names <> nil) and (Calls > 1), 'names : plusieurs lots');
  if Names <> nil then
  begin
    Check(Names.Message.Count = 41, 'names : 40 cles plus la cle partagee (' + IntToStr(Names.Message.Count) + ')');
    Check(Names.Message['shared'][0].Code = 's1', 'names : la premiere valeur d''une cle gagne');
  end;
  Names.Free;

  Writeln('echecs=', Failures);
  if Failures > 0 then
    Halt(1);
end.