---
paths:
  - "Source/**"
  - "Dist/**"
---

# Architecture et génération

## Organisation du dépôt

* `Source/` : le générateur (`OpenApiDelphiGen.dpr/.dproj`, console Win32). **RTL Delphi uniquement** : aucune dépendance tierce (VSoft.CommandLineParser et TMS BIZ ont été retirés, ne pas les réintroduire).
* `Dist/` : unités d'exécution que le code généré utilise (`OpenApiRest`, `OpenApiJson`, `OpenApiHttp`, `OpenApiUtils`, `OpenApiIndy`, `OpenApiSparkle`, `OpenApiFpc`). Elles sont livrées avec le client, pas avec le générateur.
* `Tests/` : projet DUnit et clients PetStore générés (`PetStore`, `PetStore3`). `Samples/` : exemples de configuration et de lancement.

## Chaîne de traitement

`OpenApiGen.Main` (ligne de commande) → `OpenApiGen.Engine.Run` → lecture du document (`IDocumentReader`), JSON (`System.JSON`) et détection de version → importeur V2 ou V3 → document → analyseur → métadonnées → constructeur de code → écriture Delphi en mémoire (`TGeneratedFile` : chemin + octets) → `Main` écrit les fichiers.

Le moteur n'a aucune sortie console ni écriture de fichier : `Run(TGenRequest): TGenResult` rend `Success`, `ExitCode`, `Files` et `Messages` (`TLogMessage` : niveau, code, texte, cible, clé d'endpoint, chemin JSON ; seuls niveau et texte sont renseignés pour l'instant). Les erreurs sont converties en message `llError` (`Classe: message`), jamais levées. Le lecteur (`Request.Reader`, défaut `TDefaultDocumentReader` : fichier UTF-8 ou http/https) et un journal de relais (`Request.Logger`) sont injectables ; pendant `Run`, le logger courant (`SetLogger`) est un collecteur, restauré ensuite. Pas de deux générations en parallèle : `GetLogger` et `GReserved` (`DelphiWriter`) sont des états globaux non protégés.

| Unité | Rôle |
| --- | --- |
| `Main`, `CommandLine`, `Config`, `Options` | Point d'entrée (arguments, en-tête, écriture des fichiers), chargement du JSON de configuration (RTTI), options (`TBuilderOptions`). |
| `Engine`, `Output` | Moteur sans console (`Run`, lecteur et journal injectables) ; rendu en mémoire des unités de code (`RenderFiles`, UTF-8 sans BOM). |
| `Schema` | Modèle JSON Schema (`TJsonSchema` et dérivés) et lecture depuis `System.JSON`. |
| `V2.Document`, `V3.Document` | Modèles Swagger 2.0 / OpenAPI 3.0 et lecteurs. |
| `CustomAnalyzer`, `V2.Analyzer`, `V3.Analyzer` | Schémas, chemins et opérations → métadonnées ; nommage, exclusions, résolution des services. |
| `Metadata` | `TMetaClient`, `TMetaService`, `TMetaMethod`, `IMetaType`… : le contrat entre analyse et génération. |
| `Builder` | Métadonnées → modèle objet de code (DTO, convertisseurs JSON, services, client). |
| `CodeDom`, `DelphiWriter` | Modèle objet de code Delphi et écriture du source. |
| `V2.Importer`, `V3.Importer` | Orchestration document → fichiers en mémoire. `Collections` : utilitaires. `Logging` : `ILogger` (Error/Info/Warning), `TConsoleLogger`, `SetLogger`. |

## Sortie générée

Trois unités par client : `<Nom>Client.pas`, `<Nom>Dtos.pas`, `<Nom>Json.pas` (mode `XDataService` : attributs XData, pas de convertisseur JSON).

* Le format est **figé** : UTF-8 sans BOM, fins de ligne CRLF, lignes `uses` terminées par `, `, lignes vides indentées de deux espaces dans la section `type`. Toute modification du `DelphiWriter` doit produire une sortie identique (voir `build-and-tests.md`).
* Les GUID d'interface sont aléatoires sauf ceux fournis par `ServiceOptions.InterfaceGuids`.

## Règles de lecture et d'analyse à conserver

* Un schéma sans `type` est un objet ; `anyOf` est traité comme `oneOf` (premier schéma) ; un `type` en liste (3.1) retient le premier type non nul ; `$ref` conserve la `description` voisine.
* Les paramètres de niveau chemin sont fusionnés dans chaque opération (l'opération prime) ; les `$ref` vers `requestBodies`, `responses` et `parameters` sont résolus.
* OpenAPI 3.1 est lu comme du 3.0 avec un avertissement ; seul le premier serveur est utilisé ; une URL relative exige `-u`.
* Une opération non importable (corps non JSON, style non supporté…) est ignorée avec un avertissement `Warning:` ; une erreur de schéma interrompt la génération.
* Mots réservés : liste du `DelphiWriter` (comparaison insensible à la casse), le nom est préfixé par `&`.
* Masques d'exclusion (`ExcludeSchemas`, `ExcludeProps`, `ExcludeMethods`) : `*` et `?`, sensibles à la casse.
* Toute nouvelle propriété publique de `TBuilderOptions` (ou de ses sous-objets) est automatiquement acceptée dans le JSON de configuration (noms insensibles à la casse, propriétés inconnues refusées).

## Conventions de code

* Commentaires en français ; sources en ASCII (pas de caractères accentués dans le code), CRLF.
* Le code généré doit rester compatible avec les unités de `Dist/` : toute évolution du code émis se répercute dans `Dist/` et dans les clients de `Tests/`.
