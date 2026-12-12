extends Control
## The modern screen (the browser game's hudright.js and its glass cards, done in Godot):
##  - bottom left: your vitals as rings round a big health ring, a glass card,
##    with the troubles (infected, bleeding, freezing...) as chips above it;
##  - top middle: the time big, the day and the weather;
##  - right: the weapon carousel: the one in your hand lit up, the one before it
##    and the next two that Q gives, each with its picture, ammo or wear;
##  - F1: every control on one card.
## hud.gd owns this and feeds it each frame.

const ITEMS := preload("res://scripts/items.gd")
const GLASS := Color(0.055, 0.063, 0.075, 0.62)
const LINE := Color(1, 1, 1, 0.1)
const GOLD := Color(0.95, 0.71, 0.25)

var player
var vitals: Control
var chips: HFlowContainer
var clock_card: PanelContainer
var clock_big: Label
var clock_sub: Label
var cards: VBoxContainer
var help: PanelContainer
var font_bold: Font
var _chip_text := ""
var _cards_key := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["Segoe UI", "Inter", "Arial", "sans-serif"])
	sf.font_weight = 650
	font_bold = sf
	# --- vitals ---
	vitals = Control.new()
	vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals.custom_minimum_size = Vector2(372, 92)
	vitals.size = Vector2(372, 92)
	vitals.draw.connect(_draw_vitals)
	add_child(vitals)
	chips = HFlowContainer.new()
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chips.size = Vector2(520, 30)
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 6)
	add_child(chips)
	# --- the time ---
	clock_card = _glass(14)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_big = _text(26, Color(1, 1, 1), true)
	clock_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_sub = _text(13, Color(0.8, 0.79, 0.74))
	clock_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(clock_big)
	vb.add_child(clock_sub)
	clock_card.add_child(vb)
	add_child(clock_card)
	# --- the weapon carousel ---
	cards = VBoxContainer.new()
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards.add_theme_constant_override("separation", 7)
	cards.size = Vector2(250, 300)
	add_child(cards)
	# --- F1: the controls ---
	help = _glass(16)
	var hv := VBoxContainer.new()
	hv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hv.add_theme_constant_override("separation", 4)
	var title := _text(20, GOLD, true)
	title.text = "Controls"
	hv.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 5)
	for row in [
		["W A S D", "Move"], ["Shift", "Run"], ["Alt", "Sneak"], ["Space", "Jump, climb onto a car"],
		["Mouse", "Look"], ["Right mouse", "Aim"], ["Left mouse", "Attack, shoot, throw"], ["Q", "Next weapon"],
		["R", "Reload"], ["E", "Search, pick up, open, use"], ["Shift+E", "Up the stairs, lift down"], ["Tab", "Backpack"],
		["M", "Map (right-click: pin)"], ["F", "Torch, or get in a car"], ["C", "Light a fire"], ["V", "Build"],
		["B", "Board up a window"], ["L", "Lock a door"], ["X", "Repair"], ["N", "Sleep to dusk or dawn"],
		["Enter", "Chat"], ["Y", "Accept"], ["Esc", "Free the mouse"], ["F3", "Frame rate"],
		["W A S D (grabbed)", "Tap fast to break free"], ["F1", "Show or hide this"],
	]:
		var k := _text(13, Color(0.1, 0.1, 0.1), true)
		k.text = " " + row[0] + " "
		var kb := StyleBoxFlat.new()
		kb.bg_color = Color(0.92, 0.9, 0.84)
		kb.set_corner_radius_all(5)
		kb.content_margin_left = 4
		kb.content_margin_right = 4
		k.add_theme_stylebox_override("normal", kb)
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(k)
		var d := _text(13, Color(0.9, 0.89, 0.85))
		d.text = row[1]
		grid.add_child(d)
	hv.add_child(grid)
	help.add_child(hv)
	help.visible = false
	add_child(help)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F1:
		help.visible = not help.visible
		get_viewport().set_input_as_handled()


