// Reusable host driver for evaluating Lex declarations to canonical Lex or JSON
// output and formatting Lex sources. Shared by `src/cli` and `tools/lextool`.
package driver

import "base:runtime"
import "core:fmt"
import "core:mem"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"
import "lex:blake3"
import lex_evaluator "lex:evaluator"
import declaration_eval "lex:output"
import lex_parser "lex:parser"
import lex_tools "lex:tools"
import tree_hash "lex:tree"
import value_kinds "lex:units"

LEX_EVAL_OUTPUT_BYTES_FIRST :: 64 * 1024
LEX_EVAL_OUTPUT_BYTES_MOST :: 256 * 1024 * 1024

// Largest integer magnitude every RFC 8259 / IEEE-754 double JSON reader keeps
// without loss: 2^53 - 1.
JSON_EXACT_INTEGER_MOST :: 9007199254740991

Value_Form :: enum u8 {
	Lex,
	Json,
}

@(private = "file")
Import_Folder :: struct {
	folder: string,
}

@(private = "file")
make_import_loader :: proc(folder: ^Import_Folder) -> lex_evaluator.Declaration_Loader {
	return {
		data = folder,
		load_path = proc "contextless" (data: rawptr, path: string) -> (string, bool) {
			context = runtime.default_context()
			if !declaration_eval.declaration_path_valid(path) {
				return "", false
			}
			f := (^Import_Folder)(data)
			if f == nil || f.folder == "" {
				return "", false
			}
			full_path, _ := filepath.join({f.folder, path}, context.temp_allocator)
			bytes, err := os.read_entire_file(full_path, context.temp_allocator)
			if err != nil {
				return "", false
			}
			return string(bytes), true
		},
		load_object = proc "contextless" (data: rawptr, kind: tree_hash.Tree_Entry_Kind, hash: blake3.Hash) -> ([]u8, bool) {
			return nil, false
		},
	}
}

format_source_string :: proc(source: string, allocator := context.allocator) -> (formatted: string, err: lex_tools.Format_Error) {
	cap_bytes := max(len(source) * 4 + 256, 4096)
	max_bytes := lex_parser.DECLARATION_TEXT_BYTES_MOST * 2
	for {
		buf := make([]u8, cap_bytes, allocator)
		written, fmt_err := lex_tools.lex_format(source, buf)
		if fmt_err == .Buffer_Too_Small && cap_bytes < max_bytes {
			delete(buf, allocator)
			cap_bytes = min(cap_bytes * 2, max_bytes)
			continue
		}
		if fmt_err != .None {
			delete(buf, allocator)
			return "", fmt_err
		}
		return string(buf[:written]), .None
	}
}

eval_source_to_text :: proc(
	name, source, folder: string,
	form: Value_Form,
	field_path := "",
	allocator := context.allocator,
) -> (text: string, refusal: string) {
	out, err := evaluate_source(name, source, folder, field_path, context.temp_allocator)
	if err != "" {
		return "", err
	}
	b := strings.builder_make(allocator)
	if write_err := lex_write_output(&b, out, form); write_err != "" {
		strings.builder_destroy(&b)
		return "", fmt.tprintf("%s: cannot format value: %s", name, write_err)
	}
	return strings.to_string(b), ""
}

