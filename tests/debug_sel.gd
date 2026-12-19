extends SceneTree

const Renderer := preload("res://addons/openui_lang/openui_renderer.gd")

func _init() -> void:
	var r = Renderer.new()
	get_root().add_child(r)
	r.render_source('root = Select("plan", items)\nitems = ["Free", "Pro", "Team"]')

	var n: Dictionary = r._statements.get("root", {}).get("node", {})
	var arg1: Dictionary = n["args"][1]
	print("arg1: ", arg1)
	print("_resolve(arg1): ", r._resolve(arg1))
	print("_resolve_chain(arg1): ", r._resolve_chain(arg1))
	quit(0)
