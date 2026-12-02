// Host record, enum, metadata, and error schema descriptions for standalone Lex.
//
// Zero-allocation binary schema format describing typed host records and closed
// enums for console-mode commands and record literals, plus the closed metadata
// enums (Subject, Module_Category) and Error_Record structure.
package schema

import "base:intrinsics"
import "lex:units"

PARAMETER_CAPACITY :: 12
RECORD_SIZE_LIMIT :: 256
ENUM_MEMBER_CAPACITY :: 64
ENUM_MEMBER_NAME_CAPACITY :: 31
ENUM_SET_MEMBER_VALUE_MOST :: 63

SCHEMA_MAGIC :: [8]u8{'L', 'E', 'X', 'S', 'C', 'H', 'M', 0}
SCHEMA_VERSION :: u32(1)

Module_Category :: enum u8 {
	None           = 0,
	Application    = 1,
	System_Tool    = 2,
	Developer_Tool = 3,
	Service        = 4,
	Library        = 5,
	Demonstration  = 6,
	Test           = 7,
}

Subject :: enum u8 {
	Graphics  = 0,
	Text      = 1,
	Network   = 2,
	Storage   = 3,
	Security  = 4,
	Processes = 5,
	Memory    = 6,
	Time      = 7,
	Sound     = 8,
	Input     = 9,
	Faults    = 10,
	Kernel    = 11,
}

Subjects :: bit_set[Subject; u16]
#assert(size_of(Subjects) == 2)

Type :: enum u8 {
	None     = 0,
	Integer  = 1,
	Text     = 2,
	Record   = 3,
	Handle   = 4,
	Table    = 5,
	Bytes    = 6,
	Enum     = 7,
	Enum_Set = 8,
}

type_of_word :: proc "contextless" (word: u8) -> (type: Type, ok: bool) {
	return units.member_of_word(Type, u64(word))
}

field_type :: proc "contextless" (item: Field) -> (type: Type, ok: bool) {
	return type_of_word(item.type)
}

field_kind :: proc "contextless" (item: Field) -> (kind: units.Field_Kind, ok: bool) {
	return units.field_kind_of_word(item.kind)
}

field_contract_enum :: proc "contextless" (item: Field) -> (which: units.Contract_Enum, ok: bool) {
	return units.contract_enum_of_word(item.contract_enum)
}

// Structured 7-word host error record.
Error_Record :: struct {
	kind:      i64,
	unit:      i64,
	operation: i64,
	argument:  i64,
	value:     i64,
	limit:     i64,
	found:     i64,
}
#assert(size_of(Error_Record) == 56)

Error_Kind :: enum i64 {
	None       = 0,
	Empty      = 1,
	Too_Long   = 2,
	Too_Small  = 3,
	Bad_Value  = 4,
	Over_Limit = 14,
	Full       = 15,
	Absent     = 17,
	Damaged    = 18,
}

Error_Unit :: enum i64 {
	None   = 0,
	Bytes  = 1,
	Counts = 2,
}

error_make :: proc "contextless" (
	kind: Error_Kind,
	unit: Error_Unit = .None,
	argument: i64 = 0,
	value: i64 = 0,
	limit: i64 = 0,
	found: i64 = 0,
) -> Error_Record {
	return {
		kind     = i64(kind),
		unit     = i64(unit),
		argument = argument,
		value    = value,
		limit    = limit,
		found    = found,
	}
}

Table_Kind :: enum u32 {
	Strings = 0,
	Records = 1,
	Fields  = 2,
	Enums   = 3,
	Members = 4,
}

TABLE_COUNT :: len(Table_Kind)

Table_Entry :: struct {
	offset:      u64,
	count:       u32,
	record_size: u32,
}

Header :: struct {
	magic:   [8]u8,
	version: u32,
	pad:     u32,
	tables:  [Table_Kind]Table_Entry,
}

Record :: struct {
	name_offset: u32,
	name_count:  u32,
	size:        u32,
	first_field: u32,
	field_count: u32,
	reserved:    u32,
}
#assert(size_of(Record) == 24)

Field :: struct {
	name_offset:   u32,
	name_count:    u32,
	offset:        u32,
	type:          u8,
	unsigned:      bool,
	integer_unit:  units.Integer_Unit,
	detail:        u32,
	kind:          u8,
	contract_enum: u8,
	reserved:      [2]u8,
}
#assert(size_of(Field) == 24)

Enum_Type :: struct {
	name_offset:  u32,
	name_count:   u32,
	first_member: u32,
	member_count: u32,
	size:         u8,
	unsigned:     bool,
	reserved:     [6]u8,
}
#assert(size_of(Enum_Type) == 24)

