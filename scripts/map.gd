extends CanvasLayer
## The map (the browser game's minimap.js and mapart.js). With a map in your
## backpack: a corner map turned with the camera, so "up" on it is "up" on screen,
## about 150 m round you. M opens the whole painted map: scroll to zoom, drag to
## move, M or Esc to close. The picture is painted once by the export
## (tools/export/run_map.mjs: export_out/map.png); the Godot City and every house
## the export found are drawn on top of it here.

const WT = preload("res://scripts/world_tiles.gd")
const CORNER := 210.0
const VIEW := 150.0  # metres from the centre to the corner map's edge

var player
var tex: ImageTexture
var ppm := 0.6
var bounds := Rect2()  # old-world metres: x0, z0, width, depth
var corner: Control
var full: Control
var zoom := 1.0
var center := Vector2.ZERO  # old-world metres at the middle of the full map
var dragging := false
var follow := true
# Fog (minimap.js, 18 Nov): a town shows on your map once you found its town map, or
# where you walked (25 m squares, the 3x3 round you). The countryside always shows.
const CELL := 25.0
var regions: Array = []  # regions.json: {id, name, x, z, half, spawn}
var known := {}  # region id -> true
var walked := {}  # cell key (the browser game's number) -> true
var fog: ImageTexture
var fog_img: Image
var fog_i0 := 0
var fog_j0 := 0
var fog_dirty := true
var last_cell := -1
var pins: Array = []  # your own marks: {x, z, n, c} in old-world metres (100 at most)
var press_at := Vector2.ZERO
var admin := false  # the admin account: right-click the big map to go there
var pin_box: PanelContainer = null
const PIN_COLOURS := ["#ffd46a", "#ff5a4a", "#5ad8ff", "#7dff6a", "#ff8ce6", "#ffffff"]


func setup(p) -> void:
	player = p
	layer = 5
	corner = Control.new()
	corner.clip_contents = true
	corner.size = Vector2(CORNER, CORNER)
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.draw.connect(_draw_corner)
	add_child(corner)
	full = Control.new()
	full.set_anchors_preset(Control.PRESET_FULL_RECT)
	full.visible = false
	full.mouse_filter = Control.MOUSE_FILTER_STOP
	full.draw.connect(_draw_full)
	full.gui_input.connect(_full_input)
	add_child(full)
	var d := WT.DIR
	if not FileAccess.file_exists(d + "map.png") or not FileAccess.file_exists(d + "map.json"):
		print("Map: no map.png (run tools/export/run_map.mjs)")
		return
	var j = JSON.parse_string(FileAccess.get_file_as_string(d + "map.json"))
	ppm = float(j.ppm)
	var b: Dictionary = j.bounds
	bounds = Rect2(float(b.x0), float(b.z0), float(b.x1) - float(b.x0), float(b.z1) - float(b.z0))
	var img := Image.load_from_file(d + "map.png")
	if img == null:
		return
	img.convert(Image.FORMAT_RGBA8)
	_paint_houses(img)
	if not WT.OLD_CITY:
		_paint_city(img)
	tex = ImageTexture.create_from_image(img)
	print("Map: ", img.get_width(), "x", img.get_height())
	if FileAccess.file_exists("res://assets/regions.json"):
		regions = JSON.parse_string(FileAccess.get_file_as_string("res://assets/regions.json"))
	fog_i0 = floori(bounds.position.x / CELL)
	fog_j0 = floori(bounds.position.y / CELL)
	fog_img = Image.create(ceili(bounds.size.x / CELL) + 2, ceili(bounds.size.y / CELL) + 2, false, Image.FORMAT_RGBA8)
	if "--mapopen" in OS.get_cmdline_user_args():  # a test: the full map open for the screenshot
		get_tree().create_timer(9.0).timeout.connect(func():
			zoom = 0.35
			toggle())


# ---------- painting the picture ----------

func _px(x: float, z: float) -> Vector2:  # old-world metres -> picture pixels (north up)
	return Vector2((x - bounds.position.x) * ppm, (bounds.end.y - z) * ppm)


