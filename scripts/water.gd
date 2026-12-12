extends Node3D
## The water and the fire (the browser game's main.js): fishing, the bucket, fish
## traps, campfires.
## - E at the water's edge with a rod: short casts one after another until you move;
##   a zombie coming within 11 m makes you drop the line.
## - G at the water with a bucket: two lake waters (boil them before drinking).
## - A fish trap (backpack, Place) set at the edge: a fish every half day, three at
##   most. E takes them, P packs the trap up. Traps are saved with the survivor.
## - C: a campfire (a lighter and two planks), burns 5 minutes. E at it cooks raw meat
##   and fish and boils lake water, or adds a plank (3 more minutes). Warm within 4 m.
## Where the water is: export_out/water.json (run_water.mjs).

const WT = preload("res://scripts/world_tiles.gd")
const I = preload("res://scripts/items.gd")
const COOK := {"rawmeat": "meat", "rawfish": "fish", "lakewater": "boiled"}
const EDGE := 1.8

var player
var clock
var boxes: Array = []  # Rect2 in Godot x, z
var island := {}
var traps: Array = []  # {pos, set, node}
var fires: Array = []  # {pos, t, node, light, flames}
var fishing := -1.0  # seconds to the next bite roll, or < 0
var fish_at := Vector3.ZERO
var watch_t := 0.0
var cook := {}  # {t, kind, done: Callable}
var mats := {}


