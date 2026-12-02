---
paths:
  - "Source/*.dproj"
  - "Source/*.dpr"
  - "Tests/**"
  - "Samples/**"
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

## Tests DUnit (`Tests/OpenApiDelphiGenTests`)

* Ils exécutent le client PetStore déjà généré contre l'API publique `petstore.swagger.io` : connexion Internet requise.
* Sans define, le runner est graphique. Pour la console :

```shell
msbuild Tests\OpenApiDelphiGenTests.dproj /t:Build /p:Config=Debug /p:Platform=Win32 /p:DCC_Define=CONSOLE_TESTRUNNER
Tests\Win32\Debug\OpenApiDelphiGenTests.exe
```

* Ces tests ne couvrent pas le générateur lui-même (voir ci-dessous).

## Vérifier une modification du générateur (non-régression)

Il n'y a pas de test automatique du générateur : on compare les sorties.

1. Avant de modifier : générer des clients de référence avec le dernier exécutable sain.
2. Après : régénérer avec les mêmes arguments dans un autre dossier et comparer octet à octet.
3. Neutraliser seulement les GUID d'interface aléatoires (ou fournir `InterfaceGuids` dans un fichier `-c`).
4. Couvrir au minimum : une spec OpenAPI 3.0 et une Swagger 2.0, les trois modes `-m`, `XDataService: true` et un fichier de configuration de nommage.

Jeux de référence : `Samples/PetStoreImport.bat` et `Samples/*ImportConfig.json` (clients de `Tests/PetStore*`).

## Pièges

* Dans PowerShell sous cette machine, `NoDefaultCurrentDirectoryInExePath=1` : appeler les `.bat` avec `.\`.
* Un dossier de sortie donné avec antislash final entre guillemets (`-o:"out\"`) doit continuer à fonctionner.
* Ne pas committer `Win32/`, `*.exe`, `*.dcu`, `*.res` générés.
