# Standalone CLI, JSON projection, and documentation site

## Purpose

Provide a standalone `lex` binary for evaluating, formatting, linting, and checking `.lex` files, plus a verified static documentation site at `lex.modus.systems`.

## Constraints

- Zero Modus kernel internals in the CLI or site builder.
- Semantic `Output_Style` emits ANSI color only on interactive terminals (unless overridden by `--color=always|never` or `NO_COLOR`).
- Every evaluated Lex example in `site/` and `site/SKILL.md` is verified by `tools/lextool -- docs_verify` against the real evaluator.

## Chosen form

- **CLI (`src/cli`):** exposes `lex eval <file> [field_path] [--json]`, `lex eval -e <expr> [--json]`, `lex fmt [--check] <file>...`, `lex lint <file>...`, `lex check <file>...`, `lex repl`, `lex search <file> [query] [--json]`, `lex lpf --lpf-fd <fd> --lpf-size <bytes>`, `lex version`, and `lex --help`.
- **LPF provider (`src/cli/lpf.fm`):** serves live `.lex` diagnostics, semantic tokens, hover previews with doc comments, document symbols, completion (in-scope bindings, builtins, and record fields), and go-to-definition over `std:devenv/lpf/wire` and `std:devenv/lpf/transport`.
- **Release automation (`tools/lextool/commands/release.fm`):** validates `ROADMAP.md` and `changelog.d/`, assembles fragments into `CHANGELOG.md` via `std:devenv/project`, bumps version constants, and removes consumed fragments.
- **JSON projection:** maps records, lists, strings, booleans, and exact IEEE-754 safe integers (`±(2^53 - 1)`) to native JSON and tags out-of-range integers, unit integers, hashes, members, flag sets, recipes, stores, plans, lexicons, and `described` wrappers with unambiguous `$`-prefixed object keys.
- **Site (`tools/lextool/commands/site.fm` & `site/`):** uses the real Lex tokenizer for syntax highlighting, builds a 3-column documentation layout with search and `site/SKILL.md`, writes `CNAME` (`lex.modus.systems`), `sitemap.xml` and `robots.txt` (the sitemap lists the canonical address of each page that the site writes, so a new page cannot be left out of it), and verifies every internal link, `#anchor`, `SKILL.md` URL, and evaluated code block.

## Refused forms

- Static unverified code samples on the website: stale examples mislead both human readers and AI agents.
- Shell or Python build scripts: all build, check, test, verification, and site tasks run through `tools/lextool`.
