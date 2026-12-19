@tool
class_name OpenUIRenderer
extends Control
## Renders an OpenUI Lang AST into native Godot Control nodes.
##
## Native means: real `Control` subclasses (PanelContainer, Label, Button,
## VBoxContainer, ...) in the scene tree, sized by Godot's layout system, not
## textures faked to look like UI. That is what the Renderer track asks for.
##
## Usage:
##     var r := OpenUIRenderer.new()
##     add_child(r)
##     r.render_source("root = Card([title])\ntitle = TextContent(\"Hi\")")
##
## Streaming:
##     r.feed_token_chunk(delta)   # call as text arrives; it re-renders safely

const Lexer := preload("res://addons/openui_lang/openui_lang.gd")
const Expr := preload("res://addons/openui_lang/openui_expr.gd")
const Library := preload("res://addons/openui_lang/openui_library.gd")

## Component name -> builder. Unknown components degrade to a labelled box so
## partial specs still render something useful instead of throwing.
const KNOWN := [
	"Stack", "Card", "TextContent", "Form", "FormControl", "Input", "Select",
	"Button", "Buttons", "Tabs", "TabItem", "Table", "Col", "BarChart",
]

## Reactive state, populated by `$name = ...` statements.
var state: Dictionary = {}

## Fires when the user presses a Button that carries @ToAssistant(...).
signal action(name: String, payload: Variant)

## Fires when a form is submitted, with all field values.
signal submitted(form_name: String, values: Dictionary)

var _ast: Dictionary = {}
var _statements: Dictionary = {}   # id -> {node, tokens}
var _errors: Array = []
var _root_box: Control

# Theme constants, kept in one place so the look is consistent.
const PAD := 16
const GAP := 12
const RADIUS := 10
const BG := Color("#0d1117")
const SURFACE := Color("#161b22")
const BORDER := Color("#30363d")
const TEXT := Color("#e6edf3")
const MUTED := Color("#8b949e")
const ACCENT := Color("#58a6ff")
const SUCCESS := Color("#3fb950")


func _ready() -> void:
	if _root_box == null:
		_root_box = VBoxContainer.new()
		_root_box.name = "OpenUIRoot"
		_root_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_root_box)


## Parse and render a whole document. Safe to call repeatedly while streaming.
func render_source(src: String) -> void:
	var lexer := Lexer.new()
	var closed: Dictionary = lexer.auto_close(src)
	var stmts: Array = lexer.split(lexer.lex(closed["text"]))

	_statements.clear()
	_errors.clear()
	state.clear()

	for s in stmts:
		var p := Expr.new(s.tokens)
		var node: Dictionary = p.parse(s.id)
		for e in p.errors:
			_errors.append(e)
		if s.id_is_state:
			state[s.id.trim_prefix("$")] = _literal_of(node)
		else:
			_statements[s.id] = {"node": node, "tokens": s.tokens}

	for v in Library.validate_document(_statements):
		_errors.append(v)

	var root_node: Dictionary = _pick_root(closed["text"])
	_rebuild(root_node)


## Feed a growing buffer. Re-renders the visible result each call, so the user
## watches the interface assemble itself token by token.
func feed_token_chunk(buffer: String) -> void:
	render_source(buffer)


func get_errors() -> Array:
	return _errors


func get_state() -> Dictionary:
	return state


## Which spec components this renderer can build, as a coverage report.
func coverage() -> Dictionary:
	return Library.coverage(KNOWN)


## Only the library validation findings, without parser syntax errors.
func get_validation() -> Array:
	var out: Array = []
	for e in _errors:
		if e is Dictionary and str(e.get("code", "")) in [
				"unknown-component", "missing-required", "null-required",
				"type-mismatch", "excess-args"]:
			out.append(e)
	return out


## Which spec components this renderer can build, as a coverage report.
## Validation warnings/errors from the last render, separated from parse errors.


