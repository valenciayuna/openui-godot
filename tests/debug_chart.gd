extends SceneTree

const Lexer := preload("res://addons/openui_lang/openui_lang.gd")
const Expr := preload("res://addons/openui_lang/openui_expr.gd")

func _init() -> void:
	var src := 'chart = BarChart([a, b], [v], "bar", "day", "bytes", 120)\na = TextContent("Mon")\nb = TextContent("Tue")\nv = [120, 340]'
	var lx := Lexer.new()
	var stmts := lx.split(lx.lex(src))
	for s in stmts:
		var e := Expr.new(s.tokens)
		var n: Dictionary = e.parse(s.id)
		print("id=", s.id, " kind=", n.get("k"))
		if n.get("k") == "Comp":
			var args: Array = n.get("args", [])
			print("   args=", args.size())
			for i in range(args.size()):
				var a: Dictionary = args[i]
				print("     [", i, "] k=", a.get("k"), " n=", str(a.get("n", "")), " v=", str(a.get("v", "")))
		if s.id == "v":
			print("   v node kind=", n.get("k"), " els=", str(n.get("els", [])))
	quit(0)
