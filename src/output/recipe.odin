// Canonical recipe specifications and domain-separated BLAKE3 recipe hashing
// for standalone Lex declarations.
package output

import "lex:blake3"
import "lex:tree"
import "lex:units"

RECIPE_HASH_DOMAIN :: "modus recipe v2"
MODULE_BUILDER_DOMAIN :: "modus builder module v1"

MAX_ENTRY_NAME_BYTES :: 64
MAX_RECIPE_INPUTS :: 256
MAX_RECIPE_ARG_BYTES :: 64 * 1024
SOURCE_DATE_FIELD :: "source_date"
ENTRY_NAMES_INLINE :: 4

INPUT_FIELD_BYTES_MOST :: 4 + MAX_ENTRY_NAME_BYTES + 1 + blake3.HASH_SIZE
MAX_RECIPE_ARGUMENT_VALUE_BYTES :: MAX_RECIPE_ARG_BYTES + MAX_RECIPE_INPUTS * INPUT_FIELD_BYTES_MOST
#assert(MAX_RECIPE_ARGUMENT_VALUE_BYTES == 91392)

Cache_Object_Kind :: enum u8 {
	Blob = 1,
	Tree = 2,
}

cache_object_kind_of_word :: proc "contextless" (word: u64) -> (kind: Cache_Object_Kind, ok: bool) {
	return units.member_of_word(Cache_Object_Kind, word)
}

Recipe_Input_Source :: enum u8 {
	Object       = 0,
	Output_Entry = 1,
}

recipe_input_source_of_word :: proc "contextless" (word: u64) -> (source: Recipe_Input_Source, ok: bool) {
	return units.member_of_word(Recipe_Input_Source, word)
}

Recipe_Refusal :: enum u8 {
	None                  = 0,
	Zero_Builder_Hash     = 1,
	Bad_Output_Kind       = 2,
	Bad_Build_Mode        = 3,
	Too_Many_Inputs       = 4,
	Invalid_Input_Name    = 5,
	Zero_Input_Hash       = 6,
	Duplicate_Input       = 7,
	Bad_Input_Kind        = 8,
	Arguments_Too_Large   = 9,
	Nonzero_Padding       = 10,
	Buffer_Too_Small      = 11,
	Untyped_Hash          = 27,
	Nested_Input          = 28,
	Not_A_Recipe          = 29,
	Damaged_Recipe        = 30,
	Unsupported_Argument  = 31,
	Memory_Past_Bound     = 38,
}

recipe_refusal_words :: proc "contextless" (refusal: Recipe_Refusal) -> string {
	switch refusal {
	case .None:
		return "no refusal"
	case .Zero_Builder_Hash:
		return "the builder has a zero hash"
	case .Bad_Output_Kind:
		return "the output kind is no kind"
	case .Bad_Build_Mode:
		return "the build mode is no mode"
	case .Too_Many_Inputs:
		return "more inputs than a recipe holds"
	case .Invalid_Input_Name:
		return "an input has a name that a tree refuses"
	case .Zero_Input_Hash:
		return "an input has a zero hash"
	case .Duplicate_Input:
		return "two inputs have one name"
	case .Bad_Input_Kind:
		return "an input kind is no kind"
	case .Arguments_Too_Large:
		return "the arguments pass the bytes of a recipe"
	case .Nonzero_Padding:
		return "the padding of the record is not zero"
	case .Buffer_Too_Small:
		return "the buffer is too small"
	case .Untyped_Hash:
		return "a bare hash names no input: use here() or module(...)"
	case .Nested_Input:
		return "a tree or a module below the first level of the arguments"
	case .Not_A_Recipe:
		return "the value is not a recipe"
	case .Damaged_Recipe:
		return "the recipe does not decode"
	case .Unsupported_Argument:
		return "an argument of a kind that a recipe does not take"
	case .Memory_Past_Bound:
		return "the build needs more memory than the budget allows"
	}
	return "unknown recipe refusal"
}

