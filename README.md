<p align="center"><img src="docs/wordmark.svg" width="300" alt="Lex"></p>

A typed, lazy expression and declaration language.

```lex
let
  base = { host = "cache.modus.systems", memory = 64 MiB, timeout = 250 ms },
  cfg  = base with { memory = base.memory + 512 KiB }
in
  [cfg.host, "${cfg.memory}", "${cfg.timeout}"] |> join_text(" · ")
```

```
$ lex eval example.lex
"cache.modus.systems · 66048 KiB · 250 ms"
```

- One grammar, one parser, and one bytecode VM for eager console lines and pure lazy `.lex` declarations.
- Exact checked 64-bit integers with physical size and duration units (`bytes`, `KiB`, `MiB`, `pages`, `blocks`, `ns`, `us`, `ms`, `s`).
- Strict override-only `with`, record destructuring, pattern `match`, safe `??` fallback, `|>` pipelines, and `described` metadata.
- Canonical source formatter (`lex fmt`), static linter (`lex lint`), and deterministic JSON projection (`lex eval --json`).

## Download

- Linux x86-64: [lex-linux-x64.tar.gz](https://github.com/sachahjkl/lex/releases/latest/download/lex-linux-x64.tar.gz)
- Windows x86-64: [lex-windows-x64.zip](https://github.com/sachahjkl/lex/releases/latest/download/lex-windows-x64.zip)
- Nix: `nix run github:sachahjkl/lex`

## Build from source

```
nix develop
formula build tools/lextool/build.fm --collection lex=src --out build
./build/lextool build --release
./build/lextool test
```

## Documentation

- Website: <https://lex.modus.systems>
- Agent skill: <https://lex.modus.systems/SKILL.md>
- Design intent: [src/md/README.md](src/md/README.md)
- Roadmap: [ROADMAP.md](ROADMAP.md)
