@tool
class_name OpenUILang
extends RefCounted
## A GDScript port of @openuidev/lang-core's parser.
##
## Parses OpenUI Lang (`identifier = Expression`, one statement per line) into
## an AST that a renderer can walk. Tolerates partial input, so the same parser
## works on a streamed response that has not finished arriving yet.

## Token kinds. Mirrors the reference lexer enum.
enum T {
	NEWLINE, LPAREN, RPAREN, LBRACK, RBRACK, LBRACE, RBRACE,
	COMMA, COLON, EQUALS, TRUE, FALSE, NULL, EOF,
	STR, NUM, IDENT, TYPE,
	STATEVAR, DOT, PLUS, MINUS, STAR, SLASH, PERCENT,
	EQEQ, NOTEQ, GREATER, LESS, GREATEREQ, LESSEQ, AND, OR, NOT, QUESTION,
	BUILTIN,
}


class Token:
	var t: int
	var v: Variant
	var start: int

	func _init(kind: int, value: Variant = null, offset: int = -1) -> void:
		t = kind
		v = value
		start = offset

	func _to_string() -> String:
		return "Token(%s, %s)" % [T.keys()[t], v]


## A statement: `id = expression`.
class Stmt:
	var id: String
	var id_is_state: bool
	var tokens: Array
	var start: int
	var end: int

	func _init(p_id: String, p_state: bool, p_tokens: Array, p_start: int = -1, p_end: int = -1) -> void:
		id = p_id
		id_is_state = p_state
		tokens = p_tokens
		start = p_start
		end = p_end


## Diagnose strings so callers can surface them.
class LangError:
	var code: String
	var message: String
	var severity: String

	func _init(p_code: String, p_message: String, p_severity: String = "error") -> void:
		code = p_code
		message = p_message
		severity = p_severity

	func _to_dict() -> Dictionary:
		return {"code": code, "message": message, "severity": severity}


func _is_ws(c: String) -> bool:
	return c == " " or c == "\t" or c == "\r"


func _is_digit(c: String) -> bool:
	return c >= "0" and c <= "9"