Entry_Name :: struct {
	length: u8,
	bytes:  [MAX_ENTRY_NAME_BYTES]u8,
}

Entry_Name_Table :: struct {
	inline:         [ENTRY_NAMES_INLINE]Entry_Name,
	arena:          []Entry_Name,
	count:          u32,
	grow:           proc "contextless" (data: rawptr, current: []Entry_Name, minimum: int) -> (grown: []Entry_Name, ok: bool),
	grow_data:      rawptr,
	names_in_arena: u64,
}

Recipe_Input :: struct {
	name_bytes:  [MAX_ENTRY_NAME_BYTES]u8,
	name_length: u8,
	kind:        Cache_Object_Kind,
	source:      Recipe_Input_Source,
	entry:       u32,
	hash:        blake3.Hash,
}

Recipe_Spec :: struct {
	builder_hash:       blake3.Hash,
	builder_source:     Recipe_Input_Source,
	builder_entry:      u32,
	entry_names:        ^Entry_Name_Table,
	output_kind:        Cache_Object_Kind,
	source_date_unix:   u64,
	output_block_limit: u64,
	input_count:        u32,
	inputs:             [MAX_RECIPE_INPUTS]Recipe_Input,
	arguments_length:   u32,
	arguments:          [MAX_RECIPE_ARG_BYTES]u8,
}

module_builder_hash :: proc "contextless" () -> blake3.Hash {
	return blake3.derive_key(MODULE_BUILDER_DOMAIN, nil)
}

@(private = "file")
hash_is_zero :: proc "contextless" (h: blake3.Hash) -> bool {
	return h == {}
}

@(private = "file")
bytes_equal :: proc "contextless" (a, b: []u8) -> bool {
	if len(a) != len(b) {
		return false
	}
	for i in 0 ..< len(a) {
		if a[i] != b[i] {
			return false
		}
	}
	return true
}

@(private = "file")
compare_bytes :: proc "contextless" (a, b: []u8) -> int {
	for i in 0 ..< min(len(a), len(b)) {
		if a[i] != b[i] {
			return a[i] < b[i] ? -1 : 1
		}
	}
	if len(a) < len(b) {
		return -1
	}
	if len(a) > len(b) {
		return 1
	}
	return 0
}

entry_name_text :: proc "contextless" (table: ^Entry_Name_Table, number: u32) -> (name: string, ok: bool) {
	if table == nil || number == 0 || number > table.count {
		return "", false
	}
	slot: ^Entry_Name
	if number <= ENTRY_NAMES_INLINE {
		slot = &table.inline[number - 1]
	} else {
		place := int(number) - 1 - ENTRY_NAMES_INLINE
		if place >= len(table.arena) {
			return "", false
		}
		slot = &table.arena[place]
	}
	return string(slot.bytes[:min(int(slot.length), MAX_ENTRY_NAME_BYTES)]), true
}

entry_name_number :: proc "contextless" (table: ^Entry_Name_Table, name: string) -> (number: u32, refusal: Recipe_Refusal) {
	raw := transmute([]u8)name
	if len(raw) > MAX_ENTRY_NAME_BYTES || tree.tree_name_validate(raw) != .None {
		return 0, .Invalid_Input_Name
	}
	if table == nil {
		return 0, .Buffer_Too_Small
	}
	for index in 1 ..= table.count {
		if known, _ := entry_name_text(table, index); known == name {
			return index, .None
		}
	}
	slot: ^Entry_Name
	if table.count < ENTRY_NAMES_INLINE {
		slot = &table.inline[table.count]
	} else {
		place := int(table.count) - ENTRY_NAMES_INLINE
		if place >= len(table.arena) {
			if table.grow == nil {
				return 0, .Buffer_Too_Small
			}
			grown, ok := table.grow(table.grow_data, table.arena, max(place + 1, 2 * len(table.arena)))
			if !ok || len(grown) <= place {
				return 0, .Memory_Past_Bound
			}
			table.arena = grown
		}
		slot = &table.arena[place]
		table.names_in_arena += 1
	}
	slot^ = {length = u8(len(raw))}
	copy(slot.bytes[:], raw)
	table.count += 1
	return table.count, .None
}

