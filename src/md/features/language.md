# Lex language design

## Purpose

Lex serves both interactive command lines and pure declarative files with one grammar, one value model, and one set of error rules.

## Constraints

- One parser and one evaluator execute both modes.
- Every value carries an explicit kind; integers never coerce to booleans, and arithmetic refuses signed 64-bit overflow.
- Physical size (`bytes`, `KiB`, `MiB`, `pages`, `blocks`) and duration (`ns`, `us`, `ms`, `s`) units convert only within exact families to the finer unit.
- `base with override` refuses unknown fields without forcing values so typos fail before evaluation expands.
- `|>` pipelines and `_` placeholders parse directly into the syntax tree so diagnostics keep exact source positions.

## Evaluation modes

- **Console mode:** evaluates one line eagerly left to right, permits top-level assignment (`name = expr`), and permits host commands with effects.
- **Declaration mode:** evaluates multi-line `.lex` files lazily as a thunk graph, refuses top-level assignment, and refuses every effect with `Effect_Refused`.

## Refused forms

- Implicit self-binding (`rec { ... }`) and `fix`: late binding is restricted to lexicon `inputs` references.
- Null or `nil` values: optional field lookups use right-associative `a.b ?? fallback`, which only catches absent record fields.
- Block comments: only `//` line comments exist so scanning stays line-local and unambiguous.
