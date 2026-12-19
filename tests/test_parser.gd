extends SceneTree
## Headless test harness for the OpenUI Lang parser.
## Run: godot --headless --script tests/test_parser.gd

const Lexer := preload("res://addons/openui_lang/openui_lang.gd")
const Expr := preload("res://addons/openui_lang/openui_expr.gd")

var _pass := 0
var _fail := 0


func _check(label: String, cond: bool, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("  ok   ", label)
	else:
		_fail += 1
		print("  FAIL ", label, "  ", detail)


func _init() -> void:
	print("OpenUI Lang — parser tests\n")
	_test_lexing()
	_test_statements()
	_test_expressions()
	_test_autoclose()
	_test_example_from_docs()
	_test_ternary_multiline()
	print("\n%d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


func _test_lexing() -> void:
	print("lexing")
	var lx := Lexer.new()
	var toks := lx.lex('root = Card([h])')
	_check("statement becomes 8 tokens + EOF", toks.size() == 9, str(toks.size()))
	_check("root is lowercase ident", toks[0].t == Lexer.T.IDENT and toks[0].v == "root")
	_check("Card is a Type", toks[2].t == Lexer.T.TYPE and toks[2].v == "Card")

	var toks2 := lx.lex('x = "hi there"')
	_check("string with space", toks2[2].t == Lexer.T.STR and toks2[2].v == "hi there")

	var toks3 := lx.lex('x = -3.5')
	_check("negative float", toks3[2].t == Lexer.T.NUM and absf(float(toks3[2].v) + 3.5) < 0.001)

	var toks4 := lx.lex('$n = 1')
	_check("state var carries $", toks4[0].t == Lexer.T.STATEVAR and toks4[0].v == "$n")

	var toks5 := lx.lex('b = Button("Go", @ToAssistant("go"))')
	var has_builtin := false
	for t in toks5:
		if t.t == Lexer.T.BUILTIN and t.v == "ToAssistant":
			has_builtin = true
	_check("@ToAssistant lexes as builtin", has_builtin)


func _test_statements() -> void:
	print("statement splitting")
	var lx := Lexer.new()
	var stmts := lx.split(lx.lex('a = TextContent("one")\nb = TextContent("two")'))
	_check("two statements on two lines", stmts.size() == 2, str(stmts.size()))
	_check("first id is a", stmts[0].id == "a")
	_check("second id is b", stmts[1].id == "b")

	var multi := lx.split(lx.lex('root = Card([\n  a,\n  b\n])\na = TextContent("x")\nb = TextContent("y")'))
	_check("newlines inside brackets do not split", multi.size() == 3, str(multi.size()))

	var skip := lx.split(lx.lex('garbage line without equals\na = TextContent("x")'))
	_check("invalid line is skipped", skip.size() == 1, str(skip.size()))


func _test_expressions() -> void:
	print("expressions")
	var lx := Lexer.new()
	var stmts := lx.split(lx.lex('c = Card([t, b])'))

	var e := Expr.new(stmts[0].tokens)
	var node := e.parse("c")
	_check("comp node", node.get("k") == "Comp", str(node.get("k")))
	_check("comp name", node.get("name") == "Card", str(node.get("name")))
	_check("one arg", node.get("args", []).size() == 1, str(node.get("args", []).size()))
	var arr: Dictionary = node["args"][0]
	_check("arg is array", arr.get("k") == "Arr", str(arr.get("k")))
	_check("array has 2 refs", arr.get("els", []).size() == 2)
	_check("ref name t", arr["els"][0].get("n") == "t")
	_check("component id is the statement", node.get("id") == "c")

	var obj_stmt := lx.split(lx.lex('i = Input("n", "ph", "text", {required: true, email: true})'))
	var oe := Expr.new(obj_stmt[0].tokens)
	var onode := oe.parse("i")
	var rules: Dictionary = onode["args"][3]
	_check("object arg has 2 entries", rules.get("entries", []).size() == 2)
	_check("object key required", rules["entries"][0][0] == "required")
	_check("object value is bool", rules["entries"][0][1].get("k") == "Bool", str(rules["entries"][0][1]))


func _test_autoclose() -> void:
	print("streaming auto-close")
	var lx := Lexer.new()
	var r1 := lx.auto_close('root = Card([h, s')
	_check("unclosed array gets closed", r1["incomplete"] and r1["text"].ends_with("])"), r1["text"])
	var r2 := lx.auto_close('root = Card("hello')
	_check("unclosed string gets closed", r2["incomplete"], r2["text"])
	var r3 := lx.auto_close('a = TextContent("done")')
	_check("complete input is untouched", not r3["incomplete"])

	# A realistic streamed prefix: the earlier statement is complete, the last
	# argument is cut mid-string. This is what an LLM sends every token.
	var partial := lx.auto_close('title = TextContent("Streaming")\nroot = Card([title, sub])\nsub = TextContent("partial wor')
	_check("streamed prefix is marked incomplete", partial["incomplete"])
	var stmts := lx.split(lx.lex(partial["text"]))
	_check("streamed prefix keeps complete statements", stmts.size() == 3, "got %d" % stmts.size())
	if stmts.size() == 3:
		var e := Expr.new(stmts[1].tokens)
		var root_node := e.parse("root")
		_check("the root statement parses mid-stream", root_node.get("k") == "Comp")
		_check("its first arg is the array", root_node["args"][0].get("k") == "Arr")
		var e3 := Expr.new(stmts[2].tokens)
		var sub_node := e3.parse("sub")
		_check("the cut string still yields a Comp", sub_node.get("k") == "Comp")


func _test_example_from_docs() -> void:
	print("the example from the OpenUI docs")
	var src := 'root = Stack([title, form])\ntitle = TextContent("Sign up", "large-heavy")\nform = Form("signup", actions, [nameField, emailField])\nnameField = FormControl("Name", Input("name", "Your name", "text", {required: true}))\nemailField = FormControl("Email", Input("email", "you@example.com", "email", {required: true, email: true}))\nactions = Buttons([submitBtn, cancelBtn], "row")\nsubmitBtn = Button("Submit", @ToAssistant("Sign me up"), "primary")\ncancelBtn = Button("Cancel", @ToAssistant("Cancel sign up"), "secondary")'
	var lx := Lexer.new()
	var stmts := lx.split(lx.lex(src))
	_check("8 statements", stmts.size() == 8, str(stmts.size()))

	var ids: Array = []
	for s in stmts:
		ids.append(s.id)
	_check("has root", ids.has("root"))
	_check("has form", ids.has("form"))
	_check("has submitBtn", ids.has("submitBtn"))

	# every statement must parse without a hard error
	var total_errors := 0
	for s in stmts:
		var e := Expr.new(s.tokens)
		var node := e.parse(s.id)
		_check("parsed %s -> %s" % [s.id, node.get("k")], node.get("k") != "Null" or s.tokens.size() == 0)
		total_errors += e.errors.size()
	_check("no parser errors across the doc example", total_errors == 0, str(total_errors))

	# the builtin call survives inside Button args
	var sub_stmt: Variant = null
	for s in stmts:
		if s.id == "submitBtn":
			sub_stmt = s
	var se := Expr.new(sub_stmt.tokens)
	var snode := se.parse("submitBtn")
	var action: Dictionary = snode["args"][1]
	_check("action is a Builtin", action.get("k") == "Builtin", str(action.get("k")))
	_check("builtin is ToAssistant", action.get("name") == "ToAssistant", str(action.get("name")))


func _test_ternary_multiline() -> void:
	print("multiline ternary")
	var src := 'root = $t ? a\n  : b\na = TextContent("A")\nb = TextContent("B")'
	var lx := Lexer.new()
	var stmts := lx.split(lx.lex(src))
	_check("ternary spanning lines stays one statement", stmts.size() == 3, str(stmts.size()))
	var e := Expr.new(stmts[0].tokens)
	var node := e.parse("root")
	_check("root parses as Ternary", node.get("k") == "Ternary", str(node.get("k")))
	if node.get("k") == "Ternary":
		_check("cond is StateRef $t", node["cond"].get("k") == "StateRef")
		_check("then is ref a", node["then"].get("n") == "a")
		_check("else is ref b", node["else"].get("n") == "b")