@(private = "file")
Entry_Names_Mark :: struct {
	count:          u32,
	names_in_arena: u64,
}

@(private = "file")
entry_names_mark :: proc "contextless" (table: ^Entry_Name_Table) -> Entry_Names_Mark {
	if table == nil {
		return {}
	}
	return {count = table.count, names_in_arena = table.names_in_arena}
}

@(private = "file")
entry_names_restore :: proc "contextless" (table: ^Entry_Name_Table, mark: Entry_Names_Mark) {
	if table == nil {
		return
	}
	table.count = mark.count
	table.names_in_arena = mark.names_in_arena
}

recipe_input_make :: proc "contextless" (name: string, kind: Cache_Object_Kind, hash: blake3.Hash) -> (input: Recipe_Input, refusal: Recipe_Refusal) {
	if _, kind_ok := cache_object_kind_of_word(u64(kind)); !kind_ok {
		return {}, .Bad_Input_Kind
	}
	if hash_is_zero(hash) {
		return {}, .Zero_Input_Hash
	}
	raw := transmute([]u8)name
	if tree.tree_name_validate(raw) != .None {
		return {}, .Invalid_Input_Name
	}
	copy(input.name_bytes[:len(raw)], raw)
	input.name_length = u8(len(raw))
	input.kind = kind
	input.source = .Object
	input.hash = hash
	return input, .None
}

recipe_input_entry_name :: proc "contextless" (names: ^Entry_Name_Table, input: ^Recipe_Input) -> string {
	name, _ := entry_name_text(names, input.entry)
	return name
}

recipe_builder_entry_name :: proc "contextless" (spec: ^Recipe_Spec) -> string {
	name, _ := entry_name_text(spec.entry_names, spec.builder_entry)
	return name
}

@(private = "file")
entry_name_check :: proc "contextless" (names: ^Entry_Name_Table, source: Recipe_Input_Source, entry: u32) -> Recipe_Refusal {
	if _, source_ok := recipe_input_source_of_word(u64(source)); !source_ok {
		return .Bad_Input_Kind
	}
	switch source {
	case .Object:
		if entry != 0 {
			return .Invalid_Input_Name
		}
	case .Output_Entry:
		if _, named := entry_name_text(names, entry); !named {
			return .Invalid_Input_Name
		}
	}
	return .None
}

@(private = "file")
recipe_validate_non_entries :: proc "contextless" (spec: ^Recipe_Spec) -> (refusal: Recipe_Refusal, bad_index: u32) {
	if spec == nil || hash_is_zero(spec.builder_hash) {
		return .Zero_Builder_Hash, 0
	}
	if _, source_ok := recipe_input_source_of_word(u64(spec.builder_source)); !source_ok {
		return .Bad_Input_Kind, 0
	}
	if _, out_ok := cache_object_kind_of_word(u64(spec.output_kind)); !out_ok {
		return .Bad_Output_Kind, 0
	}
	if spec.input_count > MAX_RECIPE_INPUTS {
		return .Too_Many_Inputs, 0
	}
	if spec.arguments_length > MAX_RECIPE_ARG_BYTES {
		return .Arguments_Too_Large, 0
	}
	for pad in spec.arguments[spec.arguments_length:] {
		if pad != 0 {
			return .Nonzero_Padding, 0
		}
	}
	for index in u32(0) ..< spec.input_count {
		input := &spec.inputs[index]
		if int(input.name_length) == 0 || int(input.name_length) > MAX_ENTRY_NAME_BYTES {
			return .Invalid_Input_Name, index
		}
		if tree.tree_name_validate(input.name_bytes[:input.name_length]) != .None {
			return .Invalid_Input_Name, index
		}
		for pad in input.name_bytes[input.name_length:] {
			if pad != 0 {
				return .Nonzero_Padding, index
			}
		}
		if _, kind_ok := cache_object_kind_of_word(u64(input.kind)); !kind_ok {
			return .Bad_Input_Kind, index
		}
		if _, source_ok := recipe_input_source_of_word(u64(input.source)); !source_ok {
			return .Bad_Input_Kind, index
		}
		if hash_is_zero(input.hash) {
			return .Zero_Input_Hash, index
		}
		for earlier in u32(0) ..< index {
			prev := &spec.inputs[earlier]
			if bytes_equal(prev.name_bytes[:prev.name_length], input.name_bytes[:input.name_length]) {
				return .Duplicate_Input, index
			}
		}
	}
	return .None, 0
}