func setup(p) -> void:
	player = p
	clock = p.surv.clock
	var path := WT.DIR + "water.json"
	if FileAccess.file_exists(path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			for b in d.get("boxes", []):
				var o := WT.to_godot(float(b[0]), float(b[1]))
				boxes.append(Rect2(o.x, o.z, float(b[2]) - float(b[0]), float(b[3]) - float(b[1])))
			island = d.get("island", {})
	# You can't walk on the water (in the browser game it's a wall you fish from the edge of).
	var body := StaticBody3D.new()
	body.collision_layer = 8  # only you bump into it: shots and the camera go over
	body.collision_mask = 0
	add_child(body)
	for r: Rect2 in boxes:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(r.size.x, 4.0, r.size.y)
		cs.shape = bs
		cs.position = Vector3(r.get_center().x, 1.5, r.get_center().y)
		body.add_child(cs)
	print("Water: ", boxes.size(), " boxes")
	if "--water" in OS.get_cmdline_user_args():
		get_tree().create_timer(6.0).timeout.connect(_test)


## Within d metres of the water (not on the island, away from its shore).
func near_water(at: Vector3, d: float) -> bool:
	if not island.is_empty():
		var o := WT.to_godot(float(island.x), float(island.z))
		if pow((at.x - o.x) / (float(island.rx) - d), 2) + pow((at.z - o.z) / (float(island.rz) - d), 2) < 1.0:
			return false
	for r: Rect2 in boxes:
		var dx := maxf(maxf(r.position.x - at.x, 0.0), at.x - r.end.x)
		var dz := maxf(maxf(r.position.y - at.z, 0.0), at.z - r.end.y)
		if dx * dx + dz * dz < d * d:
			return true
	return false


func _say(t: String) -> void:
	player.weapons._say(t)


func _name(id: String) -> String:
	return str(I.item(id).get("name", id))


func _m(c: String, glow := false) -> StandardMaterial3D:
	if not mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(c)
		if glow:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mats[c] = m
	return mats[c]


func _piece(parent: Node3D, mesh: Mesh, c: String, at: Vector3, glow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _m(c, glow)
	mi.position = at
	parent.add_child(mi)
	return mi


func _ahead(d: float) -> Vector3:
	var f: Vector3 = player.facing_dir()
	f.y = 0.0
	return player.global_position + f.normalized() * d


# ---------- fishing ----------

func _start_fishing() -> void:
	fishing = _cast_time()
	fish_at = player.global_position
	_say("Fishing (move to stop)")


func _fish_tick(dt: float) -> void:
	if fishing < 0.0:
		return
	if player.global_position.distance_to(fish_at) > 0.4 or not player.alive or player.in_car != null:
		fishing = -1.0
		return
	watch_t -= dt
	if watch_t <= 0.0:
		watch_t = 0.4
		var zm := get_tree().get_first_node_in_group("zombies")
		if zm:
			for z in zm.list:
				if z.alive and z.lv == 0 and Vector2(z.position.x - fish_at.x, z.position.z - fish_at.z).length() < 11.0:
					fishing = -1.0
					_say("Something is coming! You drop the line")
					return
	fishing -= dt
	if fishing > 0.0:
		return
	var lv: int = player.skills.level("fishing")
	player.skills.gain("fishing", 2)
	if randf() < 0.4 + 0.07 * lv:
		var n := 2 if lv >= 3 and randf() < 0.3 else 1  # a good fisher sometimes lands a big one
		if not player.inv.fits("rawfish", n):
			_say("Caught one, but the backpack is full")
			fishing = -1.0
			return
		player.inv.give("rawfish", n)
		player.skills.gain("fishing", 4)
		_say("A big one! (2 fish) Casting again..." if n > 1 else "Caught a fish! Casting again...")
	else:
		_say("Nothing bites... casting again")
	if player.inv.count("rod") > 0 and near_water(player.global_position, EDGE):
		fishing = _cast_time()
	else:
		fishing = -1.0


func _cast_time() -> float:
	return maxf(3.0, 5.0 + randf() * 4.0 - player.skills.level("fishing") * 0.6)


func fill_bucket() -> void:
	var n := 0
	while n < 2 and player.inv.fits("lakewater"):
		player.inv.give("lakewater")
		n += 1
	_say(("+%d Lake water. Boil it on a fire before drinking" % n) if n else "Backpack full")


# ---------- fish traps ----------

func _trap_every() -> float:
	return clock.CYCLE / 2.0


func trap_fish(t: Dictionary) -> int:
	return clampi(int(floor((clock.t - t.set) / _trap_every())), 0, 3)


func _make_trap(at: Vector3, set: float) -> Dictionary:
	var t := {"pos": at, "set": set, "node": null}
	traps.append(t)
	return t


func _show_trap(t: Dictionary) -> void:
	var g := Node3D.new()
	g.position = t.pos
	add_child(g)
	var c := CylinderMesh.new()
	c.top_radius = 0.16
	c.bottom_radius = 0.16
	c.height = 0.14
	_piece(g, c, "#d8452e", Vector3(0, 0.1, 0))
	var st := CylinderMesh.new()
	st.top_radius = 0.03
	st.bottom_radius = 0.03
	st.height = 0.7
	_piece(g, st, "#3a3632", Vector3(0, 0.4, 0))
	t.node = g


func nearest_trap(maxd: float):
	var at: Vector3 = player.global_position
	for t in traps:
		if Vector2(t.pos.x - at.x, t.pos.z - at.z).length() < maxd:
			return t
	return null


## The fish trap's Place (backpack).
func place_trap() -> void:
	if not near_water(player.global_position, EDGE):
		_say("Stand at the water's edge (a lake, pond or the river) to set the trap")
		return
	if nearest_trap(2.0) != null:
		_say("There's already a trap here")
		return
	player.inv.remove("fishtrap", 1)
	var at := _ahead(1.2)
	at.y = 0.0
	_make_trap(at, clock.t)
	_say("Trap set. Come back in half a day or more for the fish (E here)")


func empty_trap(t: Dictionary) -> void:
	var n := trap_fish(t)
	if n == 0:
		_say("Nothing in the trap yet. Come back later")
		return
	var got := 0
	while got < n and player.inv.fits("rawfish"):
		player.inv.give("rawfish")
		got += 1
	if got == 0:
		_say("Backpack full")
		return
	t.set = clock.t - (n - got) * _trap_every()  # what you couldn't carry stays in it
	player.skills.gain("fishing", 3 * got)
	_say("+%d fish from the trap" % got)


func pick_up_trap(t: Dictionary) -> void:
	if not player.inv.fits("fishtrap"):
		_say("No room in your backpack")
		return
	if trap_fish(t) > 0:
		empty_trap(t)
	if t.node:
		t.node.queue_free()
	traps.erase(t)
	player.inv.give("fishtrap")
	_say("Trap packed up")


# ---------- fires ----------

func build_fire() -> void:
	if player.global_position.y > 1.5:
		_say("Not up here: the smoke would kill you")
		return
	var miss: Array = []
	if player.inv.count("lighter") <= 0:
		miss.append("Lighter")
	if player.inv.count("plank") < 2:
		miss.append("Wood plank x2")
	if not miss.is_empty():
		_say("Need: " + ", ".join(miss) + (". Look in bars, kitchens, hardware stores" if player.inv.count("lighter") <= 0 else ""))
		return
	var at := _ahead(1.1)
	at.y = 0.0
	var q := PhysicsShapeQueryParameters3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.0, 1.0, 1.0)
	q.shape = bs
	q.collision_mask = 1
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 0.6, 0))
	if not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
		_say("No room for a fire here")
		return
	player.inv.remove("plank", 2)
	_make_fire(at, 300.0)
	if fires.size() > 4:
		var old: Dictionary = fires.pop_front()
		old.node.queue_free()
	_say("Fire lit. E: cook or add wood")