evaluate_source :: proc(
	name, source, folder: string,
	field_path := "",
	allocator := context.allocator,
) -> (out: []u8, refusal: string) {
	if len(source) > lex_parser.DECLARATION_TEXT_BYTES_MOST {
		return nil, fmt.tprintf("%s: input size %d exceeds declaration limit of %d bytes", name, len(source), lex_parser.DECLARATION_TEXT_BYTES_MOST)
	}
	imp := Import_Folder{folder = folder}
	cfg := lex_evaluator.Declaration_Config{
		loader = make_import_loader(&imp),
	}
	output_bytes := max(LEX_EVAL_OUTPUT_BYTES_FIRST, len(source) * 4)
	scale := lex_evaluator.declaration_scale_of_text(u64(len(source)))
	workspace := new(lex_evaluator.Declaration_Workspace, context.temp_allocator)

	for {
		workspace^ = {}
		pools := lex_evaluator.declaration_pools_of_scale(scale)
		memory, mem_err := mem.alloc_bytes(lex_evaluator.declaration_workspace_bytes(pools), 64, context.temp_allocator)
		if mem_err != nil {
			return nil, fmt.tprintf("%s: cannot allocate evaluator pools (%v)", name, mem_err)
		}
		lex_evaluator.declaration_workspace_carve(workspace, memory, pools)
		buffer := make([]u8, output_bytes, allocator)
		written, fits := lex_evaluator.declaration_evaluate_to_buffer(workspace, source, field_path, cfg, buffer)
		if !fits {
			delete(buffer, allocator)
			if output_bytes >= LEX_EVAL_OUTPUT_BYTES_MOST {
				return nil, fmt.tprintf("%s: evaluated output exceeds %d bytes", name, LEX_EVAL_OUTPUT_BYTES_MOST)
			}
			output_bytes = min(output_bytes * 2, LEX_EVAL_OUTPUT_BYTES_MOST)
			continue
		}
		header, val_refusal := declaration_eval.output_validate(buffer[:written])
		if val_refusal != .None {
			delete(buffer, allocator)
			return nil, fmt.tprintf("%s: canonical output validation failed (%v)", name, val_refusal)
		}
		switch header.status {
		case .Ok:
			return buffer[:written], ""
		case .Refused:
			next_scale, can_grow := lex_evaluator.declaration_scale_after(workspace, scale)
			if header.failure_kind == .Pool_Exhausted && can_grow {
				delete(buffer, allocator)
				scale = next_scale
				continue
			}
			reader := declaration_eval.Output_Reader{bytes = buffer[:written], offset = declaration_eval.OUTPUT_HEADER_BYTES}
			detail, _ := declaration_eval.output_read_string(&reader)
			sentence := refusal_sentence(name, header, detail)
			delete(buffer, allocator)
			return nil, sentence
		}
	}
}

refusal_sentence :: proc(name: string, header: declaration_eval.Output_Header, detail: string) -> string {
	place := name
	if header.line != 0 {
		place = fmt.tprintf("%s:%d:%d", name, header.line, header.column)
	}
	cause := failure_kind_words(header.failure_kind)
	if detail == "" {
		return fmt.tprintf("%s: %s", place, cause)
	}
	return fmt.tprintf("%s: %s (%s)", place, cause, detail)
}

failure_kind_words :: proc(kind: declaration_eval.Failure_Kind) -> string {
	switch kind {
	case .None:
		return "unknown evaluation failure"
	case .Parse_Error:
		return "parse error"
	case .Cycle_Detected:
		return "cycle detected"
	case .Step_Bound_Reached:
		return "step budget reached"
	case .Depth_Bound_Reached:
		return "nesting depth limit reached"
	case .Stack_Bound_Reached:
		return "stack bound reached"
	case .Effect_Refused:
		return "effect refused in declaration mode"
	case .Unknown_Name:
		return "unknown name"
	case .Unknown_Command:
		return "unknown command"
	case .Type_Error:
		return "type error"
	case .Field_Unknown:
		return "unknown record field"
	case .Division_By_Zero:
		return "division by zero"
	case .Overflow:
		return "signed 64-bit integer overflow"
	case .Import_Path_Refused:
		return "import path refused (must be a relative .lex path inside the directory)"
	case .Import_Not_Found:
		return "imported file not found"
	case .Pool_Exhausted:
		return "evaluator workspace pool exhausted"
	case .Unserializable_Value:
		return "value cannot cross the canonical output border"
	case .Recipe_Refused:
		return "recipe specification refused"
	case .Assertion_Failed:
		return "assertion failed"
	case .No_Matching_Arm:
		return "match has no matching arm"
	case .Tree_Absent:
		return "tree object absent from loader"
	case .Input_Not_Pinned:
		return "input has no pin in pins.lex"
	case .Pin_Not_Declared:
		return "pin names no declared input"
	case .Input_Name_Reserved:
		return "input uses a reserved evaluation name"
	case .Output_Name_Reserved:
		return "output uses a reserved name (inputs, source, or outputs)"
	case .Outputs_Read:
		return "read lexicon outputs directly as x.<output>, not x.outputs"
	case .Input_Override_Not_Reference:
		return "input override requires a declaration reference"
	}
	return "unknown evaluation failure"
}

lex_write_output :: proc(builder: ^strings.Builder, out: []u8, form: Value_Form) -> (problem: string) {
	header, reader, refusal := declaration_eval.output_read_header(out)
	if refusal != .None {
		return fmt.tprintf("the canonical output is refused by its reader (%v)", refusal)
	}
	if header.status != .Ok {
		return "the canonical output holds a refusal, not a value"
	}
	problem = lex_write_value(builder, &reader, 0, form)
	if problem == "" && reader.offset != len(out) {
		return "the canonical output has bytes after its value"
	}
	return problem
}

