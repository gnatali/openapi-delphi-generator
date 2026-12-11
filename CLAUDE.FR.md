# CLAUDE.md : openapi-delphi-generator

Générateur de code Delphi à partir de spécifications OpenAPI (`https://github.com/gnatali/openapi-delphi-generator`). Cible Delphi 11 ou plus récent (outil console Win32, RTL uniquement, aucune dépendance tierce). Lit des documents Swagger 2.0 et OpenAPI 3.0 (3.1 partiellement, avec avertissement) depuis un fichier ou une URL et génère un client REST Delphi : classes DTO, convertisseurs JSON et interfaces/classes de service, ainsi qu'une variante XData. Le code généré s'appuie sur les unités de `Dist/`.

## 1. Règle de taille (permanente)

* **Ce fichier ne dépasse jamais 150 lignes.** Il contient uniquement des directives courtes et l'index des modules : aucun détail, tutoriel ou documentation volumineuse.
* Si un ajout risque de dépasser cette limite : **stop**, crée un module dans `.claude/rules/` et ajoute uniquement ici une ligne d'index pointant vers celui-ci.
* Cette règle ne change qu'à la demande explicite de Guillaume.

## 2. Langue et Git (permanentes)

* **Les commentaires de code, la documentation technique, les messages de commit, ce fichier et `.claude/rules/` sont rédigés en français.** (`CLAUDE.FR.md` est le miroir français de `CLAUDE.md` : les maintenir synchronisés dans le même commit.)
* La documentation utilisateur (`README.md`) est rédigée en anglais ; le dépôt est monolingue, aucune traduction à maintenir.
* Les conversations avec Guillaume se font en français.
* Ne jamais committer les sorties de build (`Win32/`, `*.exe`, `*.dcu`) ; les fichiers `CLAUDE` sont suivis.

## 3. Modules `.claude/rules/` (chargés par Claude Code)

* Les instructions détaillées vont dans un module `.claude/rules/`, à raison d'un sujet par fichier.
* Claude Code charge ces modules lui-même :
  * un module **sans** en-tête `paths:` est chargé à chaque session ;
  * un module **avec** en-tête `paths:` (motifs glob) est chargé uniquement lorsqu'un fichier correspondant est lu ou modifié. Tout nouveau module spécialisé doit en avoir un.
* Ne pas utiliser d'imports `@path` ici : ils chargent le fichier dès le démarrage. L'index ci-dessous utilise de simples liens Markdown.

## 4. Index des modules

* [Architecture et génération](.claude/rules/architecture.md) — organisation du dépôt, chaîne de traitement (moteur, lecture, analyse, modèle de code, écriture), mode paramétrage et interface VCL, sortie générée et règles d'analyse à conserver.
* [Compilation et tests](.claude/rules/build-and-tests.md) — commandes msbuild (générateur, interface, groupe de projets), tests du moteur et DUnit, et procédure de comparaison des sorties pour détecter les régressions du générateur.

## 5. Directives clés (projet)

* Ne jamais réintroduire de dépendance tierce dans `Source/` (VSoft.CommandLineParser et TMS BIZ ont été retirés) : RTL uniquement.
* Le format du source généré est figé (voir le module architecture) : après toute modification de `Source/`, régénérer des specs de référence et comparer les sorties avant de conclure.
* Aucune entrée/sortie console (`WriteLn`/`ReadLn`) hors de `OpenApiGen.Main`, `OpenApiGen.CommandLine` et `TConsoleLogger`, aucune écriture de fichier hors de `OpenApiGen.Main`, `OpenApiGen.Project` et `OpenApiGen.SettingsEditor` (fichier de paramétrage seulement) : le moteur (`OpenApiGen.Engine`) rend fichiers et messages en mémoire.
* Toute nouvelle unité va dans le `.dpr` **et** le `.dproj` ; compiler avec `msbuild`, pas avec `dcc32` seul.
* `Gui/` ne contient que l'interface VCL (un `.dfm` minimal pour la fiche principale et pour la fenêtre des fragments de réponse seulement, contrôles construits en code, pas de logique) : sa logique est dans `OpenApiGui.Session`, `OpenApiGui.Fragments` et `OpenApiGen.SettingsEditor` (sans VCL), couvertes par `Tests/Engine`. L'interface ne modifie que les clés qu'elle présente et réécrit le reste du paramétrage sans y toucher ; les fichiers de fragment sont écrits par `OpenApiGen.Project`.