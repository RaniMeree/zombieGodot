extends CanvasLayer
## Minimal HUD: performance readout (F3 toggles) and an aiming dot.

var player: Node
var stats: Label
var dot: Control  # reticle.gd: the round aim mark
var bars: Label
var weapon: Label
var prompt: Label
var toasts: Label
var notes: Array = []   # [text, time left]
var seen_inv := {}
var clock_line: Label
var fever: TextureRect
var scope: Control  # the sniper scope's lens and crosshair (scope.gd)
var grab_box: VBoxContainer  # held by one of the dead: the big warning and how far you are from tearing free
var grab_text: Label
var grab_bar: ProgressBar
var shut: ColorRect  # eyes shut while you sleep
var modern  # hud_modern.gd: vitals rings, the time, the weapon carousel, F1 controls


func _ready() -> void:
	stats = Label.new()
	stats.position = Vector2(12, 10)
	stats.add_theme_font_size_override("font_size", 16)
	stats.add_theme_color_override("font_color", Color(0.9, 0.95, 0.9))
	stats.add_theme_color_override("font_outline_color", Color.BLACK)
	stats.add_theme_constant_override("outline_size", 4)
	add_child(stats)
	dot = preload("res://scripts/reticle.gd").new()  # ignores the mouse: the captured cursor sits right on it
	add_child(dot)
	bars = _label(Vector2(20, -96), 18)
	bars.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bars.position = Vector2(20, -90)
	weapon = _label(Vector2(-420, -90), 20)
	weapon.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	weapon.position = Vector2(-420, -90)
	weapon.size = Vector2(400, 70)
	weapon.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# The fever: the edges of the screen go dark red and throb.
	fever = TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.43, 0.04, 0.04, 0.0))
	g.set_color(1, Color(0.16, 0.0, 0.0, 0.85))
	g.add_point(0.55, Color(0.43, 0.04, 0.04, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 1.0)
	fever.texture = gt
	fever.set_anchors_preset(Control.PRESET_FULL_RECT)
	fever.stretch_mode = TextureRect.STRETCH_SCALE
	fever.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fever.modulate.a = 0.0
	add_child(fever)
	move_child(fever, 0)
	scope = preload("res://scripts/scope.gd").new()
	scope.visible = false
	add_child(scope)
	grab_box = VBoxContainer.new()
	grab_box.set_anchors_preset(Control.PRESET_CENTER)
	grab_box.position = Vector2(-260, 40)
	grab_box.size = Vector2(520, 90)
	grab_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grab_text = Label.new()
	grab_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grab_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	grab_text.add_theme_font_size_override("font_size", 30)
	grab_text.add_theme_color_override("font_color", Color(1, 0.85, 0.8))
	grab_text.add_theme_color_override("font_outline_color", Color(0.25, 0, 0))
	grab_text.add_theme_constant_override("outline_size", 8)
	grab_box.add_child(grab_text)
	grab_bar = ProgressBar.new()
	grab_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grab_bar.custom_minimum_size = Vector2(520, 22)
	grab_bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.02, 0.02, 0.8)
	bg.border_color = Color(0.9, 0.85, 0.8)
	bg.set_border_width_all(2)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color(0.95, 0.8, 0.2)
	grab_bar.add_theme_stylebox_override("background", bg)
	grab_bar.add_theme_stylebox_override("fill", fg)
	grab_box.add_child(grab_bar)
	grab_box.visible = false
	add_child(grab_box)
	shut = ColorRect.new()
	shut.color = Color(0, 0, 0, 0)
	shut.set_anchors_preset(Control.PRESET_FULL_RECT)
	shut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shut)
	move_child(shut, 0)
	clock_line = _label(Vector2.ZERO, 18)
	clock_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_line.size = Vector2(700, 30)
	prompt = _label(Vector2.ZERO, 20)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.size = Vector2(600, 30)
	toasts = _label(Vector2.ZERO, 18)
	toasts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	toasts.size = Vector2(420, 300)
	modern = preload("res://scripts/hud_modern.gd").new()
	add_child(modern)
	move_child(modern, 2)
	clock_line.visible = false
	if player:
		seen_inv = player.inv.items.duplicate()
		player.inv.changed.connect(_inv_changed)


