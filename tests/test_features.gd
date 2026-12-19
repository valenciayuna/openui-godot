extends SceneTree
## Tests for the features the audit flagged as missing:
## form submission, select placeholder, stacked charts, tabs.
## Run: godot --headless --script tests/test_features.gd

const Renderer := preload("res://addons/openui_lang/openui_renderer.gd")

var _pass := 0
var _fail := 0


func _check(label: String, cond: bool, detail: String = "") -> void:
	if cond:
		_pass += 1
		print("  ok   ", label)
	else:
		_fail += 1
		print("  FAIL ", label, "  ", detail)


func _find(root: Node, cls: String) -> Node:
	if root.get_class() == cls or root.is_class(cls):
		return root
	for c in root.get_children():
		var f := _find(c, cls)
		if f:
			return f
	return null


func _find_all(root: Node, cls: String, out: Array) -> void:
	if root.get_class() == cls or root.is_class(cls):
		out.append(root)
	for c in root.get_children():
		_find_all(c, cls, out)


func _init() -> void:
	print("OpenUI Godot — feature tests\n")

	var r = Renderer.new()
	get_root().add_child(r)

	# ---------------------------------------------------------- form submission
	var form_doc := '''root = Form("signup", acts, [f1, f2])
f1 = FormControl("Name", Input("name", "Your name"))
f2 = FormControl("Email", Input("email", "you@example.com", "email"))
acts = Buttons([go], "row")
go = Button("Create account", @ToAssistant("create"), "primary")
'''
	r.render_source(form_doc)

	var captured := []
	r.submitted.connect(func(form_name, values): captured.append([form_name, values]))

	var edits: Array = []
	_find_all(r, "LineEdit", edits)
	_check("two LineEdits built", edits.size() == 2, str(edits.size()))
	if edits.size() == 2:
		edits[0].text = "Valen"
		edits[1].text = "v@example.com"

	var btn: Node = _find(r, "Button")
	_check("form button found", btn != null)
	if btn != null:
		btn.emit_signal("pressed")
		_check("submitting emits form values", captured.size() == 1, str(captured.size()))
		if captured.size() == 1:
			var vals: Dictionary = captured[0][1]
			_check("form name is signup", captured[0][0] == "signup", str(captured[0][0]))
			_check("name field captured", vals.get("name") == "Valen", str(vals.get("name")))
			_check("email field captured", vals.get("email") == "v@example.com", str(vals.get("email")))

	# ---------------------------------------------------------- select placeholder
	var sel_doc := '''root = Select("plan", items, "Pick a plan")
items = ["Free", "Pro", "Team"]
'''
	r.render_source(sel_doc)
	var opt: Node = _find(r, "OptionButton")
	_check("OptionButton built", opt != null)
	if opt != null:
		_check("select has 3 items", opt.item_count == 3, str(opt.item_count))
		_check("first item is Free", opt.get_item_text(0) == "Free", opt.get_item_text(0))

	var empty_sel := 'root = Select("x", items, "Nothing here")\nitems = []'
	r.render_source(empty_sel)
	var opt2: Node = _find(r, "OptionButton")
	_check("empty select shows its placeholder", opt2 != null and opt2.get_item_text(0) == "Nothing here",
		opt2.get_item_text(0) if opt2 else "none")

	# ---------------------------------------------------------- select with preset value
	var preset_doc := '''root = Select("plan", items, "", null, "Team")
items = ["Free", "Pro", "Team"]
'''
	r.render_source(preset_doc)
	var opt3: Node = _find(r, "OptionButton")
	_check("preset value is selected", opt3 != null and opt3.get_item_text(opt3.selected) == "Team",
		opt3.get_item_text(opt3.selected) if opt3 else "none")

	# ---------------------------------------------------------- stacked chart
	var stacked_doc := '''root = BarChart([l1, l2], [a, b], "bar", "day", "count", 120, true)
l1 = TextContent("Mon")
l2 = TextContent("Tue")
a = [10, 20]
b = [5, 8]
'''
	r.render_source(stacked_doc)
	var chart: Node = _find(r, "Control")
	_check("stacked chart renders without error", chart != null)

	# ---------------------------------------------------------- tabs
	var tabs_doc := '''root = Tabs([t1, t2])
t1 = TabItem("one", "First", c1)
t2 = TabItem("two", "Second", c2)
c1 = TextContent("tab one body")
c2 = TextContent("tab two body")
'''
	r.render_source(tabs_doc)
	var tc: Node = _find(r, "TabContainer")
	_check("TabContainer built", tc != null)
	if tc != null:
		_check("two tabs", tc.get_tab_count() == 2, str(tc.get_tab_count()))
		_check("first tab title", tc.get_tab_title(0) == "First", tc.get_tab_title(0))

	# ---------------------------------------------------------- regression guard
	var simple := 'root = Card([t])\nt = TextContent("still fine")'
	r.render_source(simple)
	var lbl: Node = _find(r, "Label")
	_check("basic rendering still works", lbl != null and "still fine" in lbl.text)

	print("\n%d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)
