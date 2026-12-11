unit OpenApiGen.Options;

interface

uses
  System.Classes, System.Generics.Collections;

type
  /// <summary>Specifies how the method name and service classes/interfaces are generated.</summary>
  TServiceSolvingMode = (
    /// <summary>Single service, method name from the Swagger operation ID.</summary>
    SingleClientFromOperationId,

    /// <summary>From the first operation tag and operation ID (method name = operation ID, service name = first operation tag).</summary>
    MultipleClientsFromFirstTagAndOperationId,

    /// <summary>Multiple clients from the Swagger operation ID in the form 'I{service name}Service.{operation}'.</summary>
    MultipleClientsFromXDataOperationId
  );

  /// <summary>Table de correspondance entre noms (nom d'origine -> nom genere).</summary>
  TStringMapping = class(TDictionary<string, string>)
  end;

  TNamingOptions = class
  private
    FPascalCase: Boolean;
    FFormatString: string;
    FMapping: TStringMapping;
    FRequired: TList<string>;
    FUsed: TDictionary<string, Boolean>;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Cherche Key dans Mapping et note l'entree comme utilisee (controle E-MAPPING-INUTILE, M6b).</summary>
    function TryMap(const Key: string; out Value: string): Boolean;
    /// <summary>Ajoute une entree de table du parametrage : elle doit etre utilisee par la generation.</summary>
    procedure Require(const Key, Value: string);
    /// <summary>Entrees ajoutees par Require et jamais utilisees.</summary>
    function UnusedRequired: TArray<string>;
    property FormatString: string read FFormatString write FFormatString;
    property PascalCase: Boolean read FPascalCase write FPascalCase;
    property Mapping: TStringMapping read FMapping;
  end;

  TDtoOptions = class
  private
    FClassNaming: TNamingOptions;
    FPropNaming: TNamingOptions;
    FFieldNaming: TNamingOptions;
    FKeyTypes: TNamingOptions;
    FExternalTypes: TNamingOptions;
    FAddXmlDoc: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    property ClassNaming: TNamingOptions read FClassNaming;
    property PropNaming: TNamingOptions read FPropNaming;
    property FieldNaming: TNamingOptions read FFieldNaming;
    /// <summary>Type des cles d'un dictionnaire (D32) : "Schema.propriete" ou nom du dictionnaire -> String ou Integer.
    /// Utilise Mapping et Require seulement ; une entree jamais utilisee est une erreur du mode parametrage.</summary>
    property KeyTypes: TNamingOptions read FKeyTypes;
    /// <summary>Types tableau declares a la main dans une unite de uses.model (M9, D45) : leur alias (`stringArray =
    /// array of string`) n'est pas ecrit, les convertisseurs JSON le sont toujours. Utilise Mapping (valeur vide) et
    /// Require seulement ; une entree jamais utilisee est une erreur du mode parametrage.</summary>
    property ExternalTypes: TNamingOptions read FExternalTypes;
    property AddXmlDoc: Boolean read FAddXmlDoc write FAddXmlDoc;
  end;

  /// <summary>Noms imposes pour un endpoint (jalon M6b) : service, methode et parametres (nom REST -> nom Delphi final).</summary>
  TEndpointNames = class
  private
    FParams: TStringMapping;
    FUsedParams: TDictionary<string, Boolean>;
  public
    Service: string;
    Method: string;
    /// <summary>Decoupage d'URL (M8c, D31) : parametre de requete tableau, fusion (list ou dictionary), propriete de
    /// la reponse fusionnee (vide = Message), statuts ignores. Actif si SplitParam est renseigne.</summary>
    SplitParam: string;
    SplitMerge: string;
    SplitProperty: string;
    SplitStatuses: TArray<Integer>;
    constructor Create;
    destructor Destroy; override;
    function SplitActive: Boolean;
    function TryParam(const RestName: string; out CodeName: string): Boolean;
    function UnusedParams: TArray<string>;
    property Params: TStringMapping read FParams;
  end;

  /// <summary>Noms Delphi finals d'un endpoint tels que la generation les a calcules (commande « completer », M11) :
  /// service, methode et parametres (nom REST -> nom Delphi) dans l'ordre de la methode.</summary>
  TRecordedEndpoint = class
  public
    Service: string;
    Method: string;
    ParamRest: TList<string>;
    ParamCode: TList<string>;
    constructor Create;
    destructor Destroy; override;
  end;

  TServiceOptions = class
  private
    FEndpointNames: TObjectDictionary<string, TEndpointNames>;
    FRecordNames: Boolean;
    FRecorded: TObjectDictionary<string, TRecordedEndpoint>;
    FRecordedInterfaces: TStringList;
    FMethodNaming: TNamingOptions;
    FServiceNaming: TNamingOptions;
    FInterfaceNaming: TNamingOptions;
    FSolvingMode: TServiceSolvingMode;
    FClassNaming: TNamingOptions;
    FParamNaming: TNamingOptions;
    FInterfaceGuids: TStringMapping;
    FAddXmlDoc: Boolean;
    FMaxUrlLength: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    property ServiceNaming: TNamingOptions read FServiceNaming;
    property InterfaceNaming: TNamingOptions read FInterfaceNaming;
    property ClassNaming: TNamingOptions read FClassNaming;
    property MethodNaming: TNamingOptions read FMethodNaming;
    property ParamNaming: TNamingOptions read FParamNaming;
    property SolvingMode: TServiceSolvingMode read FSolvingMode write FSolvingMode;
    property InterfaceGuids: TStringMapping read FInterfaceGuids;
    property AddXmlDoc: Boolean read FAddXmlDoc write FAddXmlDoc;
    /// <summary>Longueur maximale d'URL des requetes decoupees (M8c, D9) ; 2000 par defaut.</summary>
    property MaxUrlLength: Integer read FMaxUrlLength write FMaxUrlLength;
    /// <summary>Noms imposes par endpoint, indexes par cle normalisee (D13). Renseigne par le parametrage seulement.</summary>
    property EndpointNames: TObjectDictionary<string, TEndpointNames> read FEndpointNames;
    /// <summary>Commande « completer » : la generation consigne les noms finals de chaque endpoint dans Recorded.
    /// Inactif par defaut (la sortie ne change pas).</summary>
    property RecordNames: Boolean read FRecordNames write FRecordNames;
    /// <summary>Noms finals consignes, indexes par cle normalisee (D13) ; rempli seulement avec RecordNames.</summary>
    property Recorded: TObjectDictionary<string, TRecordedEndpoint> read FRecorded;
    /// <summary>Noms des interfaces de service generees (commande « init ») ; rempli seulement avec RecordNames.</summary>
    property RecordedInterfaces: TStringList read FRecordedInterfaces;
  end;

  TGeneratorOptions = class
  private
    FInputDocument: string;
    FOutputFolder: string;
    FHelpRequested: Boolean;
    FSettingsFile: string;
    FCheckOnly: Boolean;
    FBootstrapFile: string;
    FTargetName: string;
    FApply: Boolean;
    FComplete: Boolean;
    FInitFile: string;
    FModeGiven: Boolean;
    FNameGiven: Boolean;
  public
    /// <summary>Vrai si -n a ete donne (sinon -init deduit le nom du client du titre du swagger).</summary>
    property NameGiven: Boolean read FNameGiven write FNameGiven;
    /// <summary>Creation d'un parametrage (-init) a partir du swagger -i : fichier a creer ; vide = pas de creation.</summary>
    property InitFile: string read FInitFile write FInitFile;
    /// <summary>Vrai si -m a ete donne (sinon -init choisit le mode selon les tags du swagger).</summary>
    property ModeGiven: Boolean read FModeGiven write FModeGiven;
    /// <summary>Mode parametrage (-s) : fichier de parametrage ; vide = mode historique (-i -o ...).</summary>
    property SettingsFile: string read FSettingsFile write FSettingsFile;
    /// <summary>Mode parametrage : comparer sans ecrire (-check).</summary>
    property CheckOnly: Boolean read FCheckOnly write FCheckOnly;
    /// <summary>Amorcage (-bootstrap) : swagger edite a la main a comparer a la cible ; vide = pas d'amorcage.</summary>
    property BootstrapFile: string read FBootstrapFile write FBootstrapFile;
    /// <summary>Amorcage : cible a amorcer (-target) ; vide = l'unique cible.</summary>
    property TargetName: string read FTargetName write FTargetName;
    /// <summary>Amorcage : ecrire les ajouts (-apply) au lieu d'un simple rapport.</summary>
    property Apply: Boolean read FApply write FApply;
    /// <summary>Completer (-complete) : ecrire les noms Delphi par defaut des endpoints de la cible (M11, D29).</summary>
    property Complete: Boolean read FComplete write FComplete;
    property InputDocument: string read FInputDocument write FInputDocument;
    property OutputFolder: string read FOutputFolder write FOutputFolder;
    /// <summary>Vrai lorsque l'aide a ete demandee sur la ligne de commande.</summary>
    property HelpRequested: Boolean read FHelpRequested write FHelpRequested;
  end;

  /// <summary>Noms des trois unites generees, dissocies de ClientName (vide = nom par defaut :
  /// ClientName + 'Client', 'Dtos', 'Json'). Les noms a points sont acceptes.</summary>
  TUnitNameOptions = class
  private
    FClientUnit: string;
    FModelUnit: string;
    FJsonUnit: string;
  public
    property ClientUnit: string read FClientUnit write FClientUnit;
    property ModelUnit: string read FModelUnit write FModelUnit;
    property JsonUnit: string read FJsonUnit write FJsonUnit;
  end;

  /// <summary>Options de forme des fichiers generes (jalon M5, decisions D26 et D33). Defauts neutres :
  /// la sortie ne change pas tant qu'elles ne sont pas demandees.</summary>
  TOutputOptions = class
  private
    FEncoding: string;
    FNoForwardDecls: Boolean;
  public
    constructor Create;
    /// <summary>"utf-8" (defaut, sans BOM) ou "utf-8-bom".</summary>
    property Encoding: string read FEncoding write FEncoding;
    /// <summary>Supprime les declarations anticipees (Nom = class;) sauf pour les cycles, et ordonne les types
    /// de facon que les dependances precedent leurs dependants.</summary>
    property NoForwardDecls: Boolean read FNoForwardDecls write FNoForwardDecls;
  end;

  /// <summary>Unites ajoutees a la clause uses de chacune des trois unites generees (jalon M5).</summary>
  TUsesOptions = class
  private
    FClient: TArray<string>;
    FModel: TArray<string>;
    FJson: TArray<string>;
  public
    property Client: TArray<string> read FClient write FClient;
    property Model: TArray<string> read FModel write FModel;
    property Json: TArray<string> read FJson write FJson;
  end;

  /// <summary>Parametre du constructeur du client (jalon M8a) : nom et type Delphi.</summary>
  TClientConfigParam = record
    Name: string;
    TypeName: string;
  end;

  /// <summary>Argument passe au constructeur de la classe de configuration : un parametre du client ou un litteral.</summary>
  TClientConfigArg = record
    IsParam: Boolean;
    Value: string;
  end;

  /// <summary>Classe de configuration du client ecrite a la main (jalon M8a, D28 et D30). Quand elle est declaree, le
  /// generateur ne produit pas T&lt;Client&gt;Config, n'ecrit ni n'exige aucune URL de base, et le constructeur du
  /// client prend les parametres declares. Sans classe, rien ne change.</summary>
  TClientConfigOptions = class
  private
    FConfigClass: string;
    FConfigUnit: string;
    FIsValide: Boolean;
  public
    Params: TArray<TClientConfigParam>;
    Args: TArray<TClientConfigArg>;
    function Active: Boolean;
    property ConfigClass: string read FConfigClass write FConfigClass;
    property ConfigUnit: string read FConfigUnit write FConfigUnit;
    /// <summary>Ajoute au client la fonction IsValide (Config.BaseUrl renseignee).</summary>
    property IsValide: Boolean read FIsValide write FIsValide;
  end;

  /// <summary>Noms des classes de base generees et classe ecrite a la main dont derive la classe de service (cle
  /// classes du parametrage). Les valeurs par defaut donnent la sortie historique.</summary>
  TClassNameOptions = class
  private
    FRestService: string;
    FRestServiceBase: string;
    FRestServiceUnit: string;
    FJsonConverter: string;
  public
    constructor Create;
    /// <summary>Classe dont derivent les services (defaut TRestService).</summary>
    property RestService: string read FRestService write FRestService;
    /// <summary>Ancetre de cette classe (defaut TCustomRestService) : une classe ecrite a la main peut y redefinir
    /// CheckError pour tous les services.</summary>
    property RestServiceBase: string read FRestServiceBase write FRestServiceBase;
    /// <summary>Unite de RestServiceBase, ajoutee a la clause uses de l'unite du client.</summary>
    property RestServiceUnit: string read FRestServiceUnit write FRestServiceUnit;
    /// <summary>Convertisseur JSON (defaut TJsonConverter).</summary>
    property JsonConverter: string read FJsonConverter write FJsonConverter;
  end;

  /// <summary>Mini projet de test (jalon M10, D11 et D34) : programme VCL qui appelle les endpoints generes. Actif
  /// quand Dir est renseigne ; sans Dir, rien n'est produit et la sortie historique est inchangee.</summary>
  TTestProjectOptions = class
  private
    FDir: string;
    FName: string;
    FBaseUrl: string;
    FUnitsDir: string;
  public
    /// <summary>Dossiers ajoutes au chemin de recherche des unites du projet (le runtime Dist, par exemple).</summary>
    SearchPath: TArray<string>;
    /// <summary>Expressions Pascal passees au constructeur du client quand clientConfig declare des parametres.</summary>
    ConstructorArgs: TArray<string>;
    function Active: Boolean;
    /// <summary>Dossier du projet, tel qu'ecrit dans le parametrage (relatif a ce fichier).</summary>
    property Dir: string read FDir write FDir;
    /// <summary>Nom du projet ; vide : le nom du client suivi de Test.</summary>
    property Name: string read FName write FName;
    /// <summary>URL de base preremplie dans le programme ; vide : celle du swagger, sinon aucune.</summary>
    property BaseUrl: string read FBaseUrl write FBaseUrl;
    /// <summary>Dossier des unites generees, relatif au dossier du projet (calcule par le chargeur du parametrage).</summary>
    property UnitsDir: string read FUnitsDir write FUnitsDir;
  end;

  /// <summary>Message du CheckError d'un service (jalon M8b, D30) : exception, texte par statut, texte par defaut.</summary>
  TCheckErrorEntry = class
  private
    FExceptionClass: string;
    FExceptionUnit: string;
    FDefaultText: string;
  public
    Statuses: TDictionary<Integer, string>;
    constructor Create;
    destructor Destroy; override;
    property ExceptionClass: string read FExceptionClass write FExceptionClass;
    property ExceptionUnit: string read FExceptionUnit write FExceptionUnit;
    property DefaultText: string read FDefaultText write FDefaultText;
  end;

  /// <summary>Tables CheckError par service (nom du service dans le client). Un service sans entree garde celui du runtime.</summary>
  TCheckErrorOptions = class
  private
    FEntries: TObjectDictionary<string, TCheckErrorEntry>;
    FUsed: TDictionary<string, Boolean>;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const ServiceName: string; Entry: TCheckErrorEntry);
    function TryGet(const ServiceName: string; out Entry: TCheckErrorEntry): Boolean;
    /// <summary>Entrees dont le service n'existe pas dans la sortie (controle E-MAPPING-INUTILE).</summary>
    function Unused: TArray<string>;
  end;

  TBuilderOptions = class
  private
    FClassNames: TClassNameOptions;
    FTestProject: TTestProjectOptions;
    FClientConfig: TClientConfigOptions;
    FCheckErrors: TCheckErrorOptions;
    FOutput: TOutputOptions;
    FUses: TUsesOptions;
    FUnitNames: TUnitNameOptions;
    FClientName: string;
    FDocumentUrl: string;
    FDtoOptions: TDtoOptions;
    FServiceOptions: TServiceOptions;
    FXDataService: Boolean;
    FExcludeSchemas: TArray<string>;
    FExcludeProps: TArray<string>;
    FExcludeMethods: TArray<string>;
    FForceInt64: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    property ClientName: string read FClientName write FClientName;
    property UnitNames: TUnitNameOptions read FUnitNames;
    property Output: TOutputOptions read FOutput;
    property UsedUnits: TUsesOptions read FUses;
    property DocumentUrl: string read FDocumentUrl write FDocumentUrl;
    property ClientConfig: TClientConfigOptions read FClientConfig;
    property ClassNames: TClassNameOptions read FClassNames;
    property CheckErrors: TCheckErrorOptions read FCheckErrors;
    property TestProject: TTestProjectOptions read FTestProject;
    property DtoOptions: TDtoOptions read FDtoOptions;
    property ServiceOptions: TServiceOptions read FServiceOptions;
    property XDataService: Boolean read FXDataService write FXDataService;
    property ExcludeSchemas: TArray<string> read FExcludeSchemas write FExcludeSchemas;
    property ExcludeProps: TArray<string> read FExcludeProps write FExcludeProps;
    property ExcludeMethods: TArray<string> read FExcludeMethods write FExcludeMethods;
    property ForceInt64: Boolean read FForceInt64 write FForceInt64;
  end;

