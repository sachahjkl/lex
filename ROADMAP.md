# Roadmap

Planned work for Lex, its standalone CLI, its freestanding packages, and its documentation site.

## Now

- **Standalone Lex extraction and site**: package the parser, lazy bytecode evaluator, formatter, linter, metadata validator, pin reader, CLI, and `lex.modus.systems` documentation in one standalone repository ([src/md/README.md](src/md/README.md)).

## Next

- **Release automation in `lextool`**: assemble `changelog.d/` fragments into `CHANGELOG.md`, bump the version constant, and tag releases from one `lextool release` command.
- **Interactive `lex repl` mode**: run interactive console-mode expressions with persistent session variables and tab completion from the standalone CLI.
- **Lexicon metadata search command**: expose `lex search` over described lexicon outputs with deterministic relevance ranking ([src/md/features/metadata.md](src/md/features/metadata.md)).

## Later

- **Language Server Protocol (`lex lsp`)**: provide diagnostics, formatting, hover types, and go-to-definition for `.lex` files using the freestanding parser and linter.
- **Editor tree-sitter grammar**: publish a grammar derived from the canonical Lex grammar for external editors.
- **Self-hosted Lex evaluator in Formula**: translate the freestanding evaluator core once Formula compiles full library packages.