func _glass(radius: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = GLASS
	sb.border_color = LINE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 9
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 8
	p.add_theme_stylebox_override("panel", sb)
	return p


func _text(px: int, col: Color, bold := false) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_y", 1)
	if bold:
		l.add_theme_font_override("font", font_bold)
	return l


func _chip(text: String, kind: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = GLASS
	sb.border_color = {"bad": Color(0.91, 0.31, 0.25, 0.8), "warn": Color(0.95, 0.7, 0.25, 0.8)}.get(kind, LINE)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 11
	sb.content_margin_right = 11
	sb.content_margin_top = 4
	sb.content_margin_bottom = 5
	p.add_theme_stylebox_override("panel", sb)
	var l := _text(13, {"bad": Color(1, 0.72, 0.68), "warn": Color(1, 0.86, 0.56)}.get(kind, Color(0.92, 0.91, 0.87)), true)
	l.text = text
	p.add_child(l)
	return p


## Called by hud.gd each frame.
func tick(p, bad: Array, vp: Vector2) -> void:
	player = p
	visible = p != null
	if p == null:
		return
	vitals.position = Vector2(16, vp.y - 108)
	vitals.queue_redraw()
	# troubles above the vitals
	var key := "|".join(bad.map(func(b): return str(b[0]) + str(b[1])))
	if key != _chip_text:
		_chip_text = key
		for c in chips.get_children():
			c.queue_free()
		for b in bad:
			chips.add_child(_chip(str(b[0]), str(b[1])))
	chips.position = Vector2(16, vp.y - 108 - 36 - (chips.get_minimum_size().y - 30.0))
	# the time
	var ck = p.surv.clock
	clock_big.text = ck.clock_text()
	clock_sub.text = "%s   ·   %s, %d °C" % [ck.date_text(), ck.wx().name, roundi(ck.air_temp())]
	clock_card.reset_size()
	clock_card.position = Vector2((vp.x - clock_card.size.x) * 0.5, 10)
	# the weapons
	_weapon_cards()
	cards.reset_size()
	cards.position = Vector2(vp.x - 266, vp.y - cards.size.y - 20)
	help.reset_size()
	help.position = (vp - help.size) * 0.5


# ---------- vitals ----------

func _draw_vitals() -> void:
	if player == null:
		return
	var sv = player.surv
	var card := Rect2(Vector2.ZERO, vitals.size)
	var sb := StyleBoxFlat.new()
	sb.bg_color = GLASS
	sb.border_color = LINE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(16)
	vitals.draw_style_box(sb, card)
	var t := Time.get_ticks_msec() / 1000.0
	# health, big
	_ring(Vector2(48, 46), 33.0, 5.0, player.hp / 100.0, Color(0.9, 0.3, 0.27), "%d" % roundi(player.hp), "HEALTH", 1.0)
	var small := [
		[player.stamina / 100.0, Color(0.42, 0.75, 0.95), "Breath"],
		[player.food / 100.0, Color(0.95, 0.65, 0.3), "Food"],
		[player.water / 100.0, Color(0.35, 0.62, 0.98), "Water"],
		[sv.energy / 100.0, Color(0.7, 0.55, 0.95), "Rest"],
		[clampf((sv.temp - 33.0) / 5.0, 0.0, 1.0), _temp_col(sv.temp), "%.1f°" % sv.temp],
	]
	for i in range(small.size()):
		var s: Array = small[i]
		var low: bool = float(s[0]) < 0.2 and i < 4
		var pulse := 1.0 + (0.08 * (0.5 + 0.5 * sin(t * 8.0)) if low else 0.0)
		_ring(Vector2(118 + i * 51, 40), 18.0 * pulse, 3.6, float(s[0]), s[1], "", "", 0.75 if float(s[0]) > 0.6 else 1.0)
		var lbl: String = s[2]
		var fs := 11
		var w := font_bold.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		vitals.draw_string(font_bold, Vector2(118 + i * 51 - w * 0.5, 78), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.82, 0.8, 0.75))
		_icon(i, Vector2(118 + i * 51, 40), s[1])


func _temp_col(c: float) -> Color:
	if c < 35.5:
		return Color(0.5, 0.8, 1.0)
	if c > 38.0:
		return Color(1.0, 0.45, 0.3)
	return Color(0.6, 0.9, 0.6)


func _ring(at: Vector2, r: float, w: float, k: float, col: Color, big: String, under: String, alpha: float) -> void:
	k = clampf(k, 0.0, 1.0)
	vitals.draw_arc(at, r, 0.0, TAU, 64, Color(1, 1, 1, 0.1), w, true)
	if k > 0.001:
		var c := col
		c.a = alpha
		vitals.draw_arc(at, r, -PI / 2.0, -PI / 2.0 + TAU * k, maxi(8, int(64 * k)), c, w, true)
	if big != "":
		var fs := 22
		var sz := font_bold.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		vitals.draw_string(font_bold, at + Vector2(-sz.x * 0.5, 7), big, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1))
	if under != "":
		var fs2 := 9
		var sz2 := font_bold.get_string_size(under, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2)
		vitals.draw_string(font_bold, at + Vector2(-sz2.x * 0.5, 20), under, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(0.85, 0.83, 0.78, 0.8))


