# CLAUDE.md: openapi-delphi-generator

Delphi code generator from OpenAPI specifications (`https://github.com/gnatali/openapi-delphi-generator`). Targets Delphi 11 or later (Win32 console tool, RTL only, no third-party dependency). Reads Swagger 2.0 and OpenAPI 3.0 documents (3.1 partially, with a warning) from a file or a URL and generates a Delphi REST client: DTO classes, JSON converters and service interfaces/classes, plus an XData flavour. The generated code relies on the units in `Dist/`.

## 1. Size rule (permanent)

* **This file never exceeds 150 lines.** It only holds short directives and the module index: no details, tutorials or large documentation.
* If an addition might exceed the limit: **stop**, create a module in `.claude/rules/` and only put here an index line pointing to it.
* This rule only changes at Guillaume's explicit request.

## 2. Language and Git (permanent)

* **Code comments, technical documentation, commit messages, this file and `.claude/rules/` are written in French.** (`CLAUDE.FR.md` is the French mirror of this file; keep both in sync in the same commit.)
* User documentation (`README.md`) is written in English; the repository is monolingual, there is no translation to maintain.
* Conversations with Guillaume are in French.
* Never commit build output (`Win32/`, `*.exe`, `*.dcu`); `CLAUDE.md` files are tracked.

## 3. `.claude/rules/` modules (loaded by Claude Code)

* Detailed instructions go into a `.claude/rules/` module, one topic per file.
* Claude Code loads these modules itself:
  * a module **without** a `paths:` header is loaded in every session;
  * a module **with** a `paths:` header (glob patterns) is only loaded when a matching file is read or edited. Every new specialised module has one.
* Do not use `@path` imports here: they load the file at startup. The index below uses plain Markdown links.

## 4. Module index

* [Architecture and generation](.claude/rules/architecture.md) — repository layout, processing pipeline (engine, parsing, analysis, code model, writer), settings mode and the VCL interface, generated output and parsing rules to preserve.
* [Build and tests](.claude/rules/build-and-tests.md) — msbuild commands (generator, interface, group project), engine and DUnit tests, and the output-comparison procedure used to check the generator for regressions.

## 5. Key directives (project)

* Never reintroduce a third-party dependency in `Source/` (VSoft.CommandLineParser and TMS BIZ were removed): RTL only.
* The generated source format is frozen (see the architecture module): after any change in `Source/`, regenerate reference specs and compare the output before concluding.
* No console I/O (`WriteLn`/`ReadLn`) outside `OpenApiGen.Main`, `OpenApiGen.CommandLine` and `TConsoleLogger`; no file writing outside `OpenApiGen.Main`, `OpenApiGen.Project` and `OpenApiGen.SettingsEditor` (settings file only): the engine (`OpenApiGen.Engine`) returns files and messages in memory.
* A new unit goes into both the `.dpr` and the `.dproj`; build with `msbuild`, not `dcc32` alone.
* `Gui/` only holds the VCL interface (a minimal `.dfm` for the main window and for the response fragment window only, controls built in code, no logic): its logic is in `OpenApiGui.Session`, `OpenApiGui.Fragments` and `OpenApiGen.SettingsEditor` (no VCL), covered by `Tests/Engine`. The interface only edits the keys it shows and rewrites the rest of the settings file untouched; fragment files are written through `OpenApiGen.Project`.