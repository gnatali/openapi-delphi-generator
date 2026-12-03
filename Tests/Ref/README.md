# Filet de non-regression du generateur (jalon M0)

Ce dossier verifie qu'une modification de `Source/` ne change aucun octet de la sortie du generateur
pour les cas couverts. Il n'utilise que des specifications neutres, ecrites pour ce depot (aucun acces reseau).

## Contenu

* `specs/` : `petstore2.json` (Swagger 2.0), `petstore3.json` (OpenAPI 3.0), `xdata.json` (style XData), `shapes31.json` (OpenAPI 3.1 : tuple et dictionnaires).
* `scenarios.json` : liste des scenarios (specification, fichier de configuration, mode).
* `<scenario>/config.json` : configuration du generateur ; elle fixe les GUID d'interface (`InterfaceGuids`).
* `<scenario>/expected/` : sortie de reference.
* `Compare-Generator.ps1` : genere dans un dossier temporaire et compare (SHA-256) aux references.
* `<scenario>/settings.json` et `Compare-Settings.ps1` (jalon M3) : le meme scenario decrit pour le mode parametrage (`-s`) ; `-s -check` doit sortir 0 (sortie identique a `expected/`). Le script verifie aussi les codes de retour 0/1/2.

| Scenario | Specification | Mode | Couvre |
| --- | --- | --- | --- |
| `s2-multi` | Swagger 2.0 | `MultipleClientsFromFirstTagAndOperationId` | `ClientName` du fichier de configuration, dossier de sortie avec antislash final |
| `s2-single` | Swagger 2.0 | `SingleClientFromOperationId` | `-n` et `-m` en ligne de commande |
| `s3-multi` | OpenAPI 3.0 | `MultipleClientsFromFirstTagAndOperationId` | `requestBodies`, parametres de chemin, `nullable` |
| `s3-single` | OpenAPI 3.0 | `SingleClientFromOperationId` | interface `IService` (nom different du 2.0) |
| `s3-options` | OpenAPI 3.0 | `MultipleClientsFromFirstTagAndOperationId` | nommage, tables `Mapping`, `Exclude*`, `ForceInt64`, `AddXmlDoc` |
| `s31-shapes` | OpenAPI 3.1 | `MultipleClientsFromFirstTagAndOperationId` | tuple `prefixItems` (union des champs), dictionnaires (`additionalProperties` : valeurs simples, objets, listes), `type` en liste, `anyOf` avec branche nulle |
| `xdata` | OpenAPI 3.0 | `MultipleClientsFromXDataOperationId` | `XDataService: true` |

## Utilisation

```shell
powershell -NoProfile -ExecutionPolicy Bypass -File Tests\Ref\Compare-Generator.ps1
```

Code de sortie : `0` si tout est identique, `1` au moindre ecart (fichier different, manquant ou en trop, ou echec du generateur).
`-Exe <chemin>` choisit l'executable, `-Keep` conserve la sortie temporaire.

## Regenerer les references

Seulement apres avoir decide qu'un changement de sortie est voulu, avec un executable sain :

```shell
powershell -NoProfile -ExecutionPolicy Bypass -File Tests\Ref\Compare-Generator.ps1 -Update
```

Les references actuelles ont ete produites par l'executable compile depuis le commit `835997a`.

## Pieges

* `.gitattributes` desactive la conversion des fins de ligne : ne pas l'enlever.
* Un interface sans entree dans `InterfaceGuids` recoit un GUID aleatoire et le test echoue : ajouter le nom final de l'interface a la configuration du scenario.
* Les noms d'interface ne sont pas les memes pour tous les modes (`IDemoStore2Service` en 2.0 mono-client, `IService` en 3.0 mono-client).
