@tool
class_name OpenUIExpr
extends RefCounted
## Expression parser for OpenUI Lang, on top of OpenUILang's token stream.
##
## Produces a plain Dictionary AST so a renderer can walk it without needing
## typed node classes. Node shapes:
##
##   {"k": "Comp", "name": String, "args": Array, "id": String}
##   {"k": "Str",  "v": String}
##   {"k": "Num",  "v": float}
##   {"k": "Bool", "v": bool}
##   {"k": "Null"}
##   {"k": "Arr",  "els": Array}
##   {"k": "Obj",  "entries": Array}   # [[key, node], ...]
##   {"k": "Ref",  "n": String}
##   {"k": "Ph",   "n": String}        # unresolvable reference
##   {"k": "StateRef", "n": String}    # $name
##   {"k": "BinOp", "op": String, "left": node, "right": node}
##   {"k": "UnaryOp", "op": String, "operand": node}
##   {"k": "Ternary", "cond": node, "then": node, "else": node}
##   {"k": "Member", "obj": node, "field": String}
##   {"k": "Index", "obj": node, "index": node}
##   {"k": "Assign", "target": String, "value": node}
##   {"k": "Builtin", "name": String, "args": Array}   # @ToAssistant(...)

## Token kinds, duplicated from openui_lang.gd so this script is self-contained
## (Godot does not share `class_name` across preloaded scripts reliably).
enum T {
	NEWLINE, LPAREN, RPAREN, LBRACK, RBRACK, LBRACE, RBRACE,
	COMMA, COLON, EQUALS, TRUE, FALSE, NULL, EOF,
	STR, NUM, IDENT, TYPE,
	STATEVAR, DOT, PLUS, MINUS, STAR, SLASH, PERCENT,
	EQEQ, NOTEQ, GREATER, LESS, GREATEREQ, LESSEQ, AND, OR, NOT, QUESTION,
	BUILTIN,
}

var _toks: Array
var _pos: int
var errors: Array


func _init(tokens: Array) -> void:
	_toks = tokens
	_pos = 0
	errors = []


func _err(code: String, msg: String):
	return {"code": code, "message": msg, "severity": "error"}


func _peek(o: int = 0):
	var i := _pos + o
	if i < _toks.size():
		return _toks[i]
	return _toks[-1]


func _kind(o: int = 0) -> int:
	return _peek(o).t


func _advance():
	var t = _peek()
	_pos += 1
	return t


func _expect(k: int, what: String):
	if _kind() != k:
		errors.append(_err("unexpected-token",
			"expected %s, got %s" % [what, T.keys()[_kind()]]))
		return _peek()
	return _advance()


## Parse one expression. Never throws; on failure returns a Ph node.
func parse(stmt_id: String = "") -> Dictionary:
	if _toks.is_empty():
		return {"k": "Null"}
	var node := _parse_ternary(stmt_id)
	return node


func _parse_ternary(stmt_id: String) -> Dictionary:
	var cond := _parse_binary(0, stmt_id)
	if _kind() == T.QUESTION:
		_advance()
		var then_n := _parse_ternary(stmt_id)
		_expect(T.COLON, ":")
		var else_n := _parse_ternary(stmt_id)
		return {"k": "Ternary", "cond": cond, "then": then_n, "else": else_n}
	return cond


const _PREC := {
	"||": 1, "&&": 2,
	"==": 3, "!=": 3,
	">": 4, "<": 4, ">=": 4, "<=": 4,
	"+": 5, "-": 5,
	"*": 6, "/": 6, "%": 6,
}

const _OPS := {
	T.OR: "||", T.AND: "&&",
	T.EQEQ: "==", T.NOTEQ: "!=",
	T.GREATER: ">", T.LESS: "<", T.GREATEREQ: ">=", T.LESSEQ: "<=",
	T.PLUS: "+", T.MINUS: "-",
	T.STAR: "*", T.SLASH: "/", T.PERCENT: "%",
}


