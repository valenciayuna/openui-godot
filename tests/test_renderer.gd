extends SceneTree
## Headless test for the renderer: builds the doc example and asserts the
## Control tree that comes out. Run:
##   godot --headless --script tests/test_renderer.gd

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


func _count(root: Node, type_name: String) -> int:
	var n := 0
	if root.is_class(type_name) or root.get_class() == type_name:
		n += 1
	for c in root.get_children():
		n += _count(c, type_name)
	return n


func _find_text(root: Node, needle: String) -> bool:
	if root is Label and needle in root.text:
		return true
	for c in root.get_children():
		if _find_text(c, needle):
			return true
	return false


func _init() -> void:
	print("OpenUI Godot renderer — tests\n")

	var r = Renderer.new()
	get_root().add_child(r)

	# --- 1. the example from the OpenUI docs
	var doc := 'root = Stack([title, form])\n'
	doc += 'title = TextContent("Sign up", "large-heavy")\n'
	doc += 'form = Form("signup", actions, [nameField, emailField])\n'
	doc += 'nameField = FormControl("Name", Input("name", "Your name", "text", {required: true}))\n'
	doc += 'emailField = FormControl("Email", Input("email", "you@example.com", "email", {required: true, email: true}))\n'
	doc += 'actions = Buttons([submitBtn, cancelBtn], "row")\n'
	doc += 'submitBtn = Button("Submit", @ToAssistant("Sign me up"), "primary")\n'
	doc += 'cancelBtn = Button("Cancel", @ToAssistant("Cancel sign up"), "secondary")'

	r.render_source(doc)
	_check("no parser errors", r.get_errors().is_empty(), str(r.get_errors()))
	_check("document rendered", r.get_child_count() > 0)

	var root_box: Node = r.get_node("OpenUIRoot")
	_check("root box has one child", root_box.get_child_count() == 1,
		str(root_box.get_child_count()))

	var boxes := _count(r, "VBoxContainer")
	_check("VBoxContainers created", boxes >= 3, str(boxes))

	var labels := _count(r, "Label")
	_check("Labels created (title + 2 field labels)", labels >= 3, str(labels))

	var edits := _count(r, "LineEdit")
	_check("two text inputs", edits == 2, str(edits))

	var buttons := _count(r, "Button")
	_check("two buttons", buttons == 2, str(buttons))

	_check("title text is present", _find_text(r, "Sign up"))
	_check("field label Name is present", _find_text(r, "Name"))
	_check("field label Email is present", _find_text(r, "Email"))

	# --- 2. button actions wire through as signals
	var fired: Array = []
	r.action.connect(func(name, payload): fired.append([name, payload]))

	var found := _find_button(r, "Submit")
	_check("Submit button located", found != null)
	if found != null:
		found.emit_signal("pressed")
		# a Button inside a Form fires twice: its own @ToAssistant action, and
		# the form's submit event carrying every field value
		_check("pressing Submit emits actions", fired.size() == 2, str(fired))
		var direct := fired.filter(func(f): return f[0] == "ToAssistant")
		_check("action name is ToAssistant", direct.size() == 1, str(fired))
		if direct.size() == 1:
			_check("payload is the label", direct[0][1] == "Sign me up", str(direct[0][1]))
		var submits := fired.filter(func(f): return str(f[0]).begins_with("submit:"))
		_check("form submit also fires", submits.size() == 1, str(fired))

	# --- 3. streaming: render a half-arrived document
	var stream := 'root = Card([h, s])\nh = TextContent("All green", "large")\ns = TextContent("Tes'
	r2_stream(r, stream)

	_check("streamed doc still renders a card", _count(r, "PanelContainer") >= 1)
	_check("streamed doc shows the complete heading", _find_text(r, "All green"))

	# --- 4. reactive state changes what renders
	var stateful := '$mode = "warning"\nroot = Card([t], $mode)\nt = TextContent("Disk full", "large")'
	r.render_source(stateful)
	_check("$state is captured", r.get_state().has("mode"), str(r.get_state()))
	_check("state value is warning", str(r.get_state().get("mode")) == "warning", str(r.get_state().get("mode")))

	# --- 5. ternary picks a branch from state
	var ternary := '$t = true\nroot = $t ? a : b\na = TextContent("Branch A")\nb = TextContent("Branch B")'
	r.render_source(ternary)
	_check("ternary renders the true branch", _find_text(r, "Branch A"))
	_check("ternary hides the false branch", not _find_text(r, "Branch B"))

	# --- 6. unknown component degrades instead of crashing
	var unknown := 'root = Card([weird])\nweird = Hologram("beep")'
	r.render_source(unknown)
	_check("unknown component still renders something", _find_text(r, "Hologram"))

	# --- 7. empty and broken input does not throw
	r.render_source("")
	_check("empty document is safe", r.get_errors().is_empty())
	r.render_source("garbage without an equals sign")
	_check("garbage input is safe", true)

	print("\n%d passed, %d failed" % [_pass, _fail])
	quit(1 if _fail > 0 else 0)


func r2_stream(r, src: String) -> void:
	r.render_source(src)


func _find_button(root: Node, label: String) -> Button:
	if root is Button and root.text == label:
		return root
	for c in root.get_children():
		var f := _find_button(c, label)
		if f:
			return f
	return null
