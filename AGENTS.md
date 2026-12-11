# lex: rules for agents

Lex is a typed, lazy expression and declaration language with one parser, one bytecode evaluator, a canonical formatter, and a static linter. It is implemented in pure Formula with zero external runtime dependencies. Read [src/md/README.md](src/md/README.md) before any change.

## Build and test

Run every automation step from the root of the repository inside `nix develop`:

- Build the project tool once: `formula build tools/lextool/build.fm --collection lex=src --out build`
- `./build/lextool check`: checks the format of `changelog.d/` fragments and `ROADMAP.md`.
- `./build/lextool build [--release] [--windows]`: builds the standalone `build/lex` (or `build/lex.exe`) CLI binary.
- `./build/lextool test`: runs all unit tests in `tests/` in both debug and `--release` modes via `formula test`.
- `./build/lextool docs_verify`: evaluates every verified Lex example in `site/` and `site/SKILL.md` against the real evaluator.
- `./build/lextool site`: builds `build/site/` and checks links, anchors, `SKILL.md`, and live examples.
- `./build/lextool ci`: runs `check`, package checks, `build --release`, `test`, `docs_verify`, and `site`.

## Intent

This project follows <https://srcmd.org>. The intent of each component lives in `src/md/`. Read [src/md/README.md](src/md/README.md) first.

- Change the intent file before you change the design. Update code and tests in the same commit.
- Keep `## File Index` in `src/md/README.md` complete for every file in `src/md/`.
- Put temporary work-in-progress plans in `tmp/`, which git ignores.

## Changelog

- `CHANGELOG.md` follows [Keep a Changelog 1.1.0](https://keepachangelog.com/en/1.1.0/) and semantic versioning.
- Do not edit `CHANGELOG.md` by hand. Write each user-visible change as one fragment in `changelog.d/` in the same commit.
- Follow the fragment format in [changelog.d/README.md](changelog.d/README.md).
- Omit a fragment when a change has no user-visible effect.

## Roadmap

- `ROADMAP.md` holds all planned work for this repository.
- Use plain Markdown with `# Roadmap`, then `## Now`, `## Next`, and `## Later` in order, plus optional `## Maybe`. Give no dates.
- Start each entry with a bold summary and one or two sentences on user value. Link its intent file in `src/md/` when one exists.
- Remove a completed entry in the same commit as its changelog fragment.

## Key prompts

Apply these before writing code:

- "Exercise abstract thinking when considering this task."
- "Reduce this problem to its irreducible constraints and rebuild it from zero."
- "What would a principal architect immediately rewrite before even starting this?"
- "Design the single test that breaks this design on day one."
- "What higher-level abstraction would make this entire problem disappear?"
- "Find all of the implicit state machines in my app."

## Rules

- Keep every package in `src/` (except `src/driver` and `src/cli`) free of ambient I/O and external runtime dependencies.
- Write comments and commit messages in English. Comments explain why, not what.
- Write all automation in `tools/lextool`. Do not add shell, batch, Python, or Node scripts.
- Commit under `sachahjkl <sacha@sacha.house>` with no attribution trailer and no session link.
