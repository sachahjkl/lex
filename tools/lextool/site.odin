// Static site builder for lex.modus.systems: real Lex lexer-backed syntax
// highlighting, 3-column documentation layout, non-shifting mobile menu,
// search index, CNAME output, internal link/anchor verification, SKILL.md
// verification, and live evaluator verification.
package lextool

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "lex:language"

SITE_SOURCE :: "site"
SITE_OUTPUT :: "build/site"
SITE_DOMAIN :: "lex.modus.systems"
SITE_CANONICAL_BASE :: "https://lex.modus.systems"
GITHUB_REPO :: "https://github.com/sachahjkl/lex"

@(rodata)
SITE_SHARED := [?]string{"docs/logo.svg", "docs/favicon.svg", "docs/wordmark.svg"}

Page_Heading :: struct {
	level: int,
	id:    string,
	title: string,
}

Site_Crumb :: struct {
	title: string,
	path:  string,
}

Site_Neighbour :: struct {
	title: string,
	path:  string,
}

Site_Page_Spec :: struct {
	path:        string,
	title:       string,
	short_title: string,
	description: string,
	section:     string,
	is_doc:      bool,
	body:        string,
	outline:     string,
	crumbs:      []Site_Crumb,
	prev:        Site_Neighbour,
	next:        Site_Neighbour,
}

Site_Nav_Section :: struct {
	title:    string,
	path:     string,
	headings: []Page_Heading,
}

Site_Search_Entry :: struct {
	label:     string,
	name:      string,
	section:   string,
	kind:      string,
	signature: string,
	doc:       string,
	path:      string,
}

Source_Page :: struct {
	title:       string,
	description: string,
	body:        string,
	headings:    []Page_Heading,
}

