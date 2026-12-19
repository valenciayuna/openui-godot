extends SceneTree
## Records every frame of the demo. Run:
##   xvfb-run -a godot --path . --script tools/record.gd

var renderer: Control
var caption: Label
var status: Label
var frame := 0
var stream_buf := ""
var streaming := false
var shots := 0
var root_node: Node

const OUT_DIR := "/tmp/frames"

## The answer to "plan my weekend in Tokyo" — a screen, not a paragraph.
const TRIP := '''root = Card([head, sub, stats, chart, tbl, act])
head = TextContent("Your Tokyo weekend", "large-heavy")
sub = TextContent("Sat 20 – Sun 21 Dec · 22°C, clear", "small")
stats = Stack([s1, s2, s3], "row")
s1 = TextContent("Budget ¥42,800")
s2 = TextContent("3 stops")
s3 = TextContent("2 booked")
chart = BarChart([d1, d2, d3, d4], [cost], "bar", "day", "yen", 120)
d1 = TextContent("Stay")
d2 = TextContent("Food")
d3 = TextContent("Rail")
d4 = TextContent("Fun")
cost = [18000, 9500, 8300, 7000]
tbl = Table([c1, c2, c3])
c1 = Col("When", [Times], "string")
c2 = Col("Plan", [Plans], "string")
c3 = Col("Cost", [Costs], "string")
Times = ["Sat 7:30", "Sat 11:00", "Sat 18:30"]
Plans = ["Tsukiji breakfast", "Meiji Shrine walk", "Shibuya izakaya"]
Costs = ["¥3,500", "free", "¥6,000"]
act = Buttons([book, swap], "row")
book = Button("Book the shinkansen", @ToAssistant("book"), "primary")
swap = Button("Swap dinner", @ToAssistant("swap"), "ghost")
'''

## A form the user can actually fill in and submit.
const FORM := '''root = Form("prefs", acts, [f1, f2, f3])
f1 = FormControl("Where", Input("city", "Tokyo", "text"))
f2 = FormControl("Budget", Select("budget", levels, "Pick a range", null, "Mid"))
f3 = FormControl("Style", Input("style", "food, walking, museums", "text"))
acts = Buttons([go], "row")
go = Button("Plan it", @ToAssistant("plan"), "primary")
levels = ["Budget", "Mid", "Luxury"]
'''

## The streamed follow-up.
const CONFIRM := '''root = Card([h, s, b])
h = TextContent("Trip booked", "large-heavy")
s = TextContent("Shinkansen Sun 17:10, seat 12A. Added to your calendar.", "body")
b = Button("Open itinerary", @ToAssistant("open"), "primary")
'''


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	RenderingServer.set_default_clear_color(Color("#0d1117"))


func _process(_delta: float) -> bool:
	if frame == 0:
		_build()
	frame += 1
	_grab()

	if frame == 90:
		var updated := TRIP.replace('TextContent("Budget ¥42,800")', 'TextContent("Budget ¥40,300")')
		renderer.render_source(updated)
		caption.text = "the assistant changes one number — the screen updates, nothing re-parses"

	if frame == 150:
		renderer.render_source(FORM)
		caption.text = "a form: real LineEdits, a real dropdown, and a submit that returns values"
		# type into the fields so the submit has something to report
		var edits: Array = []
		_find_all(renderer, "LineEdit", edits)
		if edits.size() >= 1:
			edits[0].text = "Osaka"
		if edits.size() >= 2:
			edits[1].text = "street food, arcades"

	if frame == 200:
		var btns: Array = []
		_find_all(renderer, "Button", btns)
		if not btns.is_empty():
			btns[0].emit_signal("pressed")
		caption.text = "submitting hands the host app the field values as a dictionary"

	if frame == 245:
		var bad := 'root = Card([h, broken])\nh = TextContent("Almost there")\nbroken = FlightCard("HND to ITM", missing)'
		renderer.render_source(bad)
		var v = renderer.get_validation()
		caption.text = "a component this renderer does not know: %d issue reported, page still usable" % v.size()

	if frame == 300:
		streaming = true
		stream_buf = ""
		renderer.render_source("")
		caption.text = "streaming — the screen builds itself while the model is still typing"

	if streaming:
		stream_buf = CONFIRM.substr(0, mini(stream_buf.length() + 1, CONFIRM.length()))
		renderer.render_source(stream_buf)
		status.text = "%d / %d chars received" % [stream_buf.length(), CONFIRM.length()]
		if stream_buf.length() >= CONFIRM.length():
			streaming = false
			caption.text = "done — that UI was never fetched, only described"
			status.text = ""

	if frame >= 600:
		print("frames written: ", shots)
		quit(0)
	return false


func _find_all(root: Node, cls: String, out: Array) -> void:
	if root.get_class() == cls or root.is_class(cls):
		out.append(root)
	for c in root.get_children():
		_find_all(c, cls, out)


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
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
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

	renderer.render_source(TRIP)
	caption.text = "an assistant answered with a screen, not a paragraph — 14/14 components"


func _grab() -> void:
	var vp := root.get_viewport()
	if vp == null:
		return
	var img: Image = vp.get_texture().get_image()
	if img == null:
		return
	img.save_png("%s/f%04d.png" % [OUT_DIR, frame])
	shots += 1