## Little line pictures in the small rings: lungs, a fork, a drop, a moon, a thermometer.
func _icon(i: int, c: Vector2, col: Color) -> void:
	var w := 1.8
	col = col.lightened(0.25)
	match i:
		0:  # breath: two lobes
			vitals.draw_arc(c + Vector2(-3.5, 1), 4.5, PI * 0.5, PI * 1.6, 12, col, w, true)
			vitals.draw_arc(c + Vector2(3.5, 1), 4.5, -PI * 0.6, PI * 0.5, 12, col, w, true)
			vitals.draw_line(c + Vector2(0, -7), c + Vector2(0, 0), col, w, true)
		1:  # food: a fork
			vitals.draw_line(c + Vector2(0, -7), c + Vector2(0, 7), col, w, true)
			for dx in [-3.0, 0.0, 3.0]:
				vitals.draw_line(c + Vector2(dx, -7), c + Vector2(dx, -2), col, w, true)
			vitals.draw_line(c + Vector2(-3, -2), c + Vector2(3, -2), col, w, true)
		2:  # water: a drop
			var pts := PackedVector2Array()
			for a in range(0, 13):
				var ang := PI * 0.15 + a * (PI * 1.7 / 12.0)
				pts.append(c + Vector2(cos(ang + PI * 0.5) * 4.5, sin(ang + PI * 0.5) * 4.5 + 2))
			pts.append(c + Vector2(0, -7))
			pts.append(pts[0])
			vitals.draw_polyline(pts, col, w, true)
		3:  # rest: a moon
			vitals.draw_arc(c, 6.0, PI * 0.35, PI * 1.65, 16, col, w, true)
			vitals.draw_arc(c + Vector2(3, -1), 4.5, PI * 0.55, PI * 1.45, 12, col, w, true)
		4:  # warmth: a thermometer
			vitals.draw_line(c + Vector2(0, -7), c + Vector2(0, 3), col, w + 0.6, true)
			vitals.draw_circle(c + Vector2(0, 5), 3.0, col)


# ---------- the weapon carousel ----------

func _weapon_cards() -> void:
	var wp = player.weapons
	var o: Array = wp.owned()
	var at := maxi(0, o.find(wp.current))
	var show: Array = []
	if o.size() == 1:
		show = [[o[0], true]]
	else:
		var before := (at - 1 + o.size()) % o.size()
		show.append([o[before], false])
		show.append([o[at], true])
		for k in range(1, 3):
			if o.size() > k + 1 or (o.size() == 2 and k == 1 and false):
				show.append([o[(at + k) % o.size()], false])
	var key := ""
	for s in show:
		key += str(s[0]) + ("*" if s[1] else "") + _ammo_text(s[0]) + ";"
	if key == _cards_key:
		return
	_cards_key = key
	for c in cards.get_children():
		c.queue_free()
	for s in show:
		cards.add_child(_card(str(s[0]), bool(s[1])))


