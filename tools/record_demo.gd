extends SceneTree
## The submission demo, built as a sequence of explained scenes.
##
## Every beat has (a) the OpenUI Lang being written, (b) the UI it becomes,
## and (c) a one-line caption saying what the viewer should notice.
## Run: xvfb-run -a godot --path . --script tools/record_demo.gd

var t := 0.0
var frame := 0
var shots := 0
var beat := -1

var script_lines: Array = []
var script_shown := ""

var lay: Control
var code_panel: PanelContainer
var code_label: Label
var stage: Control
var renderer: Control
var game_layer: Control
var headline: Label
var subline: Label
var overlay_tint: ColorRect

var stream_buf := ""
var streaming := false
var stream_source := ""

const OUT_DIR := "/tmp/demo"
const FPS := 30

# ---------------------------------------------------------------- the beats
const BEAT_TITLE := 0
const BEAT_PROBLEM := 1
const BEAT_CODE := 2
const BEAT_RESULT := 3
const BEAT_STREAM := 4
const BEAT_FORM := 5
const BEAT_GAME := 6
const BEAT_GAME_STREAM := 7
const BEAT_END := 8

const TRIP_CODE := '''root = Card([head, sub, stats, chart, tbl, act])
head = TextContent("Your Tokyo weekend", "large-heavy")
sub  = TextContent("Sat 20 – Sun 21 Dec · 22°C, clear", "small")
stats = Stack([s1, s2, s3], "row")
s1 = TextContent("Budget ¥42,800")
s2 = TextContent("3 stops")
s3 = TextContent("2 booked")
chart = BarChart([d1, d2, d3, d4], [cost], "bar", "day", "yen", 120)
tbl  = Table([c1, c2, c3])
c1 = Col("When", [Times], "string")
act  = Buttons([book], "row")
book = Button("Book the shinkansen", @ToAssistant("book"), "primary")
'''

