extends Node3D
## Street-level windows (the browser game's doors.js Window and main.js). Nobody
## walks through a window, but the dead smash the glass and climb in once it is gone
## and no boards are left. Keep them out by nailing planks across (B: a hammer, a
## plank and nails, three at most); E pries a board off (quicker with a crowbar).
## Windows of nailed-shut houses are wedged from inside: nobody gets in.
## Changed windows are saved with the survivor.
## From export_out/doors/*.json ("windows", export.js markWindows).

const WT = preload("res://scripts/world_tiles.gd")
const HD = preload("res://scripts/house_dress.gd")
const Y0 := 0.9
const Y1 := 2.0
const MAX_BOARDS := 3
const SHOW := 50.0
const GRID := 4.0

var player
var list: Array = []
var grid := {}
var changed := {}
var act := {}
var glass_mat: StandardMaterial3D
var plank_mat: StandardMaterial3D
var shard_mat: StandardMaterial3D
var t_show := 0.0


func setup(p) -> void:
	player = p
	if "--wintest" in OS.get_cmdline_user_args():
		get_tree().create_timer(30.0).timeout.connect(_win_test)
	glass_mat = StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.74, 0.8, 0.82, 0.45)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.roughness = 0.1
	glass_mat.metallic_specular = 0.9
	plank_mat = StandardMaterial3D.new()
	plank_mat.albedo_color = Color("#8a6a48")
	shard_mat = StandardMaterial3D.new()
	shard_mat.albedo_color = Color(0.78, 0.86, 0.9, 0.7)
	shard_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shard_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dir := WT.DIR + "doors/"
	var seen := {}
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".json"):
				continue
			var d = JSON.parse_string(FileAccess.get_file_as_string(dir + f))
			if not d is Dictionary:
				continue
			for r in d.get("windows", []):
				var id := "%d_%d_%d" % [roundi(float(r.x) * 10.0), roundi(float(r.z) * 10.0), roundi(float(r.y))]
				if seen.has(id) or WT.in_city(float(r.x), float(r.z), 2.0):
					continue
				seen[id] = true
				var g := WT.to_godot(float(r.x), float(r.z))
				var w := {"id": id, "pos": Vector3(g.x, float(r.y) - 0.04, g.z), "yaw": float(r.yaw), "w": float(r.w), "broken": bool(r.broken),
					"boards": [], "nailed": bool(r.nailed), "hp": 2.5, "node": null, "shake": 0.0}
				for i in range(int(r.boards)):
					w.boards.append(12.0)
				# The City's homes: one window in nine already smashed (looters, the dead), glass left in the frame.
				if not w.broken and w.boards.is_empty() and HD.in_city(float(r.x), float(r.z)) and HD.hash2(float(r.x), float(r.z), 5.0) < 0.11:
					w.broken = true
				list.append(w)
				var a := _end(w, -1.0)
				var b := _end(w, 1.0)
				for i in range(floori(minf(a.x, b.x) / GRID), floori(maxf(a.x, b.x) / GRID) + 1):
					for j in range(floori(minf(a.z, b.z) / GRID), floori(maxf(a.z, b.z) / GRID) + 1):
						var c := Vector2i(i, j)
						if not grid.has(c):
							grid[c] = []
						grid[c].append(w)
	print("Windows: ", list.size())


func _dir(w: Dictionary) -> Vector3:
	return Vector3(cos(w.yaw), 0.0, -sin(w.yaw))


func _n(w: Dictionary) -> Vector3:
	var d := _dir(w)
	return Vector3(-d.z, 0.0, d.x)


func _end(w: Dictionary, s: float) -> Vector3:
	return w.pos + _dir(w) * (float(w.w) / 2.0 * s)


func is_open(w: Dictionary) -> bool:  # the dead can climb in
	return w.broken and w.boards.is_empty() and not w.nailed


func _seg(p: Vector3, w: Dictionary) -> Array:  # [distance to the opening, along, across]
	var d: Vector3 = p - w.pos
	var along: float = d.dot(_dir(w))
	var across: float = d.dot(_n(w))
	var out := maxf(0.0, absf(along) - float(w.w) / 2.0)
	return [Vector2(out, across).length(), along, across]


