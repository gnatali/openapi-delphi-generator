# OpenAPI Client Generator for Delphi

Generate Delphi client SDKs for any REST API defined with the OpenAPI specification. 

This generator can read an OpenAPI document (from local file or URL) of a REST API and generate Delphi classes that you can use to invoke such REST API endpoints in a friendly way.

The generator creates the DTO classes (representing the JSON definitions used by the API) and the interfaces with methods you can call (representing the endpoints to invoke).

## Usage

[Download the binaries](https://github.com/landgraf-dev/openapi-delphi-generator/releases) and decompress in a folder in your disk. The generator is a single command-line exe file named `OpenApiDelphiGen.exe`. Execute it passing the proper command-line parameters. The tool provides a help file showing you all the available options.

### Generating the client

The following example generates client files for the popular [Swagger PetStore](https://petstore.swagger.io) example API.

```shell
OpenApiDelphiGen -i:"https://petstore.swagger.io/v2/swagger.json" -o:"C:\PetStore" -n:PetStore -m:MultipleClientsFromFirstTagAndOperationId
```

The `-i` parameter indicates the OpenAPI document to import. The `-o` parameter provides the output folder where the Delphi files should be generated. The `-n` parameter is the name of the API, used to prefix unit and class names. Finally, `-m` parameter indicates how the service classes and interfaces should be organized.

The generator will create the following units:

<img width="408" alt="image" src="https://user-images.githubusercontent.com/10242580/181278336-6ec72270-ee32-416b-bb69-8e90b88e5b07.png">

`PetStoreClient` is the main unit with the service classes and interfaces. `PetStoreDTOs` contains all the DTO classes, and `PetStoreJson` holds code for serializing/deserializing DTOs to and from JSON.

### Using the client

To use the client, just add the generated units to your uses classes. Instantiate the client and use its methods. Note that the generated code depends on the units provided in the [Dist](Dist) folder, so you must also add them to your project.

Once you instantiate the client, just call a method from a service to invoke an endpoint. The following example will create a new pet in the server by invoking the `POST /Pets`  endpoint:

```delphi
uses {...}, PetStoreClient, PetStoreDtos;

procedure TPetStoreClientTests.CreateAndGetPet;
const
  PetId = 61341;
  CategoryId = 61341;
  TagId = 61341;
var
  Pet: TPet;
  Tag: TTag;
  Client: IPetStoreClient;
begin
  Client := TPetStoreClient.Create;

  // Create the pet
  Pet := TPet.Create;
  try
    Pet.Id := PetId;
    Pet.Name := 'Josephine';
    Pet.Status := 'available';

    Pet.Category := TCategory.Create;
    Pet.Category.Id := CategoryId;
    Pet.Category.Name := 'Terrier Dogs';

    Pet.Tags := TTagList.Create;
    Tag := TTag.Create;
    Tag.Id := TagId;
    Tag.Name := 'Terrier';
    Pet.Tags.Add(Tag);

    Pet.PhotoUrls.Add('http://dummy.com/dog.png');
    Client.Pet.AddPet(Pet);
  finally
    Pet.Free;
  end;
```

Another example that will retrieve and then delete a pet:

```delphi
  Client := TPetStoreClient.Create;
  Pet := Client.Pet.GetPetById(PetId);
  try
    Check(Pet <> nil, Format('Pet %d not found', [PetId]));
    CheckEquals(PetId, Pet.Id);
    CheckEquals('Josephine', Pet.Name);
    CheckEquals('available', Pet.Status);
  finally
    Pet.Free;
  end;

  // Delete the newly created pet
  Client.Pet.DeletePet('special-key', PetId);
```

You must create and destroy all DTO classes yourself. The classes and lists owned by the DTO classes are destroyed automatically.

### Authentication

You can set the `Config.AccessToken` property to authenticate with the API:

```delphi
Client.Config.AccessToken := '<access token>';
```

It will set the `Authorization` HTTP header with the token value prefixed by `Bearer `.

### Client compatibility

Current the generated code doesn't require any dependency on 3rd party units, working with a plain Delphi install. The code is currently using `THttpClient` class from unit `System.Net.HttpClient` to perform the HTTP requests, so the client will only compile on Delphi versions that provide such class.

Alternatively, you can force the client to use Indy components to perform HTTP requests. For that, can use the following code snippet.

```delphi
uses {...}, OpenApiRest, OpenApiIndy;

begin
  // At the beginning of your application, set the DefaultRequestFactory
  DefaultRequestFactory := TIndyRestRequestFactory.Create;
end;
```

You can intercept the moment where a new `TIdHTTP` client is created - in case you want to setup specific properties like proxy or IO handlers. For that you can use a code like this:

```delphi
uses {...}, OpenApiRest, OpenApiIndy, IdHTTP;

procedure TMainDataModule.IndyClientCreated(Client: TIdHTTP);
begin
  // Set extra Client properties here
end;

procedure TMainDataModule.DataModuleCreate(Sender: TObject);
var
  Factory: TIndyRestRequestFactory;
begin
  // At the beginning of your application, set the DefaultRequestFactory
  Factory := TIndyRestRequestFactory.Create;
  DefaultRequestFactory := Factory;
  Factory.OnClientCreated := IndyClientCreated;
end;
```

## Compiling and running tests

You can compile and run the test project also without any dependencies. The tests were created using DUnit for maximum compatibility with several Delphi versions. 

The tests use the generated PetStore client against the public `petstore.swagger.io` API, so they need an Internet connection. To get a console runner instead of the GUI one, define `CONSOLE_TESTRUNNER`:

```shell
msbuild Tests\OpenApiDelphiGenTests.dproj /t:Build /p:Config=Debug /p:Platform=Win32 /p:DCC_Define=CONSOLE_TESTRUNNER
Tests\Win32\Debug\OpenApiDelphiGenTests.exe
```

## Compiling the generator tool

The generator tool has no 3rd party dependency: it only uses the units shipped with Delphi (the command-line parser, the OpenAPI/JSON Schema reader, the Delphi code model and writer are all part of the sources). Just open `Source\OpenApiDelphiGen.dproj` in Delphi and build it, or build it from a command prompt with `msbuild`:

```shell
msbuild Source\OpenApiDelphiGen.dproj /t:Build /p:Config=Release /p:Platform=Win32
```

### Command-line options

| Option | Description |
| --- | --- |
| `-i`, `-input:<file or URL>` | OpenAPI (Swagger 2.0 / OpenAPI 3.0) document to import. Required. |
| `-o`, `-output:<folder>` | Output folder for the generated files (created if needed). Required. |
| `-n`, `-name:<name>` | Client name, used to name the generated units and classes. |
| `-u`, `-url:<url>` | Default URL of the API, used when the document only has a relative server URL. |
| `-m`, `-mode:<mode>` | `SingleClientFromOperationId`, `MultipleClientsFromFirstTagAndOperationId` or `MultipleClientsFromXDataOperationId`. |
| `-c`, `-config:<file>` | JSON file with the detailed options (naming rules, `InterfaceGuids`, `ExcludeSchemas`, `ExcludeProps`, `ExcludeMethods`, `ForceInt64`, `XDataService`...). |

Values can be given as `-i:value`, `-i=value`, `-i value` or with the long names (`--input:value`). Use `-h` or `--help` to display the usage. The exit code is `0` on success and `1` when the command line is invalid or the generation fails.

Example of configuration file (property names are not case sensitive, unknown properties are rejected):

```json
{
    "ClientName": "PetStore3",
    "ForceInt64": false,
    "ExcludeSchemas": ["Internal*"],
    "ServiceOptions": {
        "SolvingMode": "MultipleClientsFromFirstTagAndOperationId",
        "InterfaceGuids": {
            "IPetService": "{1B571204-1E67-4BF3-A9E9-9C1489E8FF0C}"
        }
    }
}
```

### Settings mode

For a project that is regenerated over time, a settings file (JSON) replaces `-i -o -n -u -m -c`. It names the OpenAPI document and lists **targets**; each target selects its endpoints one by one and describes its output, so several generated clients can come from a single document.

```json
{
    "version": 1,
    "swagger": "petstore.json",
    "options": { "ClientName": "PetStore" },
    "targets": [
        {
            "name": "Pets",
            "outputDir": "src",
            "endpoints": [
                { "key": "GET /pet/{petId}", "method": "GetPet", "params": { "petId": "Id" } },
                { "key": "POST /pet" }
            ]
        }
    ]
}
```

| Command | Description |
| --- | --- |
| `-s:<settings.json>` | Generate every target (only the schemas reachable from the selected endpoints are generated). |
| `-s:<settings.json> -check` | Compare the generated files with the files on disk without writing anything. Exit code `0` identical, `1` differences, `2` error. |
| `-s:<settings.json> -complete [-target:<name>] [-apply]` | Print the default Delphi names (service, method, parameters) of the target endpoints that have no explicit name in the file. With `-apply`, write them into the settings, adding the missing keys only and never changing an existing value, so that the names are visible, reviewable and frozen. Running it twice changes nothing. The target must list its endpoints (`"all"` is refused). |
| `-s:<settings.json> -bootstrap:<edited.json> [-target:<name>] [-apply]` | One-off help when migrating from a hand-edited document: propose the names, response fragment and schema replacements that make the generated code match it. |

A target also accepts, among other keys: `names` (naming tables), `responseFragments`, `schemaReplacements`, `keyTypes`, `externalTypes`, `clientConfig`, `checkError`, `maxUrlLength` and `testProject` (a small generated VCL program that calls the generated endpoints). Unknown keys are rejected. The VCL tool `Gui\OpenApiDelphiGenGui.dproj` edits the same file (endpoint check boxes and one form per section).

### Notes

* Operations that cannot be imported (for example a request body that is not JSON, such as `multipart/form-data`) are skipped and a `Warning:` line is displayed for each of them.
* Parameters declared at path level are added to every operation of the path, and `$ref` to `components/requestBodies`, `components/responses` and `components/parameters` (`#/parameters` and `#/responses` in Swagger 2.0) are resolved.
* `anyOf` is handled like `oneOf` (the first schema that is not `null` is used). OpenAPI 3.1 documents are processed as OpenAPI 3.0 with a warning; of the 3.1 constructs, type lists (`["string", "null"]`), `null` branches and `prefixItems` are understood.
* A tuple (`prefixItems`) becomes a list whose items are the union of the fields of all the tuple items (a field is required only if it is required in every item; an integer and a number give a number). An object with `additionalProperties` becomes a dictionary class (`TDictionary<string, V>`, or `TObjectDictionary<string, V>` when the values are objects or lists). The generated JSON code enumerates the keys of a JSON object with `JsonWrapper.ObjKeys`, which `Dist/OpenApiJson.pas` provides for System.JSON only.

## License

This project is [fair-code](http://faircode.io) distributed under [**Apache 2.0 with Commons Clause**](LICENSE) license.
