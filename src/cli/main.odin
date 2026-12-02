// Standalone `lex` CLI: eval, fmt, lint, check, version, and --help.
package lex_cli

import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "lex:driver"
import lex_parser "lex:parser"
import lex_tools "lex:tools"

LEX_VERSION :: "0.1.0"
CLI_LINT_DIAGNOSTIC_CAPACITY :: 256
CLI_MESSAGE_BUFFER_BYTES :: 256

EXIT_OK :: 0
EXIT_FAILURE :: 1
EXIT_USAGE :: 2

main :: proc() {
	os.exit(run_cli(os.args[1:]))
}

run_cli :: proc(args: []string) -> int {
	color_mode := Color_Mode.Auto
	rest := make([dynamic]string, context.temp_allocator)
	for arg in args {
		if cm, matched, valid := parse_color_flag(arg); matched {
			if !valid {
				fmt.eprintfln("lex: invalid color mode %q (expected auto, always, or never)", arg)
				return EXIT_USAGE
			}
			color_mode = cm
			continue
		}
		append(&rest, arg)
	}

	out_style := style_for_stdout(color_mode)
	err_style := style_for_stderr(color_mode)

	if len(rest) == 0 {
		print_help(out_style)
		return EXIT_OK
	}

	cmd := rest[0]
	switch cmd {
	case "-h", "--help", "help":
		print_help(out_style)
		return EXIT_OK
	case "-v", "--version", "version":
		fmt.printfln("lex %s", LEX_VERSION)
		return EXIT_OK
	case "eval":
		return cmd_eval(rest[1:], err_style)
	case "fmt":
		return cmd_fmt(rest[1:], err_style)
	case "lint":
		return cmd_lint(rest[1:], err_style)
	case "check":
		return cmd_check(rest[1:], out_style, err_style)
	case:
		fmt.eprintfln("%s: unknown command %q", style_error(err_style, "lex"), cmd)
		fmt.eprintln("Run `lex --help` to see available commands.")
		return EXIT_USAGE
	}
}

print_help :: proc(style: Output_Style) {
	fmt.printfln("%s — typed, lazy expression and declaration language", style_heading(style, "lex"))
	fmt.println("")
	fmt.println(style_heading(style, "Usage:"))
	fmt.printfln("  %s eval <file> [field_path] [--json]", style_accent(style, "lex"))
	fmt.printfln("  %s eval -e <expr> [field_path] [--json]", style_accent(style, "lex"))
	fmt.printfln("  %s fmt [--check] <file>...", style_accent(style, "lex"))
	fmt.printfln("  %s lint <file>...", style_accent(style, "lex"))
	fmt.printfln("  %s check <file>...", style_accent(style, "lex"))
	fmt.printfln("  %s version", style_accent(style, "lex"))
	fmt.println("")
	fmt.println(style_heading(style, "Commands:"))
	fmt.println("  eval       Evaluate a .lex file or inline expression in pure declaration mode")
	fmt.println("  fmt        Format .lex files canonically in place (or verify with --check)")
	fmt.println("  lint       Run static token and syntax diagnostics without executing effects")
	fmt.println("  check      Verify formatting, static lint, and pure evaluation for each file")
	fmt.println("  version    Print the lex version")
	fmt.println("")
	fmt.println(style_heading(style, "Global options:"))
	fmt.println("  --color=auto|always|never    Control ANSI terminal styling (respects NO_COLOR)")
	fmt.println("  -h, --help                   Show this help message")
	fmt.println("  -v, --version                Print version information")
}