func nearest(p: Vector3, maxd: float):
	var best = null
	var bd := maxd
	var c := Vector2i(floori(p.x / GRID), floori(p.z / GRID))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for w in grid.get(c + Vector2i(i, j), []):
				if absf(w.pos.y - p.y) > 2.5:
					continue
				var dd: float = _seg(p, w)[0]
				if dd < bd:
					bd = dd
					best = w
	return best


## A window right in front of a zombie with its target on the other side (zombies.gd).
func between(zp: Vector3, target: Vector2):
	var w = nearest(zp, 0.7)
	if w == null:
		return null
	var s1: float = _seg(zp, w)[2]
	var s2: float = (Vector3(target.x, zp.y, target.y) - w.pos).dot(_n(w))
	return w if s1 * s2 < 0.0 else null


## Where a zombie lands climbing through.
func climb_to(w: Dictionary, zp: Vector3) -> Vector3:
	var s: Array = _seg(zp, w)
	var lim: float = float(w.w) / 2.0 - 0.35
	var along := clampf(s[1], -lim, lim)
	var side := -signf(s[2]) if s[2] != 0.0 else 1.0
	return w.pos + _dir(w) * along + _n(w) * (side * 0.55)


## A zombie clawing at it: the boards first, then the glass.
func damage(w: Dictionary, n: float) -> void:
	w.shake = 0.12
	if not w.boards.is_empty():
		w.boards[w.boards.size() - 1] -= n
		if w.boards[w.boards.size() - 1] <= 0.0:
			_remove_board(w)
		return
	if w.broken:
		return
	w.hp -= n
	if w.hp <= 0.0:
		shatter(w)


func blast(at: Vector3, r: float) -> void:
	for w in list:
		if not w.broken and Vector2(w.pos.x - at.x, w.pos.z - at.z).length() < r:
			shatter(w)


func shatter(w: Dictionary) -> void:
	if w.broken:
		return
	w.broken = true
	changed[w.id] = true
	var sn := get_tree().get_first_node_in_group("sound")
	if sn and w.has("pos"):
		sn.play("glass", w.pos, 1.5)
	if w.node != null:
		_rebuild(w)


# ---------- looks ----------

func _build(w: Dictionary) -> void:
	var root := Node3D.new()
	root.position = w.pos
	root.rotation.y = w.yaw
	add_child(root)
	w.node = root
	w.bnodes = []
	if not w.broken:
		var g := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(float(w.w), Y1 - Y0, 0.05)
		g.mesh = bm
		g.material_override = glass_mat
		g.position.y = 0.0  # the export gave the glass's own middle
		root.add_child(g)
		w.glass = g
	else:
		var r := RandomNumberGenerator.new()
		r.seed = hash(w.id)
		var jag := MeshInstance3D.new()  # what is left in the frame: jagged teeth along the edges
		jag.mesh = _jagged(float(w.w), Y1 - Y0, r)
		jag.material_override = shard_mat
		root.add_child(jag)
		for i in range(9):
			var s := MeshInstance3D.new()
			var bm := BoxMesh.new()
			var k := 0.06 + r.randf() * 0.1
			bm.size = Vector3(k, 0.01, k * (0.5 + r.randf()))
			s.mesh = bm
			s.material_override = shard_mat
			s.position = Vector3((r.randf() - 0.5) * float(w.w), 0.045 - (w.pos.y + 0.04), (r.randf() - 0.5) * 1.6)
			s.rotation.y = r.randf() * TAU
			root.add_child(s)
	for i in range(w.boards.size()):
		_board_mesh(w, i)


func _board_mesh(w: Dictionary, i: int) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(float(w.w) + 0.3, 0.2, 0.05)
	mi.mesh = bm
	mi.material_override = plank_mat
	mi.position = Vector3(0.0, 1.15 + i * 0.32 - (w.pos.y + 0.04), w.get("side", 1.0) * 0.14)
	mi.rotation.z = sin(i * 2.3 + float(w.w)) * 0.15
	w.node.add_child(mi)
	w.bnodes.append(mi)