func _rect(img: Image, x0: float, z0: float, x1: float, z1: float, c: Color) -> void:
	var a := _px(x0, z1)
	var b := _px(x1, z0)
	var r := Rect2i(Vector2i(floori(a.x), floori(a.y)), Vector2i(maxi(1, ceili(b.x - a.x)), maxi(1, ceili(b.y - a.y))))
	r = r.intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if r.size.x > 0 and r.size.y > 0:
		img.fill_rect(r, c)


## The houses the export listed with doors (the late towns' too): roofs from above.
func _paint_houses(img: Image) -> void:
	var dir := WT.DIR + "doors/"
	if not DirAccess.dir_exists_absolute(dir):
		return
	var roof := Color("#8a8478")
	var shade := Color(0, 0, 0, 0.35)
	for f in DirAccess.get_files_at(dir):
		var d = JSON.parse_string(FileAccess.get_file_as_string(dir + f))
		if not d is Dictionary:
			continue
		for h in d.get("houses", []):
			var x0 := float(h.x0)
			var z0 := float(h.z0)
			if WT.in_city(x0, z0, 0.0):
				continue
			_rect(img, x0 + 1.5, z0 - 1.5, x0 + float(h.w) + 1.5, z0 + float(h.d) - 1.5, roof.darkened(0.6))
			_rect(img, x0, z0, x0 + float(h.w), z0 + float(h.d), roof)


## The Godot City: its paved ground, then every building as a dark roof.
func _paint_city(img: Image) -> void:
	var city := get_tree().get_first_node_in_group("city")
	if city == null:
		city = get_parent().get_node_or_null("City")
	if city == null or not city.has_meta("footprints"):
		return
	var at := -WT.to_godot(0, 0)  # Godot origin in old metres
	var e: Vector2 = city.get_meta("extent")
	_rect(img, at.x - e.x, at.z - e.y, at.x + e.x, at.z + e.y, Color("#d6cfbf"))
	for fp in city.get_meta("footprints"):
		var r: Rect2 = fp[0]
		var x0 := at.x + r.position.x
		var z0 := at.z + r.position.y
		_rect(img, x0 + 1.0, z0 - 1.0, x0 + r.size.x + 1.0, z0 + r.size.y - 1.0, Color(0.2, 0.2, 0.19))
		_rect(img, x0, z0, x0 + r.size.x, z0 + r.size.y, Color("#6e6c68") if str(fp[1]) != "police" else Color("#4a74c0"))


# ---------- showing it ----------

static func cell(x: float, z: float) -> int:
	return (floori(x / CELL) + 5000) * 10000 + floori(z / CELL) + 5000


func region_at(x: float, z: float):
	for r in regions:
		if absf(x - float(r.x)) < float(r.half) and absf(z - float(r.z)) < float(r.half):
			return r
	return null


func walk(x: float, z: float) -> void:
	if walked.size() > 8000:
		return
	for i in range(-1, 2):
		for j in range(-1, 2):
			var k := cell(x + i * CELL, z + j * CELL)
			if not walked.has(k):
				walked[k] = true
				fog_dirty = true


func learn(id: String) -> void:
	if not known.has(id):
		known[id] = true
		fog_dirty = true


## A town map: read at once, it fills in this town (or, out in the country, the
## nearest town you lack).
func read_town_map() -> void:
	player.inv.remove("townmap", 1)
	var you := _you()
	var r = region_at(you.x, you.y)
	if r == null:
		var best := INF
		for g in regions:
			var d := Vector2(float(g.spawn.x) - you.x, float(g.spawn.z) - you.y).length()
			if not known.has(g.id) and d < best:
				best = d
				r = g
	if r == null or known.has(r.id):
		player.weapons._say("A town map you already have")
		return
	learn(r.id)
	player.weapons._say("Map of %s! Its streets and shops are now on your map (M)" % r.name)


