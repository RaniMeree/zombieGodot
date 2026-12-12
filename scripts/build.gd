extends Node3D
## Building (the browser game's V build menu, doors.js BUILD and WoodWall). V with a
## hammer opens the bar: 1-7 picks a piece, R turns it, click puts it where the
## outline is green, X takes down one of yours (half the cost back), V or Esc closes.
## Pieces snap to a 2 m grid so walls meet at the corners. Planks need a saw too.
## The dead tear at walls between them and you (the fast ones haven't the patience);
## a built door or gate opens with E. Saved with the survivor.

const NAV = preload("res://scripts/nav.gd")
const I := preload("res://scripts/items.gd")
const BUILD := {
	"wall": {"name": "Wood wall", "cost": [["plank", 2], ["nails", 1]], "hp": 40, "time": 4.0, "solid": true},
	"door": {"name": "Door", "cost": [["plank", 3], ["nails", 1]], "hp": 40, "time": 5.0, "solid": true},
	"fence": {"name": "Fence", "cost": [["plank", 1], ["nails", 1]], "hp": 25, "time": 3.0, "solid": true, "low": true},
	"gate": {"name": "Gate", "cost": [["plank", 2], ["nails", 1]], "hp": 25, "time": 4.0, "solid": true, "low": true},
	"metal": {"name": "Metal wall", "cost": [["sheetmetal", 2], ["nails", 1]], "hp": 120, "time": 6.0, "solid": true, "skill": 2},
	"floor": {"name": "Floor", "cost": [["plank", 2], ["nails", 1]], "hp": 30, "time": 3.0},
	"roof": {"name": "Roof", "cost": [["plank", 2], ["nails", 1]], "hp": 30, "time": 5.0, "skill": 1},
}
const IDS := ["wall", "door", "fence", "gate", "metal", "floor", "roof"]
const GRID := 4.0

var player
var on := false
var pick := "wall"
var axis := "x"
var pieces: Array = []
var grid := {}  # Vector2i -> [piece]
var ghost: MeshInstance3D
var ghost_mat: StandardMaterial3D
var bar: Label
var why := ""
var act := {}
var mats := {}


func setup(p) -> void:
	player = p
	NAV.built = self
	ghost_mat = StandardMaterial3D.new()
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.albedo_color = Color(0.43, 0.88, 0.42, 0.35)
	ghost = MeshInstance3D.new()
	ghost.mesh = BoxMesh.new()
	ghost.material_override = ghost_mat
	ghost.visible = false
	add_child(ghost)
	for k in ["plank", "metal", "rust", "roof"]:
		mats[k] = StandardMaterial3D.new()
	mats.plank.albedo_color = Color("#8a6a48")
	mats.metal.albedo_color = Color("#8a8f94")
	mats.metal.metallic = 0.6
	mats.metal.roughness = 0.55
	mats.rust.albedo_color = Color("#7a5a40")
	mats.roof.albedo_color = Color("#5a4636")
	var cl := CanvasLayer.new()
	add_child(cl)
	bar = Label.new()
	bar.add_theme_font_size_override("font_size", 15)
	bar.add_theme_color_override("font_outline_color", Color.BLACK)
	bar.add_theme_constant_override("outline_size", 5)
	bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar.visible = false
	cl.add_child(bar)
	if "--build" in OS.get_cmdline_user_args():
		get_tree().create_timer(5.0).timeout.connect(_test)


func _say(t: String) -> void:
	player.weapons._say(t)


# ---------- where a piece goes ----------

