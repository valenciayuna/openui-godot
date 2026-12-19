extends SceneTree

const Renderer := preload("res://addons/openui_lang/openui_renderer.gd")

func _init() -> void:
	var r = Renderer.new()
	get_root().add_child(r)

	# --- select: check what args the parser gives
	var doc := 'root = Select("plan", items, "Pick a plan")\nitems = ["Free", "Pro", "Team"]'
	r.render_source(doc)
	var n: Dictionary = r._statements.get("root", {}).get("node", {})
	print("Select node args: ", n.get("args", []))
	for i in r._statements.keys():
		print("  stmt ", i, " -> ", r._statements[i]["node"].get("k"), " ",
			str(r._statements[i]["node"].get("v", "")))
	print("validation errors: ", r.get_validation())

	# --- form: does the button exist inside the Form panel?
	var f := 'root = Form("signup", acts, [f1])\nf1 = FormControl("Name", Input("name"))\nacts = Buttons([go], "row")\ngo = Button("Go", @ToAssistant("x"), "primary")'
	r.render_source(f)
	var found := []
	_walk(r, found)
	print("\nnode tree classes: ", found)

	quit(0)


func _walk(n: Node, out: Array) -> void:
	out.append(n.get_class())
	for c in n.get_children():
		_walk(c, out)
