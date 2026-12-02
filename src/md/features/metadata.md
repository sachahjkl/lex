# Lexicon metadata, SPDX validation, and canonical pins

## Purpose

Keep lexicon descriptions, license expressions, source provenance, and dependency pins machine-checked in one place without duplicating facts.

## Constraints

- `described(value, meta)` is transparent to value consumers and stripped before recipe or tree hashing so prose edits trigger zero rebuilds.
- SPDX expressions validate against the pinned SPDX License List and Exceptions in `src/metadata/spdx_list.odin` without network access.
- `pins.lex` is read only through the Lex evaluator and validated by `src/pins` into one canonical field-sorted form.

## Chosen form

- **Metadata (`src/metadata`):** validates `about` sentences (one sentence, trailing full stop, at most 160 bytes), SPDX license expressions (including `LicenseRef-<name>`), relative Markdown/PNG paths, square PNG marks, `https:`/`mailto:` addresses, closed `Subject` sets, ASCII lowercase keywords, `Source_Provenance`, and OSV vulnerability statements.
- **Pins (`src/pins`):** reads canonical evaluator output of `pins.lex`, checks required `address`, `commit`, and `tree` fields plus optional `branch`, `version`, `signature`, `nix_archive_hash`, and nested `inputs`, and formats canonical sorted `pins.lex` text.

## Refused forms

- Parallel `pins.json` lock files: JSON projections are computed on demand from the canonical evaluator output.
- Free-form metadata maps: every consumer-read field is a named, checked field.
