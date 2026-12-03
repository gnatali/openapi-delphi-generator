---
paths:
  - "Source/**"
  - "Dist/**"
  - "Gui/**"
---

# Architecture et génération

## Organisation du dépôt

* `Source/` : le générateur (`OpenApiDelphiGen.dpr/.dproj`, console Win32). **RTL Delphi uniquement** : aucune dépendance tierce (VSoft.CommandLineParser et TMS BIZ ont été retirés, ne pas les réintroduire).
* `Gui/` : l'interface VCL `OpenApiDelphiGenGui` (voir plus bas), qui référence les unités de `Source/` (`..\Source\OpenApiGen.*.pas`). `OpenApiDelphiGen.groupproj` (racine) réunit le générateur, l'interface et les projets de test.
* `Dist/` : unités d'exécution que le code généré utilise (`OpenApiRest`, `OpenApiJson`, `OpenApiHttp`, `OpenApiUtils`, `OpenApiIndy`, `OpenApiSparkle`, `OpenApiFpc`). Elles sont livrées avec le client, pas avec le générateur.
* `Tests/` : projet DUnit et clients PetStore générés (`PetStore`, `PetStore3`). `Samples/` : exemples de configuration et de lancement.

## Chaîne de traitement

`OpenApiGen.Main` (ligne de commande) → `OpenApiGen.Engine.Run` → lecture du document (`IDocumentReader`), JSON (`System.JSON`) et détection de version → importeur V2 ou V3 → document → analyseur → métadonnées → constructeur de code → écriture Delphi en mémoire (`TGeneratedFile` : chemin + octets) → `Main` écrit les fichiers.

Le moteur n'a aucune sortie console ni écriture de fichier : `Run(TGenRequest): TGenResult` rend `Success`, `ExitCode`, `Files` et `Messages` (`TLogMessage` : niveau, code, texte, cible, clé d'endpoint, chemin JSON ; seuls niveau et texte sont renseignés pour l'instant). Les erreurs sont converties en message `llError` (`Classe: message`), jamais levées. Le lecteur (`Request.Reader`, défaut `TDefaultDocumentReader` : fichier UTF-8 ou http/https) et un journal de relais (`Request.Logger`) sont injectables ; pendant `Run`, le logger courant (`SetLogger`) est un collecteur, restauré ensuite. Pas de deux générations en parallèle : `GetLogger` et `GReserved` (`DelphiWriter`) sont des états globaux non protégés.

