extends Control
## A minimal, runnable example of the OpenUI → Godot renderer.
##
## Run it: open this project in Godot 4.4+ and press F5.
##
## What it shows:
##   1. a document rendered from OpenUI Lang
##   2. a button press arriving as a signal
##   3. a streamed document assembling itself
##   4. a hand-editable editor where you can type OpenUI Lang and watch it render
##
## There is no network here and no model: paste what a model wrote, and it renders.

const Renderer := preload("res://addons/openui_lang/openui_renderer.gd")

const SAMPLE := '''root = Card([head, sub, stats, act])
head = TextContent("Your Tokyo weekend", "large-heavy")
sub  = TextContent("Sat 20 – Sun 21 Dec · 22°C, clear", "small")
stats = Stack([s1, s2, s3], "row")
s1 = TextContent("Budget ¥42,800")
s2 = TextContent("3 stops")
s3 = TextContent("2 booked")
act  = Buttons([book, swap], "row")
book = Button("Book the shinkansen", @ToAssistant("book"), "primary")
swap = Button("Swap dinner", @ToAssistant("swap"), "ghost")
'''

var editor: TextEdit
var output: Control
var log_label: Label
var streaming := false
var stream_buf := ""
var stream_src := ""


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#0d1117"))

	var bg := ColorRect.new()
	bg.color = Color("#0d1117")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root_box := VBoxContainer.new()
	root_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_box.add_theme_constant_override("margin_left", 24)
	root_box.add_theme_constant_override("margin_top", 20)
	add_child(root_box)

	var title := Label.new()
	title.text = "OpenUI → Godot   ·   type OpenUI Lang on the left, the UI renders on the right"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color("#8b949e"))
	root_box.add_child(title)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 18)
	root_box.add_child(split)

	# --- left: the editor
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 8)
	split.add_child(left)

	editor = TextEdit.new()
	editor.text = SAMPLE
	editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	editor.add_theme_font_size_override("font_size", 13)
	editor.wrap_mode = TextEdit.LINE_WRAPPING_NONE
	left.add_child(editor)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 8)
	left.add_child(btns)

	var render_btn := Button.new()
	render_btn.text = "Render"
	render_btn.pressed.connect(_render)
	btns.add_child(render_btn)

	var stream_btn := Button.new()
	stream_btn.text = "Stream it"
	stream_btn.pressed.connect(_start_stream)
	btns.add_child(stream_btn)

	# --- right: the output
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	split.add_child(right)

	output = Renderer.new()
	output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	output.action.connect(_on_action)
	output.submitted.connect(_on_submit)
	right.add_child(output)

	log_label = Label.new()
	log_label.text = "ready"
	log_label.add_theme_font_size_override("font_size", 11)
	log_label.add_theme_color_override("font_color", Color("#5a6270"))
	right.add_child(log_label)

	_render()


func _process(delta: float) -> void:
	if not streaming:
		return
	var n: int = mini(stream_buf.length() + 12, stream_src.length())
	stream_buf = stream_src.substr(0, n)
	output.feed_token_chunk(stream_buf)
	log_label.text = "streaming %d / %d chars" % [stream_buf.length(), stream_src.length()]
	if n >= stream_src.length():
		streaming = false
		log_label.text = "stream complete — the UI was already on screen"


func _render() -> void:
	output.render_source(editor.text)
	var n: int = output.get_validation().size()
	log_label.text = "rendered · coverage %d%% · %d validation note(s)" % [
		int(output.coverage()["percent"]), n]


func _start_stream() -> void:
	stream_src = editor.text
	stream_buf = ""
	streaming = true
	output.render_source("")


func _on_action(name: String, payload: Variant) -> void:
	log_label.text = "action: %s(%s)" % [name, str(payload)]


func _on_submit(form_name: String, values: Dictionary) -> void:
	log_label.text = "submitted %s → %s" % [form_name, str(values)]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F5:
		_render()
