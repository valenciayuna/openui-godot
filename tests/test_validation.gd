extends SceneTree
## Validation tests: the library check must tell real spec violations apart
## from valid documents. Run: godot --headless --script tests/test_validation.gd

const Lexer := preload("res://addons/openui_lang/openui_lang.gd")
const Expr := preload("res://addons/openui_lang/openui_expr.gd")
const Library := preload("res://addons/openui_lang/openui_library.gd")

var _pass := 0
var _fail := 0


func _check(label: String, cond: bool, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("  ok   ", label)
	else:
		_fail += 1
		print("  FAIL ", label, "  ", detail)


func _stmts(src: String) -> Dictionary:
	var lx := Lexer.new()
	var out := {}
	for s in lx.split(lx.lex(src)):
		var e := Expr.new(s.tokens)
		out[s.id] = {"node": e.parse(s.id), "tokens": s.tokens}
	return out


func _codes(errors: Array) -> Array:
	var c: Array = []
	for e in errors:
		c.append(str(e.get("code", "")))
	return c


func _init() -> void:
	print("OpenUI library validation — tests\n")

	# --- valid document passes clean
	var ok_doc := _stmts('root = Card([t])\nt = TextContent("hi", "large")')
	var errs := Library.validate_document(ok_doc)
	_check("valid document has no errors", errs.is_empty(), str(_codes(errs)))

	# --- unknown component
	var bad1 := _stmts('root = Hologram("x")')
	var e1 := Library.validate_document(bad1)
	_check("unknown component is caught", "unknown-component" in _codes(e1), str(_codes(e1)))

	# --- missing required argument
	var bad2 := _stmts('root = TextContent()')
	var e2 := Library.validate_document(bad2)
	_check("missing required arg is caught", "missing-required" in _codes(e2), str(_codes(e2)))

	# --- required arg given as null
	var bad3 := _stmts('root = TextContent(null, "large")')
	var e3 := Library.validate_document(bad3)
	_check("null required arg is caught", "null-required" in _codes(e3), str(_codes(e3)))

	# --- type mismatch
	var bad4 := _stmts('root = TextContent(42)')
	var e4 := Library.validate_document(bad4)
	_check("type mismatch is caught", "type-mismatch" in _codes(e4), str(_codes(e4)))

	# --- excess arguments
	var bad5 := _stmts('root = TextContent("a", "b", "c", "d")')
	var e5 := Library.validate_document(bad5)
	_check("excess args is caught", "excess-args" in _codes(e5), str(_codes(e5)))

	# --- a reference argument is not a type error (resolved later)
	var ref_doc := _stmts('root = Card([t])\nt = TextContent("hi")')
	var e6 := Library.validate_document(ref_doc)
	_check("a Ref argument is not a type mismatch", "type-mismatch" not in _codes(e6), str(_codes(e6)))

	# --- every spec component has a signature
	_check("14 components registered", Library.SIGNATURES.size() == 14,
		str(Library.SIGNATURES.size()))

	# --- coverage report
	var cov := Library.coverage(["Stack", "Card", "TextContent", "Form",
		"FormControl", "Input", "Select", "Button", "Buttons", "Tabs",
		"TabItem", "Table", "Col", "BarChart"])
	_check("all 14 implemented", cov["missing"].is_empty(), str(cov["missing"]))
	_check("coverage is 100%", int(cov["percent"]) == 100, str(cov["percent"]))

	var cov2 := Library.coverage(["Stack"])
	_check("partial coverage is reported", int(cov2["percent"]) < 100, str(cov2["percent"]))
	_check("missing list is populated", not cov2["missing"].is_empty())

	print("\n%d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