## The root component is `root = ...`; otherwise the first statement whose
## component name matches a known container, mirroring lang-core's fallback.
func _pick_root(src: String) -> Dictionary:
	if _statements.has("root"):
		return _statements["root"]["node"]
	for id in _statements:
		var n: Dictionary = _statements[id]["node"]
		if n.get("k") == "Comp" and n.get("name") in ["Stack", "Card"]:
			return n
	return {}


func _literal_of(node: Dictionary) -> Variant:
	match node.get("k"):
		"Str": return node.get("v", "")
		"Num": return node.get("v", 0.0)
		"Bool": return node.get("v", false)
		"Null": return null
	return null


## Resolve a reference chain to a concrete node, following `Ref` ids and
## evaluating `StateRef` against the collected state.
func _resolve(node: Dictionary) -> Dictionary:
	if node.get("k") in ["Ref", "StateRef"]:
		var id: String = node.get("n", "")
		if node.get("k") == "StateRef":
			var key := id.trim_prefix("$")
			if state.has(key):
				return _wrap_literal(state[key])
			return {"k": "Null"}
		if _statements.has(id):
			return _statements[id]["node"]
		return {"k": "Ph", "n": id}
	if node.get("k") == "Ternary":
		var cond := _truthy(_resolve(node.get("cond", {})))
		return _resolve(node.get("then", {}) if cond else node.get("else", {}))
	return node


## Resolve a node repeatedly until it stops changing, so `Ref` to a statement
## whose value is itself a reference still lands on a concrete node.
func _resolve_chain(node: Dictionary) -> Dictionary:
	var cur := node
	for _i in range(8):
		var nxt := _resolve(cur)
		if nxt.is_empty() or nxt == cur:
			break
		if nxt.get("k") not in ["Ref", "StateRef", "Ternary"]:
			return nxt
		cur = nxt
	return _resolve(cur)


func _wrap_literal(v: Variant) -> Dictionary:
	if v == null:
		return {"k": "Null"}
	if v is bool:
		return {"k": "Bool", "v": v}
	if v is float or v is int:
		return {"k": "Num", "v": float(v)}
	return {"k": "Str", "v": str(v)}


func _truthy(node: Dictionary) -> bool:
	match node.get("k"):
		"Bool": return node.get("v", false)
		"Null": return false
		"Num": return float(node.get("v", 0.0)) != 0.0
		"Str": return str(node.get("v", "")) != ""
		"Arr": return not node.get("els", []).is_empty()
		"Comp", "Ref": return true
	return false


func _text_of(node: Dictionary) -> String:
	var n := _resolve(node)
	match n.get("k"):
		"Str":
			return str(n.get("v", ""))
		"Num":
			var f := float(n.get("v", 0.0))
			return str(int(f)) if f == floor(f) else str(f)
		"Bool":
			return "true" if n.get("v") else "false"
		"Null":
			return ""
		"Arr":
			var parts: Array = []
			for e in n.get("els", []):
				parts.append(_text_of(e))
			return ", ".join(parts)
	return ""


func _arg(node: Dictionary, i: int, fallback: Variant = null) -> Variant:
	var args: Array = node.get("args", [])
	if i < args.size():
		return args[i]
	return fallback


func _arg_text(node: Dictionary, i: int, fallback: String = "") -> String:
	var a = _arg(node, i)
	if a == null or not (a is Dictionary):
		return fallback
	return _text_of(a)


## Build the scene tree for the whole document.
func _rebuild(root_node: Dictionary) -> void:
	if _root_box == null:
		_ready()
	# queue_free() is deferred, so old nodes would still be findable in the same
	# frame. Detach and free eagerly: re-rendering must leave exactly one tree.
	for c in _root_box.get_children():
		_root_box.remove_child(c)
		c.queue_free()

	var n := _resolve(root_node)
	if n.is_empty() or n.get("k") != "Comp":
		var empty := Label.new()
		empty.text = "No root component in the document."
		empty.add_theme_color_override("font_color", MUTED)
		_root_box.add_child(empty)
		return

	_root_box.add_child(_build(n))