func _parse_binary(min_prec: int, stmt_id: String) -> Dictionary:
	var left := _parse_unary(stmt_id)
	while true:
		var k = _kind()
		if not _OPS.has(k):
			break
		var op: String = _OPS[k]
		var prec: int = _PREC.get(op, 0)
		if prec < min_prec:
			break
		_advance()
		var right := _parse_binary(prec + 1, stmt_id)
		left = {"k": "BinOp", "op": op, "left": left, "right": right}
	return left


func _parse_unary(stmt_id: String) -> Dictionary:
	if _kind() == T.NOT or _kind() == T.MINUS:
		var op: String = "!" if _kind() == T.NOT else "-"
		_advance()
		return {"k": "UnaryOp", "op": op, "operand": _parse_unary(stmt_id)}
	return _parse_postfix(stmt_id)


func _parse_postfix(stmt_id: String) -> Dictionary:
	var node := _parse_primary(stmt_id)
	while true:
		if _kind() == T.DOT:
			_advance()
			var f = _expect(T.IDENT, "field name")
			node = {"k": "Member", "obj": node, "field": str(f.v)}
		elif _kind() == T.LBRACK:
			_advance()
			var idx := _parse_ternary(stmt_id)
			_expect(T.RBRACK, "]")
			node = {"k": "Index", "obj": node, "index": idx}
		else:
			break
	return node


func _parse_primary(stmt_id: String) -> Dictionary:
	var t = _peek()
	match t.t:
		T.STR:
			_advance()
			return {"k": "Str", "v": str(t.v)}
		T.NUM:
			_advance()
			return {"k": "Num", "v": float(t.v)}
		T.TRUE:
			_advance()
			return {"k": "Bool", "v": true}
		T.FALSE:
			_advance()
			return {"k": "Bool", "v": false}
		T.NULL:
			_advance()
			return {"k": "Null"}
		T.STATEVAR:
			_advance()
			return {"k": "StateRef", "n": str(t.v)}
		T.IDENT:
			_advance()
			return {"k": "Ref", "n": str(t.v)}
		T.BUILTIN:
			_advance()
			var args := _parse_call_args(stmt_id)
			return {"k": "Builtin", "name": str(t.v), "args": args}
		T.TYPE:
			_advance()
			var cname := str(t.v)
			if _kind() == T.LPAREN:
				var cargs := _parse_call_args(stmt_id)
				return {"k": "Comp", "name": cname, "args": cargs, "id": stmt_id}
			# A PascalCase name with no call parens is a statement reference, not
			# a component. `Checks = [...]` then `Col("x", [Checks])` is legal.
			return {"k": "Ref", "n": cname}
		T.LBRACK:
			_advance()
			var els: Array = []
			while _kind() != T.RBRACK and _kind() != T.EOF:
				els.append(_parse_ternary(stmt_id))
				if _kind() == T.COMMA:
					_advance()
				else:
					break
			_expect(T.RBRACK, "]")
			return {"k": "Arr", "els": els}
		T.LBRACE:
			_advance()
			var entries: Array = []
			while _kind() != T.RBRACE and _kind() != T.EOF:
				var key := ""
				if _kind() == T.STR:
					key = str(_advance().v)
				elif _kind() == T.IDENT or _kind() == T.TYPE:
					key = str(_advance().v)
				else:
					errors.append(_err("bad-object-key", "object key expected"))
					break
				_expect(T.COLON, ":")
				var val := _parse_ternary(stmt_id)
				entries.append([key, val])
				if _kind() == T.COMMA:
					_advance()
				else:
					break
			_expect(T.RBRACE, "}")
			return {"k": "Obj", "entries": entries}
		T.LPAREN:
			_advance()
			var inner := _parse_ternary(stmt_id)
			_expect(T.RPAREN, ")")
			return inner
		_:
			errors.append(_err("unexpected-token",
				"unexpected %s in expression" % T.keys()[t.t]))
			_advance()
			return {"k": "Null"}


func _parse_call_args(stmt_id: String) -> Array:
	var args: Array = []
	if _kind() != T.LPAREN:
		return args
	_advance()
	while _kind() != T.RPAREN and _kind() != T.EOF:
		args.append(_parse_ternary(stmt_id))
		if _kind() == T.COMMA:
			_advance()
		else:
			break
	_expect(T.RPAREN, ")")
	return args