const TRIP_FULL := '''root = Card([head, sub, stats, chart, tbl, act])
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

const FORM_DOC := '''root = Form("prefs", acts, [f1, f2])
f1 = FormControl("Where", Input("city", "Tokyo", "text"))
f2 = FormControl("Budget", Select("budget", levels, "Pick a range", null, "Mid"))
acts = Buttons([go], "row")
go = Button("Plan it", @ToAssistant("plan"), "primary")
levels = ["Budget", "Mid", "Luxury"]
'''

const NPC_DOC := '''root = Card([who, line, opts], "warning")
who = TextContent("WARDEN  ·  depth 3", "small")
line = TextContent("You are bleeding. The gate opens for 120 gold, or you take it from me.", "body")
opts = Buttons([pay, fight], "row")
pay = Button("Pay 120 gold", @ToAssistant("pay"), "primary")
fight = Button("Fight", @ToAssistant("fight"), "secondary")
'''

const STREAM_DOC := '''root = Card([h, s, b])
h = TextContent("Trip booked", "large-heavy")
s = TextContent("Shinkansen Sun 17:10, seat 12A. Added to your calendar.", "body")
b = Button("Open itinerary", @ToAssistant("open"), "primary")
'''

# beat -> (start_second, end_second)
const TIMELINE := {
	BEAT_TITLE: [0.0, 4.0],
	BEAT_PROBLEM: [4.0, 11.0],
	BEAT_CODE: [11.0, 20.0],
	BEAT_RESULT: [20.0, 28.0],
	BEAT_STREAM: [28.0, 37.0],
	BEAT_FORM: [37.0, 46.0],
	BEAT_GAME: [46.0, 56.0],
	BEAT_GAME_STREAM: [56.0, 68.0],
	BEAT_END: [68.0, 74.0],
}


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	RenderingServer.set_default_clear_color(Color("#08090c"))


func _process(delta: float) -> bool:
	if frame == 0:
		_build()
		frame = 1
		return false

	frame += 1
	t += delta

	if headline == null:
		return false

	var b := _beat_at(t)
	if b != beat:
		beat = b
		_enter_beat(b)

	_animate_beat(b, t)
	_grab()

	if t >= 74.0:
		print("demo frames: ", shots)
		quit(0)
	return false


func _beat_at(time: float) -> int:
	for b in TIMELINE:
		var w: Array = TIMELINE[b]
		if time >= float(w[0]) and time < float(w[1]):
			return b
	return BEAT_END


func _set_renderer_layout(for_game: bool) -> void:
	if for_game:
		renderer.anchor_left = 1.0
		renderer.anchor_top = 1.0
		renderer.anchor_right = 1.0
		renderer.anchor_bottom = 1.0
		renderer.offset_left = -700
		renderer.offset_top = -330
		renderer.offset_right = -40
		renderer.offset_bottom = -50
	else:
		renderer.anchor_left = 1.0
		renderer.anchor_top = 0.0
		renderer.anchor_right = 1.0
		renderer.anchor_bottom = 1.0
		renderer.offset_left = -720
		renderer.offset_top = 150
		renderer.offset_right = -44
		renderer.offset_bottom = -60


func _enter_beat(b: int) -> void:
	# reset everything each beat
	code_panel.visible = false
	renderer.visible = false
	game_layer.visible = false
	headline.visible = false
	subline.visible = false
	code_label.text = ""
	streaming = false
	stream_buf = ""
	for c in renderer.get_children():
		c.queue_free()
	renderer.render_source("")

	match b:
		BEAT_TITLE:
			headline.visible = true
			subline.visible = true
			headline.text = "OpenUI for Godot"
			subline.text = "render OpenUI Lang as native Control nodes, live while the model streams"

		BEAT_PROBLEM:
			headline.visible = true
			headline.text = "Every generative UI demo looks the same."
			subline.text = "A card in a browser tab. Godot has no DOM — nothing renders there yet."

		BEAT_CODE:
			code_panel.visible = true
			headline.visible = true
			headline.text = "The model writes this"
			subline.text = "OpenUI Lang — a line per component, plain text"

		BEAT_RESULT:
			_set_renderer_layout(false)
			renderer.visible = true
			code_panel.visible = true
			headline.visible = true
			headline.text = "The renderer turns it into this"
			subline.text = "real PanelContainer, Label, Button — not a picture of a UI"
			code_label.text = TRIP_CODE
			renderer.render_source(TRIP_FULL)

		BEAT_STREAM:
			_set_renderer_layout(false)
			renderer.visible = true
			code_panel.visible = true
			headline.visible = true
			headline.text = "And it renders before the text finishes"
			subline.text = "every chunk re-parses; the screen assembles itself"
			streaming = true
			stream_source = STREAM_DOC
			stream_buf = ""

		BEAT_FORM:
			_set_renderer_layout(false)
			renderer.visible = true
			headline.visible = true
			headline.text = "Forms are real inputs"
			subline.text = "LineEdit and OptionButton — values come back as a dictionary"
			renderer.render_source(FORM_DOC)

		BEAT_GAME:
			_set_renderer_layout(true)
			game_layer.visible = true
			headline.visible = true
			headline.text = "In a game, the UI lives inside the world"
			subline.text = "the dungeon keeps simulating while the panel is drawn over it"

		BEAT_GAME_STREAM:
			_set_renderer_layout(true)
			game_layer.visible = true
			renderer.visible = true
			headline.visible = true
			headline.text = "An NPC hands you a new screen, mid-run"
			subline.text = "written by the model, streamed into the game, its buttons change real state"
			streaming = true
			stream_source = NPC_DOC
			stream_buf = ""

		BEAT_END:
			headline.visible = true
			subline.visible = true
			headline.text = "14/14 components · 102 tests · zero dependencies"
			subline.text = "github.com/valenciayuna/openui-godot"


func _animate_beat(b: int, time: float) -> void:
	var w: Array = TIMELINE[b]
	var local: float = time - w[0]

	match b:
		BEAT_TITLE:
			headline.modulate.a = clampf(local / 0.6, 0.0, 1.0)
			subline.modulate.a = clampf((local - 0.5) / 0.8, 0.0, 1.0)

		BEAT_PROBLEM:
			headline.modulate.a = clampf(local / 0.5, 0.0, 1.0)
			subline.modulate.a = clampf((local - 1.5) / 0.8, 0.0, 1.0)

		BEAT_CODE:
			# type the code in
			var chars := int(clampf(local / 6.0, 0.0, 1.0) * TRIP_CODE.length())
			code_label.text = TRIP_CODE.substr(0, chars)
			headline.modulate.a = clampf(local / 0.4, 0.0, 1.0)

		BEAT_STREAM:
			if streaming:
				var speed := 25.0
				var n := int(clampf(local * speed, 0.0, float(stream_source.length())))
				stream_buf = stream_source.substr(0, n)
				renderer.render_source(stream_buf)
				code_label.text = stream_buf
				if n >= stream_source.length():
					streaming = false

		BEAT_GAME:
			_game_tick(local)
			headline.modulate.a = clampf(local / 0.5, 0.0, 1.0)

		BEAT_GAME_STREAM:
			_game_tick(local + 10.0)
			if streaming:
				# stream fast enough to be readable inside a 12s beat
				var n2 := int(clampf(local * 30.0, 0.0, float(stream_source.length())))
				stream_buf = stream_source.substr(0, n2)
				renderer.render_source(stream_buf)
				if n2 >= stream_source.length():
					streaming = false

		BEAT_END:
			headline.modulate.a = clampf(local / 0.6, 0.0, 1.0)
			subline.modulate.a = clampf((local - 0.5) / 0.8, 0.0, 1.0)


var _gturn := 0
var _gacc := 0.0
var _hp := 34
var _hpbar: ColorRect
var _hudlbl: Label

func _game_tick(local: float) -> void:
	_gacc += 1.0 / float(FPS)
	if _gacc > 0.4:
		_gacc = 0.0
		_gturn += 1
		if _gturn % 5 == 0 and _hp > 1:
			_hp -= 1
			_hpbar.size.x = maxf(0.0, 180.0 * float(_hp) / 100.0)
			_hudlbl.text = "DEPTH 3          GOLD 120"


func _build() -> void:
	var Renderer := load("res://addons/openui_lang/openui_renderer.gd")

	var rootc := Control.new()
	rootc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(rootc)

	var bg := ColorRect.new()
	bg.color = Color("#08090c")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rootc.add_child(bg)

	# --- the game layer (hidden until the game beats)
	game_layer = Control.new()
	game_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rootc.add_child(game_layer)

	var art := _Dungeon.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game_layer.add_child(art)

	var player := _Actor.new()
	player.position = Vector2(300, 452)
	game_layer.add_child(player)

	var warden := _Actor.new()
	warden.set("body_color", Color("#c03030"))
	warden.set("scale_v", 1.35)
	warden.position = Vector2(860, 430)
	game_layer.add_child(warden)

	var hud := PanelContainer.new()
	hud.position = Vector2(28, 24)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.85)
	sb.border_color = Color("#1e2530")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(14)
	hud.add_theme_stylebox_override("panel", sb)
	game_layer.add_child(hud)

	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 8)
	hud.add_child(hv)

	_hudlbl = Label.new()
	_hudlbl.add_theme_font_size_override("font_size", 15)
	_hudlbl.add_theme_color_override("font_color", Color("#e8d5b0"))
	_hudlbl.text = "DEPTH 3          GOLD 120"
	hv.add_child(_hudlbl)

	var hpb := ColorRect.new()
	hpb.color = Color("#1e2530")
	hpb.custom_minimum_size = Vector2(180, 8)
	hv.add_child(hpb)

	_hpbar = ColorRect.new()
	_hpbar.color = Color("#c03030")
	_hpbar.size = Vector2(180 * 0.34, 8)
	hpb.add_child(_hpbar)

	# --- the code column
	code_panel = PanelContainer.new()
	code_panel.anchor_left = 0.0
	code_panel.anchor_top = 0.0
	code_panel.anchor_right = 0.0
	code_panel.anchor_bottom = 0.0
	code_panel.offset_left = 44
	code_panel.offset_top = 150
	code_panel.offset_right = 560
	code_panel.offset_bottom = 760
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color("#0d1117")
	csb.border_color = Color("#21262d")
	csb.set_border_width_all(1)
	csb.set_corner_radius_all(10)
	csb.set_content_margin_all(18)
	code_panel.add_theme_stylebox_override("panel", csb)
	rootc.add_child(code_panel)

	code_label = Label.new()
	code_label.add_theme_font_size_override("font_size", 13)
	code_label.add_theme_color_override("font_color", Color("#7ee787"))
	code_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	code_panel.add_child(code_label)

	# --- the render stage
	renderer = Renderer.new()
	renderer.anchor_left = 1.0
	renderer.anchor_top = 0.0
	renderer.anchor_right = 1.0
	renderer.anchor_bottom = 1.0
	renderer.offset_left = -720
	renderer.offset_top = 150
	renderer.offset_right = -44
	renderer.offset_bottom = -60
	rootc.add_child(renderer)

	# --- headline block
	headline = Label.new()
	headline.position = Vector2(44, 46)
	headline.add_theme_font_size_override("font_size", 34)
	headline.add_theme_color_override("font_color", Color("#ffffff"))
	rootc.add_child(headline)

	subline = Label.new()
	subline.position = Vector2(46, 96)
	subline.add_theme_font_size_override("font_size", 15)
	subline.add_theme_color_override("font_color", Color("#8b949e"))
	rootc.add_child(subline)


func _grab() -> void:
	var vp := root.get_viewport()
	if vp == null:
		return
	var img: Image = vp.get_texture().get_image()
	if img == null:
		return
	img.save_png("%s/f%05d.png" % [OUT_DIR, frame])
	shots += 1


class _Dungeon extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var horizon := h * 0.52
		draw_rect(Rect2(0, 0, w, horizon), Color("#0b0d11"), true)
		draw_rect(Rect2(0, horizon, w, h - horizon), Color("#0e1117"), true)
		for i in range(14):
			var tt := float(i) / 13.0
			var y := horizon + (h - horizon) * (tt * tt)
			draw_line(Vector2(0, y), Vector2(w, y), Color(0.16, 0.19, 0.24, 0.04 + 0.10 * tt), 1.0)
		var vx := w * 0.5
		for i in range(-9, 10):
			draw_line(Vector2(vx, horizon), Vector2(vx + float(i) * (w / 7.0), h),
				Color(0.13, 0.16, 0.20, 0.20), 1.0)
		for i in range(20):
			draw_rect(Rect2(0, horizon - i * 2, w, 2),
				Color(0.91, 0.64, 0.24, 0.012 * (20 - i)), true)
		draw_circle(Vector2(w * 0.18, h * 0.86), 120, Color(0.91, 0.64, 0.24, 0.030))
		draw_circle(Vector2(w * 0.82, h * 0.86), 120, Color(0.91, 0.64, 0.24, 0.030))
		for i in range(26):
			var a := 0.020 * (26 - i) / 26.0
			draw_rect(Rect2(0, i, w, 1), Color(0, 0, 0, a), true)
			draw_rect(Rect2(i, 0, 1, h), Color(0, 0, 0, a * 0.8), true)


class _Actor extends Control:
	var body_color := Color("#e8a33d")
	var scale_v := 1.0

	func _ready() -> void:
		custom_minimum_size = Vector2(26, 52)
		size = Vector2(26, 52)

	func _draw() -> void:
		var sv: float = scale_v
		draw_rect(Rect2(6, 34 * sv, 5, 16 * sv), body_color.darkened(0.35), true)
		draw_rect(Rect2(15, 34 * sv, 5, 16 * sv), body_color.darkened(0.35), true)
		draw_rect(Rect2(4, 16 * sv, 18, 20 * sv), body_color, true)
		draw_rect(Rect2(7, 4 * sv, 12, 11 * sv), body_color.lightened(0.25), true)
		draw_rect(Rect2(4, 16 * sv, 2, 20 * sv), body_color.lightened(0.4), true)
