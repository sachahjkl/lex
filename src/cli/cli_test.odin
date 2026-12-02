package lex_cli

import "core:testing"
import "lex:driver"

@(test)
eval_lex_and_json_projection :: proc(t: ^testing.T) {
	src := `let
  base = { host = "cache.modus.systems", memory = 64 MiB, timeout = 250 ms },
  cfg  = base with { memory = base.memory + 512 KiB }
in
  cfg`

	lex_out, lex_err := driver.eval_source_to_text("test.lex", src, ".", .Lex, "", context.temp_allocator)
	testing.expect_value(t, lex_err, "")
	testing.expect_value(t, lex_out, `{ host = "cache.modus.systems", memory = 66048 KiB, timeout = 250 ms }`)

	json_out, json_err := driver.eval_source_to_text("test.lex", src, ".", .Json, "", context.temp_allocator)
	testing.expect_value(t, json_err, "")
	testing.expect_value(t, json_out, `{"host":"cache.modus.systems","memory":{"$integer":"66048","$unit":"KiB"},"timeout":{"$integer":"250","$unit":"ms"}}`)
}

@(test)
eval_field_path_stays_lazy :: proc(t: ^testing.T) {
	src := `{ ok = 42, boom = 1 / 0 }`
	out, err := driver.eval_source_to_text("lazy.lex", src, ".", .Lex, "ok", context.temp_allocator)
	testing.expect_value(t, err, "")
	testing.expect_value(t, out, "42")
}

@(test)
eval_json_large_integer_tagging :: proc(t: ^testing.T) {
	safe_out, safe_err := driver.eval_source_to_text("safe.lex", "9007199254740991", ".", .Json, "", context.temp_allocator)
	testing.expect_value(t, safe_err, "")
	testing.expect_value(t, safe_out, "9007199254740991")

	big_out, big_err := driver.eval_source_to_text("big.lex", "9007199254740992", ".", .Json, "", context.temp_allocator)
	testing.expect_value(t, big_err, "")
	testing.expect_value(t, big_out, `{"$integer":"9007199254740992"}`)
}

@(test)
format_is_idempotent :: proc(t: ^testing.T) {
	src := "let x=1+2 in {a=x,b=64MiB}"
	once, err1 := driver.format_source_string(src, context.temp_allocator)
	testing.expect_value(t, err1, .None)
	twice, err2 := driver.format_source_string(once, context.temp_allocator)
	testing.expect_value(t, err2, .None)
	testing.expect_value(t, once, twice)
}

@(test)
output_style_modes :: proc(t: ^testing.T) {
	plain := style_resolve(.Never, true)
	testing.expect(t, !plain.ansi)
	testing.expect_value(t, style_error(plain, "fail"), "fail")

	colored := style_resolve(.Always, false)
	testing.expect(t, colored.ansi)
	testing.expect_value(t, style_error(colored, "fail"), "\x1b[1;31mfail\x1b[0m")
}