Member :: struct {
	name_offset: u32,
	name_count:  u32,
	value:       i64,
}
#assert(size_of(Member) == 16)

Enum_Problem :: enum u8 {
	None             = 0,
	No_Enum          = 1,
	Bad_Size         = 2,
	Bad_Member_Count = 3,
	Bad_Member_Name  = 4,
	Bad_Member_Value = 5,
}

@(private = "file")
read_at :: proc "contextless" (file: []u8, offset: u64, $T: typeid, size := u64(size_of(T))) -> (value: T, ok: bool) {
	count := min(size, size_of(T))
	if offset > u64(len(file)) || count > u64(len(file)) - offset {
		return {}, false
	}
	intrinsics.mem_copy_non_overlapping(&value, raw_data(file[offset:]), int(count))
	return value, true
}

@(private = "file")
table_of :: proc "contextless" (file: []u8, kind: Table_Kind) -> (entry: Table_Entry, ok: bool) {
	head := read_at(file, 0, Header) or_return
	if head.magic != SCHEMA_MAGIC || head.version != SCHEMA_VERSION {
		return {}, false
	}
	entry = head.tables[kind]
	size := u64(entry.count) * u64(entry.record_size)
	if entry.offset > u64(len(file)) || size > u64(len(file)) - entry.offset {
		return {}, false
	}
	return entry, true
}

@(private = "file")
table_record :: proc "contextless" (file: []u8, kind: Table_Kind, index: u32, $T: typeid) -> (value: T, ok: bool) {
	entry := table_of(file, kind) or_return
	if index >= entry.count || entry.record_size == 0 {
		return {}, false
	}
	return read_at(file, entry.offset + u64(index) * u64(entry.record_size), T, u64(entry.record_size))
}

string_at :: proc "contextless" (file: []u8, offset, count: u32) -> string {
	entry, ok := table_of(file, .Strings)
	if !ok || offset > entry.count || count > entry.count - offset {
		return ""
	}
	return string(file[entry.offset + u64(offset):][:count])
}

field_size :: proc "contextless" (item: Field) -> u32 {
	type, type_ok := field_type(item)
	if !type_ok {
		return 0
	}
	switch type {
	case .Integer:
		switch item.detail {
		case 0:
			return 8
		case 1, 2, 4, 8:
			return item.detail
		}
		return 0
	case .Handle:
		return 4
	case .Text, .Bytes:
		return item.detail <= RECORD_SIZE_LIMIT ? item.detail : 0
	case .None, .Record, .Table, .Enum, .Enum_Set:
	}
	return 0
}

field :: proc "contextless" (file: []u8, of: Record, number: u32) -> (value: Field, ok: bool) {
	if number >= of.field_count || of.first_field == 0 {
		return {}, false
	}
	return table_record(file, .Fields, of.first_field + number, Field)
}

@(private = "file")
record_alignment :: proc "contextless" (file: []u8, of: Record) -> (alignment: u32) {
	alignment = 1
	for number in 0 ..< of.field_count {
		if item, ok := field(file, of, number); ok && (item.type == u8(Type.Integer) || item.type == u8(Type.Handle)) {
			alignment = max(alignment, field_size(item))
		}
	}
	return alignment
}

record_type :: proc "contextless" (file: []u8, index: u32) -> (value: Record, ok: bool) {
	if index == 0 {
		return {}, false
	}
	value = table_record(file, .Records, index, Record) or_return
	if value.size > RECORD_SIZE_LIMIT || value.field_count > RECORD_SIZE_LIMIT / 4 {
		return {}, false
	}
	for number in 0 ..< value.field_count {
		item := field(file, value, number) or_return
		size := field_size(item)
		if size == 0 || item.offset > value.size || size > value.size - item.offset {
			return {}, false
		}
		if item.type == u8(Type.Integer) && item.offset % size != 0 {
			return {}, false
		}
		if item.type == u8(Type.Integer) && !units.integer_unit_valid(item.integer_unit) {
			return {}, false
		}
	}
	if value.size % record_alignment(file, value) != 0 {
		return {}, false
	}
	return value, true
}

