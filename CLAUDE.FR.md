# CLAUDE.md : openapi-delphi-generator

Générateur de code Delphi à partir de spécifications OpenAPI (`https://github.com/gnatali/openapi-delphi-generator`). [À préciser : versions Delphi ciblées, versions OpenAPI supportées et périmètre exact de génération.]

## 1. Règle de taille (permanente)

* **Ce fichier ne dépasse jamais 150 lignes.** Il contient uniquement des directives courtes et l'index des modules : aucun détail, tutoriel ou documentation volumineuse.
* Si un ajout risque de dépasser cette limite : **stop**, crée un module dans `.claude/rules/` et ajoute uniquement ici une ligne d'index pointant vers celui-ci.
* Cette règle ne change qu'à la demande explicite de Guillaume.

## 2. Langue et Git (permanentes)

* **Les commentaires de code, la documentation technique, les messages de commit, ce fichier et `.claude/rules/` sont rédigés en français.** [À adapter si le dépôt suit une autre convention de langue.]
* La documentation utilisateur (`README.md`, `[docs/*.en.md]`) est rédigée en `[Langue de référence]`, et **traduite en `[Langue secondaire]`** (`[README.fr.md]`, `[docs/*.fr.md]`). Toute modification sur l'une est reportée sur l'autre dans le même commit. [À supprimer si le dépôt est monolingue.]
* Les conversations avec Guillaume se font en français.

## 3. Modules `.claude/rules/` (chargés par Claude Code)

* Les instructions détaillées vont dans un module `.claude/rules/`, à raison d'un sujet par fichier.
* Claude Code charge ces modules lui-même :
  * un module **sans** en-tête `paths:` est chargé à chaque session ;
  * un module **avec** en-tête `paths:` (motifs glob) est chargé uniquement lorsqu'un fichier correspondant est lu ou modifié. Tout nouveau module spécialisé doit en avoir un.
* Ne pas utiliser d'imports `@path` ici : ils chargent le fichier dès le démarrage. L'index ci-dessous utilise de simples liens Markdown.

## 4. Index des modules

* [Architecture et génération](.claude/rules/architecture.md) — [À compléter : structure du projet, parsing OpenAPI, templates/émetteurs Delphi et code généré.]
* [Compilation et tests](.claude/rules/build-and-tests.md) — [À compléter : commandes de build, suites de tests et jeux de spécifications OpenAPI de référence.]
