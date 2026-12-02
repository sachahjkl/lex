# Canonical formatter and static linter

## Purpose

Remove layout drift across content-addressed `.lex` files and report structural mistakes before evaluation runs.

## Constraints

- Freestanding, caller-buffered `"contextless"` implementation in `src/tools/`.
- Strict idempotence: `lex_format(lex_format(x)) == lex_format(x)`.
- Preserves every comment, string escape, `${...}` interpolation, `blake3:` hash, and unit suffix.
- Preserves source field order inside records so author grouping and attached comments remain intact.

## Chosen form

- **Formatter (`format.odin`):** shares `src/language.token_next` with the parser, indents nested blocks by 2 spaces, coalesces multi-byte operators (`<=`, `>=`, `!=`), and switches blocks to multi-line when they hold comments, existing newlines, or exceed 100 bytes.
- **Linter (`lint.odin`):** runs a streaming token pass (malformed tokens, empty inputs, empty pipe targets, redundant parentheses) followed by an AST pass (duplicate record fields, parse errors, unused `let` bindings, shadowed bindings, empty records and lists).

## Refused forms

- Sorting record keys in source formatting: canonical key sorting belongs in the evaluator output and `pins.lex` writer, not in human-authored source.
- Separate hand-rolled lexer tables: sharing `src/language` prevents token boundary drift.
