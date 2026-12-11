---
paths:
  - "Source/*.dproj"
  - "Source/*.dpr"
  - "Tests/**"
  - "Samples/**"
  - "Gui/*.dpr"
  - "Gui/*.dproj"
  - "*.groupproj"
---

# Compilation et tests

## Compilation du générateur

Delphi 11 (compilateur 35.0) ou plus récent, aucune bibliothèque tierce. Depuis une invite de commandes :

```shell
call "C:\Program Files (x86)\Embarcadero\Studio\22.0\bin\rsvars.bat"
msbuild Source\OpenApiDelphiGen.dproj /t:Build /p:Config=Release /p:Platform=Win32
```

* Sortie : `Source\Win32\Release\OpenApiDelphiGen.exe` (dossiers `Win32/` ignorés par git).
* Utiliser `msbuild` et non `dcc32` seul : les ressources (`version.rc`, `.res`) sont produites par le projet.
* Toute nouvelle unité doit être ajoutée au `.dpr` **et** au `.dproj` (`DCCReference`).
* La configuration `Debug` active `ReportMemoryLeaksOnShutdown` : y lancer quelques générations pour détecter les fuites.

## Interface VCL et groupe de projets

```shell
msbuild Gui\OpenApiDelphiGenGui.dproj /t:Build /p:Config=Release /p:Platform=Win32
msbuild OpenApiDelphiGen.groupproj /t:Build /p:Config=Release /p:Platform=Win32
```

