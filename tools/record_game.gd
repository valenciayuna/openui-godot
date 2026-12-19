extends SceneTree
## Records the in-game demo: an NPC dialogue panel that arrives as streamed
## OpenUI Lang, drawn over a running game with real state.
## Run: xvfb-run -a godot --path . --script tools/record_game.gd

var world: Control
var hud: PanelContainer
var hud_label: Label
var hp_bar: ColorRect
var hp_bg: ColorRect
var actor: Control
var npc_glyph: Control
var npc_panel: Control
var caption: Label
var status: Label

var hp := 34
var gold := 120
var depth := 3
var tick := 0.0
var turn := 0
var frame := 0
var stream_buf := ""
var streaming := false
var shots := 0
var overlay: Control

const OUT_DIR := "/tmp/frames2"

const NPC_DIALOGUE := '''root = Card([who, line, opts], "warning")
who = TextContent("WARDEN  ·  depth 3", "small")
line = TextContent("You are bleeding. The gate behind me opens for 120 gold, or you take it from me.", "body")
opts = Buttons([pay, fight], "row")
pay = Button("Pay 120 gold", @ToAssistant("pay"), "primary")
fight = Button("Fight", @ToAssistant("fight"), "secondary")
'''


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	RenderingServer.set_default_clear_color(Color("#08090c"))


func _process(delta: float) -> bool:
	if frame == 0:
		_build()
	frame += 1

	# --- the game loop keeps running the whole time
	tick += delta
	if tick > 0.45:
		tick = 0.0
		turn += 1
		if turn % 5 == 0 and hp > 1:
			hp -= 1
			_refresh_hud()
		_bob()

	if frame == 80:
		streaming = true
		stream_buf = ""

	if streaming:
		stream_buf = NPC_DIALOGUE.substr(0, mini(stream_buf.length() + 2, NPC_DIALOGUE.length()))
		npc_panel.render_source(stream_buf)
		status.text = "%d / %d chars received   ·   game still running" % [
			stream_buf.length(), NPC_DIALOGUE.length()]
		if stream_buf.length() >= NPC_DIALOGUE.length():
			streaming = false
			caption.text = "the panel finished arriving mid-frame — the world never paused"
			npc_panel.action.connect(_on_action)

	if frame == 300:
		_passive_idle()

	_grab()

	if frame >= 520:
		print("frames: ", shots, "  hp=", hp, " gold=", gold)
		quit(0)
	return false


func _passive_idle() -> void:
	caption.text = "a button changes the game: paying 120 gold empties the wallet"


func _on_action(name: String, _payload: Variant) -> void:
	if name == "pay" and gold >= 120:
		gold -= 120
		hp = mini(100, hp + 20)
		caption.text = "paid the warden — GOLD 120 → 0, healed through the gate"
	elif name == "fight":
		hp = maxi(1, hp - 15)
		caption.text = "took the fight instead — HP dropped"
	_refresh_hud()


func _refresh_hud() -> void:
	hud_label.text = "DEPTH %d          GOLD %d" % [depth, gold]
	hp_bar.size.x = maxf(0.0, 180.0 * (float(hp) / 100.0))


func _bob() -> void:
	actor.position.y = 452 + (2 if turn % 2 == 0 else 0)


func _build() -> void:
	var Renderer := load("res://addons/openui_lang/openui_renderer.gd")

	world = Control.new()
	world.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(world)

	# --- dungeon art: everything drawn once in _draw, zero textures
	var art := _Dungeon.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world.add_child(art)

	# --- the player silhouette
	actor = _Actor.new()
	actor.position = Vector2(300, 452)
	world.add_child(actor)

	# --- the warden, larger and red
	npc_glyph = _Actor.new()
	npc_glyph.set("body_color", Color("#c03030"))
	npc_glyph.set("scale_v", 1.35)
	npc_glyph.position = Vector2(860, 430)
	world.add_child(npc_glyph)

	# --- HUD, top-left, reads live state
	hud = PanelContainer.new()
	hud.position = Vector2(28, 24)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.08, 0.82)
	sb.border_color = Color("#1e2530")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(14)
	hud.add_theme_stylebox_override("panel", sb)
	world.add_child(hud)

	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 8)
	hud.add_child(hv)

	hud_label = Label.new()
	hud_label.add_theme_font_size_override("font_size", 15)
	hud_label.add_theme_color_override("font_color", Color("#e8d5b0"))
	hv.add_child(hud_label)

	hp_bg = ColorRect.new()
	hp_bg.color = Color("#1e2530")
	hp_bg.custom_minimum_size = Vector2(180, 8)
	hv.add_child(hp_bg)

	hp_bar = ColorRect.new()
	hp_bar.color = Color("#c03030")
	hp_bar.size = Vector2(180, 8)
	hp_bar.position = Vector2(0, 0)
	hp_bg.add_child(hp_bar)

	_refresh_hud()

	# --- the streamed panel, bottom-right
	npc_panel = Renderer.new()
	npc_panel.anchor_left = 1.0
	npc_panel.anchor_top = 1.0
	npc_panel.anchor_right = 1.0
	npc_panel.anchor_bottom = 1.0
	npc_panel.offset_left = -700.0
	npc_panel.offset_top = -340.0
	npc_panel.offset_right = -40.0
	npc_panel.offset_bottom = -54.0
	world.add_child(npc_panel)

	caption = Label.new()
	caption.position = Vector2(28, 742)
	caption.add_theme_font_size_override("font_size", 13)
	caption.add_theme_color_override("font_color", Color("#e8a33d"))
	world.add_child(caption)
	caption.text = "in-game NPC — the dialogue panel is written by the model, live"

	status = Label.new()
	status.position = Vector2(28, 766)
	status.add_theme_font_size_override("font_size", 10)
	status.add_theme_color_override("font_color", Color("#5a6270"))
	world.add_child(status)