implementation

{ TOutputOptions }

constructor TOutputOptions.Create;
begin
  inherited Create;
  FEncoding := 'utf-8';
end;

{ TDtoOptions }

constructor TDtoOptions.Create;
begin
  inherited Create;
  FClassNaming := TNamingOptions.Create;
  FPropNaming := TNamingOptions.Create;
  FFieldNaming := TNamingOptions.Create;
  FKeyTypes := TNamingOptions.Create;
  FExternalTypes := TNamingOptions.Create;

  // Defaults
  FClassNaming.PascalCase := True;
  FClassNaming.FormatString := 'T%s';

  FFieldNaming.PascalCase := True;
  FFieldNaming.FormatString := 'F%s';

  FPropNaming.PascalCase := True;

  FAddXmlDoc := True;
end;

destructor TDtoOptions.Destroy;
begin
  FExternalTypes.Free;
  FKeyTypes.Free;
  FFieldNaming.Free;
  FPropNaming.Free;
  FClassNaming.Free;
  inherited;
end;

{ TServiceOptions }

constructor TServiceOptions.Create;
begin
  inherited Create;
  FEndpointNames := TObjectDictionary<string, TEndpointNames>.Create([doOwnsValues]);
  FRecorded := TObjectDictionary<string, TRecordedEndpoint>.Create([doOwnsValues]);
  FRecordedInterfaces := TStringList.Create;
  FMaxUrlLength := 2000;
  FInterfaceGuids := TStringMapping.Create;
  FMethodNaming := TNamingOptions.Create;
  FInterfaceNaming := TNamingOptions.Create;
  FServiceNaming := TNamingOptions.Create;
  FClassNaming := TNamingOptions.Create;
  FParamNaming := TNamingOptions.Create;

  // Defaults
  MethodNaming.PascalCase := True;

  InterfaceNaming.FormatString := 'I%sService';
  InterfaceNaming.PascalCase := True;

  ClassNaming.FormatString := 'T%sService';
  ClassNaming.PascalCase := True;

  ParamNaming.PascalCase := True;

  ServiceNaming.PascalCase := True;

  AddXmlDoc := True;
