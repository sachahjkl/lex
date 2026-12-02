# lex: rules for agents

Lex is a typed, lazy expression and declaration language with one parser, one bytecode evaluator, a canonical formatter, and a static linter. Read [src/md/README.md](src/md/README.md) before any change.

## Build and test

Run every automation step from the root of the repository inside `nix develop`:

- `odin run tools/lextool -collection:lex=src -- check`: checks the format of `changelog.d/` fragments and `ROADMAP.md`.
- `odin run tools/lextool -collection:lex=src -- build`: builds the standalone `build/lex` CLI binary.
- `odin run tools/lextool -collection:lex=src -- test`: runs all unit tests across `src/`.
- `odin run tools/lextool -collection:lex=src -- docs_verify`: evaluates every verified Lex example in `site/` and `site/SKILL.md` against the real evaluator.
- `odin run tools/lextool -collection:lex=src -- site`: builds `build/site/` and checks links, anchors, `SKILL.md`, and live examples.
- `odin run tools/lextool -collection:lex=src -- ci`: runs `check`, package typechecks, `build`, `test`, `site`, and `docs_verify`.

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

- Keep every package in `src/` free of ambient I/O and external runtime dependencies.
- Write comments and commit messages in English. Comments explain why, not what.
- Write all automation in `tools/lextool`. Do not add shell, batch, Python, or Node scripts.
- Commit under `sachahjkl <sacha@sacha.house>` with no attribution trailer and no session link.