## Turn one Comp node into a Control. Every branch returns a real Control.
func _build(node: Dictionary) -> Control:
	var n := _resolve(node)
	if n.get("k") != "Comp":
		return _plain(Variant_to_string(n))

	match n.get("name"):
		"Stack":
			return _build_stack(n)
		"Card":
			return _build_card(n)
		"TextContent":
			return _build_text(n)
		"Button":
			return _build_button(n)
		"Buttons":
			return _build_buttons(n)
		"Form":
			return _build_form(n)
		"FormControl":
			return _build_form_control(n)
		"Input":
			return _build_input(n)
		"Select":
			return _build_select(n)
		"Tabs":
			return _build_tabs(n)
		"TabItem":
			return _build_tab_item(n)
		"Table":
			return _build_table(n)
		"Col":
			return _build_col(n)
		"BarChart":
			return _build_bar_chart(n)
		_:
			return _unknown(n)


func Variant_to_string(n: Dictionary) -> String:
	return _text_of(n)


func _children_box(direction: String) -> BoxContainer:
	if direction == "row":
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", GAP)
		return h
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", GAP)
	return v


func _child_controls(child_arg: Variant) -> Array:
	var out: Array = []
	if child_arg == null or not (child_arg is Dictionary):
		return out
	var arr := _resolve(child_arg)
	if arr.get("k") == "Arr":
		for e in arr.get("els", []):
			var c := _build(e)
			if c:
				out.append(c)
	elif arr.get("k") == "Comp":
		out.append(_build(arr))
	return out


func _build_stack(n: Dictionary) -> Control:
	var direction := _arg_text(n, 1, "column")
	var box := _children_box(direction)
	box.name = "Stack"
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for c in _child_controls(_arg(n, 0)):
		if direction == "row":
			c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(c)
	return box


func _build_card(n: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.name = "Card"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var sb := StyleBoxFlat.new()
	sb.bg_color = SURFACE
	sb.border_color = BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(RADIUS)
	sb.set_content_margin_all(PAD)
	panel.add_theme_stylebox_override("panel", sb)

	var variant := _arg_text(n, 1, "")
	if variant == "warning" or variant == "danger":
		sb.border_color = Color("#d29922") if variant == "warning" else Color("#f85149")

	var direction := _arg_text(n, 2, "column")
	var box := _children_box(direction)
	for c in _child_controls(_arg(n, 0)):
		box.add_child(c)
	panel.add_child(box)
	return panel


func _build_text(n: Dictionary) -> Control:
	var text := _arg_text(n, 0, "")
	var size := _arg_text(n, 1, "body")

	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", TEXT)

	match size:
		"large-heavy":
			lbl.add_theme_font_size_override("font_size", 28)
			lbl.add_theme_color_override("font_color", Color("#ffffff"))
		"large":
			lbl.add_theme_font_size_override("font_size", 22)
		"small":
			lbl.add_theme_font_size_override("font_size", 12)
			lbl.add_theme_color_override("font_color", MUTED)
		"caption":
			lbl.add_theme_font_size_override("font_size", 11)
			lbl.add_theme_color_override("font_color", MUTED)
		_:
			lbl.add_theme_font_size_override("font_size", 15)
	return lbl


func _build_button(n: Dictionary) -> Control:
	var label := _arg_text(n, 0, "Button")
	var action_node: Variant = _arg(n, 1)
	var variant := _arg_text(n, 2, "primary")

	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = Vector2(0, 34)

	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	match variant:
		"primary":
			sb.bg_color = ACCENT
			btn.add_theme_color_override("font_color", Color("#0d1117"))
		"secondary":
			sb.bg_color = Color("#21262d")
			sb.border_color = BORDER
			sb.set_border_width_all(1)
		"ghost":
			sb.bg_color = Color(0, 0, 0, 0)
		_:
			sb.bg_color = Color("#21262d")
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)

	if action_node != null and action_node is Dictionary:
		var a := _resolve(action_node)
		if a.get("k") == "Builtin":
			var aname: String = a.get("name", "")
			var payload := _text_of(a["args"][0]) if a.get("args", []).size() > 0 else ""
			btn.pressed.connect(func(): action.emit(aname, payload))
	return btn


