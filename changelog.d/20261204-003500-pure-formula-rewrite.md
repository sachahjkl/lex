type: Changed

**Pure Formula rewrite of Lex and lextool**: rewrote all freestanding Lex packages (`src/`), the standalone `lex` CLI, the full unit test suite (`tests/`), and the `tools/lextool` automation and site builder into pure Formula with zero Odin or libc dependencies, emitting static Linux x86-64 ELF64 and native Windows x86-64 PE32+ binaries directly from Formula.