func _is_ident_start(c: String) -> bool:
	return (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or c == "_"


func _is_ident_char(c: String) -> bool:
	return _is_ident_start(c) or _is_digit(c)


## Lex a source string into tokens. Never throws: unknown characters are skipped.
func lex(src: String) -> Array:
	var out: Array = []
	var i := 0
	var n := src.length()

	while i < n:
		var c := src[i]

		if c == "\n":
			out.append(Token.new(T.NEWLINE, null, i))
			i += 1
			continue
		if _is_ws(c):
			i += 1
			continue

		# comment: # to end of line
		if c == "#":
			while i < n and src[i] != "\n":
				i += 1
			continue

		# string, double or single quoted
		if c == "\"" or c == "'":
			var quote := c
			var buf := ""
			var start := i
			i += 1
			while i < n:
				var ch := src[i]
				if ch == "\\" and i + 1 < n:
					var esc := src[i + 1]
					match esc:
						"n": buf += "\n"
						"t": buf += "\t"
						"\"": buf += "\""
						"'": buf += "'"
						"\\": buf += "\\"
						_: buf += esc
					i += 2
					continue
				if ch == quote:
					i += 1
					break
				buf += ch
				i += 1
			out.append(Token.new(T.STR, buf, start))
			continue

		# number: digits with optional single decimal point
		if _is_digit(c) or (c == "-" and i + 1 < n and _is_digit(src[i + 1])):
			var start2 := i
			if c == "-":
				i += 1
			while i < n and _is_digit(src[i]):
				i += 1
			if i < n and src[i] == "." and i + 1 < n and _is_digit(src[i + 1]):
				i += 1
				while i < n and _is_digit(src[i]):
					i += 1
			out.append(Token.new(T.NUM, src.substr(start2, i - start2).to_float(), start2))
			continue

		# $state
		if c == "$":
			var s3 := i
			i += 1
			var name := ""
			while i < n and _is_ident_char(src[i]):
				name += src[i]
				i += 1
			out.append(Token.new(T.STATEVAR, "$" + name, s3))
			continue

		# @builtin
		if c == "@":
			var s4 := i
			i += 1
			var bname := ""
			while i < n and _is_ident_char(src[i]):
				bname += src[i]
				i += 1
			out.append(Token.new(T.BUILTIN, bname, s4))
			continue

		# identifier or type (PascalCase)
		if _is_ident_start(c):
			var s5 := i
			var ident := ""
			while i < n and _is_ident_char(src[i]):
				ident += src[i]
				i += 1
			match ident:
				"true":
					out.append(Token.new(T.TRUE, null, s5))
					continue
				"false":
					out.append(Token.new(T.FALSE, null, s5))
					continue
				"null":
					out.append(Token.new(T.NULL, null, s5))
					continue
			var first := ident.substr(0, 1)
			var is_type := first == first.to_upper() and first != first.to_lower()
			out.append(Token.new(T.TYPE if is_type else T.IDENT, ident, s5))
			continue

		# punctuation and operators
		var two := src.substr(i, 2)
		match two:
			"==":
				out.append(Token.new(T.EQEQ, null, i)); i += 2; continue
			"!=":
				out.append(Token.new(T.NOTEQ, null, i)); i += 2; continue
			">=":
				out.append(Token.new(T.GREATEREQ, null, i)); i += 2; continue
			"<=":
				out.append(Token.new(T.LESSEQ, null, i)); i += 2; continue
			"&&":
				out.append(Token.new(T.AND, null, i)); i += 2; continue
			"||":
				out.append(Token.new(T.OR, null, i)); i += 2; continue

		match c:
			"(":
				out.append(Token.new(T.LPAREN, null, i))
			")":
				out.append(Token.new(T.RPAREN, null, i))
			"[":
				out.append(Token.new(T.LBRACK, null, i))
			"]":
				out.append(Token.new(T.RBRACK, null, i))
			"{":
				out.append(Token.new(T.LBRACE, null, i))
			"}":
				out.append(Token.new(T.RBRACE, null, i))
			",":
				out.append(Token.new(T.COMMA, null, i))
			":":
				out.append(Token.new(T.COLON, null, i))
			"=":
				out.append(Token.new(T.EQUALS, null, i))
			".":
				out.append(Token.new(T.DOT, null, i))
			"+":
				out.append(Token.new(T.PLUS, null, i))
			"-":
				out.append(Token.new(T.MINUS, null, i))
			"*":
				out.append(Token.new(T.STAR, null, i))
			"/":
				out.append(Token.new(T.SLASH, null, i))
			"%":
				out.append(Token.new(T.PERCENT, null, i))
			">":
				out.append(Token.new(T.GREATER, null, i))
			"<":
				out.append(Token.new(T.LESS, null, i))
			"!":
				out.append(Token.new(T.NOT, null, i))
			"?":
				out.append(Token.new(T.QUESTION, null, i))
		i += 1

	out.append(Token.new(T.EOF, null, n))
	return out


## Close unclosed strings and brackets so partial input parses.
##
## Only the LAST line can be incomplete. Earlier lines are complete statements,
## so a balanced bracket on a finished line must never be reopened by the next.
## Returns {"text": String, "incomplete": bool}.
func auto_close(src: String) -> Dictionary:
	# Find the start of the final line.
	var last_nl := src.rfind("\n")
	var head := ""
	var tail := src
	if last_nl >= 0:
		head = src.substr(0, last_nl + 1)
		tail = src.substr(last_nl + 1)

	var stack: Array = []
	var in_str := ""
	var esc := false
	var i := 0
	var n := tail.length()

	while i < n:
		var c := tail[i]
		if esc:
			esc = false
			i += 1
			continue
		if in_str != "":
			if c == "\\":
				esc = true
			elif c == in_str:
				in_str = ""
			i += 1
			continue
		if c == "\"" or c == "'":
			in_str = c
		elif c == "(" or c == "[" or c == "{":
			stack.push_back(c)
		elif c == ")":
			if stack.size() > 0 and stack[-1] == "(":
				stack.pop_back()
		elif c == "]":
			if stack.size() > 0 and stack[-1] == "[":
				stack.pop_back()
		elif c == "}":
			if stack.size() > 0 and stack[-1] == "{":
				stack.pop_back()
		i += 1

	if in_str == "" and stack.is_empty():
		return {"text": src, "incomplete": false}

	var out := head + tail
	if esc:
		out += "\\"
	if in_str != "":
		out += in_str
	for j in range(stack.size() - 1, -1, -1):
		match stack[j]:
			"(":
				out += ")"
			"[":
				out += "]"
			_:
				out += "}"
	return {"text": out, "incomplete": true}


## Split a token stream into statements.
## Newlines at bracket depth 0 terminate a statement; newlines inside
## brackets or an open ternary are skipped.
func split(tokens: Array) -> Array:
	var stmts: Array = []
	var pos := 0
	var n := tokens.size()

	while pos < n:
		while pos < n and tokens[pos].t == T.NEWLINE:
			pos += 1
		if pos >= n or tokens[pos].t == T.EOF:
			break

		var tok: Token = tokens[pos]
		if tok.t != T.IDENT and tok.t != T.TYPE and tok.t != T.STATEVAR:
			while pos < n and tokens[pos].t != T.NEWLINE and tokens[pos].t != T.EOF:
				pos += 1
			continue

		var id: String = tok.v
		var is_state: bool = tok.t == T.STATEVAR
		var stmt_start: int = tok.start
		pos += 1

		if pos >= n or tokens[pos].t != T.EQUALS:
			while pos < n and tokens[pos].t != T.NEWLINE and tokens[pos].t != T.EOF:
				pos += 1
			continue
		pos += 1

		var expr: Array = []
		var depth := 0
		var ternary_depth := 0

		while pos < n and tokens[pos].t != T.EOF:
			var tt: int = tokens[pos].t
			if tt == T.NEWLINE and depth <= 0 and ternary_depth <= 0:
				# a ternary may continue on the next line
				var peek := pos + 1
				while peek < n and tokens[peek].t == T.NEWLINE:
					peek += 1
				var next_t: int = tokens[peek].t if peek < n else T.EOF
				if next_t == T.QUESTION or (next_t == T.COLON and ternary_depth > 0):
					pos += 1
					continue
				break
			if tt == T.NEWLINE:
				pos += 1
				continue
			if tt == T.LPAREN or tt == T.LBRACK or tt == T.LBRACE:
				depth += 1
			elif tt == T.RPAREN or tt == T.RBRACK or tt == T.RBRACE:
				if depth > 0:
					depth -= 1
			elif tt == T.QUESTION and depth == 0:
				ternary_depth += 1
			elif tt == T.COLON and depth == 0 and ternary_depth > 0:
				ternary_depth -= 1
			expr.append(tokens[pos])
			pos += 1

		if expr.size() > 0:
			var end_off: int = tokens[pos].start if pos < n else -1
			stmts.append(Stmt.new(id, is_state, expr, stmt_start, end_off))

	return stmts
