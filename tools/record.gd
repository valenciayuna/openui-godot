extends SceneTree
## Records every frame of the demo as a PNG so they can be cut into a video.
## Run: xvfb-run -a godot --path . --script tools/record.gd

var renderer: Control
var caption: Label
var status: Label
var frame := 0
var stream_buf := ""
var streaming := false
var shots := 0
var root_node: Node

const OUT_DIR := "/tmp/frames"

const FULL := '''root = Card([head, sub, metrics, chart, tbl, actions])
head = TextContent("Disk health", "large-heavy")
sub = TextContent("dsk-0000000000024612 · gcp-us-central1", "small")
metrics = Stack([m1, m2, m3], "row")
m1 = TextContent("91 / 100 score")
m2 = TextContent("3 warnings")
m3 = TextContent("0 critical")
chart = BarChart([d1, d2, d3, d4, d5], [bytes], "bar", "day", "bytes", 130)
d1 = TextContent("Mon")
d2 = TextContent("Tue")
d3 = TextContent("Wed")
d4 = TextContent("Thu")
d5 = TextContent("Fri")
bytes = [120, 340, 210, 480, 300]
tbl = Table([c1, c2])
c1 = Col("Check", [Checks], "string")
c2 = Col("Severity", [Severities], "string")
Checks = ["mount tokens", "metrics", "client count"]
Severities = ["warning", "warning", "warning"]
actions = Buttons([again, ignore], "row")
again = Button("Run scan again", @ToAssistant("scan"), "primary")
ignore = Button("Ignore", @ToAssistant("ignore"), "ghost")
'''

const STREAM_TEXT := '''root = Card([h, s, b])
h = TextContent("All green", "large-heavy")
s = TextContent("188 tests passing, nothing to fix.", "body")
b = Button("Ship it", @ToAssistant("ship"), "primary")
'''


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	RenderingServer.set_default_clear_color(Color("#0d1117"))
	pass


func _initialize() -> void:
	pass


func _process(_delta: float) -> bool:
	if frame == 0:
		_build()
	frame += 1

	_grab()

	if frame == 70:
		var sw := FULL.replace('TextContent("3 warnings")', 'TextContent("1 warning")')
		renderer.render_source(sw)
		caption.text = "same document, changed $state — reactive"

	if frame == 115:
		var bad := 'root = Card([h, broken])\nh = TextContent("Almost right")\nbroken = TextContnt("typo")'
		renderer.render_source(bad)
		var v = renderer.get_validation()
		caption.text = "validation caught %d issue instead of crashing" % v.size()

	if frame == 155:
		streaming = true
		stream_buf = ""
		renderer.render_source("")
		caption.text = "streaming — rendering before the answer finishes"

	if streaming:
		stream_buf = STREAM_TEXT.substr(0, mini(stream_buf.length() + 1, STREAM_TEXT.length()))
		renderer.render_source(stream_buf)
		status.text = "%d / %d chars received" % [stream_buf.length(), STREAM_TEXT.length()]
		if stream_buf.length() >= STREAM_TEXT.length():
			streaming = false
			caption.text = "stream complete — the UI was already on screen"
			status.text = ""

	if frame >= 600:
		print("frames written: ", shots)
		quit(0)
	return false


func _build() -> void:
	var Renderer := load("res://addons/openui_lang/openui_renderer.gd")

	root_node = Control.new()
	root_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(root_node)

	var bg := ColorRect.new()
	bg.color = Color("#0d1117")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_node.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 30)
	root_node.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	var bar := Label.new()
	bar.text = "OpenUI  →  Godot      native Control nodes · streamed · validated"
	bar.add_theme_font_size_override("font_size", 12)
	bar.add_theme_color_override("font_color", Color("#6e7681"))
	col.add_child(bar)

	renderer = Renderer.new()
	renderer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(renderer)

	caption = Label.new()
	caption.add_theme_font_size_override("font_size", 12)
	caption.add_theme_color_override("font_color", Color("#58a6ff"))
	col.add_child(caption)

	status = Label.new()
	status.add_theme_font_size_override("font_size", 10)
	status.add_theme_color_override("font_color", Color("#484f58"))
	col.add_child(status)

	renderer.render_source(FULL)
	caption.text = "14/14 OpenUI Lang components, rendered as native Godot Controls"


func _grab() -> void:
	var vp := root.get_viewport()
	if vp == null:
		return
	var img: Image = vp.get_texture().get_image()
	if img == null:
		return
	img.save_png("%s/f%04d.png" % [OUT_DIR, frame])
	shots += 1
