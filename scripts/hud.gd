extends CanvasLayer
## Minimal HUD: performance readout (F3 toggles) and an aiming dot.

var player: Node
var stats: Label
var dot: ColorRect
var bars: Label
var weapon: Label
var prompt: Label
var toasts: Label
var notes: Array = []   # [text, time left]
var seen_inv := {}


func _ready() -> void:
	stats = Label.new()
	stats.position = Vector2(12, 10)
	stats.add_theme_font_size_override("font_size", 16)
	stats.add_theme_color_override("font_color", Color(0.9, 0.95, 0.9))
	stats.add_theme_color_override("font_outline_color", Color.BLACK)
	stats.add_theme_constant_override("outline_size", 4)
	add_child(stats)
	dot = ColorRect.new()
	dot.size = Vector2(4, 4)
	dot.color = Color(1, 1, 1, 0.85)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.position -= Vector2(2, 2)
	add_child(dot)
	bars = _label(Vector2(20, -96), 18)
	bars.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bars.position = Vector2(20, -90)
	weapon = _label(Vector2(-420, -90), 20)
	weapon.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	weapon.position = Vector2(-420, -90)
	weapon.size = Vector2(400, 70)
	weapon.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prompt = _label(Vector2.ZERO, 20)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.size = Vector2(600, 30)
	toasts = _label(Vector2.ZERO, 18)
	toasts.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	toasts.size = Vector2(420, 300)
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
	var vp := get_viewport().get_visible_rect().size
	bars.position = Vector2(20, vp.y - 90)
	weapon.position = Vector2(vp.x - 420, vp.y - 90)
	if player:
		bars.text = "Health %d    Stamina %d%s" % [roundi(player.hp), roundi(player.stamina), "   (out of breath)" if player.winded else ""]
		if player.grabbed:
			var zm := get_tree().get_first_node_in_group("zombies")
			if zm and zm.held != null:
				bars.text += "\nGRABBED! Tap W A S D to break free  %d / %d" % [zm.held.got, zm.held.need]
		if not player.alive:
			bars.text = "YOU DIED.  Press Enter to try again"
		weapon.text = player.weapons.hud_line()
		prompt.position = Vector2(vp.x / 2.0 - 300.0, vp.y * 0.62)
		prompt.text = ""
		var lt := get_tree().get_first_node_in_group("loot")
		var bp := get_tree().get_first_node_in_group("backpack")
		if lt and player.alive and not (bp and bp.visible):
			var s: Dictionary = lt.nearest(player.global_position)
			if not s.is_empty():
				prompt.text = "E   " + ("Search: " if s.items == null else "") + s.label + ("  (empty)" if s.items != null and s.items.is_empty() else "")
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
	stats.text = "%d fps  (%.1f ms a frame)\ndraw calls %d   objects %d\nvideo mem %.0f MB   static mem %.0f MB\n%s\nWASD move, Shift run, Alt sneak, Space jump, right mouse aim, click attack, Q switch, R reload, E search, Tab backpack, F light, Esc mouse, F3 hide" % [
		Engine.get_frames_per_second(),
		1000.0 / maxf(1.0, Engine.get_frames_per_second()),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"occlusion culling ON" if get_viewport().use_occlusion_culling else "occlusion culling OFF",
	]