func _build_buttons(n: Dictionary) -> Control:
	var direction := _arg_text(n, 1, "row")
	var box := _children_box(direction)
	box.alignment = BoxContainer.ALIGNMENT_END
	for c in _child_controls(_arg(n, 0)):
		box.add_child(c)
	return box


func _build_form(n: Dictionary) -> Control:
	var form_name := _arg_text(n, 0, "form")
	var panel := PanelContainer.new()
	panel.name = "Form"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0f141b")
	sb.border_color = BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(RADIUS)
	sb.set_content_margin_all(PAD)
	panel.add_theme_stylebox_override("panel", sb)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", GAP)
	v.name = "fields"

	var fields := _child_controls(_arg(n, 2))
	for f in fields:
		v.add_child(f)

	var buttons := _child_controls(_arg(n, 1))
	for b in buttons:
		v.add_child(b)

	panel.add_child(v)

	# wire every Button that actually landed in this panel, after the tree exists
	var found_btns: Array = []
	_collect_buttons(panel, found_btns)
	for b in found_btns:
		var nm: String = form_name
		b.pressed.connect(func():
			var values := _collect_fields(panel)
			submitted.emit(nm, values)
			action.emit("submit:" + nm, values))
	panel.set_meta("form_name", form_name)
	return panel


## Walk a container and read every LineEdit / OptionButton that carries a
## field_name meta, so a form submits real values.
func _collect_fields(root: Node) -> Dictionary:
	var out := {}
	_walk_fields(root, out)
	return out


func _collect_buttons(node: Node, out: Array) -> void:
	if node is Button:
		out.append(node)
	for c in node.get_children():
		_collect_buttons(c, out)


func _walk_fields(node: Node, out: Dictionary) -> void:
	if node.has_meta("field_name"):
		var key: String = str(node.get_meta("field_name"))
		if node is LineEdit:
			out[key] = node.text
		elif node is OptionButton:
			out[key] = node.get_item_text(node.selected) if node.selected >= 0 else ""
	for c in node.get_children():
		_walk_fields(c, out)


func _build_form_control(n: Dictionary) -> Control:
	var label := _arg_text(n, 0, "")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var lbl := Label.new()
	lbl.text = label
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", MUTED)
	v.add_child(lbl)

	var inner := _arg(n, 1)
	if inner != null and inner is Dictionary:
		var c := _build(inner)
		if c:
			v.add_child(c)

	var hint := _arg_text(n, 2, "")
	if hint != "":
		var h := Label.new()
		h.text = hint
		h.add_theme_font_size_override("font_size", 11)
		h.add_theme_color_override("font_color", MUTED)
		v.add_child(h)
	return v


func _build_input(n: Dictionary) -> Control:
	var field_name := _arg_text(n, 0, "field")
	var placeholder := _arg_text(n, 1, "")
	var input_type := _arg_text(n, 2, "text")

	var le := LineEdit.new()
	le.name = "input_" + field_name
	le.placeholder_text = placeholder
	le.custom_minimum_size = Vector2(0, 34)
	le.set_meta("field_name", field_name)
	if input_type == "password":
		le.secret = true

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0d1117")
	sb.border_color = BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	le.add_theme_stylebox_override("normal", sb)
	return le


func _build_select(n: Dictionary) -> Control:
	var field_name := _arg_text(n, 0, "select")
	var placeholder := _arg_text(n, 2, "")
	var preset := _arg_text(n, 4, "")

	var opt := OptionButton.new()
	opt.name = "select_" + field_name
	opt.custom_minimum_size = Vector2(0, 34)
	opt.set_meta("field_name", field_name)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0d1117")
	sb.border_color = BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	opt.add_theme_stylebox_override("normal", sb)

	var items = _resolve_chain(_arg(n, 1, {"k": "Arr", "els": []}))
	var added := 0
	if items.get("k") == "Arr":
		for e in items.get("els", []):
			var item = _resolve_chain(e) if e is Dictionary else e
			var label := _text_of(item) if item is Dictionary else str(item)
			if label != "":
				opt.add_item(label)
				if label == preset:
					opt.selected = added
				added += 1

	if added == 0:
		# no items: still show the placeholder so the control is not blank
		opt.add_item(placeholder if placeholder != "" else "—")
		opt.disabled = true
	return opt