end;

destructor TServiceOptions.Destroy;
begin
  FInterfaceGuids.Free;
  FMethodNaming.Free;
  FInterfaceNaming.Free;
  FServiceNaming.Free;
  FClassNaming.Free;
  FParamNaming.Free;
  FEndpointNames.Free;
  FRecorded.Free;
  FRecordedInterfaces.Free;
  inherited;
end;

{ TRecordedEndpoint }

constructor TRecordedEndpoint.Create;
begin
  inherited Create;
  ParamRest := TList<string>.Create;
  ParamCode := TList<string>.Create;
end;

destructor TRecordedEndpoint.Destroy;
begin
  ParamCode.Free;
  ParamRest.Free;
  inherited;
end;

{ TEndpointNames }

constructor TEndpointNames.Create;
begin
  inherited Create;
  FParams := TStringMapping.Create;
  FUsedParams := TDictionary<string, Boolean>.Create;
end;

destructor TEndpointNames.Destroy;
begin
  FUsedParams.Free;
  FParams.Free;
  inherited;
end;

function TEndpointNames.SplitActive: Boolean;
begin
  Result := SplitParam <> '';
end;

function TEndpointNames.TryParam(const RestName: string; out CodeName: string): Boolean;
begin
  Result := FParams.TryGetValue(RestName, CodeName);
  if Result then
    FUsedParams.AddOrSetValue(RestName, True);
