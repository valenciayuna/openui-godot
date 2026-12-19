extends SceneTree

const Lexer := preload("res://addons/openui_lang/openui_lang.gd")
const Expr := preload("res://addons/openui_lang/openui_expr.gd")
const Renderer := preload("res://addons/openui_lang/openui_renderer.gd")

func _init() -> void:
	var src := 'root = Table([c1, c2])\nc1 = Col("Check", [Checks], "string")\nc2 = Col("Severity", [Sev], "string")\nChecks = ["a", "b", "c"]\nSev = ["w", "w", "w"]'
	var lx := Lexer.new()
	var stmts := lx.split(lx.lex(src))
	for s in stmts:
		var e := Expr.new(s.tokens)
		var n: Dictionary = e.parse(s.id)
		print(s.id, " -> ", n.get("k"), "  args=", str(n.get("args", [])) if n.get("k") == "Comp" else "")

	var r = Renderer.new()
	get_root().add_child(r)
	r.render_source(src)
	print("\nstatements known: ", r._statements.keys())
	print("Checks node: ", r._statements.get("Checks", {}).get("node"))
	var c1: Dictionary = r._statements.get("c1", {}).get("node", {})
	print("c1 args: ", c1.get("args", []))
	if c1.get("args", []).size() > 1:
		var raw = c1["args"][1]
		print("raw data node: ", raw)
		print("resolve(raw): ", r._resolve(raw))
		print("resolve_chain(raw): ", r._resolve_chain(raw))
	quit(0)
