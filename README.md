# OpenAPI Client Generator for Delphi

Generate Delphi client SDKs for any REST API defined with the OpenAPI specification. 

This generator can read an OpenAPI document (from local file or URL) of a REST API and generate Delphi classes that you can use to invoke such REST API endpoints in a friendly way.

The generator creates the DTO classes (representing the JSON definitions used by the API) and the interfaces with methods you can call (representing the endpoints to invoke).

## Usage

[Download the binaries](https://github.com/gnatali/openapi-delphi-generator/releases) and decompress in a folder in your disk. The generator is a single command-line exe file named `OpenApiDelphiGen.exe`. Execute it passing the proper command-line parameters. The tool provides a help file showing you all the available options.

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
| `-i:<swagger> -init:<settings.json> [-o:<folder>] [-n:<name>] [-m:<mode>] [-u:<url>] [-target:<name>]` | Create a settings file from a swagger, to start a project: one target listing every importable endpoint, the client name taken from the document title (or `-n`), one service per tag when every operation has a tag (or `-m`), a random GUID for every service interface, the output folder `src` (or `-o`, relative to the settings file). An existing file is never overwritten. The result is complete: `-s` generates it right away. |
| `-s:<settings.json>` | Generate every target (only the schemas reachable from the selected endpoints are generated). |
| `-s:<settings.json> -check` | Compare the generated files with the files on disk without writing anything. Exit code `0` identical, `1` differences, `2` error. |
| `-s:<settings.json> -complete [-target:<name>] [-apply]` | Print the default Delphi names (service, method, parameters) of the target endpoints that have no explicit name in the file. With `-apply`, write them into the settings, adding the missing keys only and never changing an existing value, so that the names are visible, reviewable and frozen. Running it twice changes nothing. The target must list its endpoints (`"all"` is refused). |
| `-s:<settings.json> -bootstrap:<edited.json> [-target:<name>] [-apply]` | One-off help when migrating from a hand-edited document: propose the names, response fragment and schema replacements that make the generated code match it. |

The VCL tool `Gui\OpenApiDelphiGenGui.dproj` (`OpenApiDelphiGenGui [settings.json]`) edits the same file and does not need the command line:

* **Start from a swagger**: `File > New from a swagger...` (Ctrl+N), `Open...` on a swagger, or dropping a swagger on the window runs the same logic as `-init` after a wizard (client name, target, files, mode, API URL) that shows what will be created. Recent files are remembered.
* **Endpoints**: grouped by tag, with the final Delphi name (`Service.Method`) next to each endpoint, grey while it is only the default. Tick or untick all the filtered endpoints, invert, tick a whole tag from the context menu, rename a method (F2 or double click), and `Write the default names` to freeze the implicit names in the file (the interface form of `-complete`). The form of the selected endpoint is under the list.
* **Forms**: one tab per section, with an explanation at the top, tooltips, grids for the `name=value` settings (`Add...` proposes the tags, operationIds, parameters and schemas found in the swagger), and the rarely used sections (Client, CheckError, Test project) under `Advanced`. A dot on a tab means that its section holds values.
* **Errors**: click a message to jump to the field or endpoint it names; the field is shown in red and its tab gets a `!`. `Verify` (F6) and `Generate` (F5) list every file with its status (identical, differs, missing, written) and open its folder.
* **Response fragment editor**: `Tools > Response fragments...` (Ctrl+R), or `Edit...` next to `responseFragments` in the Responses tab, opens the fragment files of the current target (see `responseFragments` below) in a separate window, so that their schemas can be written without typing JSON:
  * `New...` creates an empty fragment file and adds it to the target; `Open...` edits any fragment file; `Save` (Ctrl+S) writes it; `Check` (F6) reports the references found neither in the fragment nor in the swagger, the schema names shared with another fragment of the target and the schemas that nothing uses (shown in grey in the tree).
  * The tree shows the schemas, their properties, the items of an array and the values of a dictionary. `Add schema...`, `From swagger...` (copies a schema of the swagger as a starting point, its references to other swagger schemas are kept), `Duplicate...`, `Add property...`, `Delete` (refused while another schema references it), `Up` and `Down` (Ctrl+Up, Ctrl+Down) change it.
  * The panel of the selected node edits its name (F2), type (string, integer, number, boolean, object, array, reference, dictionary), format, referenced schema, `Required` and description. `Used by` lists the endpoints and the `schemaReplacements` entry that name a schema.
  * The keys the panel does not show (`enum`, `title`, `minLength`, `allOf`...) are kept as they are and listed under `Other keys`; `Advanced JSON...` edits the JSON of the node.
  * Renaming a schema updates its `$ref` in the file and the `response.schema` of the endpoints that name it. A schema listed in `schemaReplacements` must keep the name of the swagger schema it replaces, so that entry is not renamed: the window warns first and reports it. Changes to the settings are not saved until you save the settings file.
  * A file that was loaded and saved without any change keeps its bytes, apart from a final line break added to a file that had none.
* The window size and position are remembered (registry, `HKCU\Software\OpenApiDelphiGen\Gui`); the interface follows the screen DPI.

#### Target keys

Every path is relative to the settings file, and an unknown key is an error (`E-CLE-INCONNUE`). Only `name` and `endpoints` are needed; everything else is optional and, when absent, keeps the historical output.

Several targets of one settings file may list the same endpoint, for instance a target that takes the endpoints of another one and adds a few; each target then generates it with its own names and options. Two targets must not write the same file (`E-COLLISION`).

| Key | Meaning |
| --- | --- |
| `name`, `outputDir` | Target name (used by `-target` and in messages) and output folder. |
| `units` | `client`, `model` and `json`: names of the three generated units (dotted names are accepted). |
| `output` | `encoding` (`utf-8`, the default, or `utf-8-bom`) and `noForwardDecls` (types are ordered dependencies first, so a forward declaration is written only where a cycle needs it). |
| `uses` | Units appended to the `uses` clause of the `client`, `model` or `json` unit, without duplicates. |
| `interfaceGuids` | GUID of every generated service interface, and of the client interface (`I<ClientName>Client`) if you want one. A missing GUID is an error (`E-GUID`), so that regenerating never changes an interface identity. |
| `names` | Forces names: `service`, `method`, `param` and `schema` map a name of the document to the Delphi name (case sensitive; `schema`, `method` and `param` give the final name, such as `TAnimal`; `service` gives the part inside `I<Service>Service`). An entry the generation does not use is an error (`E-MAPPING-INUTILE`). |
| `responseFragments`, `schemaReplacements` | OpenAPI 3.x only. Files holding schemas (an OpenAPI document with `components/schemas`) that replace or enrich the response of an endpoint (see `response` below), and names of schemas of the document that are replaced, everywhere in the target, by the schema of the same name found in a fragment. |
| `keyTypes` | Key type of a generated dictionary: `"Schema.property": "Integer"` (default `String`). |
| `externalTypes` | Names of array types (for example `stringArray`) or list classes (for example `stringList`, declared as `stringList = TStringList`) that you declare yourself in a unit listed in `uses.model`: they are not written, their JSON converters are. |
| `clientConfig` | Replaces the generated `T<Client>Config`: `class` and `unit` of your configuration class, `constructorParams` (`name`/`type`, taken by the client constructor), `args` (what the client passes to the constructor of the class: `{ "param": ... }` or `{ "literal": ... }`) and `isValide` (adds `IsValide` to the client class and interface, true when the base URL is not empty). No base URL is required in the document then. |
| `classes` | Class names: `restService` (the class every service derives from, default `TRestService`), `restServiceBase` (its ancestor, default `TCustomRestService`: set it to a class you write, for example to override `CheckError` for every service), `restServiceUnit` (the unit of that class, added to the client unit `uses`) and `jsonConverter` (the generated JSON converter, default `TJsonConverter`). |
| `checkError` | Per service: overrides `CheckError` to raise your `exception` (constructor taking message, response content and response) with the text of `statuses` (status code to message), or `default`. |
| `maxUrlLength` | Length (256 to 65535, default 2000) above which `urlSplit` divides a request. |
| `testProject` | Generates a small VCL program (`dir`, `name`, `baseUrl`, `searchPath`, `constructorArgs`) that calls every generated endpoint with the values you type. Only the file with the list of calls is overwritten by a later generation, so you can edit the others. |
| `endpoints` | `"all"` or a list of endpoint entries (below). |

An endpoint entry is `{ "key": "GET /pet/{petId}" }` plus, optionally: `service` (tag modes), `method`, `params` (name in the document to Delphi name; the request body is `Body`), `response` (`schema` taken from a fragment, and `mode`: `replace` points the response to that schema, also when the document describes the response without a body, or to a schema of the document when no fragment holds that name, `enrich` merges it into the schema of the document) and `urlSplit` (an array query parameter that is cut into several requests to keep the URL short: `param`, `merge` of the answers as a `list` or a `dictionary`, `property` of the answer that holds them, `ignoreStatus` list). `-complete` fills `service`, `method` and `params` for you.

```json
{
    "version": 1,
    "swagger": "petstore.json",
    "options": {
        "ClientName": "PetStore",
        "ServiceOptions": { "SolvingMode": "MultipleClientsFromFirstTagAndOperationId" }
    },
    "targets": [
        {
            "name": "Pets",
            "outputDir": "src",
            "units": { "client": "PetStore.Client", "model": "PetStore.Model", "json": "PetStore.Json" },
            "output": { "encoding": "utf-8-bom", "noForwardDecls": true },
            "uses": { "model": ["PetStore.Types"] },
            "interfaceGuids": {
                "IPetService": "{5B0F1A10-0901-4C2A-9D11-A1B2C3D4E5F1}",
                "IPetStoreClient": "{5B0F1A10-0901-4C2A-9D11-A1B2C3D4E5F2}"
            },
            "names": { "schema": { "Pet": "TAnimal" } },
            "responseFragments": [ "pet-details.json" ],
            "clientConfig": {
                "class": "TPetStoreConfig",
                "unit": "PetStore.Config",
                "isValide": true,
                "constructorParams": [ { "name": "pURL", "type": "string" } ],
                "args": [ { "param": "pURL" } ]
            },
            "checkError": {
                "Pet": {
                    "exception": "EPetStoreError",
                    "unit": "PetStore.Errors",
                    "statuses": { "404": "Pet not found", "503": "Service unavailable" },
                    "default": "Request failed"
                }
            },
            "maxUrlLength": 2000,
            "endpoints": [
                {
                    "key": "GET /pet/{petId}",
                    "method": "GetAnimal",
                    "params": { "petId": "AnimalId" },
                    "response": { "schema": "AnimalDetails", "mode": "enrich" }
                },
                { "key": "POST /pet" }
            ]
        }
    ]
}
```

with `pet-details.json` next to it:

```json
{
    "openapi": "3.0.3",
    "info": { "title": "Response fragment", "version": "1" },
    "components": {
        "schemas": {
            "AnimalDetails": {
                "type": "object",
                "properties": { "owner": { "type": "string" } }
            }
        }
    }
}
```

`urlSplit` and `testProject` on a small API whose `GET /prices?codes=...` answers `{ "items": [ ... ] }`:

```json
{
    "key": "GET /prices",
    "urlSplit": { "param": "codes", "merge": "list", "property": "Items", "ignoreStatus": [ 404 ] }
}
```

```json
"testProject": {
    "dir": "prices-test",
    "name": "PricesTest",
    "baseUrl": "https://api.example.com",
    "searchPath": [ "..\\Dist" ]
}
```

Generated code that uses these options needs the `Dist` units of the same version as the generator (see below).

### Runtime units (`Dist`)

The generated code is only the API-specific part: the HTTP layer and the JSON helpers live in the units of [Dist](Dist), which you add to your project (or to a shared library path). Keep `Dist` in step with the generator you use: a newer generator can emit calls to units that an older `Dist` does not have, and the generated code then fails to compile. In particular:

* `checkError` overrides `TCustomRestService.CheckError` of `OpenApiRest`.
* `urlSplit` relies on `OpenApiUtils.EncodedQueryLength` and `TCustomRestService.UrlBaseLength` (`OpenApiRest`).
* Dictionaries read their keys with `JsonWrapper.ObjKeys`, which `OpenApiJson` provides for System.JSON only.

When you update the generator, copy its `Dist` over yours, then regenerate with `-s:<settings> -check` to see what changes.

### Notes

* Operations that cannot be imported (for example a request body that is not JSON, such as `multipart/form-data`) are skipped and a `Warning:` line is displayed for each of them.
* Parameters declared at path level are added to every operation of the path, and `$ref` to `components/requestBodies`, `components/responses` and `components/parameters` (`#/parameters` and `#/responses` in Swagger 2.0) are resolved.
* `anyOf` is handled like `oneOf` (the first schema that is not `null` is used). OpenAPI 3.1 documents are processed as OpenAPI 3.0 with a warning; of the 3.1 constructs, type lists (`["string", "null"]`), `null` branches and `prefixItems` are understood.
* A tuple (`prefixItems`) becomes a list whose items are the union of the fields of all the tuple items (a field is required only if it is required in every item; an integer and a number give a number). An object with `additionalProperties` becomes a dictionary class (`TDictionary<string, V>`, or `TObjectDictionary<string, V>` when the values are objects or lists). The generated JSON code enumerates the keys of a JSON object with `JsonWrapper.ObjKeys`, which `Dist/OpenApiJson.pas` provides for System.JSON only.

## License

This project is [fair-code](http://faircode.io) distributed under [**Apache 2.0 with Commons Clause**](LICENSE) license.