@(private = "file")
lex_read_problem :: proc(refusal: declaration_eval.Output_Refusal) -> string {
	return fmt.tprintf("the canonical output is refused by its reader (%v)", refusal)
}

lex_write_value :: proc(builder: ^strings.Builder, reader: ^declaration_eval.Output_Reader, depth: int, form: Value_Form) -> (problem: string) {
	if depth >= declaration_eval.OUTPUT_DEPTH_LIMIT {
		return fmt.tprintf("the value nests deeper than %d levels", declaration_eval.OUTPUT_DEPTH_LIMIT)
	}
	tag, tag_refusal := declaration_eval.output_read_tag(reader)
	if tag_refusal != .None {
		return lex_read_problem(tag_refusal)
	}
	switch tag {
	case .Integer:
		value, refusal := declaration_eval.output_read_i64(reader)
		if refusal != .None {
			return lex_read_problem(refusal)
		}
		switch form {
		case .Json:
			if value >= -JSON_EXACT_INTEGER_MOST && value <= JSON_EXACT_INTEGER_MOST {
				write_integer(builder, value)
			} else {
				strings.write_string(builder, "{\"$integer\":\"")
				write_integer(builder, value)
				strings.write_string(builder, "\"}")
			}
		case .Lex:
			write_integer(builder, value)
		}
	case .Integer_Unit:
		value, unit, refusal := declaration_eval.output_read_integer_unit(reader)
		if refusal != .None {
			return lex_read_problem(refusal)
		}
		unit_name := strings.trim_left_space(value_kinds.integer_unit_text(unit))
		if unit_name == "" {
			return "an integer has a unit that names no unit of Lex"
		}
		switch form {
		case .Json:
			strings.write_string(builder, "{\"$integer\":\"")
			write_integer(builder, value)
			strings.write_string(builder, "\",\"$unit\":\"")
			strings.write_string(builder, unit_name)
			strings.write_string(builder, "\"}")
		case .Lex:
			write_integer(builder, value)
			strings.write_byte(builder, ' ')
			strings.write_string(builder, unit_name)
		}
	case .Boolean:
		value, refusal := declaration_eval.output_read_u8(reader)
		if refusal != .None {
			return lex_read_problem(refusal)
		}
		if value > 1 {
			return lex_read_problem(.Bad_Boolean)
		}
		strings.write_string(builder, value == 1 ? "true" : "false")
	case .Text:
		text, refusal := declaration_eval.output_read_string(reader)
		if refusal != .None {
			return lex_read_problem(refusal)
		}
		write_text(builder, text, form)
	case .Member:
		name, refusal := declaration_eval.output_read_string(reader)
		if refusal != .None {
			return lex_read_problem(refusal)
		}
		switch form {
		case .Json:
			strings.write_string(builder, "{\"$member\":")
			write_text(builder, name, .Json)
			strings.write_byte(builder, '}')
		case .Lex:
			strings.write_byte(builder, '.')
			strings.write_string(builder, name)
		}
	case .Hash, .Module_Ref, .Tree_Ref:
		hash, refusal := declaration_eval.output_read_hash(reader)
		if refusal != .None {
			return lex_read_problem(refusal)
		}
		tag_name := tag == .Hash ? "hash" : tag == .Module_Ref ? "module" : "tree"
		switch form {
		case .Json:
			fmt.sbprintf(builder, "{{\"$%s\":\"", tag_name)
			write_hash(builder, hash)
			strings.write_string(builder, "\"}")
		case .Lex:
			if tag != .Hash {
				fmt.sbprintf(builder, "%s(", tag_name)
			}
			write_hash(builder, hash)
			if tag != .Hash {
				strings.write_byte(builder, ')')
			}
		}
	case .Follow_Ref:
		publisher, hash_refusal := declaration_eval.output_read_hash(reader)
		if hash_refusal != .None {
			return lex_read_problem(hash_refusal)
		}
		name, name_refusal := declaration_eval.output_read_string(reader)
		if name_refusal != .None {
			return lex_read_problem(name_refusal)
		}
		switch form {
		case .Json:
			strings.write_string(builder, "{\"$follow\":{\"name\":")
			write_text(builder, name, .Json)
			strings.write_string(builder, ",\"publisher\":\"")
			write_hash(builder, publisher)
			strings.write_string(builder, "\"}}")
		case .Lex:
			strings.write_string(builder, "follow(publisher = ")
			write_hash(builder, publisher)
			strings.write_string(builder, ", name = ")
			write_text(builder, name, .Lex)
			strings.write_byte(builder, ')')
		}
	case .Store_Ref:
		name, name_refusal := declaration_eval.output_read_string(reader)
		if name_refusal != .None {
			return lex_read_problem(name_refusal)
		}
		right_count, count_refusal := declaration_eval.output_read_u32(reader)
		if count_refusal != .None {
			return lex_read_problem(count_refusal)
		}
		switch form {
		case .Json:
			strings.write_string(builder, "{\"$store\":{\"name\":")
			write_text(builder, name, .Json)
			strings.write_string(builder, ",\"rights\":[")
		case .Lex:
			strings.write_string(builder, "store(")
			write_text(builder, name, .Lex)
		}
		for index in 0 ..< right_count {
			right, right_refusal := declaration_eval.output_read_string(reader)
			if right_refusal != .None {
				return lex_read_problem(right_refusal)
			}
			switch form {
			case .Json:
				if index > 0 {
					strings.write_byte(builder, ',')
				}
				write_text(builder, right, .Json)
			case .Lex:
				strings.write_string(builder, index == 0 ? ", ." : " | .")
				strings.write_string(builder, right)
			}
		}
		strings.write_string(builder, form == .Json ? "]}}" : ")")
	case .Recipe_Ref:
		recipe, recipe_refusal := declaration_eval.output_read_hash(reader)
		if recipe_refusal != .None {
			return lex_read_problem(recipe_refusal)
		}
		builder_hash, builder_refusal := declaration_eval.output_read_hash(reader)
		if builder_refusal != .None {
			return lex_read_problem(builder_refusal)
		}
		builder_entry, entry_refusal := declaration_eval.output_read_string(reader)
		if entry_refusal != .None {
			return lex_read_problem(entry_refusal)
		}
		switch form {
		case .Json:
			strings.write_string(builder, "{\"$recipe\":{\"arguments\":")
			if problem = lex_write_value(builder, reader, depth + 1, form); problem != "" {
				return problem
			}
			strings.write_string(builder, ",\"builder\":")
			write_builder(builder, builder_hash, builder_entry, .Json)
			strings.write_string(builder, ",\"recipe\":\"")
			write_hash(builder, recipe)
			strings.write_string(builder, "\"}}")
		case .Lex:
			strings.write_string(builder, "recipe(")
			write_hash(builder, recipe)
			strings.write_string(builder, ", builder = ")
			write_builder(builder, builder_hash, builder_entry, .Lex)
			strings.write_string(builder, ", arguments = ")
			if problem = lex_write_value(builder, reader, depth + 1, form); problem != "" {
				return problem
			}
			strings.write_byte(builder, ')')
		}
	case .Entry_Ref:
		recipe, recipe_refusal := declaration_eval.output_read_hash(reader)
		if recipe_refusal != .None {
			return lex_read_problem(recipe_refusal)
		}
		name, name_refusal := declaration_eval.output_read_string(reader)
		if name_refusal != .None {
			return lex_read_problem(name_refusal)
		}
		write_builder(builder, recipe, name, form)
	case .List:
		count, refusal := declaration_eval.output_read_u32(reader)
		if refusal != .None {
			return lex_read_problem(refusal)
		}
		strings.write_byte(builder, '[')
		for index in 0 ..< count {
			if index > 0 {
				strings.write_string(builder, form == .Json ? "," : ", ")
			}
			if problem = lex_write_value(builder, reader, depth + 1, form); problem != "" {
				return problem
			}
		}
		strings.write_byte(builder, ']')
	case .Record:
		count, refusal := declaration_eval.output_read_u32(reader)
		if refusal != .None {
			return lex_read_problem(refusal)
		}
		if count == 0 {
			strings.write_string(builder, "{}")
			return ""
		}
		strings.write_string(builder, form == .Json ? "{" : "{ ")
		for index in 0 ..< count {
			name, name_refusal := declaration_eval.output_read_string(reader)
			if name_refusal != .None {
				return lex_read_problem(name_refusal)
			}
			if !is_lex_name(name) {
				return fmt.tprintf("the record field %q is not a Lex name", name)
			}
			if index > 0 {
				strings.write_string(builder, form == .Json ? "," : ", ")
			}
			switch form {
			case .Json:
				write_text(builder, name, .Json)
				strings.write_byte(builder, ':')
			case .Lex:
				strings.write_string(builder, name)
				strings.write_string(builder, " = ")
			}
			if problem = lex_write_value(builder, reader, depth + 1, form); problem != "" {
				return problem
			}
		}
		strings.write_string(builder, form == .Json ? "}" : " }")
	case .Declaration_Ref:
		tree_hash_val, tree_refusal := declaration_eval.output_read_hash(reader)
		if tree_refusal != .None {
			return lex_read_problem(tree_refusal)
		}
		override_count, count_refusal := declaration_eval.output_read_u32(reader)
		if count_refusal != .None {
			return lex_read_problem(count_refusal)
		}
		if override_count == 0 {
			switch form {
			case .Json:
				strings.write_string(builder, "{\"$declaration\":\"")
				write_hash(builder, tree_hash_val)
				strings.write_string(builder, "\"}")
			case .Lex:
				strings.write_string(builder, "declaration(")
				write_hash(builder, tree_hash_val)
				strings.write_byte(builder, ')')
			}
			return ""
		}
		switch form {
		case .Json:
			strings.write_string(builder, "{\"$declaration\":{\"overrides\":[")
		case .Lex:
			strings.write_string(builder, "declaration(")
			write_hash(builder, tree_hash_val)
			strings.write_string(builder, ") with { ")
		}
		for index in 0 ..< override_count {
			path, path_refusal := declaration_eval.output_read_string(reader)
			if path_refusal != .None {
				return lex_read_problem(path_refusal)
			}
			if index > 0 {
				strings.write_string(builder, form == .Json ? "," : ", ")
			}
			switch form {
			case .Json:
				strings.write_string(builder, "{\"path\":")
				write_text(builder, path, .Json)
				strings.write_string(builder, ",\"value\":")
			case .Lex:
				strings.write_string(builder, path)
				strings.write_string(builder, " = ")
			}
			if problem = lex_write_value(builder, reader, depth + 1, form); problem != "" {
				return problem
			}
			if form == .Json {
				strings.write_byte(builder, '}')
			}
		}
		switch form {
		case .Json:
			strings.write_string(builder, "],\"tree\":\"")
			write_hash(builder, tree_hash_val)
			strings.write_string(builder, "\"}}")
		case .Lex:
			strings.write_string(builder, " }")
		}
	case .Plan, .Lexicon:
		tag_name := tag == .Plan ? "plan" : "lexicon"
		switch form {
		case .Json:
			fmt.sbprintf(builder, "{{\"$%s\":", tag_name)
			if problem = lex_write_value(builder, reader, depth + 1, form); problem != "" {
				return problem
			}
			strings.write_byte(builder, '}')
		case .Lex:
			fmt.sbprintf(builder, "%s ", tag_name)
			if problem = lex_write_value(builder, reader, depth + 1, form); problem != "" {
				return problem
			}
		}
	case .Described:
		switch form {
		case .Json:
			strings.write_string(builder, "{\"$described\":{\"value\":")
			if problem = lex_write_value(builder, reader, depth + 1, form); problem != "" {
				return problem
			}
			strings.write_string(builder, ",\"description\":")
			if problem = lex_write_value(builder, reader, depth + 1, form); problem != "" {
				return problem
			}
			strings.write_string(builder, "}}")
		case .Lex:
			strings.write_string(builder, "described(")
			if problem = lex_write_value(builder, reader, depth + 1, form); problem != "" {
				return problem
			}
			strings.write_string(builder, ", ")
			if problem = lex_write_value(builder, reader, depth + 1, form); problem != "" {
				return problem
			}
			strings.write_byte(builder, ')')
		}
	case .Flag_Set:
		count, count_refusal := declaration_eval.output_read_u32(reader)
		if count_refusal != .None {
			return lex_read_problem(count_refusal)
		}
		if form == .Json {
			strings.write_string(builder, "{\"$flag_set\":[")
		}
		for index in 0 ..< count {
			name, name_refusal := declaration_eval.output_read_string(reader)
			if name_refusal != .None {
				return lex_read_problem(name_refusal)
			}
			if index > 0 {
				strings.write_string(builder, form == .Json ? "," : " | ")
			}
			if form == .Json {
				write_text(builder, name, .Json)
			} else {
				strings.write_byte(builder, '.')
				strings.write_string(builder, name)
			}
		}
		if form == .Json {
			strings.write_string(builder, "]}")
		}
	}
	return ""
}