cmd_eval :: proc(args: []string, err_style: Output_Style) -> int {
	form := driver.Value_Form.Lex
	inline_expr := ""
	has_inline := false
	path := ""
	field_path := ""

	i := 0
	for i < len(args) {
		arg := args[i]
		if arg == "--json" {
			form = .Json
		} else if arg == "-e" || arg == "--expr" {
			if i + 1 >= len(args) {
				fmt.eprintfln("%s: %s requires an expression argument", style_error(err_style, "lex eval"), arg)
				return EXIT_USAGE
			}
			i += 1
			inline_expr = args[i]
			has_inline = true
		} else if strings.has_prefix(arg, "-") {
			fmt.eprintfln("%s: unknown option %q", style_error(err_style, "lex eval"), arg)
			return EXIT_USAGE
		} else if !has_inline && path == "" {
			path = arg
		} else if field_path == "" {
			field_path = arg
		} else {
			fmt.eprintfln("%s: expected at most one input and one field path", style_error(err_style, "lex eval"))
			return EXIT_USAGE
		}
		i += 1
	}

	if has_inline {
		text, problem := driver.eval_source_to_text("<expr>", inline_expr, ".", form, field_path, context.temp_allocator)
		if problem != "" {
			fmt.eprintfln("%s: %s", style_error(err_style, "error"), problem)
			return EXIT_FAILURE
		}
		fmt.println(text)
		return EXIT_OK
	}

	if path == "" {
		fmt.eprintfln("%s: missing input file or -e <expr>", style_error(err_style, "lex eval"))
		return EXIT_USAGE
	}

	raw, read_err := os.read_entire_file(path, context.temp_allocator)
	if read_err != nil {
		fmt.eprintfln("%s: cannot read %s: %v", style_error(err_style, "error"), path, read_err)
		return EXIT_FAILURE
	}
	text, problem := driver.eval_source_to_text(path, string(raw), filepath.dir(path), form, field_path, context.temp_allocator)
	if problem != "" {
		fmt.eprintfln("%s: %s", style_error(err_style, "error"), problem)
		return EXIT_FAILURE
	}
	fmt.println(text)
	return EXIT_OK
}

cmd_fmt :: proc(args: []string, err_style: Output_Style) -> int {
	check_only := false
	files := make([dynamic]string, context.temp_allocator)
	for arg in args {
		if arg == "--check" {
			check_only = true
		} else if strings.has_prefix(arg, "-") {
			fmt.eprintfln("%s: unknown option %q", style_error(err_style, "lex fmt"), arg)
			return EXIT_USAGE
		} else {
			append(&files, arg)
		}
	}
	if len(files) == 0 {
		fmt.eprintfln("%s: expected at least one file", style_error(err_style, "lex fmt"))
		return EXIT_USAGE
	}
	failed := false
	for path in files {
		if !format_one_file(path, check_only, err_style) {
			failed = true
		}
	}
	return failed ? EXIT_FAILURE : EXIT_OK
}

format_one_file :: proc(path: string, check_only: bool, err_style: Output_Style) -> bool {
	raw, read_err := os.read_entire_file(path, context.temp_allocator)
	if read_err != nil {
		fmt.eprintfln("%s: cannot read %s: %v", style_error(err_style, "error"), path, read_err)
		return false
	}
	source := string(raw)
	formatted, fmt_err := driver.format_source_string(source, context.temp_allocator)
	if fmt_err != .None {
		fmt.eprintfln("%s: %s: %s", style_error(err_style, "error"), path, lex_tools.format_error_name(fmt_err))
		return false
	}
	if check_only {
		if formatted != source {
			fmt.eprintfln("%s: %s: not canonically formatted", style_error(err_style, "error"), path)
			return false
		}
		return true
	}
	if formatted != source {
		if write_err := os.write_entire_file(path, transmute([]u8)formatted); write_err != nil {
			fmt.eprintfln("%s: cannot write %s: %v", style_error(err_style, "error"), path, write_err)
			return false
		}
	}
	return true
}

