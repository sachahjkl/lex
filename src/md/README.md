# Lex design intent

This folder records the architecture, constraints, and refused alternatives of Lex following [srcmd](https://srcmd.org). User documentation lives on [lex.modus.systems](https://lex.modus.systems) and in `site/`.

## Overview

Lex is a typed, lazy expression and declaration language designed for two closed evaluation modes:

1. **Console mode** evaluates single interactive lines eagerly from left to right and permits host-provided commands with effects.
2. **Declaration mode** evaluates multi-line `.lex` files lazily as a thunk graph, refuses every effect at the border, and serializes results into canonical sorted bytes.

All core packages in `src/` are `"contextless"` or caller-buffered with explicit memory bounds so the same code runs inside embedded hosts, OS sandboxes, and the standalone `lex` CLI.

## Subtleties

- **No silent coercions or wrapping:** integers are signed 64-bit with overflow checks, units convert only within exact families, and booleans never coerce from integers.
- **Strict overrides:** `base with override` refuses unknown fields before forcing field values; use `extend(base, extra)` to add fields.
- **Descriptions change no hash:** `described(value, meta)` attaches metadata without altering canonical recipe or tree hashes.
- **Single source of truth for examples:** `tools/lextool -- docs_verify` evaluates documented examples directly with the real evaluator so prose never drifts from runtime behavior.

## File Index

- [features/language.md](features/language.md): Grammar, value kinds, physical units, operators, and evaluation modes.
- [features/evaluator.md](features/evaluator.md): Compact AST, 32-bit register bytecode compiler, lazy thunk VM, and explicit bounds.
- [features/tools.md](features/tools.md): Canonical source formatter and two-pass static linter.
- [features/metadata.md](features/metadata.md): Lexicon metadata fields, `described(...)`, SPDX validation, and canonical `pins.lex`.
- [features/cli_and_site.md](features/cli_and_site.md): Standalone `lex` CLI, semantic `Output_Style`, JSON projection, and `lex.modus.systems` verification.
