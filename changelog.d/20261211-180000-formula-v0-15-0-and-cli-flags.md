type: Changed

**Formula v0.15.0 compatibility and CLI invocation order.** Update the pinned Formula compiler to `72d06774` (`v0.15.0`), place Formula subcommands before scoped flags across `flake.nix`, `tools/lextool`, workflows, and documentation, switch `lex lpf` flags to `--descriptor` and `--size` to match `std:devenv/lpf/transport`, adapt `build.fm` and `tools/lextool` to the updated `std:binary/pe` and `std:devenv/project` APIs, and migrate `tests/` to `@(test)` procedures.