records_equal :: proc "contextless" (file: []u8, index: u32, other_file: []u8, other_index: u32) -> bool {
	first := record_type(file, index) or_return
	second := record_type(other_file, other_index) or_return
	if first.size != second.size || first.field_count != second.field_count || string_at(file, first.name_offset, first.name_count) != string_at(other_file, second.name_offset, second.name_count) {
		return false
	}
	for number in 0 ..< first.field_count {
		a := field(file, first, number) or_return
		b := field(other_file, second, number) or_return
		if a.offset != b.offset || a.type != b.type || a.unsigned != b.unsigned || a.detail != b.detail || a.integer_unit != b.integer_unit || a.kind != b.kind || a.contract_enum != b.contract_enum || string_at(file, a.name_offset, a.name_count) != string_at(other_file, b.name_offset, b.name_count) {
			return false
		}
	}
	return true
}

field_integer :: proc "contextless" (record: []u8, item: Field) -> i64 {
	size := field_size(item)
	if item.type != u8(Type.Integer) || u64(item.offset) > u64(len(record)) || u64(size) > u64(len(record)) - u64(item.offset) {
		return 0
	}
	bits: u64
	for index in 0 ..< size {
		bits |= u64(record[item.offset + index]) << (8 * index)
	}
	if !item.unsigned && size < 8 && bits >> (8 * size - 1) & 1 != 0 {
		bits |= ~u64(0) << (8 * size)
	}
	return i64(bits)
}

field_integer_fits :: proc "contextless" (item: Field, value: i64) -> bool {
	size := field_size(item)
	if item.type != u8(Type.Integer) || size == 0 || size == 8 {
		return item.type == u8(Type.Integer) && size == 8
	}
	bits := 8 * u64(size)
	if item.unsigned {
		return value >= 0 && u64(value) < u64(1) << bits
	}
	return value >= -(i64(1) << (bits - 1)) && value < i64(1) << (bits - 1)
}

field_integer_set :: proc "contextless" (record: []u8, item: Field, value: i64) {
	size := field_size(item)
	if item.type != u8(Type.Integer) || u64(item.offset) > u64(len(record)) || u64(size) > u64(len(record)) - u64(item.offset) {
		return
	}
	for index in 0 ..< size {
		record[item.offset + index] = u8(u64(value) >> (8 * index))
	}
}

field_text :: proc "contextless" (record: []u8, item: Field) -> string {
	if item.type != u8(Type.Text) || u64(item.offset) > u64(len(record)) || u64(item.detail) > u64(len(record)) - u64(item.offset) {
		return ""
	}
	bytes := record[item.offset:][:item.detail]
	count := 0
	for count < len(bytes) && bytes[count] != 0 {
		count += 1
	}
	return string(bytes[:count])
}

field_bytes :: proc "contextless" (record: []u8, item: Field) -> []u8 {
	if item.type != u8(Type.Bytes) || u64(item.offset) > u64(len(record)) || u64(item.detail) > u64(len(record)) - u64(item.offset) {
		return nil
	}
	return record[item.offset:][:item.detail]
}

enum_value_fits :: proc "contextless" (size: u8, unsigned: bool, value: i64) -> bool {
	if size == 8 {
		return true
	}
	bits := 8 * u64(size)
	if unsigned {
		return value >= 0 && u64(value) < u64(1) << bits
	}
	return value >= -(i64(1) << (bits - 1)) && value < i64(1) << (bits - 1)
}

enum_member_name_valid :: proc "contextless" (name: string) -> bool {
	if len(name) == 0 || len(name) > ENUM_MEMBER_NAME_CAPACITY || name[0] < 'a' || name[0] > 'z' {
		return false
	}
	for index in 0 ..< len(name) {
		c := name[index]
		if !(c >= 'a' && c <= 'z' || c >= '0' && c <= '9' || c == '_') {
			return false
		}
	}
	return true
}

enum_member :: proc "contextless" (file: []u8, of: Enum_Type, number: u32) -> (value: Member, ok: bool) {
	if number >= of.member_count || of.first_member == 0 {
		return {}, false
	}
	return table_record(file, .Members, of.first_member + number, Member)
}