| Unité | Rôle |
| --- | --- |
| `Main`, `CommandLine`, `Config`, `Options` | Point d'entrée (arguments, en-tête, écriture des fichiers), chargement du JSON de configuration (RTTI), options (`TBuilderOptions`). |
| `Engine`, `Output` | Moteur sans console (`Run`, `ListEndpointsOf`, lecteur et journal injectables) ; rendu en mémoire des unités de code (`RenderFiles`, UTF-8 sans BOM, fichier = nom d'unité + `.pas`). |
| `EndpointKeys`, `Selection` | Clé d'endpoint `METHODE chemin` et clé logique (sans `/api/vN`, `{x}` → `{}`) ; sélection des opérations et élagage des schémas inatteignables, sur le JSON avant l'analyse. |
| `Responses` | Adaptation des réponses OpenAPI 3.x par fragment (M6a) : `replace`, `enrich`, `schemaReplacements`, appliquée sur le JSON avant la sélection. |
| `Bootstrap` | Amorçage des noms et du fragment (D29, M6c) : compare le swagger fusionné d'une cible à un swagger édité à la main et rend une proposition (sans effet de bord). |
| `Settings`, `Project` | Fichier de paramétrage (`-s`, JSON strict à chemins d'erreur) ; génération par cible et `-check` octet à octet (codes 0/1/2). |
| `SettingsEditor` | Édition du paramétrage sans le réécrire (interface, D35) : ne change que `targets[i].endpoints`, le reste est écrit tel quel ; refuse une `version` plus récente (`E-VERSION`). Sans VCL. |
| `Schema` | Modèle JSON Schema (`TJsonSchema` et dérivés) et lecture depuis `System.JSON`. |
| `V2.Document`, `V3.Document` | Modèles Swagger 2.0 / OpenAPI 3.0 et lecteurs. |
| `CustomAnalyzer`, `V2.Analyzer`, `V3.Analyzer` | Schémas, chemins et opérations → métadonnées ; nommage, exclusions, résolution des services. |
| `Metadata` | `TMetaClient`, `TMetaService`, `TMetaMethod`, `IMetaType`… : le contrat entre analyse et génération. |
| `Builder` | Métadonnées → modèle objet de code (DTO, convertisseurs JSON, services, client). |
| `CodeDom`, `DelphiWriter` | Modèle objet de code Delphi et écriture du source. |
| `TypeOrder` | Ordre des types d'une unité (post-ordre : dépendances d'abord) et déclarations anticipées nécessaires aux cycles (option `noForwardDecls`, D33). |
| `V2.Importer`, `V3.Importer` | Orchestration document → fichiers en mémoire. `Collections` : utilitaires. `Logging` : `ILogger` (Error/Info/Warning), `TConsoleLogger`, `SetLogger`. |

## Mode paramétrage (`-s`, `-check`)

* `OpenApiDelphiGen -s:<paramétrage.json> [-check]` ; incompatible avec `-i -o -n -u -m -c` (code 2). Pas d'en-tête de version ; rapport « cible: fichier: statut » sur stdout ; messages `error|warning CODE: texte [cible, endpoint, chemin]` sur stderr.
* Codes de retour (mode `-s` seulement) : 0 réussi ou identique, 1 écart (`-check`), 2 erreur. Le mode historique garde 0 et 1.
* Format version 1 : `version`, `swagger`, `options` (mêmes propriétés que `-c`), `targets[]` = `name`, `outputDir`, `units` (`client`, `model`, `json`, noms à points acceptés), `output` (`encoding` : `utf-8` défaut ou `utf-8-bom` ; `noForwardDecls` : booléen), `uses` (`client`, `model`, `json` : unités ajoutées en fin de clause `uses`, sans doublon), `interfaceGuids` (aussi le GUID de l'interface du client, indexé par son nom final, émis seulement s'il est donné), `responseFragments` (fichiers de fragment, relatifs au paramétrage), `schemaReplacements` (noms de schémas du document remplacés pour toute la cible), `names` (`service`, `method`, `param`, `schema` : nom du swagger → nom Delphi final, sensibles à la casse), `keyTypes` (M7 : `"Schema.propriete"` ou nom du dictionnaire → `String` ou `Integer`), `endpoints` (`"all"` ou `[{ "key": "GET /x", "service": "Nom", "method": "Nom", "params": { "nom_rest": "NomDelphi" }, "response": { "schema": "Nom", "mode": "replace"|"enrich" } }]`). Toute autre clé est `E-CLE-INCONNUE` (les clés des jalons suivants s'ajoutent à leur jalon). Chemins relatifs au fichier de paramétrage.
* Le moteur reçoit `Selection.Enabled` : opérations non cochées retirées, schémas inatteignables élagués (jamais lus), puis analyse **stricte** (`Strict` sur les analyseurs et le constructeur) : un endpoint ou schéma atteignable que le générateur ne sait pas produire est `E-ENDPOINT-NON-GENERE`, une collision de noms de méthode ou de DTO de structure différente `E-COLLISION`, un GUID d'interface absent ou invalide `E-GUID`. Hors mode strict, avertissement et endpoint ignoré comme avant.
* Les erreurs typées sont des `EGeneratorError` (code, clé d'endpoint, chemin JSON). Codes déjà émis : `E-PARAM-ILLISIBLE`, `E-VERSION`, `E-CLE-INCONNUE`, `E-SWAGGER-ILLISIBLE`, `E-ENDPOINT-DISPARU`, `E-ENDPOINT-DOUBLON`, `E-VERSION-MELANGEE`, `E-COLLISION`, `E-ENDPOINT-NON-GENERE`, `E-GUID`, `E-ECRITURE`, `W-3.1`, plus `E-GENERATION` (toute autre erreur, hors catalogue du brief). Réponses (M6a, `OpenApiGen.Responses`) : `E-REPONSE-INTROUVABLE`, `E-REPONSE-CONFLIT`, `E-MAPPING-INUTILE`, `E-FRAGMENT-MANQUANT`, `W-REPONSE-DERIVE`, `W-FRAGMENT-ORPHELIN` ; noms (M6b) : `E-MAPPING-INUTILE` ; amorçage (M6c) : `E-BOOTSTRAP-AMBIGU`. Les codes des fonctions à venir (réponses, amorçage, découpage d'URL…) viennent avec leur jalon.
* Adaptation des réponses (M6a) : appliquée par le moteur (`Request.Adaptation`) après la lecture et avant la sélection, **OpenAPI 3.x seulement** (Swagger 2.0 : `E-PARAM-ILLISIBLE`) ; `Project` lit les fichiers de fragment (absent : `E-FRAGMENT-MANQUANT`). `replace` fait pointer la réponse 2xx JSON sur le schéma du fragment (copié avec ses dépendances transitives, résolues fragment d'abord) ; `enrich` fusionne en profondeur une copie de la réponse courante avec le schéma du fragment (même nom : remplace, objets fusionnés, type différent : `E-REPONSE-CONFLIT`, `required` : union, `required: []` le retire) et la nomme comme `response.schema`. Sans `schemaReplacements`, un schéma du fragment de même nom et de structure différente est `E-COLLISION` (même structure : dédoublonné). Limite : `W-REPONSE-DERIVE` compare les propriétés de premier niveau.
* Noms imposés (M6b) : `names.*` alimente les `Mapping` existants des options (`ServiceNaming`, `MethodNaming`, `ParamNaming`, `DtoOptions.ClassNaming`) par `TNamingOptions.Require`, qui note aussi les entrées à utiliser ; `names.schema` donne le nom **final complet** (`TAnimal`), `names.method` et `names.param` aussi, `names.service` le nom de service qui entre dans `I%sService` / `T%sService`. Par endpoint (`TServiceOptions.EndpointNames`, lu par `CustomAnalyzer.BeginEndpoint`) : `service` (même sens), `method`, `params` (le corps se nomme `Body`) ; ils priment sur les tables. En mode paramétrage, une entrée de table ou un `params` que la génération n'a pas utilisé est `E-MAPPING-INUTILE` (une erreur par entrée, avec chemin JSON et clé d'endpoint, contrôle `CheckUnusedMappings` du moteur) ; deux méthodes de même nom dans un service restent `E-COLLISION`. Le remplacement d'un type partagé (`StairAngle` : paramètre, corps, réponse) passe par `schemaReplacements` (M6a), pas par les tables.
* Amorçage (M6c, opération unique avant la bascule) : `OpenApiDelphiGen -s:<paramétrage> -bootstrap:<swagger édité> [-target:<cible>] [-apply]`, incompatible avec `-check`. Sans `-apply`, rapport sur stdout (`+` ajout, `!` valeur existante différente conservée, `?` endpoint sans équivalent) ; avec `-apply`, `Project.RunBootstrap` écrit **seulement les clés absentes** dans le paramétrage (`SettingsEditor.SetNameIfAbsent` et suivants) et le fragment (créé à côté du paramétrage sous `<cible>-responses.json` si la cible n'en déclare pas), donc idempotent. La cible doit lister ses endpoints (`"all"` refusé). `Bootstrap.ComputeBootstrap` apparie les endpoints par clé logique (D13) puis descend en parallèle : service (premier tag, modes à tags), méthode (`operationId`), paramètres (même emplacement et nom, puis dans l'ordre s'il en reste autant de chaque côté), schémas du corps et des réponses (`names.schema`) ; un schéma du fusionné apparié à deux noms édités différents est `E-BOOTSTRAP-AMBIGU` (de même un schéma déjà présent dans le fragment avec un autre contenu). Une réponse dont l'ensemble (nom, type) des propriétés à plat diffère est routée (`response` en `replace`, schéma et dépendances copiés dans le fragment, descente arrêtée à sa racine) ; un schéma du fragment de même nom et de structure différente que celui du fusionné est proposé dans `schemaReplacements`. Limites : pas de renommage de propriétés, types en ligne des paramètres non comparés.
* `-check` : fichier absent = écart, fichiers en trop ignorés, écart limité aux fins de ligne signalé à part ; ne réécrit jamais ; la génération ne réécrit pas un fichier identique.

## Interface VCL (`Gui/`, jalon M4)

* `OpenApiDelphiGenGui [paramétrage.json]` (Win32, VCL). Fiche construite en code (aucun `.dfm`), textes en anglais comme les messages du générateur. Fonctions de la première version (D35) : ouvrir un paramétrage et son swagger, cocher les endpoints par cible (filtre, un endpoint appartient à une seule cible), signaler en rouge les clés cochées mais absentes du swagger, enregistrer, vérifier (`-check`), générer, onglet JSON (texte brut validé à l'application).
* `OpenApiGui.Session` porte toute la logique (sans VCL, testée dans `Tests/Engine/SessionTests.pas`) ; `OpenApiGui.MainForm` n'affiche que cet état. La vérification et la génération portent sur le fichier **enregistré** (la fiche propose d'enregistrer d'abord).
* Garanties d'édition : « charger puis enregistrer sans changement ne change aucune clé » ; une entrée d'endpoint qui reste cochée garde ses sous-objets inconnus (`response`, `urlSplit`... des jalons suivants) ; décocher une entrée qui en porte demande confirmation ; sans le swagger, une cible `"all"` n'est pas modifiable. Le texte enregistré est du JSON indenté de deux espaces, UTF-8 sans BOM, CRLF, sans échapper `/` ni les accents (écrit par `SettingsEditor`, pas par `System.JSON`).
* Les formulaires par section (options, unités, GUID…) viennent après M8 ; l'onglet JSON les remplace d'ici là.

## Sortie générée

Trois unités par client : `<Nom>Client.pas`, `<Nom>Dtos.pas`, `<Nom>Json.pas` (mode `XDataService` : attributs XData, pas de convertisseur JSON).

* Le format est **figé** : UTF-8 sans BOM, fins de ligne CRLF, lignes `uses` terminées par `, `, lignes vides indentées de deux espaces dans la section `type`. Toute modification du `DelphiWriter` doit produire une sortie identique (voir `build-and-tests.md`).
* Les GUID d'interface sont aléatoires sauf ceux fournis par `ServiceOptions.InterfaceGuids`.
* Options de forme (jalon M5), **toutes neutres par défaut** (`Tests/Ref` reste identique) : `Output.Encoding` (`utf-8` sans BOM, `utf-8-bom` ; jamais Windows-1252, D26), `Output.NoForwardDecls` (types ordonnés dépendances d'abord par `TypeOrder`, déclaration anticipée seulement pour la cible d'une arête de retour, donc pas pour une classe qui se référence elle-même ; une classe de liste `TXList = class(TObjectList<TX>)` forme un vrai cycle avec `TX`), `UsedUnits.Client|Model|Json` (propriétés de `TBuilderOptions`, donc aussi acceptées dans `-c` ; clé `uses` du paramétrage). Dans `-c` : `"Output": { "Encoding": "utf-8-bom", "NoForwardDecls": true }`.
* L'interface du client reçoit un GUID seulement si `InterfaceGuids` contient son nom final (`I<ClientName>Client` par défaut) ; absent : aucun GUID, sortie historique inchangée ; invalide : `E-GUID` en mode `-s`.

## Règles de lecture et d'analyse à conserver

* Un schéma sans `type` est un objet ; `anyOf` est traité comme `oneOf` (premier schéma **non nul** : une branche `{type: null}` ne compte pas et n'avertit pas) ; un `type` en liste (3.1) retient le premier type non nul ; `$ref` conserve la `description` voisine.
* Tuples et dictionnaires (M7, D32), `Schema` lit `prefixItems` (ou `items` en liste) et `additionalProperties` objet non vide (booléen et `{}` ignorés). **Tuple** : `CustomAnalyzer.MetaTypeFromTuple` fait de l'élément de la liste un objet qui est l'union des champs de tous les éléments (obligatoire seulement s'il l'est partout ; entier et nombre donnent nombre, Integer et Int64 Int64 ; autre conflit de type, ou élément qui n'est pas un objet : `E-ENDPOINT-NON-GENERE`) ; son nom vient du chemin (`<Schéma><Propriété>ItemItem`) et se fixe par `names.schema`. **Dictionnaire** : `TDictionaryMetaType`, classe nommée comme un objet (`T<Schéma><Propriété>`, `names.schema` applicable, clé `keyTypes` = `Schéma.propriété` ou nom du dictionnaire) ; `class(TDictionary<K,V>)`, ou `class(TObjectDictionary<K,V>)` à constructeur `inherited Create([doOwnsValues])` quand les valeurs sont gérées (objets, listes) ; clé `String` (défaut) ou `Integer` ; objet avec `properties` et `additionalProperties`, ou saveur XData : erreur. Le JSON généré lit les clés par `Json.ObjKeys` (`Dist/OpenApiJson.pas`, **System.JSON seulement**, déclaré sous `{$IF}` : les autres moteurs échouent à la compilation, D20) ; unités `Generics.Collections` (et `SysUtils` pour clé entière) citées dans l'unité JSON. Une entrée `keyTypes` jamais utilisée est `E-MAPPING-INUTILE`.
* Les paramètres de niveau chemin sont fusionnés dans chaque opération (l'opération prime) ; les `$ref` vers `requestBodies`, `responses` et `parameters` sont résolus.
* OpenAPI 3.1 est lu comme du 3.0 avec l'avertissement `W-3.1`, en plus de ce que M7 sait lire (`prefixItems`, `type` en liste, branches nulles) ; `const`, `examples`, `webhooks`… sont ignorés ; seul le premier serveur est utilisé ; une URL relative exige `-u`.
* Une opération non importable (corps non JSON, style non supporté…) est ignorée avec un avertissement `Warning:` ; une erreur de schéma interrompt la génération.
* Mots réservés : liste du `DelphiWriter` (comparaison insensible à la casse), le nom est préfixé par `&`.
* Masques d'exclusion (`ExcludeSchemas`, `ExcludeProps`, `ExcludeMethods`) : `*` et `?`, sensibles à la casse.
* Toute nouvelle propriété publique de `TBuilderOptions` (ou de ses sous-objets) est automatiquement acceptée dans le JSON de configuration (noms insensibles à la casse, propriétés inconnues refusées).

## Conventions de code

* Commentaires en français ; sources en ASCII (pas de caractères accentués dans le code), CRLF.
* Le code généré doit rester compatible avec les unités de `Dist/` : toute évolution du code émis se répercute dans `Dist/` et dans les clients de `Tests/`.
