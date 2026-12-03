// Project automation tool for Lex: check, build, test, docs_verify, site, and ci.
// Run from the repository root: odin run tools/lextool -collection:lex=src -- <command>.
package lextool

import "core:fmt"
import "core:os"
import "core:slice"

USAGE :: "usage: lextool check | build | test | docs_verify | site | package | ci"

ALL_PACKAGES :: [?]string{
	"src/blake3",
	"src/text",
	"src/hash_table",
	"src/units",
	"src/schema",
	"src/tree",
	"src/output",
	"src/language",
	"src/parser",
	"src/metadata",
	"src/pins",
	"src/evaluator",
	"src/tools",
	"src/driver",
}

TEST_PACKAGES :: [?]string{
	"src/parser",
	"src/metadata",
	"src/pins",
	"src/evaluator",
	"src/tools",
	"src/cli",
}

entries_sorted :: proc(folder: string) -> (entries: []os.File_Info, ok: bool) {
	error: os.Error
	entries, error = os.read_all_directory_by_path(folder, context.allocator)
	if error != nil {
		fmt.eprintfln("lextool: cannot read folder %s: %v", folder, error)
		return nil, false
	}
	slice.sort_by(entries, proc(a, b: os.File_Info) -> bool {return a.name < b.name})
	return entries, true
}

run_cmd :: proc(args: []string) -> bool {
	desc := os.Process_Desc{
		command = args,
		stdout  = os.stdout,
		stderr  = os.stderr,
	}
	p, err := os.process_start(desc)
	if err != nil {
		fmt.eprintfln("lextool: cannot start %v: %v", args, err)
		return false
	}
	state, wait_err := os.process_wait(p)
	if wait_err != nil {
		fmt.eprintfln("lextool: process wait failed for %v: %v", args, wait_err)
		return false
	}
	if !state.exited || state.exit_code != 0 {
		fmt.eprintfln("lextool: command failed (exit %d): %v", state.exit_code, args)
		return false
	}
	return true
}

build_cli :: proc() -> bool {
	if err := os.make_directory_all("build"); err != nil && err != .Exist {
		fmt.eprintfln("lextool: cannot create build/: %v", err)
		return false
	}
	out_path := ODIN_OS == .Windows ? "build/lex.exe" : "build/lex"
	fmt.printfln("lextool: building %s", out_path)
	return run_cmd({"odin", "build", "src/cli", "-collection:lex=src", fmt.tprintf("-out:%s", out_path)})
}

run_tests :: proc() -> bool {
	for pkg in TEST_PACKAGES {
		fmt.printfln("lextool: testing %s", pkg)
		if !run_cmd({"odin", "test", pkg, "-collection:lex=src"}) {
			return false
		}
	}
	return true
}

run_ci :: proc() -> bool {
	fmt.println("lextool: checking changelog.d/ and ROADMAP.md")
	check() or_return

	for pkg in ALL_PACKAGES {
		fmt.printfln("lextool: checking %s", pkg)
		run_cmd({"odin", "check", pkg, "-collection:lex=src", "-no-entry-point"}) or_return
	}
	fmt.println("lextool: checking src/cli")
	run_cmd({"odin", "check", "src/cli", "-collection:lex=src"}) or_return

	build_cli() or_return
	run_tests() or_return
	docs_verify() or_return
	site() or_return
	fmt.println("lextool: ci passed")
	return true
}

main :: proc() {
	if len(os.args) != 2 {
		fmt.eprintln(USAGE)
		os.exit(2)
	}
	ok: bool
	switch os.args[1] {
	case "check":
		ok = check()
	case "build":
		ok = build_cli()
	case "test":
		ok = run_tests()
	case "docs_verify":
		ok = docs_verify()
	case "site":
		ok = site()
	case "package":
		ok = package_release()
	case "ci":
		ok = run_ci()
	case:
		fmt.eprintln(USAGE)
		os.exit(2)
	}
	if !ok {
		os.exit(1)
	}
}