func _build_tabs(n: Dictionary) -> Control:
	var tabs := TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size = Vector2(0, 140)
	for c in _child_controls(_arg(n, 0)):
		tabs.add_child(c)
	return tabs


func _build_tab_item(n: Dictionary) -> Control:
	var trigger := _arg_text(n, 1, "Tab")
	var vb := VBoxContainer.new()
	vb.name = trigger if trigger != "" else "Tab"
	var content := _arg(n, 2)
	if content != null and content is Dictionary:
		var c := _build(content)
		if c:
			vb.add_child(c)
	return vb


func _build_table(n: Dictionary) -> Control:
	## A table is a set of Col(label, data, type). Vanilla Godot ships no
	## DataTable, so the honest native approach is a GridContainer with a header
	## row built from each Col's label and one row per data index.
	var panel := PanelContainer.new()
	panel.name = "Table"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#0f141b")
	sb.border_color = BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)

	var cols := _resolve(_arg(n, 0, {}))
	var col_nodes: Array = []
	if cols.get("k") == "Arr":
		for c in cols.get("els", []):
			col_nodes.append(_resolve(c))

	if col_nodes.is_empty():
		panel.add_child(_plain("empty table"))
		return panel

	var grid := GridContainer.new()
	grid.columns = col_nodes.size()
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# header row
	for cn in col_nodes:
		var h := Label.new()
		h.text = _arg_text(cn, 0, "") if cn.get("k") == "Comp" else _text_of(cn)
		h.add_theme_font_size_override("font_size", 11)
		h.add_theme_color_override("font_color", MUTED)
		grid.add_child(h)

	# data rows: read every Col's data array in parallel
	var heights: int = 0
	var cell_values: Array = []
	for cn in col_nodes:
		var vals: Array = []
		var d: Dictionary = {"k": "Arr", "els": []}
		if cn.get("k") == "Comp":
			var raw: Variant = _arg(cn, 1)
			if raw is Dictionary:
				d = _resolve_chain(raw)
		if d.get("k") == "Arr":
			for e in d.get("els", []):
				var inner = _resolve_chain(e) if e is Dictionary else e
				if inner is Dictionary and inner.get("k") == "Arr":
					# a Col given [[a, b, c]] means one series: splice it
					for ie in inner.get("els", []):
						vals.append(_text_of(ie))
				else:
					vals.append(_text_of(inner if inner is Dictionary else e))
		cell_values.append(vals)
		heights = maxi(heights, vals.size())

	for row in range(heights):
		for col_i in range(col_nodes.size()):
			var vals: Array = cell_values[col_i]
			var cell := Label.new()
			cell.text = str(vals[row]) if row < vals.size() else ""
			cell.add_theme_font_size_override("font_size", 13)
			cell.add_theme_color_override("font_color", TEXT)
			grid.add_child(cell)

	panel.add_child(grid)
	return panel


func _build_col(n: Dictionary) -> Control:
	## A standalone Col only makes sense inside a Table; render it as a caption
	## so a document that references it directly still shows something.
	var lbl := Label.new()
	lbl.text = "%s: %s" % [_arg_text(n, 0, ""), _arg_text(n, 1, "")]
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", MUTED)
	return lbl


func _build_bar_chart(n: Dictionary) -> Control:
	## Drawn with a custom Control so it is real, not an image.
	var chart := _BarChart.new()
	chart.labels = _resolve(_arg(n, 0, {"k": "Arr", "els": []}))
	chart.series = _resolve(_arg(n, 1, {"k": "Arr", "els": []}))
	chart.resolve = Callable(self, "_text_of")
	chart.deref = Callable(self, "_resolve")
	chart.x_label = _arg_text(n, 3, "")
	chart.y_label = _arg_text(n, 4, "")
	var stack_arg: Variant = _arg(n, 6)
	if stack_arg is Dictionary and stack_arg.get("k") == "Bool":
		chart.stacked = bool(stack_arg.get("v", false))
	chart.custom_minimum_size = Vector2(0, _arg(n, 5, 140.0) if typeof(_arg(n, 5)) == TYPE_FLOAT else 140)
	return chart