func _rebuild(w: Dictionary) -> void:
	if w.node != null:
		w.node.queue_free()
		w.node = null
	_build(w)


func _process(dt: float) -> void:
	if player == null or "--nowin" in OS.get_cmdline_user_args():
		return
	var at: Vector3 = player.global_position
	t_show -= dt
	if t_show <= 0.0:
		t_show = 0.5
		for w in list:
			var near: bool = absf(w.pos.x - at.x) < SHOW and absf(w.pos.z - at.z) < SHOW
			if near and w.node == null:
				_build(w)
			elif not near and w.node != null and (absf(w.pos.x - at.x) > SHOW + 15.0 or absf(w.pos.z - at.z) > SHOW + 15.0):
				w.node.queue_free()
				w.node = null
	if not act.is_empty():
		if player.global_position.distance_to(act.at) > 0.6 or not player.alive:
			act = {}
		else:
			act.t -= dt
			if act.t <= 0.0:
				var f: Callable = act.done
				act = {}
				f.call()


# ---------- you ----------

func _say(t: String) -> void:
	player.weapons._say(t)


func _start(text: String, sec: float, done: Callable) -> void:
	act = {"t": sec, "text": text, "at": player.global_position, "done": done}
	_say(text)


func _mine():
	if player.in_car != null or not player.alive:
		return null
	return nearest(player.global_position, 1.2)


func hint() -> String:
	if not act.is_empty():
		return "%s... %d s" % [act.text, ceili(act.t)]
	var w = _mine()
	if w == null:
		return ""
	if w.nailed:
		return "Wedged shut from inside: no way in here"
	if not w.boards.is_empty():
		return "Window boarded %d/%d   E   pry off%s" % [w.boards.size(), MAX_BOARDS, "   B   add board" if w.boards.size() < MAX_BOARDS else ""]
	if is_open(w):
		return "E   Climb through the broken window   B   board it up"
	return ("Broken window" if w.broken else "Window   (break the glass to climb through)") + "   B   board it up"


func _remove_board(w: Dictionary) -> void:
	if w.boards.is_empty():
		return
	w.boards.pop_back()
	changed[w.id] = true
	if w.node != null and not w.bnodes.is_empty():
		w.bnodes.pop_back().queue_free()


func board_up(w: Dictionary) -> void:
	if w.nailed:
		_say("Wedged shut from inside. Nobody gets in here")
		return
	if w.boards.size() >= MAX_BOARDS:
		_say("No room for more boards")
		return
	var miss: Array = []
	for id in ["hammer", "plank", "nails"]:
		if player.inv.count(id) <= 0:
			miss.append(id)
	if not miss.is_empty():
		_say("You need: " + ", ".join(miss))
		return
	var clv: int = player.skills.level("carpentry")
	_start("Nailing a board", 3.0 - 0.35 * clv, func():
		if w.boards.size() >= MAX_BOARDS or player.inv.count("plank") <= 0 or player.inv.count("nails") <= 0:
			return
		player.inv.remove("plank", 1)
		player.inv.remove("nails", 1)
		w.side = 1.0 if (player.global_position - w.pos).dot(_n(w)) > 0.0 else -1.0
		w.boards.append(12.0 + 6.0 * clv)
		player.skills.gain("carpentry", 6)
		changed[w.id] = true
		if w.node != null:
			_board_mesh(w, w.boards.size() - 1)
		_say("Board nailed (%d/%d)" % [w.boards.size(), MAX_BOARDS]))


func _input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo) or not act.is_empty():
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var bp := get_tree().get_first_node_in_group("backpack")
	if bp and bp.visible:
		return
	var w = _mine()
	if w == null:
		return
	if (e as InputEventKey).keycode == KEY_B:
		get_viewport().set_input_as_handled()
		board_up(w)
	elif e.is_action_pressed("interact") and is_open(w) and player.in_car == null:
		get_viewport().set_input_as_handled()
		climb_through(w)
	elif e.is_action_pressed("interact") and not w.boards.is_empty() and not w.nailed:
		get_viewport().set_input_as_handled()
		_start("Prying off a board", 0.7 if player.inv.count("crowbar") > 0 else 2.0, func():
			_remove_board(w)
			if player.inv.fits("plank"):
				player.inv.give("plank")
				_say("+1 Wood plank")
			else:
				_say("The plank drops; backpack full"))