func _ammo_text(id: String) -> String:
	var wp = player.weapons
	if wp.BOOM.is_throw(id):
		return "x%d" % player.inv.count(id)
	var d: Dictionary = wp.DATA.get(id, {})
	if d.has("gun"):
		var r := "  reloading" if wp.reload_t > 0.0 and wp.current == id else ""
		return "%d / %d%s" % [wp.loaded.get(id, 0), wp.ammo(d.gun.ammo), r]
	if d.has("melee") and wp.wear.has(id):
		return "%d%%" % roundi(100.0 * wp.wear[id] / d.melee.uses)
	return ""


func _cond(id: String) -> float:
	var wp = player.weapons
	var d: Dictionary = wp.DATA.get(id, {})
	if d.has("gun"):
		var cap := float(d.gun.get("mag", d.gun.get("clip", 0)))
		if cap <= 0.0:
			return -1.0
		return clampf(float(wp.loaded.get(id, 0)) / cap, 0.0, 1.0)
	if d.has("melee") and wp.wear.has(id):
		return clampf(float(wp.wear[id]) / float(d.melee.uses), 0.0, 1.0)
	return -1.0


func _card(id: String, on: bool) -> PanelContainer:
	var wp = player.weapons
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = Vector2(250, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = GLASS
	sb.border_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.8) if on else LINE
	sb.set_border_width_all(2 if on else 1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 7
	sb.content_margin_bottom = 8
	if on:
		sb.shadow_color = Color(0, 0, 0, 0.4)
		sb.shadow_size = 10
	p.add_theme_stylebox_override("panel", sb)
	p.modulate.a = 1.0 if on else 0.62
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 10)
	var pic := TextureRect.new()
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.custom_minimum_size = Vector2(46, 46) if on else Vector2(34, 34)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture = ITEMS.icon({"sniper50": "rifle", "devrpg": "rocket"}.get(id, id), 96)
	hb.add_child(pic)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 1)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nm := _text(15 if on else 13, Color(1, 1, 1) if on else Color(0.85, 0.84, 0.8), true)
	var dname: String = wp.BOOM.NAMES[id] if wp.BOOM.is_throw(id) else str(wp.DATA.get(id, {}).get("name", id.capitalize()))
	nm.text = dname
	nm.clip_text = true
	vb.add_child(nm)
	var am := _ammo_text(id)
	if am != "":
		var al := _text(14 if on else 12, Color(1, 0.86, 0.56) if on else Color(0.7, 0.72, 0.72), on)
		al.text = am
		vb.add_child(al)
	var k := _cond(id)
	if k >= 0.0:
		var bar := ColorRect.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.custom_minimum_size = Vector2(150, 3)
		bar.color = Color(1, 1, 1, 0.1)
		var fill := ColorRect.new()
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.size = Vector2(150.0 * k, 3)
		fill.color = Color(0.9, 0.35, 0.28) if k < 0.25 else (GOLD if on else Color(0.75, 0.75, 0.72))
		bar.add_child(fill)
		vb.add_child(bar)
	hb.add_child(vb)
	if on:
		var q := _text(11, Color(0.08, 0.08, 0.08), true)
		q.text = " IN HAND "
		var qb := StyleBoxFlat.new()
		qb.bg_color = GOLD
		qb.set_corner_radius_all(5)
		q.add_theme_stylebox_override("normal", qb)
		q.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		hb.add_child(q)
	else:
		var q2 := _text(11, Color(0.7, 0.72, 0.72), true)
		q2.text = " Q "
		var qb2 := StyleBoxFlat.new()
		qb2.bg_color = Color(0, 0, 0, 0)
		qb2.border_color = Color(1, 1, 1, 0.18)
		qb2.set_border_width_all(1)
		qb2.set_corner_radius_all(5)
		q2.add_theme_stylebox_override("normal", qb2)
		q2.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		hb.add_child(q2)
	p.add_child(hb)
	return p