recipe_validate :: proc "contextless" (spec: ^Recipe_Spec) -> (refusal: Recipe_Refusal, bad_index: u32) {
	if non_entry_refusal, idx := recipe_validate_non_entries(spec); non_entry_refusal != .None {
		return non_entry_refusal, idx
	}
	if builder_refusal := entry_name_check(spec.entry_names, spec.builder_source, spec.builder_entry); builder_refusal != .None {
		return builder_refusal, 0
	}
	for index in u32(0) ..< spec.input_count {
		input := &spec.inputs[index]
		if entry_refusal := entry_name_check(spec.entry_names, input.source, input.entry); entry_refusal != .None {
			return entry_refusal, index
		}
	}
	return .None, 0
}

@(private = "file")
sort_recipe_input_indices :: proc "contextless" (spec: ^Recipe_Spec, order: ^[MAX_RECIPE_INPUTS]u32) {
	for index in u32(0) ..< spec.input_count {
		order[index] = index
	}
	for i in u32(1) ..< spec.input_count {
		key_index := order[i]
		key_name := spec.inputs[key_index].name_bytes[:spec.inputs[key_index].name_length]
		j := int(i) - 1
		for j >= 0 {
			cur := &spec.inputs[order[j]]
			if compare_bytes(cur.name_bytes[:cur.name_length], key_name) <= 0 {
				break
			}
			order[j + 1] = order[j]
			j -= 1
		}
		order[j + 1] = key_index
	}
}

@(private = "file")
hash_byte :: proc "contextless" (hasher: ^blake3.Hasher, value: u8) {
	bytes := [1]u8{value}
	blake3.hasher_update(hasher, bytes[:])
}

@(private = "file")
hash_u32 :: proc "contextless" (hasher: ^blake3.Hasher, value: u32) {
	bytes := transmute([4]u8)u32le(value)
	blake3.hasher_update(hasher, bytes[:])
}

@(private = "file")
hash_u64 :: proc "contextless" (hasher: ^blake3.Hasher, value: u64) {
	bytes := transmute([8]u8)u64le(value)
	blake3.hasher_update(hasher, bytes[:])
}