cmd_lint :: proc(args: []string, err_style: Output_Style) -> int {
	files := make([dynamic]string, context.temp_allocator)
	for arg in args {
		if strings.has_prefix(arg, "-") {
			fmt.eprintfln("%s: unknown option %q", style_error(err_style, "lex lint"), arg)
			return EXIT_USAGE
		}
		append(&files, arg)
	}
	if len(files) == 0 {
		fmt.eprintfln("%s: expected at least one file", style_error(err_style, "lex lint"))
		return EXIT_USAGE
	}
	failed := false
	for path in files {
		if !lint_one_file(path, err_style) {
			failed = true
		}
	}
	return failed ? EXIT_FAILURE : EXIT_OK
}

lint_one_file :: proc(path: string, err_style: Output_Style) -> bool {
	raw, read_err := os.read_entire_file(path, context.temp_allocator)
	if read_err != nil {
		fmt.eprintfln("%s: cannot read %s: %v", style_error(err_style, "error"), path, read_err)
		return false
	}
	source := string(raw)
	node_cap := max(len(source) + 64, lex_tools.LINT_INLINE_NODE_CAPACITY)
	int_cap := max(len(source) / 4 + 32, lex_tools.LINT_INLINE_INT_CONST_CAPACITY)
	nodes := make([]lex_parser.Ast_Node, node_cap, context.temp_allocator)
	extra := make([]lex_parser.Node_Index, node_cap, context.temp_allocator)
	scratch := make([]lex_parser.Node_Index, node_cap, context.temp_allocator)
	ints := make([]i64, int_cap, context.temp_allocator)

	storage := lex_parser.Tree_Storage{
		nodes            = nodes,
		extra_children   = extra,
		scratch_children = scratch,
		int_consts       = ints,
	}
	diags: [CLI_LINT_DIAGNOSTIC_CAPACITY]lex_tools.Lint_Diagnostic
	count, truncated := lex_tools.lex_lint_with_storage(source, storage, diags[:])

	msg_buf: [CLI_MESSAGE_BUFFER_BYTES]u8
	for i in 0 ..< count {
		d := diags[i]
		msg := lex_tools.lint_diagnostic_message(d, msg_buf[:])
		sev_text := lex_tools.lint_severity_name(d.severity)
		sev_styled := d.severity == .Error ? style_error(err_style, sev_text) : style_warning(err_style, sev_text)
		fmt.eprintfln(
			"%s:%d:%d: %s: %s: %s",
			path,
			d.place.line,
			d.place.column,
			sev_styled,
			lex_tools.lint_kind_name(d.kind),
			msg,
		)
	}
	if truncated {
		fmt.eprintfln("%s: %s: additional diagnostics omitted", style_warning(err_style, "warning"), path)
	}
	return count == 0
}

cmd_check :: proc(args: []string, out_style, err_style: Output_Style) -> int {
	files := make([dynamic]string, context.temp_allocator)
	for arg in args {
		if strings.has_prefix(arg, "-") {
			fmt.eprintfln("%s: unknown option %q", style_error(err_style, "lex check"), arg)
			return EXIT_USAGE
		}
		append(&files, arg)
	}
	if len(files) == 0 {
		fmt.eprintfln("%s: expected at least one file", style_error(err_style, "lex check"))
		return EXIT_USAGE
	}
	failed := false
	for path in files {
		fmt_ok := format_one_file(path, true, err_style)
		lint_ok := lint_one_file(path, err_style)
		raw, read_err := os.read_entire_file(path, context.temp_allocator)
		eval_ok := false
		if read_err == nil {
			_, problem := driver.evaluate_source(path, string(raw), filepath.dir(path), "", context.temp_allocator)
			if problem != "" {
				fmt.eprintfln("%s: %s", style_error(err_style, "error"), problem)
			} else {
				eval_ok = true
			}
		}
		if fmt_ok && lint_ok && eval_ok {
			fmt.printfln("%s %s", style_ok(out_style, "ok"), path)
		} else {
			failed = true
		}
	}
	return failed ? EXIT_FAILURE : EXIT_OK
}
