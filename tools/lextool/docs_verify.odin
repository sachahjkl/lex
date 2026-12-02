// Evaluates every verified Lex code block in site/**/*.html and site/SKILL.md
// directly against the real Lex evaluator and canonical formatter.
package lextool

import "core:fmt"
import "core:os"
import "core:strings"
import "lex:driver"

docs_verify :: proc() -> bool {
	html_files := make([dynamic]string)
	site_collect_html_files(SITE_SOURCE, SITE_SOURCE, &html_files) or_return

	verified := 0
	ok := true

	for rel in html_files {
		full := fmt.tprintf("%s/%s", SITE_SOURCE, rel)
		raw, err := os.read_entire_file(full, context.allocator)
		if err != nil {
			fmt.eprintfln("lextool: docs_verify: cannot read %s: %v", full, err)
			return false
		}
		count, page_ok := verify_html_examples(full, string(raw))
		verified += count
		if !page_ok {
			ok = false
		}
	}

	skill_path := fmt.tprintf("%s/SKILL.md", SITE_SOURCE)
	skill_raw, skill_err := os.read_entire_file(skill_path, context.allocator)
	if skill_err != nil {
		fmt.eprintfln("lextool: docs_verify: cannot read %s: %v", skill_path, skill_err)
		return false
	}
	skill_count, skill_ok := verify_skill_examples(skill_path, string(skill_raw))
	verified += skill_count
	if !skill_ok {
		ok = false
	}

	if verified == 0 {
		fmt.eprintln("lextool: docs_verify: no evaluated examples found")
		return false
	}
	if ok {
		fmt.printfln("lextool: docs_verify: verified %d Lex examples against the real evaluator", verified)
	}
	return ok
}

@(private = "file")
extract_attr :: proc(tag_attrs, attr_name: string) -> (val: string, found: bool) {
	needle := fmt.tprintf("%s=\"", attr_name)
	pos := strings.index(tag_attrs, needle)
	if pos < 0 {
		return "", false
	}
	s := pos + len(needle)
	e := strings.index_byte(tag_attrs[s:], '"')
	if e < 0 {
		return "", false
	}
	return html_unescape(tag_attrs[s:s + e]), true
}

@(private = "file")
verify_html_examples :: proc(path, html: string) -> (verified: int, ok: bool) {
	ok = true
	at := 0
	for at < len(html) {
		rel := strings.index(html[at:], `<pre class="lex"`)
		if rel < 0 {
			break
		}
		pre_start := at + rel
		gt := strings.index_byte(html[pre_start:], '>')
		if gt < 0 {
			break
		}
		attrs := html[pre_start:pre_start + gt]
		code_open := strings.index(html[pre_start + gt:], "<code>")
		if code_open < 0 {
			at = pre_start + gt + 1
			continue
		}
		code_start := pre_start + gt + code_open + len("<code>")
		code_end_rel := strings.index(html[code_start:], "</code></pre>")
		if code_end_rel < 0 {
			break
		}
		code := html_unescape(html[code_start:code_start + code_end_rel])
		at = code_start + code_end_rel + len("</code></pre>")

		if check_fmt, has_fmt := extract_attr(attrs, "data-check-fmt"); has_fmt && check_fmt == "true" {
			formatted, fmt_err := driver.format_source_string(code, context.temp_allocator)
			if fmt_err != .None {
				fmt.eprintfln("lextool: docs_verify: %s: format error (%v) on:\n%s", path, fmt_err, code)
				ok = false
			} else if strings.trim_right(formatted, "\n") != strings.trim_right(code, "\n") {
				fmt.eprintfln("lextool: docs_verify: %s: example is not canonically formatted:\n--- got ---\n%s\n--- expected ---\n%s", path, code, formatted)
				ok = false
			}
		}

		if expected, has_exp := extract_attr(attrs, "data-expect"); has_exp {
			got, problem := driver.eval_source_to_text(path, code, ".", .Lex, "", context.temp_allocator)
			if problem != "" {
				fmt.eprintfln("lextool: docs_verify: %s: evaluation failed: %s\nsource:\n%s", path, problem, code)
				ok = false
			} else if got != expected {
				fmt.eprintfln("lextool: docs_verify: %s: output mismatch\n  expected: %s\n  actual:   %s\n  source:   %s", path, expected, got, code)
				ok = false
			}
			verified += 1
		}

		if expected_json, has_json := extract_attr(attrs, "data-expect-json"); has_json {
			got, problem := driver.eval_source_to_text(path, code, ".", .Json, "", context.temp_allocator)
			if problem != "" {
				fmt.eprintfln("lextool: docs_verify: %s: JSON evaluation failed: %s\nsource:\n%s", path, problem, code)
				ok = false
			} else if got != expected_json {
				fmt.eprintfln("lextool: docs_verify: %s: JSON output mismatch\n  expected: %s\n  actual:   %s", path, expected_json, got)
				ok = false
			}
			verified += 1
		}
	}
	return verified, ok
}

@(private = "file")
verify_skill_examples :: proc(path, md: string) -> (verified: int, ok: bool) {
	ok = true
	lines := strings.split_lines(md)
	i := 0
	for i < len(lines) {
		line := strings.trim_space(lines[i])
		is_lex := strings.has_prefix(line, "<!-- lex-expect:") && strings.has_suffix(line, "-->")
		is_json := strings.has_prefix(line, "<!-- lex-expect-json:") && strings.has_suffix(line, "-->")
		if !is_lex && !is_json {
			i += 1
			continue
		}
		prefix_len := is_json ? len("<!-- lex-expect-json:") : len("<!-- lex-expect:")
		expected := strings.trim_space(line[prefix_len:len(line) - len("-->")])
		i += 1
		if i >= len(lines) || strings.trim_space(lines[i]) != "```lex" {
			fmt.eprintfln("lextool: docs_verify: %s:%d: expected ```lex fence after marker", path, i + 1)
			ok = false
			continue
		}
		i += 1
		code_b := strings.builder_make(context.temp_allocator)
		for i < len(lines) && strings.trim_space(lines[i]) != "```" {
			if strings.builder_len(code_b) > 0 {
				strings.write_byte(&code_b, '\n')
			}
			strings.write_string(&code_b, lines[i])
			i += 1
		}
		code := strings.to_string(code_b)
		form := is_json ? driver.Value_Form.Json : driver.Value_Form.Lex
		got, problem := driver.eval_source_to_text(path, code, ".", form, "", context.temp_allocator)
		if problem != "" {
			fmt.eprintfln("lextool: docs_verify: %s: SKILL.md example failed: %s\nsource:\n%s", path, problem, code)
			ok = false
		} else if got != expected {
			fmt.eprintfln("lextool: docs_verify: %s: SKILL.md mismatch\n  expected: %s\n  actual:   %s", path, expected, got)
			ok = false
		}
		verified += 1
		i += 1
	}
	return verified, ok
}