end;

function TEndpointNames.UnusedParams: TArray<string>;
var
  Key: string;
  List: TList<string>;
begin
  List := TList<string>.Create;
  try
    for Key in FParams.Keys do
      if not FUsedParams.ContainsKey(Key) then
        List.Add(Key);
    List.Sort;
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

{ TNamingOptions }

constructor TNamingOptions.Create;
begin
  inherited Create;
  FMapping := TStringMapping.Create;
  FRequired := TList<string>.Create;
  FUsed := TDictionary<string, Boolean>.Create;
end;

destructor TNamingOptions.Destroy;
begin
  FUsed.Free;
  FRequired.Free;
  FMapping.Free;
  inherited;
end;

function TNamingOptions.TryMap(const Key: string; out Value: string): Boolean;
begin
  Result := FMapping.TryGetValue(Key, Value);
  if Result then
    FUsed.AddOrSetValue(Key, True);
end;

procedure TNamingOptions.Require(const Key, Value: string);
begin
  FMapping.AddOrSetValue(Key, Value);
  if not FRequired.Contains(Key) then
    FRequired.Add(Key);
end;

function TNamingOptions.UnusedRequired: TArray<string>;
var
  Key: string;
  List: TList<string>;
begin
  List := TList<string>.Create;
  try
    for Key in FRequired do
      if not FUsed.ContainsKey(Key) then
        List.Add(Key);
    List.Sort;
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

