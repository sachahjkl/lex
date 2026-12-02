# changelog.d

This folder holds one fragment for each user-visible change that no release holds yet. `CHANGELOG.md` holds published releases.

## The format

Name each fragment `changelog.d/<yyyymmdd-hhmmss>-<subject>.md`. Use lowercase ASCII letters `a-z`, digits `0-9`, and `-` in `<subject>`, with at most 48 bytes.

```
type: Added

**Short summary**: what changed for the user in one or two sentences.
```

- Line 1 is `type: <type>`. Valid types are `Added`, `Changed`, `Deprecated`, `Removed`, `Fixed`, and `Security`.
- Line 2 is empty.
- The entry is one paragraph with no empty line, no heading, and no list.
- Start the entry with a bold summary. Describe the user-visible effect.

## Verification

Run `odin run tools/lextool -collection:lex=src -- check` to validate every fragment and `ROADMAP.md`.