recipe_hash :: proc "contextless" (spec: ^Recipe_Spec) -> (digest: blake3.Hash, refusal: Recipe_Refusal) {
	validation_refusal, _ := recipe_validate(spec)
	if validation_refusal != .None {
		return {}, validation_refusal
	}
	order: [MAX_RECIPE_INPUTS]u32
	sort_recipe_input_indices(spec, &order)

	hasher := blake3.hasher_make_derive_key(RECIPE_HASH_DOMAIN)
	builder_entry := recipe_builder_entry_name(spec)
	hash_byte(&hasher, u8(spec.builder_source))
	blake3.hasher_update(&hasher, spec.builder_hash[:])
	hash_u32(&hasher, u32(len(builder_entry)))
	blake3.hasher_update(&hasher, transmute([]u8)builder_entry)
	hash_byte(&hasher, u8(spec.output_kind))
	hash_u64(&hasher, spec.source_date_unix)
	hash_u64(&hasher, spec.output_block_limit)
	hash_u32(&hasher, spec.input_count)
	for pos in u32(0) ..< spec.input_count {
		input := &spec.inputs[order[pos]]
		hash_u32(&hasher, u32(input.name_length))
		blake3.hasher_update(&hasher, input.name_bytes[:input.name_length])
		hash_byte(&hasher, u8(input.kind))
		entry := recipe_input_entry_name(spec.entry_names, input)
		hash_byte(&hasher, u8(input.source))
		blake3.hasher_update(&hasher, input.hash[:])
		hash_u32(&hasher, u32(len(entry)))
		blake3.hasher_update(&hasher, transmute([]u8)entry)
	}
	hash_u32(&hasher, spec.arguments_length)
	blake3.hasher_update(&hasher, spec.arguments[:spec.arguments_length])
	return blake3.hasher_finish(&hasher), .None
}

recipe_spec_of_arguments :: proc "contextless" (builder: blake3.Hash, builder_entry: string, arguments: []u8, spec: ^Recipe_Spec) -> Recipe_Refusal {
	if spec == nil {
		return .Buffer_Too_Small
	}
	names := spec.entry_names
	mark := entry_names_mark(names)
	refusal := spec_of_arguments(builder, builder_entry, arguments, spec)
	if refusal != .None {
		entry_names_restore(names, mark)
		spec^ = {}
		spec.entry_names = names
	}
	return refusal
}

