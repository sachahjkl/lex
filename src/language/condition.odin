// Condition head parsing and value checks for Lex table `where` arguments.
package language

import "lex:schema"

Comparison :: enum u8 {
	Equal            = 0,
	Not_Equal        = 1,
	Less             = 2,
	Less_Or_Equal    = 3,
	Greater          = 4,
	Greater_Or_Equal = 5,
}

@(rodata)
COMPARISON_TEXTS := [Comparison]string {
	.Equal            = "=",
	.Not_Equal        = "!=",
	.Less             = "<",
	.Less_Or_Equal    = "<=",
	.Greater          = ">",
	.Greater_Or_Equal = ">=",
}

Condition :: struct {
	field:      string,
	comparison: Comparison,
	compared:   i64,
	text:       string,
}

Condition_Refusal :: enum u8 {
	None                  = 0,
	No_Field              = 1,
	No_Operator           = 2,
	Lone_Bang             = 3,
	Double_Equal          = 4,
	No_Value              = 5,
	Unknown_Field         = 6,
	Not_Comparable        = 7,
	No_Order              = 8,
	Member_Is_A_Name      = 9,
	Unknown_Member        = 10,
	Wrong_Kind            = 11,
	Negative_For_Unsigned = 12,
	Out_Of_Field          = 13,
	Too_Many              = 14,
}

Condition_Head :: struct {
	field:       string,
	comparison:  Comparison,
	value_start: int,
}

comparison_at :: proc "contextless" (text: string, place: int) -> (comparison: Comparison, end: int, refusal: Condition_Refusal) {
	if place < 0 || place >= len(text) {
		return .Equal, place, .No_Operator
	}
	second := place + 1 < len(text) ? text[place + 1] : 0
	switch text[place] {
	case '=':
		if second == '=' {
			return .Equal, place, .Double_Equal
		}
		return .Equal, place + 1, .None
	case '!':
		if second == '=' {
			return .Not_Equal, place + 2, .None
		}
		return .Equal, place, .Lone_Bang
	case '<':
		if second == '=' {
			return .Less_Or_Equal, place + 2, .None
		}
		return .Less, place + 1, .None
	case '>':
		if second == '=' {
			return .Greater_Or_Equal, place + 2, .None
		}
		return .Greater, place + 1, .None
	}
	return .Equal, place, .No_Operator
}

@(private = "file")
condition_value_follows :: proc "contextless" (text: string, token: Token) -> bool {
	if token.kind == .None {
		return false
	}
	return !(token.kind == .Operator && (text[token.start] == ')' || text[token.start] == ','))
}

condition_head_read :: proc "contextless" (text: string, place: int) -> (head: Condition_Head, refusal: Condition_Refusal) {
	field := token_next(text, place)
	if field.kind != .Name {
		return {}, .No_Field
	}
	head.field = text[field.start:field.end]
	operator := token_next(text, field.end)
	if operator.kind != .Operator {
		return head, .No_Operator
	}
	end: int
	head.comparison, end, refusal = comparison_at(text, operator.start)
	if refusal != .None {
		return head, refusal
	}
	head.value_start = end
	if !condition_value_follows(text, token_next(text, end)) {
		return head, .No_Value
	}
	return head, .None
}

condition_value_check :: proc "contextless" (item: schema.Field, kind: schema.Type, value: i64) -> Condition_Refusal {
	type, type_ok := schema.field_type(item)
	if !type_ok {
		return .Not_Comparable
	}
	switch type {
	case .Text:
		return kind == .Text ? .None : .Wrong_Kind
	case .Integer:
		if kind != .Integer {
			return .Wrong_Kind
		}
		if item.unsigned && value < 0 {
			return .Negative_For_Unsigned
		}
		return schema.field_integer_fits(item, value) ? .None : .Out_Of_Field
	case .Handle:
		if kind != .Integer {
			return .Wrong_Kind
		}
		return value >= 0 && value <= i64(max(u32)) ? .None : .Out_Of_Field
	case .Bytes:
		if fk, fk_ok := schema.field_kind(item); fk_ok && fk == .Text_View {
			return kind == .Text ? .None : .Wrong_Kind
		}
	case .None, .Record, .Table, .Enum, .Enum_Set:
	}
	return .Not_Comparable
}