site :: proc() -> bool {
	if os.exists(SITE_OUTPUT) {
		if err := os.remove_all(SITE_OUTPUT); err != nil {
			fmt.eprintfln("lextool: cannot clean %s: %v", SITE_OUTPUT, err)
			return false
		}
	}

	// 1. Copy static assets and shared logo/wordmark SVGs, plus CNAME.
	site_copy_assets(SITE_SOURCE, SITE_OUTPUT) or_return
	for p in SITE_SHARED {
		site_copy_raw(p, fmt.tprintf("%s/%s", SITE_OUTPUT, filepath.base(p))) or_return
	}
	if err := os.write_entire_file(fmt.tprintf("%s/CNAME", SITE_OUTPUT), transmute([]u8)string(SITE_DOMAIN + "\n")); err != nil {
		fmt.eprintfln("lextool: cannot write CNAME: %v", err)
		return false
	}

	// 2. Read and syntax-highlight all pages.
	home_src := site_read_source_page("site/index.html", false) or_return
	lang_src := site_read_source_page("site/language/index.html", true) or_return
	std_src := site_read_source_page("site/stdlib/index.html", true) or_return
	decl_src := site_read_source_page("site/declarations/index.html", true) or_return
	tools_src := site_read_source_page("site/tools/index.html", true) or_return
	cli_src := site_read_source_page("site/cli/index.html", true) or_return
	sources_src := site_read_source_page("site/sources.html", true) or_return

	nav_sections := [?]Site_Nav_Section{
		{"Language Reference", "language/index.html", lang_src.headings},
		{"Standard Library & Units", "stdlib/index.html", std_src.headings},
		{"Declarations & Metadata", "declarations/index.html", decl_src.headings},
		{"Formatting & Linting", "tools/index.html", tools_src.headings},
		{"CLI & Embedding", "cli/index.html", cli_src.headings},
		{"Sources & Credits", "sources.html", sources_src.headings},
	}

	pages := [?]Site_Page_Spec{
		{
			path        = "index.html",
			title       = home_src.title,
			short_title = "Home",
			description = home_src.description,
			section     = "home",
			is_doc      = false,
			body        = home_src.body,
		},
		{
			path        = "language/index.html",
			title       = lang_src.title,
			short_title = "Language Reference",
			description = lang_src.description,
			section     = "language",
			is_doc      = true,
			body        = lang_src.body,
			outline     = site_render_outline_headings(lang_src.headings),
			crumbs      = {{title = "Lex", path = "index.html"}},
			next        = {title = "Standard Library & Units", path = "stdlib/index.html"},
		},
		{
			path        = "stdlib/index.html",
			title       = std_src.title,
			short_title = "Standard Library & Units",
			description = std_src.description,
			section     = "stdlib",
			is_doc      = true,
			body        = std_src.body,
			outline     = site_render_outline_headings(std_src.headings),
			crumbs      = {{title = "Lex", path = "index.html"}},
			prev        = {title = "Language Reference", path = "language/index.html"},
			next        = {title = "Declarations & Metadata", path = "declarations/index.html"},
		},
		{
			path        = "declarations/index.html",
			title       = decl_src.title,
			short_title = "Declarations & Metadata",
			description = decl_src.description,
			section     = "declarations",
			is_doc      = true,
			body        = decl_src.body,
			outline     = site_render_outline_headings(decl_src.headings),
			crumbs      = {{title = "Lex", path = "index.html"}},
			prev        = {title = "Standard Library & Units", path = "stdlib/index.html"},
			next        = {title = "Formatting & Linting", path = "tools/index.html"},
		},
		{
			path        = "tools/index.html",
			title       = tools_src.title,
			short_title = "Formatting & Linting",
			description = tools_src.description,
			section     = "tools",
			is_doc      = true,
			body        = tools_src.body,
			outline     = site_render_outline_headings(tools_src.headings),
			crumbs      = {{title = "Lex", path = "index.html"}},
			prev        = {title = "Declarations & Metadata", path = "declarations/index.html"},
			next        = {title = "CLI & Embedding", path = "cli/index.html"},
		},
		{
			path        = "cli/index.html",
			title       = cli_src.title,
			short_title = "CLI & Embedding",
			description = cli_src.description,
			section     = "cli",
			is_doc      = true,
			body        = cli_src.body,
			outline     = site_render_outline_headings(cli_src.headings),
			crumbs      = {{title = "Lex", path = "index.html"}},
			prev        = {title = "Formatting & Linting", path = "tools/index.html"},
			next        = {title = "Sources & Credits", path = "sources.html"},
		},
		{
			path        = "sources.html",
			title       = sources_src.title,
			short_title = "Sources & Credits",
			description = sources_src.description,
			section     = "sources",
			is_doc      = true,
			body        = sources_src.body,
			outline     = site_render_outline_headings(sources_src.headings),
			crumbs      = {{title = "Lex", path = "index.html"}},
			prev        = {title = "CLI & Embedding", path = "cli/index.html"},
		},
	}

	// 3. Write all framed HTML pages.
	for spec in pages {
		rendered := site_render_framed_page(spec, nav_sections[:])
		out_path := fmt.tprintf("%s/%s", SITE_OUTPUT, spec.path)
		if err := os.make_directory_all(filepath.dir(out_path)); err != nil && err != .Exist {
			fmt.eprintfln("lextool: cannot create %s: %v", filepath.dir(out_path), err)
			return false
		}
		if err := os.write_entire_file(out_path, transmute([]u8)rendered); err != nil {
			fmt.eprintfln("lextool: cannot write %s: %v", out_path, err)
			return false
		}
	}

	// 4. Write search-index.json.
	search_entries := make([dynamic]Site_Search_Entry)
	append(&search_entries, Site_Search_Entry{
		label   = "SKILL.md (For agents)",
		name    = "SKILL.md",
		section = "agents",
		kind    = "skill",
		doc     = "Evaluator-verified Lex language, stdlib, units, and CLI guide for AI coding agents.",
		path    = "SKILL.md",
	})
	for ns in nav_sections {
		clean_path := strings.has_suffix(ns.path, "/index.html") ? ns.path[:len(ns.path) - len("index.html")] : ns.path
		append(&search_entries, Site_Search_Entry{
			label   = ns.title,
			name    = ns.title,
			section = clean_path,
			kind    = "page",
			path    = clean_path,
		})
		for h in ns.headings {
			if h.level == 2 {
				append(&search_entries, Site_Search_Entry{
					label   = fmt.tprintf("%s: %s", ns.title, h.title),
					name    = h.title,
					section = clean_path,
					kind    = "section",
					path    = fmt.tprintf("%s#%s", clean_path, h.id),
				})
			}
		}
	}
	builtins := [?]struct { name, sig, doc, anchor: string }{
		{"map", "map(list, fn)", "Apply function to each list element.", "list-functions"},
		{"filter", "filter(list, pred)", "Keep list elements matching predicate.", "list-functions"},
		{"fold", "fold(list, init, fn)", "Iterative left fold in O(1) stack space.", "list-functions"},
		{"zip", "zip(left, right)", "Pair elements into { first, second } records.", "list-functions"},
		{"len", "len(list_or_text)", "Count list items or UTF-8 Unicode code points.", "list-functions"},
		{"at", "at(list, index)", "Bounds-checked 0-based list element lookup.", "list-functions"},
		{"slice", "slice(list, start, end)", "Bounds-checked sub-list [start, end).", "list-functions"},
		{"any", "any(list, pred)", "Short-circuiting existential predicate check.", "list-functions"},
		{"all", "all(list, pred)", "Short-circuiting universal predicate check.", "list-functions"},
		{"flat_map", "flat_map(list, fn)", "Map each element to a list and flatten.", "list-functions"},
		{"unique", "unique(list)", "Deduplicate scalar items preserving order.", "list-functions"},
		{"sort_by", "sort_by(list, key_fn)", "Stable ascending merge sort by key.", "list-functions"},
		{"fields", "fields(rec)", "Return canonical sorted field names without forcing values.", "record-functions"},
		{"values", "values(rec)", "Force and return field values in key order.", "record-functions"},
		{"has", "has(rec, name)", "Check field presence without forcing values.", "record-functions"},
		{"extend", "extend(a, b)", "Lazily add and override fields onto a record.", "record-functions"},
		{"merge_deep", "merge_deep(a, b)", "Recursively merge nested records lazily.", "record-functions"},
		{"from_entries", "from_entries(list)", "Build a canonical record from { name, value } entries.", "record-functions"},
		{"split", "split(text, sep)", "Split text by non-empty separator.", "text-functions"},
		{"join_text", "join_text(list, sep)", "Join a list of texts with separator.", "text-functions"},
		{"starts_with", "starts_with(text, prefix)", "Test text prefix.", "text-functions"},
		{"ends_with", "ends_with(text, suffix)", "Test text suffix.", "text-functions"},
		{"contains", "contains(text, needle)", "Test substring membership.", "text-functions"},
		{"replace_text", "replace_text(text, old, new)", "Replace non-overlapping occurrences.", "text-functions"},
		{"assert", "assert(cond, msg, value)", "Refuse with Assertion_Failed when cond is false.", "assertions-and-tracing"},
		{"trace", "trace(msg, value)", "Record a bounded trace message without ambient I/O.", "assertions-and-tracing"},
	}
	for bi in builtins {
		append(&search_entries, Site_Search_Entry{
			label     = bi.name,
			name      = bi.name,
			section   = "stdlib",
			kind      = "builtin",
			signature = bi.sig,
			doc       = bi.doc,
			path      = fmt.tprintf("stdlib/#%s", bi.anchor),
		})
	}

	search_bytes, marshal_err := json.marshal(search_entries[:])
	if marshal_err != nil {
		fmt.eprintfln("lextool: cannot marshal search-index.json: %v", marshal_err)
		return false
	}
	if err := os.write_entire_file(fmt.tprintf("%s/search-index.json", SITE_OUTPUT), search_bytes); err != nil {
		fmt.eprintfln("lextool: cannot write search-index.json: %v", err)
		return false
	}

	// 5. Verify internal links, anchors, SKILL.md, and evaluated examples.
	site_verify_all_links(SITE_OUTPUT) or_return
	site_verify_skill(SITE_OUTPUT) or_return
	docs_verify() or_return
	fmt.printfln("lextool: site built in %s", SITE_OUTPUT)
	return true
}