@(private = "file")
spec_of_arguments :: proc "contextless" (builder: blake3.Hash, builder_entry: string, arguments: []u8, spec: ^Recipe_Spec) -> Recipe_Refusal {
	names := spec.entry_names
	spec^ = {}
	spec.entry_names = names
	if hash_is_zero(builder) {
		return .Zero_Builder_Hash
	}
	if len(builder_entry) > 0 {
		raw_entry := transmute([]u8)builder_entry
		if len(raw_entry) > MAX_ENTRY_NAME_BYTES || tree.tree_name_validate(raw_entry) != .None {
			return .Invalid_Input_Name
		}
		spec.builder_source = .Output_Entry
	} else {
		spec.builder_source = .Object
	}
	spec.builder_hash = builder
	spec.output_kind = .Tree

	whole := Output_Reader{bytes = arguments}
	if output_skip_value(&whole, 0) != .None || whole.offset != len(arguments) {
		return .Damaged_Recipe
	}

	reader := Output_Reader{bytes = arguments}
	if tag, refusal := output_read_tag(&reader); refusal != .None || tag != .Record {
		return refusal != .None ? .Damaged_Recipe : .Not_A_Recipe
	}
	field_count, count_refusal := output_read_u32(&reader)
	if count_refusal != .None {
		return .Damaged_Recipe
	}
	fields_start := reader.offset

	input_entry_names: [MAX_RECIPE_INPUTS]string
	other_count: u32
	for _ in 0 ..< field_count {
		name, name_refusal := output_read_string(&reader)
		if name_refusal != .None {
			return .Damaged_Recipe
		}
		value_start := reader.offset
		tag, tag_refusal := output_read_tag(&reader)
		if tag_refusal != .None {
			return .Damaged_Recipe
		}
		if name == SOURCE_DATE_FIELD && tag != .Integer {
			return .Unsupported_Argument
		}
		switch tag {
		case .Tree_Ref, .Module_Ref:
			hash, hash_refusal := output_read_hash(&reader)
			if hash_refusal != .None {
				return .Damaged_Recipe
			}
			if spec.input_count >= MAX_RECIPE_INPUTS {
				return .Too_Many_Inputs
			}
			kind := tag == .Tree_Ref ? Cache_Object_Kind.Tree : Cache_Object_Kind.Blob
			input, input_refusal := recipe_input_make(name, kind, hash)
			if input_refusal != .None {
				return input_refusal
			}
			spec.inputs[spec.input_count] = input
			spec.input_count += 1
		case .Entry_Ref:
			recipe, hash_refusal := output_read_hash(&reader)
			entry, entry_refusal := output_read_string(&reader)
			if hash_refusal != .None || entry_refusal != .None {
				return .Damaged_Recipe
			}
			if spec.input_count >= MAX_RECIPE_INPUTS {
				return .Too_Many_Inputs
			}
			input, input_refusal := recipe_input_make(name, .Blob, recipe)
			if input_refusal != .None {
				return input_refusal
			}
			raw_entry := transmute([]u8)entry
			if len(raw_entry) == 0 || len(raw_entry) > MAX_ENTRY_NAME_BYTES || tree.tree_name_validate(raw_entry) != .None {
				return .Invalid_Input_Name
			}
			input.source = .Output_Entry
			input_entry_names[spec.input_count] = entry
			spec.inputs[spec.input_count] = input
			spec.input_count += 1
		case .Hash:
			return .Untyped_Hash
		case .Integer, .Integer_Unit, .Boolean, .Text, .Member, .Flag_Set, .Record, .List, .Recipe_Ref, .Follow_Ref, .Store_Ref, .Plan, .Lexicon, .Declaration_Ref, .Described:
			reader.offset = value_start
			if refusal := argument_value_check(&reader, 0); refusal != .None {
				return refusal
			}
			if tag == .Integer && name == SOURCE_DATE_FIELD {
				date_reader := Output_Reader{bytes = arguments, offset = value_start + 1}
				date, date_refusal := output_read_i64(&date_reader)
				if date_refusal != .None {
					return .Damaged_Recipe
				}
				if date < 0 {
					return .Unsupported_Argument
				}
				spec.source_date_unix = u64(date)
			}
			other_count += 1
		}
	}

	writer := Output_Writer{buffer = spec.arguments[:]}
	output_write_u8(&writer, u8(Value_Tag.Record))
	output_write_u32(&writer, other_count)
	reader.offset = fields_start
	for _ in 0 ..< field_count {
		name_start := reader.offset
		if _, refusal := output_read_string(&reader); refusal != .None {
			return .Damaged_Recipe
		}
		value_start := reader.offset
		tag, tag_refusal := output_read_tag(&reader)
		if tag_refusal != .None {
			return .Damaged_Recipe
		}
		reader.offset = value_start
		if output_skip_value(&reader, 1) != .None {
			return .Damaged_Recipe
		}
		if tag == .Tree_Ref || tag == .Module_Ref || tag == .Entry_Ref {
			continue
		}
		output_write_bytes(&writer, arguments[name_start:reader.offset])
	}
	if writer.overflow {
		return .Arguments_Too_Large
	}
	spec.arguments_length = u32(writer.written)
	if non_entry_refusal, _ := recipe_validate_non_entries(spec); non_entry_refusal != .None {
		return non_entry_refusal
	}
	if spec.builder_source == .Output_Entry {
		spec.builder_entry = entry_name_number(names, builder_entry) or_return
	}
	for index in 0 ..< int(spec.input_count) {
		if spec.inputs[index].source == .Output_Entry {
			spec.inputs[index].entry = entry_name_number(names, input_entry_names[index]) or_return
		}
	}
	refusal, _ := recipe_validate(spec)
	return refusal
}