func _grab() -> void:
	var vp := root.get_viewport()
	if vp == null:
		return
	var img: Image = vp.get_texture().get_image()
	if img == null:
		return
	img.save_png("%s/f%04d.png" % [OUT_DIR, frame])
	shots += 1


## The dungeon: perspective floor, walls, two torch pools, vignette.
## All flat fills and lines — no shaders, no textures, no lights.
class _Dungeon extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		var horizon := h * 0.52

		# back wall
		draw_rect(Rect2(0, 0, w, horizon), Color("#0b0d11"), true)
		# floor
		draw_rect(Rect2(0, horizon, w, h - horizon), Color("#0e1117"), true)

		# floor depth lines, brighter near the viewer
		for i in range(14):
			var t := float(i) / 13.0
			var y := horizon + (h - horizon) * (t * t)
			var alpha := 0.04 + 0.10 * t
			draw_line(Vector2(0, y), Vector2(w, y), Color(0.16, 0.19, 0.24, alpha), 1.0)

		# converging floor lines to a vanishing point
		var vx := w * 0.5
		for i in range(-9, 10):
			var xb := vx + float(i) * (w / 7.0)
			draw_line(Vector2(vx, horizon), Vector2(xb, h), Color(0.13, 0.16, 0.20, 0.20), 1.0)

		# horizon glow
		for i in range(20):
			var a := 0.012 * (20 - i)
			draw_rect(Rect2(0, horizon - i * 2, w, 2), Color(0.91, 0.64, 0.24, a), true)

		# two torch pools on the floor
		draw_circle(Vector2(w * 0.18, h * 0.86), 120, Color(0.91, 0.64, 0.24, 0.030))
		draw_circle(Vector2(w * 0.18, h * 0.86), 70, Color(0.91, 0.64, 0.24, 0.040))
		draw_circle(Vector2(w * 0.82, h * 0.86), 120, Color(0.91, 0.64, 0.24, 0.030))
		draw_circle(Vector2(w * 0.82, h * 0.86), 70, Color(0.91, 0.64, 0.24, 0.040))

		# vignette, four edge bands
		for i in range(26):
			var a := 0.020 * (26 - i) / 26.0
			draw_rect(Rect2(0, i, w, 1), Color(0, 0, 0, a), true)
			draw_rect(Rect2(i, 0, 1, h), Color(0, 0, 0, a * 0.8), true)


## A character silhouette: head, torso, two legs. Flat fills only.
class _Actor extends Control:
	var body_color := Color("#e8a33d")
	var scale_v := 1.0

	func _ready() -> void:
		custom_minimum_size = Vector2(26, 52)
		size = Vector2(26, 52)

	func _draw() -> void:
		var sv: float = scale_v
		var w := 26.0
		# legs
		draw_rect(Rect2(6, 34 * sv, 5, 16 * sv), body_color.darkened(0.35), true)
		draw_rect(Rect2(15, 34 * sv, 5, 16 * sv), body_color.darkened(0.35), true)
		# torso
		draw_rect(Rect2(4, 16 * sv, 18, 20 * sv), body_color, true)
		# head
		draw_rect(Rect2(7, 4 * sv, 12, 11 * sv), body_color.lightened(0.25), true)
		# rim light on the left edge
		draw_rect(Rect2(4, 16 * sv, 2, 20 * sv), body_color.lightened(0.4), true)