func _unknown(n: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#161b22")
	sb.border_color = Color("#6e40c9")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.text = "[%s]" % n.get("name", "?")
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color("#b392f0"))
	panel.add_child(lbl)
	return panel


func _plain(text: String) -> Control:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_color_override("font_color", TEXT)
	return lbl


## A real Control that paints a bar chart from parsed labels/series.
class _BarChart extends Control:
	var labels: Dictionary
	var series: Dictionary
	var resolve: Callable
	## Resolves a Ref/StateRef node to its concrete node. Set by the renderer.
	var deref: Callable

	func _collect(node: Dictionary, out: Array) -> void:
		var n: Dictionary = node
		if deref.is_valid() and n.get("k") in ["Ref", "StateRef"]:
			n = deref.call(n)
		match n.get("k"):
			"Num":
				out.append(float(n.get("v", 0.0)))
			"Arr":
				for e in n.get("els", []):
					_collect(e, out)

	## Multiple series arrays stack or group side by side depending on the flag.
	var stacked := false
	var x_label := ""
	var y_label := ""

	func _draw() -> void:
		var bar_w := 28.0
		var gap := 10.0
		var max_h := size.y - 34.0
		var x := 8.0
		var top := 14.0

		# each entry in `series` is one data series
		var all_series: Array = []
		if series.get("k") == "Arr":
			for s in series.get("els", []):
				var one: Array = []
				_collect(s, one)
				if not one.is_empty():
					all_series.append(one)
		if all_series.is_empty():
			return

		var peak: float = 0.0001
		if stacked:
			var n := 0
			for sr in all_series:
				n = maxi(n, sr.size())
			for i in range(n):
				var total := 0.0
				for sr in all_series:
					if i < sr.size():
						total += float(sr[i])
				peak = maxf(peak, total)
		else:
			for sr in all_series:
				for v in sr:
					peak = maxf(peak, float(v))

		var font := ThemeDB.fallback_font
		var label_names: Array = []
		if labels.get("k") == "Arr":
			for l in labels.get("els", []):
				label_names.append(resolve.call(l))

		var count: int = all_series[0].size()
		for i in range(count):
			var base_y: float = size.y - 20.0
			if stacked:
				for si in range(all_series.size()):
					var sr: Array = all_series[si]
					if i >= sr.size():
						continue
					var hh: float = (float(sr[i]) / peak) * max_h
					var col := Color("#58a6ff") if si == 0 else Color("#3fb950")
					draw_rect(Rect2(x, base_y - hh, bar_w, hh), col, true)
					base_y -= hh
			else:
				var n_s: int = all_series.size()
				var w_each: float = maxf(6.0, (bar_w - (n_s - 1) * 2.0) / float(n_s))
				for si in range(n_s):
					var sr: Array = all_series[si]
					if i >= sr.size():
						continue
					var hh: float = (float(sr[i]) / peak) * max_h
					var col := Color("#58a6ff") if si == 0 else Color("#3fb950")
					draw_rect(Rect2(x + si * (w_each + 2.0), size.y - 20.0 - hh, w_each, hh), col, true)

			if i < label_names.size():
				draw_string(font, Vector2(x, size.y - 6.0), str(label_names[i]),
					HORIZONTAL_ALIGNMENT_LEFT, bar_w + gap, 10, Color("#8b949e"))
			x += bar_w + gap

		# axis labels
		if y_label != "":
			draw_string(font, Vector2(2, 10), y_label, HORIZONTAL_ALIGNMENT_LEFT, 200, 9, Color("#6e7681"))
		if x_label != "":
			draw_string(font, Vector2(size.x - 80, size.y - 2), x_label,
				HORIZONTAL_ALIGNMENT_RIGHT, 78, 9, Color("#6e7681"))