enum_type :: proc "contextless" (file: []u8, index: u32) -> (value: Enum_Type, problem: Enum_Problem) {
	if index == 0 {
		return {}, .No_Enum
	}
	ok: bool
	value, ok = table_record(file, .Enums, index, Enum_Type)
	if !ok {
		return {}, .No_Enum
	}
	switch value.size {
	case 1, 2, 4, 8:
	case:
		return {}, .Bad_Size
	}
	if value.reserved != {} {
		return {}, .Bad_Size
	}
	members_tbl, tbl_ok := table_of(file, .Members)
	if !tbl_ok || value.member_count == 0 || value.member_count > ENUM_MEMBER_CAPACITY || value.first_member == 0 || u64(value.first_member) + u64(value.member_count) > u64(members_tbl.count) {
		return {}, .Bad_Member_Count
	}
	if len(string_at(file, value.name_offset, value.name_count)) == 0 {
		return {}, .Bad_Member_Name
	}
	for number in 0 ..< value.member_count {
		item, item_ok := enum_member(file, value, number)
		if !item_ok {
			return {}, .Bad_Member_Count
		}
		name := string_at(file, item.name_offset, item.name_count)
		if u32(len(name)) != item.name_count || !enum_member_name_valid(name) {
			return {}, .Bad_Member_Name
		}
		if !enum_value_fits(value.size, value.unsigned, item.value) {
			return {}, .Bad_Member_Value
		}
		for earlier in 0 ..< number {
			other, _ := enum_member(file, value, earlier)
			if string_at(file, other.name_offset, other.name_count) == name {
				return {}, .Bad_Member_Name
			}
			if other.value == item.value {
				return {}, .Bad_Member_Value
			}
		}
	}
	return value, .None
}

enum_name :: proc "contextless" (file: []u8, of: Enum_Type) -> string {
	return string_at(file, of.name_offset, of.name_count)
}

enum_name_of_value :: proc "contextless" (file: []u8, of: Enum_Type, value: i64) -> (name: string, found: bool) {
	for number in 0 ..< of.member_count {
		item := enum_member(file, of, number) or_continue
		if item.value == value {
			return string_at(file, item.name_offset, item.name_count), true
		}
	}
	return "", false
}

enum_value_of_name :: proc "contextless" (file: []u8, of: Enum_Type, name: string) -> (value: i64, found: bool) {
	for number in 0 ..< of.member_count {
		item := enum_member(file, of, number) or_continue
		if string_at(file, item.name_offset, item.name_count) == name {
			return item.value, true
		}
	}
	return 0, false
}

enums_equal :: proc "contextless" (file: []u8, index: u32, other_file: []u8, other_index: u32) -> bool {
	first, first_problem := enum_type(file, index)
	second, second_problem := enum_type(other_file, other_index)
	if first_problem != .None || second_problem != .None {
		return false
	}
	if first.size != second.size || first.unsigned != second.unsigned || first.member_count != second.member_count || enum_name(file, first) != enum_name(other_file, second) {
		return false
	}
	for number in 0 ..< first.member_count {
		a := enum_member(file, first, number) or_return
		b := enum_member(other_file, second, number) or_return
		if a.value != b.value || string_at(file, a.name_offset, a.name_count) != string_at(other_file, b.name_offset, b.name_count) {
			return false
		}
	}
	return true
}

enum_set_values_fit :: proc "contextless" (file: []u8, of: Enum_Type) -> bool {
	for number in 0 ..< of.member_count {
		item := enum_member(file, of, number) or_return
		if item.value < 0 || item.value > ENUM_SET_MEMBER_VALUE_MOST {
			return false
		}
	}
	return true
}

enum_set_bits_fit :: proc "contextless" (file: []u8, of: Enum_Type, bits: u64) -> bool {
	known: u64
	for number in 0 ..< of.member_count {
		item := enum_member(file, of, number) or_return
		if item.value >= 0 && item.value <= ENUM_SET_MEMBER_VALUE_MOST {
			known |= u64(1) << uint(item.value)
		}
	}
	return bits & ~known == 0
}

// ---- Minimal schema writer for tests and host embeddings ----

Member_Description :: struct {
	name:  string,
	value: i64,
}

Enum_Description :: struct {
	name:     string,
	size:     u8,
	unsigned: bool,
	members:  []Member_Description,
}

Field_Description :: struct {
	name:          string,
	offset:        u32,
	type:          Type,
	detail:        u32,
	unsigned:      bool,
	integer_unit:  units.Integer_Unit,
	kind:          units.Field_Kind,
	contract_enum: units.Contract_Enum,
}

Record_Description :: struct {
	name:   string,
	size:   u32,
	fields: []Field_Description,
}

Parts :: struct {
	records: []Record_Description,
	enums:   []Enum_Description,
}

Refusal :: enum u8 {
	None,
	Buffer_Too_Small,
	Bad_Description,
}

Refusal_Record :: struct {
	refusal: Refusal,
	index:   u32,
}

@(private = "file")
align8 :: proc "contextless" (v: int) -> int {
	return (v + 7) & ~int(7)
}