// ---- HTML helpers and real Lex lexer-backed syntax highlighting ----

html_escape :: proc(text: string) -> string {
	b := strings.builder_make()
	for i := 0; i < len(text); i += 1 {
		switch text[i] {
		case '&':
			strings.write_string(&b, "&amp;")
		case '<':
			strings.write_string(&b, "&lt;")
		case '>':
			strings.write_string(&b, "&gt;")
		case '"':
			strings.write_string(&b, "&quot;")
		case:
			strings.write_byte(&b, text[i])
		}
	}
	return strings.to_string(b)
}

html_unescape :: proc(text: string) -> string {
	s := text
	s, _ = strings.replace_all(s, "&lt;", "<")
	s, _ = strings.replace_all(s, "&gt;", ">")
	s, _ = strings.replace_all(s, "&quot;", "\"")
	s, _ = strings.replace_all(s, "&amp;", "&")
	return s
}

html_extract_tag :: proc(text, open, close: string) -> string {
	s := strings.index(text, open)
	if s < 0 {
		return ""
	}
	start := s + len(open)
	e := strings.index(text[start:], close)
	if e < 0 {
		return ""
	}
	return strings.trim_space(text[start:start + e])
}

html_extract_meta_desc :: proc(text: string) -> string {
	needle :: `<meta name="description" content="`
	s := strings.index(text, needle)
	if s < 0 {
		return ""
	}
	start := s + len(needle)
	e := strings.index_byte(text[start:], '"')
	if e < 0 {
		return ""
	}
	return html_unescape(text[start:start + e])
}

html_strip_tags :: proc(text: string) -> string {
	b := strings.builder_make()
	in_tag := false
	for i := 0; i < len(text); i += 1 {
		c := text[i]
		if c == '<' {
			in_tag = true
		} else if c == '>' {
			in_tag = false
		} else if !in_tag {
			strings.write_byte(&b, c)
		}
	}
	return html_unescape(strings.trim_space(strings.to_string(b)))
}

lex_token_hint :: proc(tok: string) -> string {
	switch tok {
	case "let":
		return "Binds local names and record destructuring patterns inside an expression."
	case "with":
		return "Strict override-only record composition: refuses unknown fields before forcing values."
	case "match":
		return "Pattern match over literals, enum members, nested records, and boolean guards."
	case "|>":
		return "Pipe operator: passes the left value into the first argument or _ placeholder."
	case "??":
		return "Safe field fallback: evaluates right-hand side lazily only when a left field is absent."
	case "MiB", "KiB", "bytes", "pages", "blocks":
		return "Checked physical size unit; compatible byte units convert exactly to the finer unit."
	case "ns", "us", "ms", "s":
		return "Checked physical duration unit; compatible durations convert exactly to the finer unit."
	case "described":
		return "Attaches metadata transparently without changing recipe or tree hashes."
	case "extend":
		return "Lazily adds or overrides record fields without forcing field values."
	case "merge_deep":
		return "Recursively merges nested records lazily within 64 levels."
	case "assert":
		return "Checks a boolean condition and returns value in tail position, or stops with Assertion_Failed."
	}
	return ""
}

lex_is_keyword :: proc(w: string) -> bool {
	switch w {
	case "let", "in", "with", "if", "then", "else", "match", "for", "true", "false":
		return true
	}
	return false
}

lex_is_unit :: proc(w: string) -> bool {
	switch w {
	case "bytes", "KiB", "MiB", "pages", "blocks", "ns", "us", "ms", "s":
		return true
	}
	return false
}

lex_is_builtin :: proc(w: string) -> bool {
	switch w {
	case "map", "filter", "fold", "zip", "len", "at", "slice", "any", "all",
	     "flat_map", "unique", "sort_by", "fields", "values", "has", "extend",
	     "merge_deep", "from_entries", "split", "join_text", "starts_with",
	     "ends_with", "contains", "replace_text", "assert", "trace", "described",
	     "lexicon", "plan", "recipe", "module", "here", "import", "declaration", "store":
		return true
	}
	return false
}

