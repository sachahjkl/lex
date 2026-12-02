// Semantic CLI output styling: plain text by default when piped or under
// NO_COLOR, and ANSI styling on interactive terminals or --color=always.
package lex_cli

import "core:fmt"
import "core:os"
import "core:strings"

Color_Mode :: enum u8 {
	Auto,
	Always,
	Never,
}

Output_Style :: struct {
	ansi: bool,
}

style_resolve :: proc(mode: Color_Mode, stream_is_tty: bool) -> Output_Style {
	switch mode {
	case .Always:
		return {ansi = true}
	case .Never:
		return {ansi = false}
	case .Auto:
		if val, found := os.lookup_env("NO_COLOR", context.temp_allocator); found && len(val) > 0 {
			return {ansi = false}
		}
		if term, found := os.lookup_env("TERM", context.temp_allocator); found && term == "dumb" {
			return {ansi = false}
		}
		return {ansi = stream_is_tty}
	}
	return {ansi = false}
}

style_for_stdout :: proc(mode: Color_Mode) -> Output_Style {
	return style_resolve(mode, os.is_tty(os.stdout))
}

style_for_stderr :: proc(mode: Color_Mode) -> Output_Style {
	return style_resolve(mode, os.is_tty(os.stderr))
}

style_wrap :: proc(style: Output_Style, code, text: string, allocator := context.temp_allocator) -> string {
	if !style.ansi || len(text) == 0 {
		return text
	}
	return fmt.aprintf("\x1b[%sm%s\x1b[0m", code, text, allocator = allocator)
}

style_heading :: proc(style: Output_Style, text: string) -> string {
	return style_wrap(style, "1", text)
}

style_error :: proc(style: Output_Style, text: string) -> string {
	return style_wrap(style, "1;31", text)
}

style_warning :: proc(style: Output_Style, text: string) -> string {
	return style_wrap(style, "1;33", text)
}

style_ok :: proc(style: Output_Style, text: string) -> string {
	return style_wrap(style, "1;32", text)
}

style_accent :: proc(style: Output_Style, text: string) -> string {
	return style_wrap(style, "36", text)
}

style_dim :: proc(style: Output_Style, text: string) -> string {
	return style_wrap(style, "2", text)
}

parse_color_flag :: proc(arg: string) -> (mode: Color_Mode, matched: bool, valid: bool) {
	if arg == "--color" {
		return .Always, true, true
	}
	if !strings.has_prefix(arg, "--color=") {
		return .Auto, false, true
	}
	val := arg[len("--color="):]
	switch val {
	case "auto":
		return .Auto, true, true
	case "always":
		return .Always, true, true
	case "never":
		return .Never, true, true
	case:
		return .Auto, true, false
	}
}