* Sortie : `Gui\OpenApiDelphiGenGui.exe` (le `.dproj` réenregistré par l'IDE écrit l'exécutable à côté du projet, ignoré par git). Le `.groupproj` construit le générateur, l'interface, `Tests/Engine` et le projet DUnit.
* Toute nouvelle unité de l'interface va dans `Gui\OpenApiDelphiGenGui.dpr` **et** `.dproj` ; une unité de `Source/` utilisée par l'interface s'ajoute aussi aux `.dpr` de `Tests/Engine` si les tests s'en servent.
* En `Debug` l'interface active `ReportMemoryLeaksOnShutdown`. Vérification sans clavier : lancer l'exe avec un paramétrage en argument, lire le titre de la fenêtre et fermer avec `CloseMainWindow` (un processus qui reste vivant = fuite signalée).
* Images de contrôle (Debug) : `/shot:<png> [/page:N] [/row:N] [/do:…]` (fiche principale), `/newshot:<swagger> /shot:<png>` (assistant), `/fragshot:<png> [/node:<chemin>]` (éditeur de fragments sur la première cible du paramétrage passé en argument ; le travailler sur une **copie** du paramétrage et de ses fragments). Dans cet environnement, seule `GetFormImage` donne une image (copie d'écran noire, `PrintWindow` blanche).

## Tests DUnit (`Tests/OpenApiDelphiGenTests`)

* Ils exécutent le client PetStore déjà généré contre l'API publique `petstore.swagger.io` : connexion Internet requise.
* Sans define, le runner est graphique. Pour la console :

```shell
msbuild Tests\OpenApiDelphiGenTests.dproj /t:Build /p:Config=Debug /p:Platform=Win32 /p:DCC_Define=CONSOLE_TESTRUNNER
Tests\Win32\Debug\OpenApiDelphiGenTests.exe
```

* Ces tests ne couvrent pas le générateur lui-même (voir ci-dessous).

## Tests du moteur (`Tests/Engine`)

Projet console sans framework (compile les unités de `Source/`), à lancer depuis la racine du dépôt : deux appels successifs identiques, sortie identique aux références `Tests/Ref`, lecteur injecté, erreurs converties en messages, avertissement 3.1 relayé au logger injecté. `SettingsTests.pas` couvre le mode paramétrage : clés d'endpoint, sélection et élagage (Swagger 2.0 et 3.0), erreurs du paramétrage avec codes et chemins, mode strict (endpoint ou schéma illisible, collisions, GUID), noms d'unités à points, génération et `-check` sur un dossier temporaire. `EditorTests.pas` couvre l'éditeur de paramétrage (aller-retour des six `settings.json` de `Tests/Ref`, sous-objets inconnus conservés, édition de `endpoints` seulement, version plus récente refusée, texte lisible) et `SessionTests.pas` la logique de l'interface (cocher, absents, endpoint partagé entre cibles, enregistrer, générer puis vérifier) et `SectionTests.pas` les formulaires par section de D35 (chaque champ de `OpenApiGui.Sections` : exemple écrit, relu, accepté par le chargeur strict, effacé sans reste ; services dynamiques de `checkError` ; textes mal formés refusés ; swagger et nom de cible ; clés inconnues conservées) et `OutputTests.pas` les options de sortie du jalon M5 (défauts, `noForwardDecls` sur un document à cycles, BOM, `uses`, GUID du client, clés `output`/`uses` du paramétrage) et `ResponseTests.pas` l'adaptation des réponses du jalon M6a (replace, enrich, schemaReplacements, collisions, replace d'une réponse sans corps et vers un schéma du document, `$ref` comparé par nom, erreurs, clés du paramétrage, projet avec fichier de fragment et `-check`, remplacement d'un type partagé) et `NameTests.pas` les noms imposés du jalon M6b (tables `names`, noms par endpoint, `E-MAPPING-INUTILE`, collisions, clés du paramétrage, projet) et `BootstrapTests.pas` l'amorçage du jalon M6c (proposition, ambiguïté, clé exacte avant clé logique, application sur un projet temporaire, idempotence, génération avec le résultat) et `ShapeTests.pas` les formes du jalon M7 (tuple en union, dictionnaires simples, à valeurs objets et listes, clés entières `keyTypes`, noms par `names.schema`, branches nulles 3.1, erreurs, clé `keyTypes` du paramétrage, puis `externalTypes` de M9 : alias ou classe de liste absent, convertisseurs conservés, `E-MAPPING-INUTILE`, clé du paramétrage) et `ClientTests.pas` la configuration du client et `CheckError` du jalon M8 (classe de configuration sans URL, constructeur, `IsValide` dans l'interface et la classe, table par service, statuts ordonnés, service inexistant, noms de `classes`, clés `clientConfig`/`checkError`/`classes` du paramétrage, projet et `-check`) et `SplitTests.pas` le découpage d'URL du jalon M8c (liste, dictionnaire, seuil par défaut, collision de noms locaux, huit erreurs `E-DECOUPAGE-TYPE`, clés `urlSplit`/`maxUrlLength`, projet et `-check`) et `CompleteTests.pas` la commande « compléter » du jalon M11 (propositions sans écriture, application, idempotence, sortie générée inchangée, valeurs existantes conservées, service des modes à tags, cible `"all"` ou inconnue et endpoint disparu refusés) et `WizardTests.pas` l'assistant « Nouveau » de l'interface (aperçu sans écriture, création puis ouverture, état conservé si la création échoue, liste des fichiers récents) et `InitTests.pas` la commande `-init` (nom du client déduit du titre, mode selon les tags, endpoints importables listés un par un, GUID de chaque interface, chemin du swagger relatif, `DocumentUrl`, refus d'écraser, erreurs, reconnaissance d'un swagger par `IsOpenApiDocument` ; `Compare-Settings.ps1` vérifie en plus les codes de la ligne de commande) et `ListTests.pas` la liste de l'interface (tags, paramètres et schémas du swagger, coche groupée, noms Delphi par défaut ou écrits, complétion, propositions, marqueurs d'onglet, localisation des messages) et `GridTests.pas` la conversion texte/grille (`OpenApiGui.Grids`) et `FragmentTests.pas` l'éditeur des fragments de réponse (`OpenApiGui.Fragments` : aller-retour octet pour octet, enveloppe identique à l'amorçage, erreurs de lecture, nœuds et chemins, chaque opération d'édition, import depuis le swagger et contrôle des références ; projet temporaire dont le fragment est écrit par l'éditeur en `replace` et `enrich`, génération puis `-check` = 0, puis écart après une modification ; liens de la session : fichiers d'une cible, ajout sans doublon, usage, renommage reporté dans `response.schema`) et `TestProjectTests.pas` le mini projet de test du jalon M10 (inactif par défaut, cinq fichiers dont la table d'appels seule régénérée, fiche chargée depuis son `.dfm`, clés de la table, URL de base, arguments du constructeur et marqueurs `$baseUrl`/`$apiKey`, squelettes JSON, nom de fichier de données, erreurs, clés `testProject` du paramétrage, projet : `-check` ignore les gabarits modifiés ou absents, la régénération ne les écrase pas et restaure la table). Un mini projet généré se compile par `msbuild <Nom>.dproj /p:Config=Debug` (le dossier `Dist` doit figurer dans `testProject.searchPath`) ; vérifié sur PetStore 3 et sur une cible à `clientConfig` : tous les appels exécutés avec `Config.OnExecuteRequest` simulé, puis aller-retour JSON, sans fuite. `Tests/Runtime/Run-SplitRuntime.ps1` génère un client neutre découpé, le compile avec `Dist/` (`dcc32`) et l'exécute avec des requêtes simulées (lots, fusion, statut ignoré, absence de fuite) : à lancer après toute modification du découpage, le générateur Release étant compilé. Pour vérifier qu'une sortie compile : écrire un `.dpr` qui cite les unités générées et lancer `dcc32 -U<Dist> -I<Dist>` dans le dossier de sortie (le client XData exige les bibliothèques XData, le reste compile avec `Dist/` seul). En `Debug` il active `ReportMemoryLeaksOnShutdown` (contrôle des fuites).