func _make_fire(at: Vector3, t: float) -> Dictionary:
	var g := Node3D.new()
	g.position = at
	add_child(g)
	var stone := SphereMesh.new()
	stone.radius = 0.11
	stone.height = 0.18
	stone.radial_segments = 6
	stone.rings = 3
	for i in range(8):
		var a := i / 8.0 * TAU
		_piece(g, stone, "#6a6660", Vector3(cos(a) * 0.45, 0.06, sin(a) * 0.45))
	var log_m := CylinderMesh.new()
	log_m.top_radius = 0.05
	log_m.bottom_radius = 0.06
	log_m.height = 0.6
	log_m.radial_segments = 6
	for i in range(3):
		var l := _piece(g, log_m, "#5a3e26", Vector3(0, 0.09, 0))
		l.rotation = Vector3(PI / 2.0 - 0.25, i / 3.0 * PI, 0)
	var flames: Array = []
	for i in range(2):
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.2 - i * 0.07
		cone.height = 0.6 - i * 0.15
		cone.radial_segments = 7
		flames.append(_piece(g, cone, ["#ff7a1a", "#ffc23a"][i], Vector3(0, 0.35 - i * 0.05, 0), true))
	var light := OmniLight3D.new()
	light.light_color = Color("#ff9a40")
	light.omni_range = 12.0
	light.position = Vector3(0, 0.8, 0)
	g.add_child(light)
	var f := {"pos": at, "t": t, "node": g, "light": light, "flames": flames}
	fires.append(f)
	return f


func nearest_fire(maxd: float):
	var at: Vector3 = player.global_position
	for f in fires:
		if f.t > 0.0 and Vector2(f.pos.x - at.x, f.pos.z - at.z).length() < maxd:
			return f
	return null


func tend_fire(f: Dictionary) -> void:
	var done: Array = []
	for from in COOK:
		var n: int = player.inv.count(from)
		if n == 0:
			continue
		player.inv.remove(from, n)
		player.inv.give(COOK[from], n)
		done.append("%d %s" % [n, _name(COOK[from])])
	if not done.is_empty():
		_say("Ready: " + ", ".join(done))
		return
	if player.inv.count("plank") <= 0:
		_say("Bring meat, fish or lake water to cook, or a plank to keep it burning")
		return
	player.inv.remove("plank", 1)
	f.t = minf(600.0, f.t + 180.0)
	_say("The fire burns brighter")


func _fires_tick(dt: float) -> void:
	var warm := false
	var now := Time.get_ticks_msec()
	var at: Vector3 = player.global_position
	for f in fires:
		if f.t <= 0.0:
			continue
		f.t -= dt
		var flick := 0.85 + 0.3 * sin(now / 70.0 + f.pos.x) * sin(now / 113.0 + f.pos.z)
		f.light.light_energy = (3.0 if clock.night else 0.8) * flick
		for i in range(f.flames.size()):
			f.flames[i].scale = Vector3(1, flick * (1.0 + i * 0.2), 1)
		if Vector2(f.pos.x - at.x, f.pos.z - at.z).length() < 4.0:
			warm = true
		if f.t <= 0.0:  # burnt out: ash and the stone ring
			f.light.visible = false
			for fl in f.flames:
				fl.visible = false
	player.surv.warm = warm


