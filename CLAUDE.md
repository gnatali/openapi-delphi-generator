# CLAUDE.md: openapi-delphi-generator

Delphi code generator from OpenAPI specifications (`https://github.com/gnatali/openapi-delphi-generator`). [To be specified: target Delphi versions, supported OpenAPI versions, and generation scope.]

## 1. Size rule (permanent)

* **This file never exceeds 150 lines.** It only holds short directives and the module index: no details, tutorials or large documentation.
* If an addition might exceed the limit: **stop**, create a module in `.claude/rules/` and only put here an index line pointing to it.
* This rule only changes at Guillaume's explicit request.

## 2. Language and Git (permanent)

* **Code comments, technical documentation, commit messages, this file and `.claude/rules/` are written in French.** [Adjust if the repository follows a different language convention.]
* User documentation (`README.md`, `[docs/*.en.md]`) is written in `[Reference Language]`, and **translated into `[Secondary Language]`** (`[README.fr.md]`, `[docs/*.fr.md]`). Any change to one is carried over to the other in the same commit. [Remove if the repository is monolingual.]
* Conversations with Guillaume are in French.

## 3. `.claude/rules/` modules (loaded by Claude Code)

* Detailed instructions go into a `.claude/rules/` module, one topic per file.
* Claude Code loads these modules itself:
  * a module **without** a `paths:` header is loaded in every session;
  * a module **with** a `paths:` header (glob patterns) is only loaded when a matching file is read or edited. Every new specialised module has one.
* Do not use `@path` imports here: they load the file at startup. The index below uses plain Markdown links.

## 4. Module index

* [Architecture and generation](.claude/rules/architecture.md) — [To complete: repository layout, OpenAPI parsing, Delphi emitters/templates, and generated output.]
* [Build and tests](.claude/rules/build-and-tests.md) — [To complete: build commands, test suites, and sample OpenAPI specs.]