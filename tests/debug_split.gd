extends SceneTree

const Lexer := preload("res://addons/openui_lang/openui_lang.gd")

func _init() -> void:
	var lx := Lexer.new()
	var src := 'root = Card([title]\ntitle = TextContent("Streaming")'
	print("INPUT: ", src.replace("\n", "\\n"))
	var toks := lx.lex(src)
	for i in range(toks.size()):
		var t = toks[i]
		print("  %2d  %-12s %s" % [i, Lexer.T.keys()[t.t], str(t.v)])
	var stmts := lx.split(toks)
	print("STATEMENTS: ", stmts.size())
	for s in stmts:
		print("  id=", s.id, " tokens=", s.tokens.size())
	quit(0)