## Paint the fog picture: one pixel a 25 m square, dark over towns you don't know.
func _paint_fog() -> void:
	fog_dirty = false
	fog_img.fill(Color(0, 0, 0, 0))
	var dark := Color(0.04, 0.05, 0.04, 0.88)
	for r in regions:
		if known.has(r.id):
			continue
		var h := float(r.half)
		var i0 := floori((float(r.x) - h) / CELL) - fog_i0
		var i1 := floori((float(r.x) + h) / CELL) - fog_i0
		var j0 := floori((float(r.z) - h) / CELL) - fog_j0
		var j1 := floori((float(r.z) + h) / CELL) - fog_j0
		var W := fog_img.get_width()
		var H := fog_img.get_height()
		for i in range(maxi(0, i0), mini(W, i1 + 1)):
			for j in range(maxi(0, j0), mini(H, j1 + 1)):
				var k := (i + fog_i0 + 5000) * 10000 + (j + fog_j0 + 5000)
				if not walked.has(k):
					fog_img.set_pixel(i, H - 1 - j, dark)  # north up
	if fog == null:
		fog = ImageTexture.create_from_image(fog_img)
	else:
		fog.update(fog_img)


## Draw the fog over the picture (the caller set the picture's transform).
func _draw_fog(ctl: Control) -> void:
	if fog == null:
		return
	var H := fog_img.get_height()
	# fog pixel (i, row) covers x from (i + i0) * CELL, z top = (j0 + H - row) * CELL
	var top_left := _px(fog_i0 * CELL, (fog_j0 + H) * CELL)
	var sz := Vector2(fog_img.get_width(), H) * CELL * ppm
	ctl.draw_texture_rect(fog, Rect2(top_left, sz), false)


func save_state() -> Dictionary:
	return {"maps": known.keys(), "walked": walked.keys(), "pins": pins}


func load_state(d: Dictionary) -> void:
	known.clear()
	walked.clear()
	for k in d.get("maps", []):
		known[str(k)] = true
	for k in d.get("walked", []):
		walked[int(k)] = true
	pins = (d.get("pins", []) as Array).duplicate(true)
	fog_dirty = true


func has_map() -> bool:
	return player != null and player.inv.count("map") > 0 and tex != null


func _you() -> Vector2:  # where you are, old-world metres
	var g: Vector3 = player.global_position
	return Vector2(g.x - 2063.0, g.z + 1163.0)


func _cam_yaw() -> float:
	return player.cam_yaw.global_rotation.y if player.cam_yaw else 0.0


func _process(_dt: float) -> void:
	if player == null:
		return
	var you := _you()
	var cl := cell(you.x, you.y)
	if cl != last_cell:
		last_cell = cl
		walk(you.x, you.y)
	if player.inv.count("townmap") > 0:
		read_town_map()
	if fog_dirty and fog_img != null and (corner.visible or full.visible):
		_paint_fog()
	var vp := get_viewport().get_visible_rect().size
	corner.position = Vector2(vp.x - CORNER - 16.0, 160.0)
	corner.visible = has_map() and not full.visible
	if corner.visible:
		corner.queue_redraw()
	if full.visible:
		if follow:
			center = _you()
		full.queue_redraw()


func _draw_corner() -> void:
	if tex == null or player == null:
		return
	var c := Vector2(CORNER, CORNER) / 2.0
	corner.draw_rect(Rect2(Vector2.ZERO, corner.size), Color(0.08, 0.1, 0.08, 0.85))
	var you := _you()
	var k := (CORNER / 2.0) / VIEW  # screen pixels a metre
	# Turned so the camera's forward is up: Godot yaw 0 looks along -z (north on the picture).
	var yaw := _cam_yaw()
	corner.draw_set_transform(c, yaw, Vector2.ONE * (k / ppm))
	var p := _px(you.x, you.y)
	corner.draw_texture(tex, -p)
	corner.draw_set_transform(c, yaw, Vector2.ONE * (k / ppm))
	corner.draw_set_transform_matrix(Transform2D(yaw, Vector2.ONE * (k / ppm), 0.0, c) * Transform2D(0.0, -p))
	_draw_fog(corner)
	for pn in pins:  # your marks
		corner.draw_circle(_px(float(pn.x), float(pn.z)), 4.0 / (k / ppm), Color(str(pn.c)))
	corner.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_arrow(corner, c, yaw - _face(), 9.0)
	corner.draw_rect(Rect2(Vector2.ZERO, corner.size), Color(0.8, 0.85, 0.7, 0.6), false, 2.0)
	var n := c + Vector2(0, -CORNER / 2.0 + 12.0).rotated(yaw)  # north
	corner.draw_string(ThemeDB.fallback_font, n - Vector2(4, -5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.9, 0.6))