```shell
msbuild Tests\Engine\EngineTests.dproj /t:Build /p:Config=Debug /p:Platform=Win32
Tests\Engine\EngineTests.exe
```

* L'exécutable des tests est écrit à côté du `.dproj` (réglage de l'IDE), pas dans `Win32\Debug` : un ancien `Win32\Debug\EngineTests.exe` peut subsister et ne contient pas les derniers tests.

Code de sortie 0 si tout passe.

## Vérifier une modification du générateur (non-régression)

Le filet de sécurité est `Tests/Ref/` (voir son `README.md`) : six scénarios sur des spécifications neutres locales (Swagger 2.0, OpenAPI 3.0, style XData), GUID d'interface fixés par des fichiers `-c`, références sous `Tests/Ref/<scénario>/expected/`.

```shell
powershell -NoProfile -ExecutionPolicy Bypass -File Tests\Ref\Compare-Generator.ps1
```

* Code de sortie 0 si tous les octets sont identiques, 1 au moindre écart. À lancer avant de conclure toute modification de `Source/`.
* `Tests/Ref/Compare-Settings.ps1` vérifie le mode `-s` : chaque scénario a un `<scénario>/settings.json` (sortie = `expected/`) qui doit donner `-s -check` = 0, donc la même sortie que le mode historique ; il vérifie aussi les codes de retour 0/1/2 de la ligne de commande. Les deux scripts doivent sortir 0.
* `-Update` régénère les références : seulement avec un exécutable sain et un changement de sortie décidé.
* Un nouveau cas de sortie (option, mode, spécification) devient un scénario de `Tests/Ref/scenarios.json`, avec ses `InterfaceGuids`.
* Les références ont été produites par l'exécutable du commit `835997a`.

Pour les spécifications réelles (hors dépôt), comparer en plus avec le dernier exécutable sain, en neutralisant seulement les GUID d'interface aléatoires. Jeux d'exemple : `Samples/PetStoreImport.bat` et `Samples/*ImportConfig.json` (clients de `Tests/PetStore*`).

## Pièges

* Dans PowerShell sous cette machine, `NoDefaultCurrentDirectoryInExePath=1` : appeler les `.bat` avec `.\`.
* Un dossier de sortie donné avec antislash final entre guillemets (`-o:"out\"`) doit continuer à fonctionner.
* Ne pas committer `Win32/`, `*.exe`, `*.dcu`, `*.res` générés.