// Highlights Lex source using the real `lex:language.token_next` scanner.
lex_highlight_source :: proc(source: string) -> string {
	b := strings.builder_make()
	seen_hints := make(map[string]bool)
	pos := 0
	prev_was_number := false
	for pos < len(source) {
		// Preserve whitespace and highlight line comments cleanly.
		if source[pos] == ' ' || source[pos] == '\t' || source[pos] == '\n' || source[pos] == '\r' {
			if source[pos] == '\n' {
				prev_was_number = false
			}
			strings.write_byte(&b, source[pos])
			pos += 1
			continue
		}
		if language.comment_starts(source, pos) {
			end := language.comment_end(source, pos)
			fmt.sbprintf(&b, `<span class="tok-cm">%s</span>`, html_escape(source[pos:end]))
			pos = end
			prev_was_number = false
			continue
		}
		tok := language.token_next(source, pos)
		if tok.kind == .None || tok.end <= pos {
			strings.write_string(&b, html_escape(source[pos:pos + 1]))
			pos += 1
			prev_was_number = false
			continue
		}
		if tok.start > pos {
			strings.write_string(&b, html_escape(source[pos:tok.start]))
		}
		// Coalesce multi-byte operators (`|>`, `=>`, `??`, `++`, `<=`, `>=`, `!=`, `&&`, `||`).
		tok_end := tok.end
		if tok.kind == .Operator && tok_end < len(source) {
			a := source[tok.start]
			c := source[tok_end]
			if (a == '|' && (c == '>' || c == '|')) ||
			   (a == '=' && c == '>') ||
			   (a == '?' && c == '?') ||
			   (a == '+' && c == '+') ||
			   ((a == '<' || a == '>' || a == '!') && c == '=') ||
			   (a == '&' && c == '&') {
				tok_end += 1
			}
		}
		raw := source[tok.start:tok_end]
		cls := ""
		switch tok.kind {
		case .Number, .Text, .Hash:
			cls = "tok-lit"
		case .Member:
			cls = "tok-dir"
		case .Pipe, .Function_Arrow, .Arrow, .Bar:
			cls = "tok-op"
		case .Operator:
			if raw == "|>" || raw == "=>" || raw == "??" || raw == "++" || raw == "|" || raw == "=" || raw == "!=" || raw == "<=" || raw == ">=" {
				cls = "tok-op"
			}
		case .Name:
			switch {
			case lex_is_keyword(raw):
				cls = "tok-kw"
			case prev_was_number && lex_is_unit(raw):
				cls = "tok-ty"
			case lex_is_builtin(raw):
				cls = "tok-fn"
			case raw == "Integer" || raw == "Boolean" || raw == "Text" || raw == "List" || raw == "Record" || raw == "Enum" || raw == "Tree_Ref":
				cls = "tok-ty"
			}
		case .None, .Text_Unfinished, .Unknown:
		}
		hint := ""
		if cls != "" {
			if h := lex_token_hint(raw); h != "" && !seen_hints[raw] {
				seen_hints[raw] = true
				hint = h
			}
		}
		if cls != "" && hint != "" {
			fmt.sbprintf(&b, `<span class="%s" data-hint="%s">%s</span>`, cls, html_escape(hint), html_escape(raw))
		} else if cls != "" {
			fmt.sbprintf(&b, `<span class="%s">%s</span>`, cls, html_escape(raw))
		} else {
			strings.write_string(&b, html_escape(raw))
		}
		prev_was_number = tok.kind == .Number
		pos = tok_end
	}
	return strings.to_string(b)
}

site_highlight_body :: proc(body: string) -> string {
	b := strings.builder_make()
	at := 0
	for at < len(body) {
		rel := strings.index(body[at:], `<pre class="lex"`)
		if rel < 0 {
			strings.write_string(&b, body[at:])
			break
		}
		pre_start := at + rel
		strings.write_string(&b, body[at:pre_start])
		gt := strings.index_byte(body[pre_start:], '>')
		if gt < 0 {
			strings.write_string(&b, body[pre_start:])
			break
		}
		attrs := body[pre_start:pre_start + gt]
		code_open := strings.index(body[pre_start + gt:], "<code>")
		if code_open < 0 {
			strings.write_string(&b, body[pre_start:pre_start + gt + 1])
			at = pre_start + gt + 1
			continue
		}
		code_start := pre_start + gt + code_open + len("<code>")
		code_end_rel := strings.index(body[code_start:], "</code></pre>")
		if code_end_rel < 0 {
			strings.write_string(&b, body[pre_start:])
			break
		}
		code := html_unescape(body[code_start:code_start + code_end_rel])
		highlighted := lex_highlight_source(code)
		fmt.sbprintf(&b, `<pre class="lex"><code>%s</code></pre>`, highlighted)

		inline_out := true
		if inline_val, has_inline := extract_attr_local(attrs, "data-inline-out"); has_inline && inline_val == "false" {
			inline_out = false
		}
		if inline_out {
			if exp, has_exp := extract_attr_local(attrs, "data-expect"); has_exp {
				fmt.sbprintf(&b, "\n<div class=\"eval-out\"><span class=\"eval-out-label\">=&gt;</span><code>%s</code></div>", html_escape(exp))
			} else if exp_json, has_json := extract_attr_local(attrs, "data-expect-json"); has_json {
				fmt.sbprintf(&b, "\n<div class=\"eval-out\"><span class=\"eval-out-label\">json =&gt;</span><code>%s</code></div>", html_escape(exp_json))
			}
		}
		at = code_start + code_end_rel + len("</code></pre>")
	}
	return strings.to_string(b)
}

