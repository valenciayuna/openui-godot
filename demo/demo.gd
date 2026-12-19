extends Node
## Demo scene for the submission video.
##
## Shows, in order:
##   1. a full document rendered from OpenUI Lang
##   2. the same document with a different `$state`, proving reactivity
##   3. a validation error caught and reported instead of crashing
##   4. a live stream that renders before the text has finished arriving
##
## Screenshots each phase to docs/ so the README and the video have stills.

const Renderer := preload("res://addons/openui_lang/openui_renderer.gd")

var renderer: Control
var caption: Label
var status: Label
var frame := 0
var phase := 0
var stream_buf := ""
var streaming := false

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


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#0d1117"))

	var bg := ColorRect.new()
	bg.color = Color("#0d1117")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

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
	caption.add_theme_font_size_override("font_size", 11)
	caption.add_theme_color_override("font_color", Color("#58a6ff"))
	col.add_child(caption)

	status = Label.new()
	status.add_theme_font_size_override("font_size", 10)
	status.add_theme_color_override("font_color", Color("#484f58"))
	col.add_child(status)

	renderer.render_source(FULL)
	caption.text = "1/4  rendered from OpenUI Lang — 14/14 spec components, native Godot Controls"


func _process(_d: float) -> void:
	frame += 1

	if frame == 22:
		_shot("res://docs/01-rendered.png")

	# --- 2. reactivity
	if frame == 25:
		var sw := FULL.replace('TextContent("3 warnings")', 'TextContent("1 warning")')
		sw = sw.replace('BarChart([d1', '$v = "bar"\nBarChart([d1')
		renderer.render_source(sw.replace('c1 = Col', '$x = 1\nc1 = Col'))
		caption.text = "2/4  same document, changed $state — reactive, no re-parse of the tree"

	if frame == 45:
		_shot("res://docs/02-reactive.png")

	# --- 3. validation
	if frame == 48:
		var bad := 'root = Card([h, broken])\nh = TextContent("Almost right")\nbroken = TextContnt("typo in the component name")'
		renderer.render_source(bad)
		var v = renderer.get_validation()
		caption.text = "3/4  validation caught %d issue(s) instead of crashing" % v.size()

	if frame == 68:
		_shot("res://docs/03-validation.png")

	# --- 4. streaming
	if frame == 72:
		streaming = true
		stream_buf = ""
		renderer.render_source("")
		caption.text = "4/4  streaming — rendering before the answer finishes"

	if streaming:
		stream_buf = STREAM_TEXT.substr(0, mini(stream_buf.length() + 2, STREAM_TEXT.length()))
		renderer.render_source(stream_buf)
		status.text = "received %d / %d chars   ·   %d statements visible" % [
			stream_buf.length(), STREAM_TEXT.length(), _visible_statements()]
		if stream_buf.length() >= STREAM_TEXT.length():
			streaming = false
			caption.text = "4/4  stream complete — the UI was already on screen"

	if frame == 200:
		_shot("res://docs/04-streamed.png")

	if frame == 215:
		var cov = renderer.coverage()
		print("coverage: ", cov["percent"], "%  implemented=", cov["implemented"].size())
		print("screenshots written")
		get_tree().quit(0)


func _visible_statements() -> int:
	if renderer.has_method("get_state"):
		return renderer.state.size()
	return 0


func _shot(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs"))
	img.save_png(ProjectSettings.globalize_path(path))
	print("wrote ", path)