func save_state() -> Dictionary:
	var out := {}
	for w in list:
		if changed.has(w.id):
			out[w.id] = [1 if w.broken else 0, w.boards.size(), w.get("side", 1.0)]
	return out


func load_state(s: Dictionary) -> void:
	for w in list:
		if s.has(w.id):
			var v: Array = s[w.id]
			w.broken = int(v[0]) == 1
			w.boards = []
			for i in range(int(v[1])):
				w.boards.append(12.0)
			w.side = float(v[2])
			changed[w.id] = true


## A bullet crossing a whole pane before it reaches distance max_t: the pane breaks
## (the bullet goes on). Returns how many broke.
func on_ray(start: Vector3, dir: Vector3, max_t: float) -> int:
	var n := 0
	var seen := {}
	var step := GRID * 0.5
	var t := 0.0
	while t <= max_t:
		var p := start + dir * t
		var c := Vector2i(floori(p.x / GRID), floori(p.z / GRID))
		for w in grid.get(c, []):
			if seen.has(w.id):
				continue
			seen[w.id] = true
			if w.broken or not w.boards.is_empty():
				continue
			var nv := _n(w)
			var dn := dir.dot(nv)
			if absf(dn) < 0.01:
				continue
			var tt: float = (w.pos - start).dot(nv) / dn
			if tt < 0.0 or tt > max_t + 0.5:  # the wall behind the pane may stop the ray a little short
				continue
			var hp: Vector3 = start + dir * tt
			if absf((hp - w.pos).dot(_dir(w))) > float(w.w) / 2.0 or absf(hp.y - w.pos.y) > (Y1 - Y0) / 2.0 + 0.05:
				continue
			shatter(w)
			n += 1
		t += step
	return n


## Does the straight line from `a` to `b` pass through a window (whole, broken or
## boarded)? Reaching for things: you can't open a fridge from the street through a window.
func crosses(a: Vector3, b: Vector3) -> bool:
	var d := b - a
	var len := d.length()
	if len < 0.01:
		return false
	var dir := d / len
	var seen := {}
	var t := 0.0
	while t <= len + GRID * 0.5:
		var p := a + dir * minf(t, len)
		var c := Vector2i(floori(p.x / GRID), floori(p.z / GRID))
		for w in grid.get(c, []):
			if seen.has(w.id):
				continue
			seen[w.id] = true
			var nv := _n(w)
			var dn := dir.dot(nv)
			if absf(dn) < 0.01:
				continue
			var tt: float = (w.pos - a).dot(nv) / dn
			if tt < 0.0 or tt > len:
				continue
			var hp: Vector3 = a + dir * tt
			if absf((hp - w.pos).dot(_dir(w))) <= float(w.w) / 2.0 + 0.1 and absf(hp.y - w.pos.y) <= (Y1 - Y0) / 2.0 + 0.4:
				return true
		t += GRID * 0.5
	return false


## A swing in front of you: the nearest whole pane within reach breaks.
func in_swing(at: Vector3, fwd: Vector3, reach: float) -> bool:
	var w = nearest(at + fwd * (reach * 0.6), reach)
	if w == null or w.broken or not w.boards.is_empty():
		return false
	if absf(at.y - w.pos.y) > 1.6:
		return false
	shatter(w)
	return true