func _aim() -> Vector3:
	var cam: Camera3D = player.cam
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 40.0, 1)
	q.exclude = [player.get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if not r.is_empty():
		return r.position
	if dir.y < -0.01:
		return from + dir * ((player.global_position.y - from.y) / dir.y)
	return player.global_position + player.facing_dir() * 3.0


func spot() -> Dictionary:
	var a := _aim()
	var def: Dictionary = BUILD[pick]
	var x: float
	var z: float
	if not def.get("solid", false):
		x = floorf(a.x / 2.0) * 2.0 + 1.0
		z = floorf(a.z / 2.0) * 2.0 + 1.0
	elif axis == "x":
		x = floorf(a.x / 2.0) * 2.0 + 1.0
		z = roundf(a.z / 2.0) * 2.0
	else:
		x = roundf(a.x / 2.0) * 2.0
		z = floorf(a.z / 2.0) * 2.0 + 1.0
	var hx := (1.0 if axis == "x" else 0.12) if def.get("solid", false) else 1.0
	var hz := (0.12 if axis == "x" else 1.0) if def.get("solid", false) else 1.0
	return {"id": pick, "axis": axis, "x": x, "z": z, "y": player.global_position.y, "len": 2.0, "hx": hx, "hz": hz}


func problem(s: Dictionary) -> String:
	var def: Dictionary = BUILD[s.id]
	var p: Vector3 = player.global_position
	if Vector2(s.x - p.x, s.z - p.z).length() > 6.0:
		return "Too far: move closer"
	for w in pieces:
		if absf(w.x - s.x) < 0.05 and absf(w.z - s.z) < 0.05 and (w.axis == s.axis if def.get("solid", false) else w.id == s.id) and BUILD[w.id].get("solid", false) == def.get("solid", false):
			return "Already built here"
	if def.get("solid", false):
		var q := PhysicsShapeQueryParameters3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(s.hx * 2.0 - (0.4 if s.axis == "x" else 0.0), 1.6, s.hz * 2.0 - (0.4 if s.axis == "z" else 0.0))
		q.shape = bs
		q.transform = Transform3D(Basis(), Vector3(s.x, s.y + 1.1, s.z))
		q.collision_mask = 1 | 2
		q.exclude = []
		if not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return "Something is in the way"
	if def.has("skill") and player.skills.level("carpentry") < int(def.skill):
		return "Needs Carpentry level %d" % def.skill
	var need: Array = []
	if player.inv.count("hammer") <= 0:
		need.append("Hammer")
	for c in def.cost:
		if player.inv.count(c[0]) < int(c[1]):
			need.append("%s x%d" % [I.item_name(c[0]), c[1]])
	if def.cost[0][0] == "plank" and player.inv.count("saw") <= 0 and player.inv.count("esaw") <= 0:
		need.append("Saw")
	return "" if need.is_empty() else "Need: " + ", ".join(need)


# ---------- the pieces ----------

func _put(root: Node3D, size: Vector3, at: Vector3, m: Material, tilt := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	mi.rotation.z = tilt
	root.add_child(mi)


func _block(root: Node3D, o0: float, o1: float, h: float) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(o1 - o0, h, 0.2)
	cs.shape = bs
	cs.position = Vector3((o0 + o1) / 2.0, h / 2.0, 0)
	sb.add_child(cs)
	root.add_child(sb)


## Built along local x (turned for the z axis); a door or gate's panel swings in the middle.
func _make(w: Dictionary) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_position = Vector3(w.x, w.y, w.z)
	root.rotation.y = 0.0 if w.axis == "x" else PI / 2.0
	w.node = root
	var L: float = w.len / 2.0
	var pl: Material = mats.plank
	match w.id:
		"wall":
			for y in [0.35, 0.8, 1.25, 1.7]:
				_put(root, Vector3(w.len, 0.22, 0.06), Vector3(0, y, 0), pl, randf_range(-0.02, 0.02))
			for o in [-L + 0.1, L - 0.1]:
				_put(root, Vector3(0.12, 2.0, 0.12), Vector3(o, 1.0, 0), pl)
			_block(root, -L, L, 2.2)
		"metal":
			_put(root, Vector3(w.len - 0.1, 2.1, 0.04), Vector3(0, 1.08, 0), mats.metal)
			var o := -L + 0.2
			while o < L - 0.1:
				_put(root, Vector3(0.05, 2.1, 0.07), Vector3(o, 1.08, 0), mats.rust if randf() < 0.2 else mats.metal)
				o += 0.25
			_block(root, -L, L, 2.2)
		"fence":
			for o2 in [-L + 0.06, 0.0, L - 0.06]:
				_put(root, Vector3(0.12, 1.25, 0.12), Vector3(o2, 0.625, 0), pl)
			for y in [0.35, 0.9]:
				_put(root, Vector3(w.len, 0.08, 0.05), Vector3(0, y, 0), pl)
			var o3 := -L + 0.1
			while o3 < L - 0.05:
				_put(root, Vector3(0.1, 1.1, 0.03), Vector3(o3, 0.6, 0.04), pl)
				o3 += 0.24
			_block(root, -L, L, 1.2)
		"door", "gate":
			var h := 2.3 if w.id == "door" else 1.25
			for s in [-1.0, 1.0]:
				if w.id == "door":
					for y in [0.35, 0.8, 1.25, 1.7]:
						_put(root, Vector3(0.5, 0.22, 0.06), Vector3(s * (L - 0.25), y, 0), pl)
				else:
					for y in [0.35, 0.9]:
						_put(root, Vector3(0.5, 0.08, 0.05), Vector3(s * (L - 0.25), y, 0), pl)
			for o4 in [-L + 0.06, L - 0.06, -0.5, 0.5]:
				_put(root, Vector3(0.12, h, 0.12), Vector3(o4, h / 2.0, 0), pl)
			if w.id == "door":
				_put(root, Vector3(w.len, 0.15, 0.12), Vector3(0, 2.25, 0), pl)
			_block(root, -L, -0.5, h - 0.1)
			_block(root, 0.5, L, h - 0.1)
			var piv := Node3D.new()  # the panel hangs on the post at -0.5
			piv.position = Vector3(-0.5, 0, 0)
			root.add_child(piv)
			var ph := 2.1 if w.id == "door" else 1.15
			_put(piv, Vector3(0.98, ph, 0.05), Vector3(0.5, ph / 2.0 + 0.02, 0), pl)
			var sb := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(1.0, ph, 0.15)
			cs.shape = bs
			cs.position = Vector3(0.5, ph / 2.0, 0)
			sb.add_child(cs)
			piv.add_child(sb)
			w.piv = piv
			w.cs = cs
			_pose(w)
		"floor":
			for i in range(8):
				_put(root, Vector3(w.len, 0.04, 0.24), Vector3(0, 0.03, -0.875 + i * 0.25), pl)
		"roof":
			_put(root, Vector3(2.1, 0.1, 2.1), Vector3(0, 2.4, 0), mats.roof)
			for o5 in [Vector2(-0.95, -0.95), Vector2(0.95, -0.95), Vector2(-0.95, 0.95), Vector2(0.95, 0.95)]:
				_put(root, Vector3(0.1, 2.35, 0.1), Vector3(o5.x, 1.18, o5.y), pl)


func _pose(w: Dictionary) -> void:
	if not w.has("piv"):
		return
	(w.piv as Node3D).rotation.y = -1.5 if w.get("open", false) else 0.0
	(w.cs as CollisionShape3D).disabled = w.get("open", false)


func _cells(w: Dictionary) -> Array:
	var out: Array = []
	var hx: float = 1.0 if w.axis == "x" or not BUILD[w.id].get("solid", false) else 0.2
	var hz: float = 1.0 if w.axis == "z" or not BUILD[w.id].get("solid", false) else 0.2
	for i in range(floori((w.x - hx) / GRID), floori((w.x + hx) / GRID) + 1):
		for j in range(floori((w.z - hz) / GRID), floori((w.z + hz) / GRID) + 1):
			out.append(Vector2i(i, j))
	return out


func _add(w: Dictionary) -> void:
	pieces.append(w)
	for c in _cells(w):
		if not grid.has(c):
			grid[c] = []
		grid[c].append(w)
	_make(w)


func _remove(w: Dictionary) -> void:
	pieces.erase(w)
	for c in _cells(w):
		if grid.has(c):
			grid[c].erase(w)
	if w.node != null:
		w.node.queue_free()


## Is a wall (or a shut door or gate) here? For the dead's way round (nav.gd blocked).
func solid_at(x: float, z: float, y: float) -> bool:
	for w in grid.get(Vector2i(floori(x / GRID), floori(z / GRID)), []):
		if not BUILD[w.id].get("solid", false) or absf(w.y - y) > 1.5:
			continue
		var along: float = (x - w.x) if w.axis == "x" else (z - w.z)
		var across: float = (z - w.z) if w.axis == "x" else (x - w.x)
		if absf(across) < 0.35 and absf(along) < 1.0:
			if (w.id == "door" or w.id == "gate") and absf(along) < 0.5 and w.get("open", false):
				return false
			return true
	return false


## A wall right in front of one of the dead with its target behind it (zombies.gd).
func between(zp: Vector3, target: Vector2):
	for w in grid.get(Vector2i(floori(zp.x / GRID), floori(zp.z / GRID)), []):
		if not BUILD[w.id].get("solid", false):
			continue
		var along: float = (zp.x - w.x) if w.axis == "x" else (zp.z - w.z)
		var across: float = (zp.z - w.z) if w.axis == "x" else (zp.x - w.x)
		var t_across: float = (target.y - w.z) if w.axis == "x" else (target.x - w.x)
		if absf(along) < 1.1 and absf(across) < 0.7 and across * t_across < 0.0:
			if (w.id == "door" or w.id == "gate") and absf(along) < 0.5 and w.get("open", false):
				continue
			return w
	return null


func damage(w: Dictionary, n: float) -> void:
	w.hp -= n
	if w.hp <= 0.0:
		_remove(w)
		_say("Something you built was torn down")


func blast(at: Vector3, r: float) -> void:
	for w in pieces.duplicate():
		var d := Vector2(w.x - at.x, w.z - at.z).length()
		if d < r + 1.0:
			damage(w, w.max * (0.42 - 0.22 * minf(1.0, d / (r + 1.0))))


# ---------- you ----------

func toggle(state := not on) -> void:
	if state and player.inv.count("hammer") <= 0:
		_say("You need a hammer to build")
		return
	on = state
	if on:
		var f: Vector3 = player.facing_dir()
		axis = "x" if absf(f.z) >= absf(f.x) else "z"
	ghost.visible = false
	bar.visible = on


func _bar_text() -> String:
	var parts: Array = []
	for i in range(IDS.size()):
		var d: Dictionary = BUILD[IDS[i]]
		var cost: Array = []
		for c in d.cost:
			cost.append("%s %d" % [I.item_name(c[0]).to_lower(), c[1]])
		parts.append(("[%d %s]" if IDS[i] == pick else "%d %s") % [i + 1, d.name] + " (" + ", ".join(cost) + ")")
	return "   ".join(parts) + "\n" + (why if why != "" else "Click to build") + "   R turn   X take down yours   V / Esc close"


func _process(dt: float) -> void:
	if player == null:
		return
	if not act.is_empty():
		if player.global_position.distance_to(act.at) > 0.6 or not player.alive:
			act = {}
		else:
			act.t -= dt
			if act.t <= 0.0:
				var f: Callable = act.done
				act = {}
				f.call()
	if not on:
		return
	if not player.alive or player.in_car != null:
		toggle(false)
		return
	var s := spot()
	why = problem(s)
	var def: Dictionary = BUILD[s.id]
	var h := 1.25 if def.get("low", false) else (0.12 if s.id == "roof" else (0.06 if s.id == "floor" else 2.2))
	(ghost.mesh as BoxMesh).size = Vector3(s.hx * 2.0, h, s.hz * 2.0)
	ghost.global_position = Vector3(s.x, s.y + (2.4 if s.id == "roof" else h / 2.0), s.z)
	ghost_mat.albedo_color = Color(0.88, 0.35, 0.29, 0.35) if why != "" else Color(0.43, 0.88, 0.42, 0.35)
	ghost.visible = true
	var vp := get_viewport().get_visible_rect().size
	bar.text = _bar_text()
	bar.size = Vector2(vp.x, 50)
	bar.position = Vector2(0, vp.y - 150)


func place() -> void:
	var s := spot()
	var w0 := problem(s)
	if w0 != "":
		_say(w0)
		return
	var def: Dictionary = BUILD[s.id]
	var lv: int = player.skills.level("carpentry")
	act = {"t": maxf(1.5, def.time - 0.4 * lv), "text": "Building: " + def.name, "at": player.global_position, "done": func():
		if problem(s) != "":
			_say(problem(s))
			return
		for c in def.cost:
			player.inv.remove(c[0], int(c[1]))
		var hp: float = def.hp + roundf(def.hp * 0.35 * lv)
		_add({"id": s.id, "axis": s.axis, "x": s.x, "z": s.z, "y": s.y, "len": 2.0, "hp": hp, "max": hp, "node": null})
		player.skills.gain("carpentry", 5)
		_say(def.name + " built")}
	_say(act.text)


func nearest(maxd := 1.6):
	var p: Vector3 = player.global_position
	var best = null
	var bd := maxd
	for w in pieces:
		var d := Vector2(w.x - p.x, w.z - p.z).length()
		if d < bd and absf(w.y - p.y) < 2.0:
			bd = d
			best = w
	return best


func take_down() -> void:
	var w = nearest(2.2)
	if w == null:
		_say("Nothing you built here")
		return
	act = {"t": 2.0, "text": "Taking down the " + str(BUILD[w.id].name).to_lower(), "at": player.global_position, "done": func():
		_remove(w)
		for c in BUILD[w.id].cost:
			var n := maxi(1, int(c[1]) / 2) if c[0] != "nails" else 0
			if n > 0:
				player.inv.give(c[0], n)
		_say("Taken down: half the material back")}
	_say(act.text)


func hint() -> String:
	if not act.is_empty():
		return "%s... %d s" % [act.text, ceili(act.t)]
	if on:
		return ""
	var w = nearest(1.4)
	if w != null and (w.id == "door" or w.id == "gate"):
		return "E   %s %s" % ["Close" if w.get("open", false) else "Open", "the gate" if w.id == "gate" else "the door"]
	return ""


func _input(e: InputEvent) -> void:
	if player == null or not player.alive or not act.is_empty():
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var bp := get_tree().get_first_node_in_group("backpack")
	if bp and bp.visible:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		var k := (e as InputEventKey).keycode
		if k == KEY_V and player.in_car == null:
			toggle()
			get_viewport().set_input_as_handled()
			return
		if on:
			if k == KEY_ESCAPE:
				toggle(false)
			elif k == KEY_R:
				axis = "z" if axis == "x" else "x"
			elif k == KEY_X:
				take_down()
			elif k >= KEY_1 and k <= KEY_7:
				pick = IDS[k - KEY_1]
			else:
				return
			get_viewport().set_input_as_handled()
			return
		if e.is_action_pressed("interact"):
			var w = nearest(1.4)
			if w != null and (w.id == "door" or w.id == "gate"):
				w.open = not w.get("open", false)
				_pose(w)
				get_viewport().set_input_as_handled()
	elif on and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		place()
		get_viewport().set_input_as_handled()


func save_state() -> Array:
	var out: Array = []
	for w in pieces:
		out.append([w.id, w.axis, w.x, w.y, w.z, w.hp, w.max, 1 if w.get("open", false) else 0])
	return out


func load_state(s: Array) -> void:
	for v in s:
		if BUILD.has(str(v[0])):
			_add({"id": str(v[0]), "axis": str(v[1]), "x": float(v[2]), "y": float(v[3]), "z": float(v[4]), "len": 2.0, "hp": float(v[5]), "max": float(v[6]), "open": int(v[7]) == 1, "node": null})


func _test() -> void:
	for it in [["hammer", 1], ["saw", 1], ["plank", 12], ["nails", 6]]:
		player.inv.give(it[0], it[1])
	toggle(true)
	var p: Vector3 = player.global_position
	var f: Vector3 = player.facing_dir()
	var s := {"id": "wall", "axis": axis, "x": 0.0, "z": 0.0, "y": p.y, "len": 2.0, "hx": 1.0 if axis == "x" else 0.12, "hz": 0.12 if axis == "x" else 1.0}
	var at := p + f * 3.0
	if axis == "x":
		s.x = floorf(at.x / 2.0) * 2.0 + 1.0
		s.z = roundf(at.z / 2.0) * 2.0
	else:
		s.x = roundf(at.x / 2.0) * 2.0
		s.z = floorf(at.z / 2.0) * 2.0 + 1.0
	print("BUILD problem: '", problem(s), "'")
	var hp: float = 40.0
	_add({"id": "wall", "axis": s.axis, "x": s.x, "z": s.z, "y": s.y, "len": 2.0, "hp": hp, "max": hp, "node": null})
	print("BUILD wall at ", s.x, ",", s.z, " solid there: ", solid_at(s.x, s.z, p.y), "  nav blocked: ", NAV.built == self)
	print("BUILD again: '", problem(s), "'")
	var t := Vector2(s.x, s.z) + (Vector2(0, 1) if s.axis == "x" else Vector2(1, 0))
	var zp := Vector3(s.x, p.y, s.z) - (Vector3(0, 0, 0.5) if s.axis == "x" else Vector3(0.5, 0, 0))
	var w = between(zp, t)
	print("BUILD between: ", w != null)
	if w != null:
		damage(w, 100.0)
	print("BUILD torn down: ", pieces.size() == 0)
	print("BUILD save: ", save_state())
	toggle(false)