func _face() -> float:  # which way you face (Godot yaw: 0 is north, -z)
	return player.model.global_rotation.y if player.model else _cam_yaw()


func _arrow(ctl: Control, at: Vector2, rot: float, s: float) -> void:
	var pts := PackedVector2Array([Vector2(0, -s), Vector2(s * 0.65, s * 0.75), Vector2(0, s * 0.35), Vector2(-s * 0.65, s * 0.75)])
	var out := PackedVector2Array()
	for q in pts:
		out.append(at + q.rotated(rot))
	ctl.draw_colored_polygon(out, Color("#ffd46a"))
	out.append(out[0])
	ctl.draw_polyline(out, Color.BLACK, 1.5)


func _full_scale() -> float:  # screen pixels a metre
	var vp := full.size
	return minf(vp.x / bounds.size.x, vp.y / bounds.size.y) * zoom


func _draw_full() -> void:
	var vp := full.size
	full.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.03, 0.035, 0.04, 0.96))
	if tex == null:
		full.draw_string(ThemeDB.fallback_font, vp / 2.0 - Vector2(140, 0), "No map picture yet (run the map export)", HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
		return
	var k := _full_scale()
	var mid := vp / 2.0
	var p := _px(center.x, center.y)
	full.draw_set_transform(mid - p * (k / ppm), 0.0, Vector2.ONE * (k / ppm))
	full.draw_texture(tex, Vector2.ZERO)
	_draw_fog(full)
	full.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var you := _you()
	var gr := get_tree().get_first_node_in_group("gear")
	if gr:  # supply drops you heard of on the radio, until they're emptied
		for s in gr.drops:
			if s.items is Dictionary and s.items.is_empty():
				continue
			var o := Vector2(s.pos.x - 2063.0, s.pos.z + 1163.0)
			var dp := mid + Vector2(o.x - center.x, center.y - o.y) * k
			full.draw_circle(dp, 7.0, Color("#4f5e3a"))
			full.draw_arc(dp, 7.0, 0.0, TAU, 16, Color("#e8e4da"), 2.0)
	var f := ThemeDB.fallback_font
	for pn in pins:
		var pp := mid + Vector2(float(pn.x) - center.x, center.y - float(pn.z)) * k
		full.draw_circle(pp, 7.0, Color(str(pn.c)))
		full.draw_arc(pp, 7.0, 0.0, TAU, 16, Color.BLACK, 1.5)
		if str(pn.n) != "":
			full.draw_string(f, pp + Vector2(10, 5), str(pn.n), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	var sp := mid + Vector2(you.x - center.x, center.y - you.y) * k
	_arrow(full, sp, -_face(), 11.0)
	full.draw_string(f, Vector2(20, vp.y - 24), ("Right-click: go there (admin).  " if admin else "") + "Scroll to zoom, drag to move, click to pin a place, click a pin to change it, C to centre on you, M or Esc to close", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.9, 0.93, 0.85))
	var col := "ABCDEFGHIJ"[clampi(floori((you.x - bounds.position.x) / 1000.0), 0, 9)]
	var row := floori((bounds.end.y - you.y) / 1000.0) + 1
	full.draw_string(f, Vector2(20, 34), "You are in square %s%d" % [col, row], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.83, 0.42))


func toggle() -> void:
	if not full.visible and player.inv.count("map") <= 0:
		player.weapons._say("You have no map")
		return
	full.visible = not full.visible
	if full.visible:
		follow = true
		zoom = 3.0
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _full_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		var old := zoom
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = minf(40.0, zoom * 1.2)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = maxf(1.0, zoom / 1.2)
		if zoom != old:  # zoom about the mouse
			var k0 := minf(full.size.x / bounds.size.x, full.size.y / bounds.size.y)
			var m: Vector2 = (e.position - full.size / 2.0)
			var w := center + Vector2(m.x, -m.y) / (k0 * old)
			center = w - Vector2(m.x, -m.y) / (k0 * zoom)
			follow = false
	if admin and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
		_teleport(e.position)
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		dragging = e.pressed
		if e.pressed:
			press_at = e.position
		elif e.position.distance_to(press_at) < 5.0 and pin_box == null:
			_pin_click(e.position)
	elif e is InputEventMouseMotion and dragging:
		var k := _full_scale()
		center -= Vector2(e.relative.x, -e.relative.y) / k
		follow = false