## Over the sill of a broken window to the other side (careful of the glass).
func climb_through(w: Dictionary) -> void:
	var p: Vector3 = player.global_position
	var s: Array = _seg(p, w)
	var lim: float = float(w.w) / 2.0 - 0.3
	var along := clampf(s[1], -lim, lim)
	var side := -signf(s[2]) if s[2] != 0.0 else 1.0
	var sill: float = w.pos.y - (Y1 - Y0) / 2.0
	var n := _n(w)
	var d := _dir(w)
	# As a person gets through a window: up to the wall, a knee onto the sill, through
	# crouched (the head under the top of the frame), and down on the other side.
	var a: Vector3 = w.pos + d * along + n * (-side * 0.5)
	var s0: Vector3 = w.pos + d * along + n * (-side * 0.2)
	var s1: Vector3 = w.pos + d * along + n * (side * 0.2)
	var b: Vector3 = w.pos + d * along + n * (side * 0.65)
	# Crouched, the body is about 1.4 m from feet to the top of the head: through the
	# frame it sits low enough that the head clears the top (the shins on the sill).
	var top: float = w.pos.y + (Y1 - Y0) / 2.0
	var low := minf(sill, top - 1.5)
	var path := PackedVector3Array([p, Vector3(a.x, p.y, a.z), Vector3(s0.x, low, s0.z), Vector3(s1.x, low, s1.z), Vector3(b.x, p.y, b.z)])
	player.climb(path, 2.2, func():
		player.velocity = Vector3.ZERO
		if randf() < 0.25:
			player.lose(4.0)
			_say("You cut yourself on the glass"), "CrouchWalk", false)


## Test hook (--wintest): break the nearest ground-floor window, climb in through it
## and take pictures from the side (shots/win_*.png), printing the head's height
## against the top of the frame.
func _win_test() -> void:
	var me: Vector3 = player.global_position
	var best = null
	var bd := 1e9
	for w in list:
		var dd: float = (w.pos as Vector3).distance_to(me)
		if dd < bd and absf(w.pos.y - 1.45 - me.y) < 0.6 and w.boards.is_empty():
			bd = dd
			best = w
	if best == null:
		print("WIN no window")
		get_tree().quit()
		return
	var w: Dictionary = best
	var nv := _n(w)
	var dv := _dir(w)
	player.global_position = w.pos - nv * 1.2 + Vector3(0, -1.45, 0)
	player.velocity = Vector3.ZERO
	if not w.broken:
		shatter(w)
	await get_tree().create_timer(1.0).timeout
	var cam := Camera3D.new()
	get_tree().current_scene.add_child(cam)
	cam.global_position = w.pos + dv * 2.2 - nv * 3.0 + Vector3(0, 0.3, 0)
	cam.look_at(w.pos - Vector3(0, 0.3, 0))
	cam.fov = 60.0
	cam.make_current()
	climb_through(w)
	var top: float = w.pos.y + (Y1 - Y0) / 2.0
	for i in range(8):
		await get_tree().create_timer(0.3).timeout
		var head: float = player.body.head_y() if player.body.has_method("head_y") else player.global_position.y + 1.7
		print("WIN t=%.1f feet %.2f head %.2f frame top %.2f" % [0.3 * (i + 1), player.global_position.y, head, top])
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/win_%d.png" % i))
	get_tree().quit()


## Broken glass left in a frame w x h (centred on 0): teeth of glass from each edge.
func _jagged(w: float, h: float, r: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	var edges := [[Vector2(-w / 2, -h / 2), Vector2(w / 2, -h / 2), Vector2(0, 1)], [Vector2(w / 2, -h / 2), Vector2(w / 2, h / 2), Vector2(-1, 0)],
		[Vector2(w / 2, h / 2), Vector2(-w / 2, h / 2), Vector2(0, -1)], [Vector2(-w / 2, h / 2), Vector2(-w / 2, -h / 2), Vector2(1, 0)]]
	for e in edges:
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		var inn: Vector2 = e[2]
		var n := maxi(2, int(a.distance_to(b) / 0.22))
		for k in range(n):
			if r.randf() < 0.25:
				continue
			var t0 := float(k) / n
			var t1 := float(k + 1) / n
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			var tip := a.lerp(b, lerpf(t0, t1, r.randf())) + inn * r.randf_range(0.06, 0.38) * (1.6 if k == 0 or k == n - 1 else 1.0)
			for v in [p0, tip, p1]:
				st.add_vertex(Vector3(v.x, v.y, 0.0))
	return st.commit()