## Pickup notes: what came into (or left) the backpack. Skipped when many kinds
## change at once.
func _inv_changed() -> void:
	var now: Dictionary = player.inv.items
	var lines: Array = []
	for id in now:
		var d: int = now[id] - seen_inv.get(id, 0)
		if d > 0:
			lines.append("+%s %s" % [str(d) + " " if d > 1 else "", preload("res://scripts/items.gd").item_name(id)])
	seen_inv = now.duplicate()
	if lines.size() <= 6:
		for l in lines:
			notes.append([l, 3.0])


func _label(at: Vector2, size: int) -> Label:
	var l := Label.new()
	l.position = at
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.92, 0.92, 0.88))
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	add_child(l)
	return l


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("toggle_stats"):
		stats.visible = not stats.visible


var frame := 0


func _process(_dt: float) -> void:
	if player == null:
		return
	frame += 1
	if frame == 90 and "--shot" in OS.get_cmdline_user_args():
		# Test hook: save what the player sees, then quit.
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/player_view.png"))
		get_tree().quit()
	dot.visible = player != null and player.aiming
	var scoped: bool = player != null and player.aiming and player.weapons.DATA.get(player.weapons.current, {}).get("gun", {}).get("scope", false) and player.cam.fov < 25.0
	scope.visible = scoped
	if player != null and player.body != null:
		player.body.visible = not scoped  # looking down the scope: your own head is not in the way
	var vp := get_viewport().get_visible_rect().size
	bars.position = Vector2(20, vp.y - 90)
	weapon.position = Vector2(vp.x * 0.5 - 200.0, vp.y - 86.0)
	weapon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if player:
		var sv = player.surv
		bars.text = ""
		var bad: Array = []  # [text, "bad" | "warn" | ""]: the chips over the vitals
		if not sv.infection.is_empty():
			bad.append(["Infected: turns in " + sv.turns_in() + ("  (the serum still works)" if sv.clock.t - sv.infection.at < sv.clock.CYCLE else ""), "bad"])
		if sv.injuries() != "":
			bad.append([sv.injuries(), "bad"])
		if sv.temp < 35.5:
			bad.append(["Freezing", "bad"])
		if player.food < 15.0:
			bad.append(["Starving", "warn"])
		if player.water < 15.0:
			bad.append(["Thirsty", "warn"])
		if sv.energy < 12.0:
			bad.append(["Worn out", "warn"])
		if sv.wet > 0.3:
			bad.append(["Soaked", ""])
		if player.winded:
			bad.append(["Out of breath", ""])
		if player.in_cover:
			bad.append(["Rising to shoot" if player.peeking() else "In cover", ""])
		modern.tick(player if player.alive else null, bad, vp)
		var ck = sv.clock
		clock_line.position = Vector2(vp.x / 2.0 - 350.0, 12.0)
		clock_line.text = "%s    %s    %s, %d °C" % [ck.clock_text(), ck.date_text(), ck.wx().name, roundi(ck.air_temp())]
		var k: float = sv.inf_k()
		fever.modulate.a = maxf(0.0, (k - 0.15) * 1.1) * (0.85 + 0.15 * sin(Time.get_ticks_msec() / 600.0)) if k > 0.0 else 0.0
		var zg := get_tree().get_first_node_in_group("zombies")
		var hd = zg.held if zg else null
		grab_box.visible = hd != null and player.alive
		if hd != null:
			var tms := Time.get_ticks_msec()
			grab_text.text = ("PULLED DOWN!" if hd.down else "GRABBED!") + "\nTap  W  A  S  D  fast to break free" + ("\nor hit it" if not hd.down else "")
			grab_text.position.x = sin(tms / 37.0) * 3.0  # it shakes
			grab_bar.max_value = float(hd.need)
			grab_bar.value = float(hd.got)
			fever.modulate.a = maxf(fever.modulate.a, 0.55 + 0.25 * sin(tms / 140.0))
		shut.color.a = move_toward(shut.color.a, 0.92 if sv.sleeping else 0.0, _dt * 1.5)
		if not player.alive:
			bars.text = ("YOU FROZE TO DEATH." if player.surv.froze else ("THE BITE TOOK YOU. YOU TURNED." if player.surv.turned else "YOU DIED.")) + ("  Press Enter to get up again" if player.death_t > 3.5 else "")
		weapon.text = player.weapons.msg if player.weapons.msg_t > 0.0 else ""  # the cards show the rest
		dot.visible = player.alive and player.in_car == null and not scope.visible  # always on: what it points at is what E picks
		# the ring opens to the real spread of the next shot (moving, in the air, a hot spray)
		var gd: Dictionary = player.weapons.DATA.get(player.weapons.current, {}).get("gun", {})
		var want_sp := clampf(player.hvel.length() / 7.0, 0.0, 0.6)
		if not gd.is_empty():
			want_sp = clampf(player.weapons.spread_now(gd, player.aiming) / 0.06, 0.0, 1.0)
		dot.spread = maxf(dot.spread, want_sp)
		prompt.position = Vector2(vp.x / 2.0 - 300.0, vp.y * 0.62)
		prompt.text = ""
		var lt := get_tree().get_first_node_in_group("loot")
		var bp := get_tree().get_first_node_in_group("backpack")
		if lt and player.alive and not (bp and bp.visible):
			var s: Dictionary = lt.nearest(player.global_position)
			if not s.is_empty():
				prompt.text = "E   " + ("Search: " if s.items == null else "") + s.label + ("  (empty)" if s.items != null and s.items.is_empty() else "")
		var so := get_tree().get_first_node_in_group("social")
		if so and so.near_id() != 0 and so.menu == null:
			prompt.text = "E   " + str(so.net.others[so.near_id()].n)
		if player.surv.near_bed() and not player.surv.sleeping and player.alive:
			prompt.text = "E   Sleep"
		var fl := get_tree().get_first_node_in_group("floors")
		if fl and not (bp and bp.visible):
			var st: String = fl.hint()
			if st != "":
				prompt.text = st
		var fmh := get_tree().get_first_node_in_group("farm")
		if fmh and not (bp and bp.visible) and player.alive:
			var fh: String = fmh.hint()
			if fh != "":
				prompt.text = fh
		var drh := get_tree().get_first_node_in_group("doors")
		if drh and not (bp and bp.visible) and player.alive:
			var dh: String = drh.hint()
			if dh != "":
				prompt.text = dh
		var quh := get_tree().get_first_node_in_group("quest")
		if quh and not (bp and bp.visible) and player.alive:
			var qih: String = quh.hint()
			if qih != "":
				prompt.text = qih
		var trh := get_tree().get_first_node_in_group("trees")
		if trh and not (bp and bp.visible) and player.alive and prompt.text == "":
			var tih: String = trh.hint()
			if tih != "":
				prompt.text = tih
		var buh := get_tree().get_first_node_in_group("build")
		if buh and not (bp and bp.visible) and player.alive and prompt.text == "":
			var bih: String = buh.hint()
			if bih != "":
				prompt.text = bih
		var grh := get_tree().get_first_node_in_group("gear")
		if grh and not (bp and bp.visible) and player.alive and prompt.text == "":
			var gih: String = grh.hint()
			if gih != "":
				prompt.text = gih
		var pkh := get_tree().get_first_node_in_group("picks")
		if pkh and not (bp and bp.visible) and player.alive and prompt.text == "":
			var pih: String = pkh.hint()
			if pih != "":
				prompt.text = pih
		var wnh := get_tree().get_first_node_in_group("windows")
		if wnh and not (bp and bp.visible) and player.alive and prompt.text == "":
			var wih: String = wnh.hint()
			if wih != "":
				prompt.text = wih
		var wah := get_tree().get_first_node_in_group("water")
		if wah and not (bp and bp.visible) and player.alive:
			var wh: String = wah.hint()
			if wh != "":
				prompt.text = wh
		var anh := get_tree().get_first_node_in_group("animals")
		if anh and not (bp and bp.visible) and player.alive:
			var ah: String = anh.hint()
			if ah != "":
				prompt.text = ah
		var crs := get_tree().get_first_node_in_group("cars")
		if crs and not (bp and bp.visible) and player.alive:
			var ch: String = crs.hint()
			if ch != "" and prompt.text == "":
				prompt.text = ch
			var dl: String = crs.hud_line()
			if dl != "":
				prompt.text = dl
		toasts.position = Vector2(vp.x - 440.0, 150.0)
		var tl: Array = []
		for n in notes.duplicate():
			n[1] -= _dt
			if n[1] <= 0.0:
				notes.erase(n)
			else:
				tl.append(n[0])
		toasts.text = "\n".join(tl)
	if not stats.visible:
		return
	stats.text = "%d fps  (%.1f ms a frame)\ndraw calls %d   objects %d\nvideo mem %.0f MB   static mem %.0f MB\n%s\nF1 controls   F3 hide this" % [
		Engine.get_frames_per_second(),
		1000.0 / maxf(1.0, Engine.get_frames_per_second()),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"occlusion culling ON" if get_viewport().use_occlusion_culling else "occlusion culling OFF",
	]