func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var k := (e as InputEventKey).keycode
	if k == KEY_M:
		toggle()
		get_viewport().set_input_as_handled()
	elif full.visible and k == KEY_ESCAPE and pin_box != null:
		_close_pin()
	elif full.visible and k == KEY_ESCAPE:
		toggle()
		get_viewport().set_input_as_handled()
	elif full.visible and k == KEY_C:
		follow = true
		get_viewport().set_input_as_handled()


# ---------- your pins ----------

func _pin_click(at: Vector2) -> void:
	var k := _full_scale()
	var mid := full.size / 2.0
	var w := center + Vector2(at.x - mid.x, mid.y - at.y) / k  # old-world metres
	var hit = null
	for pn in pins:
		var pp := mid + Vector2(float(pn.x) - center.x, center.y - float(pn.z)) * k
		if pp.distance_to(at) < 10.0:
			hit = pn
	_open_pin(hit, w, at)


func _open_pin(pn, w: Vector2, at: Vector2) -> void:
	pin_box = PanelContainer.new()
	pin_box.position = (at + Vector2(14, -20)).clamp(Vector2.ZERO, full.size - Vector2(260, 140))
	full.add_child(pin_box)
	var v := VBoxContainer.new()
	pin_box.add_child(v)
	var ed := LineEdit.new()
	ed.placeholder_text = "Name this place"
	ed.max_length = 24
	ed.custom_minimum_size = Vector2(240, 0)
	ed.text = "" if pn == null else str(pn.n)
	v.add_child(ed)
	var chosen := [PIN_COLOURS[0] if pn == null else str(pn.c)]
	var row := HBoxContainer.new()
	v.add_child(row)
	for c in PIN_COLOURS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(30, 26)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(c)
		b.add_theme_stylebox_override("normal", sb)
		b.pressed.connect(func(): chosen[0] = c)
		row.add_child(b)
	var btns := HBoxContainer.new()
	v.add_child(btns)
	var ok := Button.new()
	ok.text = "Save"
	ok.pressed.connect(func():
		if pn == null:
			if pins.size() < 100:
				pins.append({"x": snappedf(w.x, 0.1), "z": snappedf(w.y, 0.1), "n": ed.text.strip_edges(), "c": chosen[0]})
		else:
			pn.n = ed.text.strip_edges()
			pn.c = chosen[0]
		_close_pin())
	btns.add_child(ok)
	if pn != null:
		var del := Button.new()
		del.text = "Remove"
		del.pressed.connect(func():
			pins.erase(pn)
			_close_pin())
		btns.add_child(del)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(_close_pin)
	btns.add_child(cancel)
	ed.grab_focus()


func _close_pin() -> void:
	if pin_box:
		pin_box.queue_free()
		pin_box = null
	full.queue_redraw()


## Admin: go to the place you right-clicked (on the ground, out of any car).
func _teleport(at: Vector2) -> void:
	if player.in_car != null or not player.alive:
		return
	var k := _full_scale()
	var mid := full.size / 2.0
	var w := center + Vector2(at.x - mid.x, mid.y - at.y) / k
	var g: Vector3 = WT.to_godot(w.x, w.y)
	player.global_position = Vector3(g.x, 60.0, g.z)
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)  # held up there while the ground loads
	await get_tree().create_timer(1.5).timeout
	var q := PhysicsRayQueryParameters3D.create(Vector3(g.x, 120.0, g.z), Vector3(g.x, -20.0, g.z), 1)
	var r: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	player.global_position = (r.position if not r.is_empty() else Vector3(g.x, 0.0, g.z)) + Vector3(0, 0.3, 0)
	player.velocity = Vector3.ZERO
	player.set_physics_process(true)
	toggle()
