# Parser and lazy bytecode evaluator

## Purpose

Evaluate both small interactive lines and large declarative `.lex` graphs deterministically in bounded caller-supplied memory.

## Constraints

- Zero ambient heap allocation or ambient I/O inside `src/parser` and `src/evaluator`.
- Compact 16-byte structure-of-arrays `Ast_Node` records and interned symbols (`src/parser`).
- Flat 32-bit register bytecode compiler, sorted `Record_Shape` descriptors, O(1) tail-call reuse, and explicit thunk states (`Unforced -> Computing -> Forced`).
- Explicit resource bounds: step budget (`EVALUATION_BUDGET_STEPS`), frame depth (`EVALUATION_DEPTH_LIMIT`), deep-merge depth (`MERGE_DEEP_DEPTH_LIMIT`), and stack byte bound.

## Chosen form

- **Cycle detection:** re-entering a `Computing` thunk stops immediately with `Cycle_Detected` across `let` bindings, record fields, and `import(...)` graphs.
- **Canonical output:** declaration evaluation serializes forced values with record fields sorted by UTF-8 byte order into `src/output` buffers checked by `output_validate`.
- **Query cache:** incremental memoization keyed by tree hash and override identity prevents redundant re-evaluation.

## Refused forms

- Recursive tree-walking evaluation: risks unbounded native stack growth and lacks uniform step accounting.
- Implicit host filesystem access: `import("path.lex")` and `declaration(blake3:...)` read only through the caller-supplied `Declaration_Loader`.