// write encodes records and enums into output in the standalone binary schema format.
write :: proc "contextless" (parts: Parts, output: []u8) -> (written: int, refusal: Refusal_Record) {
	// Measure string bytes (byte 0 is NUL so offset 0 means empty).
	str_bytes := 1
	field_count := 0
	for r in parts.records {
		str_bytes += len(r.name)
		field_count += len(r.fields)
		for f in r.fields {
			str_bytes += len(f.name)
		}
	}
	member_count := 0
	for e in parts.enums {
		str_bytes += len(e.name)
		member_count += len(e.members)
		for m in e.members {
			str_bytes += len(m.name)
		}
	}

	rec_entries := len(parts.records) > 0 ? len(parts.records) + 1 : 0
	fld_entries := field_count > 0 ? field_count + 1 : 0
	enm_entries := len(parts.enums) > 0 ? len(parts.enums) + 1 : 0
	mem_entries := member_count > 0 ? member_count + 1 : 0

	cursor := align8(size_of(Header))
	str_off := cursor
	cursor = align8(cursor + str_bytes)
	rec_off := cursor
	cursor = align8(cursor + rec_entries * size_of(Record))
	fld_off := cursor
	cursor = align8(cursor + fld_entries * size_of(Field))
	enm_off := cursor
	cursor = align8(cursor + enm_entries * size_of(Enum_Type))
	mem_off := cursor
	cursor = align8(cursor + mem_entries * size_of(Member))

	if cursor > len(output) {
		return 0, {refusal = .Buffer_Too_Small}
	}
	for i in 0 ..< cursor {
		output[i] = 0
	}

	str_pos := 1
	put_str :: proc "contextless" (output: []u8, str_off: int, str_pos: ^int, s: string) -> (u32, u32) {
		if len(s) == 0 {
			return 0, 0
		}
		off := u32(str_pos^)
		copy(output[str_off + str_pos^:], transmute([]u8)s)
		str_pos^ += len(s)
		return off, u32(len(s))
	}
	put_val :: proc "contextless" (output: []u8, offset: int, val: $T) {
		v := val
		intrinsics.mem_copy_non_overlapping(raw_data(output[offset:]), &v, size_of(T))
	}

	next_fld := u32(1)
	for r, ri in parts.records {
		name_off, name_cnt := put_str(output, str_off, &str_pos, r.name)
		first_fld := len(r.fields) > 0 ? next_fld : u32(0)
		for f in r.fields {
			fn_off, fn_cnt := put_str(output, str_off, &str_pos, f.name)
			fld := Field{
				name_offset   = fn_off,
				name_count    = fn_cnt,
				offset        = f.offset,
				type          = u8(f.type),
				unsigned      = f.unsigned,
				integer_unit  = f.integer_unit,
				detail        = f.detail,
				kind          = u8(f.kind),
				contract_enum = u8(f.contract_enum),
			}
			put_val(output, fld_off + int(next_fld) * size_of(Field), fld)
			next_fld += 1
		}
		rec := Record{
			name_offset = name_off,
			name_count  = name_cnt,
			size        = r.size,
			first_field = first_fld,
			field_count = u32(len(r.fields)),
		}
		put_val(output, rec_off + (ri + 1) * size_of(Record), rec)
	}

	next_mem := u32(1)
	for e, ei in parts.enums {
		name_off, name_cnt := put_str(output, str_off, &str_pos, e.name)
		first_mem := len(e.members) > 0 ? next_mem : u32(0)
		for m in e.members {
			mn_off, mn_cnt := put_str(output, str_off, &str_pos, m.name)
			mem := Member{
				name_offset = mn_off,
				name_count  = mn_cnt,
				value       = m.value,
			}
			put_val(output, mem_off + int(next_mem) * size_of(Member), mem)
			next_mem += 1
		}
		enm := Enum_Type{
			name_offset  = name_off,
			name_count   = name_cnt,
			first_member = first_mem,
			member_count = u32(len(e.members)),
			size         = e.size,
			unsigned     = e.unsigned,
		}
		put_val(output, enm_off + (ei + 1) * size_of(Enum_Type), enm)
	}

	head := Header{
		magic   = SCHEMA_MAGIC,
		version = SCHEMA_VERSION,
		tables  = {
			.Strings = {offset = u64(str_off), count = u32(str_bytes), record_size = 1},
			.Records = {offset = u64(rec_off), count = u32(rec_entries), record_size = size_of(Record)},
			.Fields  = {offset = u64(fld_off), count = u32(fld_entries), record_size = size_of(Field)},
			.Enums   = {offset = u64(enm_off), count = u32(enm_entries), record_size = size_of(Enum_Type)},
			.Members = {offset = u64(mem_off), count = u32(mem_entries), record_size = size_of(Member)},
		},
	}
	put_val(output, 0, head)
	return cursor, {}
}