# ---------- input, the screen, every frame ----------

func hint() -> String:
	if player.in_car != null or not player.alive:
		return ""
	var f = nearest_fire(1.8)
	if f != null:
		return "E   Cook / boil" if _has_raw() else "E   Add a plank   (burns %d s more)" % int(f.t)
	var t = nearest_trap(2.2)
	if t != null:
		var n := trap_fish(t)
		return ("E   Take %d fish from the trap" % n if n else "Fish trap: empty for now") + "   P   pack it up"
	if fishing >= 0.0:
		return "Fishing... move to stop"
	if player.global_position.y < 1.5 and near_water(player.global_position, EDGE):
		var s: Array = []
		if player.inv.count("rod") > 0:
			s.append("E   Fish")
		if player.inv.count("bucket") > 0:
			s.append("G   Fill the bucket")
		return "   ".join(s) if not s.is_empty() else "Water: a rod to fish, a bucket to fill"
	return ""


func _has_raw() -> bool:
	for id in COOK:
		if player.inv.count(id) > 0:
			return true
	return false


func _input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo) or not player.alive or player.in_car != null:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var bp := get_tree().get_first_node_in_group("backpack")
	if bp and bp.visible:
		return
	var k := (e as InputEventKey).keycode
	var low: bool = player.global_position.y < 1.5
	if e.is_action_pressed("interact"):
		var f = nearest_fire(1.8)
		if f != null:
			get_viewport().set_input_as_handled()
			tend_fire(f)
			return
		var t = nearest_trap(2.2)
		if t != null:
			get_viewport().set_input_as_handled()
			empty_trap(t)
			return
		if low and fishing < 0.0 and player.inv.count("rod") > 0 and near_water(player.global_position, EDGE):
			get_viewport().set_input_as_handled()
			_start_fishing()
	elif k == KEY_P:
		var t = nearest_trap(2.2)
		if t != null:
			get_viewport().set_input_as_handled()
			pick_up_trap(t)
	elif k == KEY_G and low and player.inv.count("bucket") > 0 and near_water(player.global_position, EDGE):
		get_viewport().set_input_as_handled()
		fill_bucket()
	elif k == KEY_C and not Input.is_key_pressed(KEY_SHIFT):
		get_viewport().set_input_as_handled()
		build_fire()


func _process(dt: float) -> void:
	if player == null:
		return
	_fish_tick(dt)
	_fires_tick(dt)
	var at: Vector3 = player.global_position
	for t in traps:
		var near: bool = absf(t.pos.x - at.x) < 80.0 and absf(t.pos.z - at.z) < 80.0
		if near and t.node == null:
			_show_trap(t)
		elif not near and t.node != null:
			t.node.queue_free()
			t.node = null


func save_state() -> Array:
	var out: Array = []
	for t in traps:
		out.append([snappedf(t.pos.x, 0.01), snappedf(t.pos.z, 0.01), roundi(t.set)])
	return out


func load_state(list: Array) -> void:
	for v in list:
		_make_trap(Vector3(float(v[0]), 0.0, float(v[1])), float(v[2]))


## Test hook (--water): a fire (cook), a trap a day old, a fishing cast, all at the
## nearest water if there is any.
func _test() -> void:
	player.inv.give("lighter")
	player.inv.give("plank", 3)
	player.inv.give("rawmeat", 2)
	player.inv.give("lakewater")
	build_fire()
	print("WATER fire: ", fires.size())
	if fires.size() > 0:
		tend_fire(fires[0])
		print("WATER cooked: meat ", player.inv.count("meat"), " boiled ", player.inv.count("boiled"))
	await get_tree().create_timer(0.5).timeout
	print("WATER warm by the fire: ", player.surv.warm)
	var t := _make_trap(_ahead(3.0), clock.t - clock.CYCLE)
	print("WATER trap fish after a day: ", trap_fish(t))
	var fish0: int = player.inv.count("rawfish")
	empty_trap(t)
	print("WATER emptied: +", player.inv.count("rawfish") - fish0)
	print("WATER near water here: ", near_water(player.global_position, EDGE), "  boxes ", boxes.size(), "  at old ", player.global_position - WT.to_godot(0, 0))