{ TClientConfigOptions }

function TClientConfigOptions.Active: Boolean;
begin
  Result := FConfigClass <> '';
end;

{ TClassNameOptions }

constructor TClassNameOptions.Create;
begin
  inherited Create;
  FRestService := 'TRestService';
  FRestServiceBase := 'TCustomRestService';
  FJsonConverter := 'TJsonConverter';
end;

{ TTestProjectOptions }

function TTestProjectOptions.Active: Boolean;
begin
  Result := FDir <> '';
end;

{ TCheckErrorEntry }

constructor TCheckErrorEntry.Create;
begin
  inherited Create;
  Statuses := TDictionary<Integer, string>.Create;
end;

destructor TCheckErrorEntry.Destroy;
begin
  Statuses.Free;
  inherited;
end;

{ TCheckErrorOptions }

constructor TCheckErrorOptions.Create;
begin
  inherited Create;
  FEntries := TObjectDictionary<string, TCheckErrorEntry>.Create([doOwnsValues]);
  FUsed := TDictionary<string, Boolean>.Create;
end;

destructor TCheckErrorOptions.Destroy;
begin
  FUsed.Free;
  FEntries.Free;
  inherited;
end;

procedure TCheckErrorOptions.Add(const ServiceName: string; Entry: TCheckErrorEntry);
begin
  FEntries.AddOrSetValue(ServiceName, Entry);