@(private = "file")
write_builder :: proc(builder: ^strings.Builder, hash: blake3.Hash, entry: string, form: Value_Form) {
	if entry == "" {
		switch form {
		case .Json:
			strings.write_byte(builder, '"')
			write_hash(builder, hash)
			strings.write_byte(builder, '"')
		case .Lex:
			write_hash(builder, hash)
		}
		return
	}
	switch form {
	case .Json:
		strings.write_string(builder, "{\"$entry\":{\"name\":")
		write_text(builder, entry, .Json)
		strings.write_string(builder, ",\"recipe\":\"")
		write_hash(builder, hash)
		strings.write_string(builder, "\"}}")
	case .Lex:
		strings.write_string(builder, "entry(recipe = ")
		write_hash(builder, hash)
		strings.write_string(builder, ", name = ")
		write_text(builder, entry, .Lex)
		strings.write_byte(builder, ')')
	}
}

is_lex_name :: proc(text: string) -> bool {
	if len(text) == 0 {
		return false
	}
	for ch, index in transmute([]u8)text {
		letter := (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_'
		digit := ch >= '0' && ch <= '9'
		if !letter && !(digit && index > 0) {
			return false
		}
	}
	return true
}

@(private = "file")
write_integer :: proc(builder: ^strings.Builder, value: i64) {
	digits: [32]u8
	strings.write_string(builder, strconv.write_int(digits[:], value, 10))
}

@(private = "file")
write_hash :: proc(builder: ^strings.Builder, hash: blake3.Hash) {
	HEX :: "0123456789abcdef"
	hex := HEX
	strings.write_string(builder, "blake3:")
	for b in hash {
		strings.write_byte(builder, hex[b >> 4])
		strings.write_byte(builder, hex[b & 0x0F])
	}
}

json_string_write :: proc(builder: ^strings.Builder, text: string) {
	HEX :: "0123456789abcdef"
	hex := HEX
	strings.write_byte(builder, '"')
	bytes := transmute([]u8)text
	i := 0
	for i < len(bytes) {
		b := bytes[i]
		if b == 0xE2 && i + 2 < len(bytes) && bytes[i + 1] == 0x80 && (bytes[i + 2] == 0xA8 || bytes[i + 2] == 0xA9) {
			strings.write_string(builder, bytes[i + 2] == 0xA8 ? "\\u2028" : "\\u2029")
			i += 3
			continue
		}
		switch b {
		case '"':
			strings.write_string(builder, "\\\"")
		case '\\':
			strings.write_string(builder, "\\\\")
		case '\n':
			strings.write_string(builder, "\\n")
		case '\r':
			strings.write_string(builder, "\\r")
		case '\t':
			strings.write_string(builder, "\\t")
		case '<':
			strings.write_string(builder, "\\u003c")
		case '>':
			strings.write_string(builder, "\\u003e")
		case '&':
			strings.write_string(builder, "\\u0026")
		case:
			if b < 0x20 || b == 0x7F {
				strings.write_string(builder, "\\u00")
				strings.write_byte(builder, hex[b >> 4])
				strings.write_byte(builder, hex[b & 0x0F])
			} else {
				strings.write_byte(builder, b)
			}
		}
		i += 1
	}
	strings.write_byte(builder, '"')
}

write_text :: proc(builder: ^strings.Builder, text: string, form: Value_Form) {
	switch form {
	case .Json:
		json_string_write(builder, text)
	case .Lex:
		HEX :: "0123456789abcdef"
		hex := HEX
		strings.write_byte(builder, '"')
		for ch in transmute([]u8)text {
			switch {
			case ch == '"':
				strings.write_string(builder, "\\\"")
			case ch == '\\':
				strings.write_string(builder, "\\\\")
			case ch == '$':
				strings.write_string(builder, "\\$")
			case ch < 0x20:
				strings.write_string(builder, "\\u{")
				strings.write_byte(builder, hex[ch >> 4])
				strings.write_byte(builder, hex[ch & 0x0F])
				strings.write_byte(builder, '}')
			case:
				strings.write_byte(builder, ch)
			}
		}
		strings.write_byte(builder, '"')
	}
}