@(private = "file")
extract_attr_local :: proc(tag_attrs, attr_name: string) -> (val: string, found: bool) {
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

site_read_source_page :: proc(file_path: string, extract_headings: bool) -> (page: Source_Page, ok: bool) {
	raw, err := os.read_entire_file(file_path, context.allocator)
	if err != nil {
		fmt.eprintfln("lextool: cannot read %s: %v", file_path, err)
		return {}, false
	}
	text := string(raw)
	page.title = html_unescape(html_extract_tag(text, "<title>", "</title>"))
	page.description = html_extract_meta_desc(text)
	body := html_extract_tag(text, "<main>", "</main>")
	if body == "" {
		fmt.eprintfln("lextool: %s has no <main>...</main>", file_path)
		return {}, false
	}
	body = site_highlight_body(body)
	if extract_headings {
		body, page.headings = site_process_headings(body)
	}
	page.body = strings.trim_space(body)
	return page, true
}

heading_slug :: proc(title: string, seen: ^map[string]int) -> string {
	b := strings.builder_make()
	prev_dash := true
	for i := 0; i < len(title); i += 1 {
		c := title[i]
		if c >= 'A' && c <= 'Z' {
			strings.write_byte(&b, c + 32)
			prev_dash = false
		} else if (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') {
			strings.write_byte(&b, c)
			prev_dash = false
		} else if !prev_dash {
			strings.write_byte(&b, '-')
			prev_dash = true
		}
	}
	base := strings.trim_right(strings.to_string(b), "-")
	if base == "" {
		base = "section"
	}
	count := seen^[base]
	seen^[base] = count + 1
	if count == 0 {
		return base
	}
	return fmt.tprintf("%s-%d", base, count + 1)
}

site_process_headings :: proc(html: string) -> (rewritten: string, headings: []Page_Heading) {
	b := strings.builder_make()
	out := make([dynamic]Page_Heading)
	seen := make(map[string]int)
	at := 0
	for at < len(html) {
		rel2 := strings.index(html[at:], "<h2")
		rel3 := strings.index(html[at:], "<h3")
		rel := -1
		level := 2
		if rel2 >= 0 && (rel3 < 0 || rel2 < rel3) {
			rel = rel2
			level = 2
		} else if rel3 >= 0 {
			rel = rel3
			level = 3
		}
		if rel < 0 {
			strings.write_string(&b, html[at:])
			break
		}
		start := at + rel
		after_tag := start + 3
		if after_tag >= len(html) || (html[after_tag] != '>' && html[after_tag] != ' ') {
			strings.write_string(&b, html[at:after_tag])
			at = after_tag
			continue
		}
		gt_rel := strings.index_byte(html[after_tag:], '>')
		if gt_rel < 0 {
			strings.write_string(&b, html[at:])
			break
		}
		tag_end := after_tag + gt_rel
		close_tag := level == 2 ? "</h2>" : "</h3>"
		close_rel := strings.index(html[tag_end + 1:], close_tag)
		if close_rel < 0 {
			strings.write_string(&b, html[at:])
			break
		}
		inner_start := tag_end + 1
		inner_end := inner_start + close_rel
		inner := html[inner_start:inner_end]
		title := html_strip_tags(inner)
		attrs := html[after_tag:tag_end]

		id := ""
		if id_pos := strings.index(attrs, `id="`); id_pos >= 0 {
			id_s := id_pos + 4
			if id_e := strings.index_byte(attrs[id_s:], '"'); id_e >= 0 {
				id = attrs[id_s:id_s + id_e]
			}
		}
		strings.write_string(&b, html[at:start])
		if id == "" {
			id = heading_slug(title, &seen)
			fmt.sbprintf(&b, "<h%d id=\"%s\"%s>%s%s", level, id, attrs, inner, close_tag)
		} else {
			seen[id] = seen[id] + 1
			strings.write_string(&b, html[start:inner_end + len(close_tag)])
		}
		append(&out, Page_Heading{level = level, id = id, title = title})
		at = inner_end + len(close_tag)
	}
	return strings.to_string(b), out[:]
}

site_root_prefix :: proc(from_page: string) -> string {
	depth := strings.count(from_page, "/")
	if depth == 0 {
		return "./"
	}
	b := strings.builder_make()
	for _ in 0 ..< depth {
		strings.write_string(&b, "../")
	}
	return strings.to_string(b)
}

site_href :: proc(from_page, target: string) -> string {
	root := site_root_prefix(from_page)
	clean := target
	anchor := ""
	if hash := strings.index_byte(target, '#'); hash >= 0 {
		clean = target[:hash]
		anchor = target[hash:]
	}
	if clean == "index.html" {
		return fmt.tprintf("%s%s", root, anchor)
	}
	if strings.has_suffix(clean, "/index.html") {
		dir := clean[:len(clean) - len("index.html")]
		return fmt.tprintf("%s%s%s", root, dir, anchor)
	}
	return fmt.tprintf("%s%s%s", root, clean, anchor)
}

site_canonical_url :: proc(page_path: string) -> string {
	if page_path == "index.html" {
		return fmt.tprintf("%s/", SITE_CANONICAL_BASE)
	}
	if strings.has_suffix(page_path, "/index.html") {
		return fmt.tprintf("%s/%s", SITE_CANONICAL_BASE, page_path[:len(page_path) - len("index.html")])
	}
	return fmt.tprintf("%s/%s", SITE_CANONICAL_BASE, page_path)
}

site_render_tree :: proc(from_page: string, sections: []Site_Nav_Section) -> string {
	b := strings.builder_make()
	strings.write_string(&b, "<nav class=\"tree\" aria-label=\"Documentation\">\n<ul class=\"tree-sections\">\n")
	for sec, idx in sections {
		cur := from_page == sec.path ? ` aria-current="page"` : ""
		fmt.sbprintf(&b, "<li>\n<a href=\"%s\"%s><span><span class=\"tree-sec-num\">&sect;%d</span> %s</span></a>\n", site_href(from_page, sec.path), cur, idx + 1, html_escape(sec.title))
		if len(sec.headings) > 0 {
			strings.write_string(&b, "<ul class=\"tree-lines\">\n")
			for h in sec.headings {
				if h.level != 2 {
					continue
				}
				href := from_page == sec.path ? fmt.tprintf("#%s", h.id) : site_href(from_page, fmt.tprintf("%s#%s", sec.path, h.id))
				fmt.sbprintf(&b, "<li><a href=\"%s\">%s</a></li>\n", href, html_escape(h.title))
			}
			strings.write_string(&b, "</ul>\n")
		}
		strings.write_string(&b, "</li>\n")
	}
	strings.write_string(&b, "</ul>\n</nav>\n")
	return strings.to_string(b)
}

site_render_outline_headings :: proc(headings: []Page_Heading) -> string {
	if len(headings) == 0 {
		return ""
	}
	b := strings.builder_make()
	strings.write_string(&b, "<details class=\"outline\">\n<summary>On this page</summary>\n<p class=\"outline-title\" aria-hidden=\"true\">On this page</p>\n<ul class=\"tree-lines\">\n")
	i := 0
	for i < len(headings) {
		h := headings[i]
		fmt.sbprintf(&b, "<li><a href=\"#%s\">%s</a>", h.id, html_escape(h.title))
		if h.level == 2 && i + 1 < len(headings) && headings[i + 1].level == 3 {
			strings.write_string(&b, "\n<ul class=\"tree-lines\">\n")
			i += 1
			for i < len(headings) && headings[i].level == 3 {
				fmt.sbprintf(&b, "<li><a href=\"#%s\">%s</a></li>\n", headings[i].id, html_escape(headings[i].title))
				i += 1
			}
			strings.write_string(&b, "</ul>\n")
		} else {
			i += 1
		}
		strings.write_string(&b, "</li>\n")
	}
	strings.write_string(&b, "</ul>\n</details>\n")
	return strings.to_string(b)
}

site_render_framed_page :: proc(spec: Site_Page_Spec, sections: []Site_Nav_Section) -> string {
	b := strings.builder_make()
	root := site_root_prefix(spec.path)
	canonical := site_canonical_url(spec.path)
	layout_cls := spec.is_doc ? "layout-documentation" : "layout-presentation"

	title_esc := html_escape(spec.title)
	desc_esc := html_escape(spec.description)
	og_image := fmt.tprintf("%s/og.png", SITE_CANONICAL_BASE)

	fmt.sbprintf(&b, `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>%s</title>
<meta name="description" content="%s">
<meta name="theme-color" content="#f5f8f4">
<link rel="canonical" href="%s">
<meta property="og:site_name" content="Lex Programming Language">
<meta property="og:type" content="website">
<meta property="og:title" content="%s">
<meta property="og:description" content="%s">
<meta property="og:url" content="%s">
<meta property="og:image" content="%s">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="Lex Programming Language">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="%s">
<meta name="twitter:description" content="%s">
<meta name="twitter:image" content="%s">
<link rel="icon" href="%sfavicon.svg" type="image/svg+xml">
<link rel="stylesheet" href="%sstyle.css">
<script src="%shints.js" defer></script>
<script src="%snav.js" data-root="%s" defer></script>
</head>
<body class="section-%s %s">
<a class="skip" href="#content">Skip to the content</a>
`,
		title_esc,
		desc_esc,
		canonical,
		title_esc,
		desc_esc,
		canonical,
		og_image,
		title_esc,
		desc_esc,
		og_image,
		root,
		root,
		root,
		root,
		root,
		spec.section,
		layout_cls,
	)

	lang_cur := spec.section == "language" ? ` aria-current="page"` : ""
	std_cur := spec.section == "stdlib" ? ` aria-current="page"` : ""
	decl_cur := spec.section == "declarations" ? ` aria-current="page"` : ""
	tools_cur := spec.section == "tools" ? ` aria-current="page"` : ""
	cli_cur := spec.section == "cli" ? ` aria-current="page"` : ""
	src_cur := spec.section == "sources" ? ` aria-current="page"` : ""

	fmt.sbprintf(&b, `<header class="bar">
<div class="bar-inner">
<a class="bar-home" href="%s"><img src="%slogo.svg" width="28" height="30" alt="">Lex</a>
<details class="bar-menu">
<summary class="bar-menu-button" aria-label="Menu"><svg class="icon icon-menu" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 12h16"/><path d="M4 6h16"/><path d="M4 18h16"/></svg><svg class="icon icon-close" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M18 6 6 18"/><path d="m6 6 12 12"/></svg><span class="bar-menu-name">Menu</span></summary>
<div class="bar-menu-content">
<nav class="bar-sections" aria-label="Sections">
<ul>
<li><a href="%s"%s>Language</a></li>
<li><a href="%s"%s>Stdlib</a></li>
<li><a href="%s"%s>Declarations</a></li>
<li><a href="%s"%s>Tools</a></li>
<li><a href="%s"%s>CLI</a></li>
<li><a href="%s"%s>Sources</a></li>
<li><a href="%s">GitHub</a></li>
</ul>
</nav>
<div class="search" role="search">
<label class="search-label" for="site-search-input">Search</label>
<input id="site-search-input" type="search" placeholder="Search (/)" autocomplete="off">
<div id="site-search-panel" class="search-panel" hidden>
<ul id="site-search-list" class="search-list"></ul>
</div>
</div>
`,
		site_href(spec.path, "index.html"),
		root,
		site_href(spec.path, "language/index.html"), lang_cur,
		site_href(spec.path, "stdlib/index.html"), std_cur,
		site_href(spec.path, "declarations/index.html"), decl_cur,
		site_href(spec.path, "tools/index.html"), tools_cur,
		site_href(spec.path, "cli/index.html"), cli_cur,
		site_href(spec.path, "sources.html"), src_cur,
		GITHUB_REPO,
	)

	if spec.is_doc {
		strings.write_string(&b, site_render_tree(spec.path, sections))
	}
	strings.write_string(&b, "</div>\n</details>\n</div>\n</header>\n")

	if spec.is_doc {
		strings.write_string(&b, "<main id=\"content\" class=\"documentation\">\n")
		if spec.outline != "" {
			strings.write_string(&b, spec.outline)
		}
		strings.write_string(&b, "<div class=\"text\">\n")
		if len(spec.crumbs) > 0 {
			strings.write_string(&b, "<nav class=\"crumbs\" aria-label=\"Breadcrumbs\">\n<ol>\n")
			for c in spec.crumbs {
				fmt.sbprintf(&b, "<li><a href=\"%s\">%s</a></li>\n", site_href(spec.path, c.path), html_escape(c.title))
			}
			fmt.sbprintf(&b, "<li aria-current=\"page\">%s</li>\n</ol>\n</nav>\n", html_escape(spec.short_title))
		}
		strings.write_string(&b, spec.body)
		strings.write_byte(&b, '\n')
		if spec.prev.path != "" || spec.next.path != "" {
			strings.write_string(&b, "<nav class=\"neighbours\" aria-label=\"Previous and next\">\n")
			if spec.prev.path != "" {
				fmt.sbprintf(&b, "<a class=\"neighbours-prev\" href=\"%s\">&larr; %s</a>\n", site_href(spec.path, spec.prev.path), html_escape(spec.prev.title))
			}
			if spec.next.path != "" {
				fmt.sbprintf(&b, "<a class=\"neighbours-next\" href=\"%s\">%s &rarr;</a>\n", site_href(spec.path, spec.next.path), html_escape(spec.next.title))
			}
			strings.write_string(&b, "</nav>\n")
		}
		strings.write_string(&b, "</div>\n</main>\n")
	} else {
		strings.write_string(&b, "<main id=\"content\" class=\"page\">\n")
		strings.write_string(&b, spec.body)
		strings.write_string(&b, "\n</main>\n")
	}

	fmt.sbprintf(&b, `<footer class="foot">
<div class="foot-inner">
<span class="foot-brand"><img src="%sfavicon.svg" width="18" height="19" alt="">Lex</span>
<span><a href="%s">Language</a> &middot; <a href="%s">Stdlib</a> &middot; <a href="%s">Declarations</a> &middot; <a href="%s">Tools</a> &middot; <a href="%s">CLI</a> &middot; <a href="%s">Sources &amp; Credits</a> &middot; <a href="%s">For agents</a> &middot; <a href="%s">GitHub</a></span>
</div>
</footer>
</body>
</html>
`,
		root,
		site_href(spec.path, "language/index.html"),
		site_href(spec.path, "stdlib/index.html"),
		site_href(spec.path, "declarations/index.html"),
		site_href(spec.path, "tools/index.html"),
		site_href(spec.path, "cli/index.html"),
		site_href(spec.path, "sources.html"),
		site_href(spec.path, "SKILL.md"),
		GITHUB_REPO,
	)

	return strings.to_string(b)
}

site_copy_assets :: proc(from, to: string) -> bool {
	if error := os.make_directory_all(to); error != nil && error != .Exist {
		fmt.eprintfln("lextool: cannot create folder %s: %v", to, error)
		return false
	}
	entries := entries_sorted(from) or_return
	for entry in entries {
		source := fmt.tprintf("%s/%s", from, entry.name)
		target := fmt.tprintf("%s/%s", to, entry.name)
		if entry.type == .Directory {
			site_copy_assets(source, target) or_return
		} else if !strings.has_prefix(entry.name, ".") && !strings.has_suffix(entry.name, ".html") {
			site_copy_raw(source, target) or_return
		}
	}
	return true
}

site_copy_raw :: proc(from, to: string) -> bool {
	data, error := os.read_entire_file(from, context.allocator)
	if error != nil {
		fmt.eprintfln("lextool: cannot read %s: %v", from, error)
		return false
	}
	if write_error := os.write_entire_file(to, data); write_error != nil {
		fmt.eprintfln("lextool: cannot write %s: %v", to, write_error)
		return false
	}
	return true
}

site_collect_html_files :: proc(base_dir, dir: string, out: ^[dynamic]string) -> bool {
	entries := entries_sorted(dir) or_return
	for entry in entries {
		full := fmt.tprintf("%s/%s", dir, entry.name)
		if entry.type == .Directory {
			site_collect_html_files(base_dir, full, out) or_return
		} else if entry.type == .Regular && strings.has_suffix(entry.name, ".html") {
			rel := strings.trim_prefix(full, fmt.tprintf("%s/", base_dir))
			append(out, rel)
		}
	}
	return true
}

site_verify_all_links :: proc(root_dir: string) -> bool {
	html_files := make([dynamic]string)
	site_collect_html_files(root_dir, root_dir, &html_files) or_return
	if len(html_files) == 0 {
		fmt.eprintln("lextool: no HTML files generated in build/site")
		return false
	}

	anchors := make(map[string]map[string]bool)
	contents := make(map[string]string)

	for rel in html_files {
		full := fmt.tprintf("%s/%s", root_dir, rel)
		raw, err := os.read_entire_file(full, context.allocator)
		if err != nil {
			fmt.eprintfln("lextool: cannot read %s: %v", full, err)
			return false
		}
		text := string(raw)
		contents[rel] = text
		ids := make(map[string]bool)
		at := 0
		for {
			pos := strings.index(text[at:], `id="`)
			if pos < 0 {
				break
			}
			s := at + pos + 4
			e := strings.index_byte(text[s:], '"')
			if e < 0 {
				break
			}
			ids[text[s:s + e]] = true
			at = s + e + 1
		}
		anchors[rel] = ids
	}

	ok := true
	attrs := [2]string{`href="`, `src="`}
	for rel, text in contents {
		page_dir := filepath.dir(fmt.tprintf("%s/%s", root_dir, rel))
		for attr in attrs {
			at := 0
			for {
				pos := strings.index(text[at:], attr)
				if pos < 0 {
					break
				}
				before := at + pos - 1
				s := at + pos + len(attr)
				e := strings.index_byte(text[s:], '"')
				if e < 0 {
					break
				}
				val := text[s:s + e]
				at = s + e + 1
				if before >= 0 && text[before] != ' ' && text[before] != '\n' && text[before] != '\t' {
					continue
				}
				if strings.has_prefix(val, "http://") || strings.has_prefix(val, "https://") ||
				   strings.has_prefix(val, "mailto:") || strings.has_prefix(val, "data:") {
					continue
				}
				target_part := val
				target_anchor := ""
				if hash := strings.index_byte(val, '#'); hash >= 0 {
					target_part = val[:hash]
					target_anchor = val[hash + 1:]
				}
				target_full := ""
				if target_part == "" {
					target_full = fmt.tprintf("%s/%s", root_dir, rel)
				} else {
					joined := fmt.tprintf("%s/%s", page_dir, target_part)
					if strings.has_suffix(target_part, "/") {
						joined = fmt.tprintf("%sindex.html", joined)
					}
					cleaned, _ := filepath.clean(joined)
					target_full = cleaned
				}
				if !os.exists(target_full) {
					fmt.eprintfln("lextool: broken link in %s: %s (missing %s)", rel, val, target_full)
					ok = false
					continue
				}
				if target_anchor != "" {
					target_rel := strings.trim_prefix(target_full, fmt.tprintf("%s/", root_dir))
					if ids, has_file := anchors[target_rel]; !has_file || !ids[target_anchor] {
						fmt.eprintfln("lextool: broken anchor in %s: %s (missing #%s in %s)", rel, val, target_anchor, target_rel)
						ok = false
					}
				}
			}
		}
	}
	return ok
}

site_verify_skill :: proc(root_dir: string) -> bool {
	skill_path := fmt.tprintf("%s/SKILL.md", root_dir)
	raw, err := os.read_entire_file(skill_path, context.allocator)
	if err != nil {
		fmt.eprintfln("lextool: missing %s: %v", skill_path, err)
		return false
	}
	text := string(raw)
	if !strings.has_prefix(text, "---\n") {
		fmt.eprintln("lextool: site/SKILL.md must start with YAML frontmatter (---)")
		return false
	}
	end_fm := strings.index(text[4:], "\n---\n")
	if end_fm < 0 {
		fmt.eprintln("lextool: site/SKILL.md YAML frontmatter is not closed with ---")
		return false
	}
	fm := text[4:4 + end_fm]
	if !strings.contains(fm, "name: lex") || !strings.contains(fm, "description:") {
		fmt.eprintln("lextool: site/SKILL.md frontmatter must declare name: lex and description:")
		return false
	}

	ok := true
	prefix := fmt.tprintf("%s/", SITE_CANONICAL_BASE)
	at := 0
	for {
		pos := strings.index(text[at:], prefix)
		if pos < 0 {
			break
		}
		s := at + pos + len(prefix)
		e := s
		for e < len(text) {
			c := text[e]
			if c == ')' || c == ']' || c == '`' || c == '"' || c == '\'' || c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '>' {
				break
			}
			e += 1
		}
		rel := text[s:e]
		at = e
		if hash := strings.index_byte(rel, '#'); hash >= 0 {
			rel = rel[:hash]
		}
		if rel == "" || strings.has_suffix(rel, "/") {
			rel = fmt.tprintf("%sindex.html", rel)
		}
		target := fmt.tprintf("%s/%s", root_dir, rel)
		if !os.exists(target) {
			fmt.eprintfln("lextool: broken link in site/SKILL.md: %s%s (missing %s)", prefix, rel, target)
			ok = false
		}
	}
	return ok
}