end;

function TCheckErrorOptions.TryGet(const ServiceName: string; out Entry: TCheckErrorEntry): Boolean;
begin
  Result := FEntries.TryGetValue(ServiceName, Entry);
  if Result then
    FUsed.AddOrSetValue(ServiceName, True);
end;

function TCheckErrorOptions.Unused: TArray<string>;
var
  Key: string;
  List: TList<string>;
begin
  List := TList<string>.Create;
  try
    for Key in FEntries.Keys do
      if not FUsed.ContainsKey(Key) then
        List.Add(Key);
    List.Sort;
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

{ TBuilderOptions }

constructor TBuilderOptions.Create;
begin
  inherited Create;
  FClientConfig := TClientConfigOptions.Create;
  FClassNames := TClassNameOptions.Create;
  FTestProject := TTestProjectOptions.Create;
  FCheckErrors := TCheckErrorOptions.Create;
  FDtoOptions := TDtoOptions.Create;
  FServiceOptions := TServiceOptions.Create;
  FUnitNames := TUnitNameOptions.Create;
  FOutput := TOutputOptions.Create;
  FUses := TUsesOptions.Create;
  FClientName := 'Api';
end;

destructor TBuilderOptions.Destroy;
begin
  FCheckErrors.Free;
  FTestProject.Free;
  FClassNames.Free;
  FClientConfig.Free;
  FUses.Free;
  FOutput.Free;
  FUnitNames.Free;
  FDtoOptions.Free;
  FServiceOptions.Free;
  inherited;
end;

end.