@(private = "file")
argument_value_check :: proc "contextless" (reader: ^Output_Reader, depth: int) -> Recipe_Refusal {
	if depth >= OUTPUT_DEPTH_LIMIT {
		return .Damaged_Recipe
	}
	tag, tag_refusal := output_read_tag(reader)
	if tag_refusal != .None {
		return .Damaged_Recipe
	}
	switch tag {
	case .Integer, .Integer_Unit, .Boolean, .Text, .Member, .Flag_Set:
		reader.offset -= 1
		if output_skip_value(reader, depth) != .None {
			return .Damaged_Recipe
		}
		return .None
	case .Hash:
		return .Untyped_Hash
	case .Tree_Ref, .Module_Ref, .Entry_Ref:
		return .Nested_Input
	case .Recipe_Ref, .Follow_Ref, .Store_Ref, .Plan, .Lexicon, .Declaration_Ref, .Described:
		return .Unsupported_Argument
	case .List:
		count, count_refusal := output_read_u32(reader)
		if count_refusal != .None {
			return .Damaged_Recipe
		}
		for _ in 0 ..< count {
			if refusal := argument_value_check(reader, depth + 1); refusal != .None {
				return refusal
			}
		}
		return .None
	case .Record:
		count, count_refusal := output_read_u32(reader)
		if count_refusal != .None {
			return .Damaged_Recipe
		}
		for _ in 0 ..< count {
			if _, name_refusal := output_read_string(reader); name_refusal != .None {
				return .Damaged_Recipe
			}
			if refusal := argument_value_check(reader, depth + 1); refusal != .None {
				return refusal
			}
		}
		return .None
	}
	return .Damaged_Recipe
}

recipe_spec_of_output :: proc "contextless" (output_bytes: []u8, spec: ^Recipe_Spec) -> (hash: blake3.Hash, refusal: Recipe_Refusal) {
	if spec == nil {
		return {}, .Buffer_Too_Small
	}
	names := spec.entry_names
	hash, refusal = spec_of_output(output_bytes, spec)
	if refusal != .None {
		spec^ = {}
		spec.entry_names = names
		return {}, refusal
	}
	return hash, .None
}

@(private = "file")
spec_of_output :: proc "contextless" (output_bytes: []u8, spec: ^Recipe_Spec) -> (hash: blake3.Hash, refusal: Recipe_Refusal) {
	names := spec.entry_names
	spec^ = {}
	spec.entry_names = names
	header, header_refusal := output_validate(output_bytes)
	if header_refusal != .None {
		return {}, .Damaged_Recipe
	}
	if header.status != .Ok {
		return {}, .Not_A_Recipe
	}
	_, reader, reader_refusal := output_read_header(output_bytes)
	if reader_refusal != .None {
		return {}, .Damaged_Recipe
	}
	tag, tag_refusal := output_read_tag(&reader)
	if tag_refusal != .None {
		return {}, .Damaged_Recipe
	}
	has_description := false
	if tag == .Described {
		has_description = true
		tag, tag_refusal = output_read_tag(&reader)
		if tag_refusal != .None {
			return {}, .Damaged_Recipe
		}
	}
	if tag != .Recipe_Ref {
		return {}, .Not_A_Recipe
	}
	written, written_refusal := output_read_hash(&reader)
	builder, builder_refusal := output_read_hash(&reader)
	builder_entry, builder_entry_refusal := output_read_string(&reader)
	if written_refusal != .None || builder_refusal != .None || builder_entry_refusal != .None {
		return {}, .Damaged_Recipe
	}
	arguments_start := reader.offset
	if output_skip_value(&reader, 1) != .None {
		return {}, .Damaged_Recipe
	}
	arguments_end := reader.offset
	if has_description {
		if output_skip_value(&reader, 1) != .None {
			return {}, .Damaged_Recipe
		}
	}
	if reader.offset != len(output_bytes) {
		return {}, .Damaged_Recipe
	}
	if refusal = recipe_spec_of_arguments(builder, builder_entry, output_bytes[arguments_start:arguments_end], spec); refusal != .None {
		return {}, refusal
	}
	hash, refusal = recipe_hash(spec)
	if refusal != .None {
		return {}, refusal
	}
	if hash != written {
		return {}, .Damaged_Recipe
	}
	return hash, .None
}
