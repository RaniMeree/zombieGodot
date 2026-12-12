extends Node3D
## Generators and the radio (the browser game's main.js).
## - Generator (backpack: Place): set down in front of you. G pours in a fuel can
##   (6 minutes of running), E switches it on or off, P packs it up (switched off).
##   It lights the room round it at night, but the dead within 20 m hear it.
## - Radio (backpack: Listen, one AA battery each time, then 2 minutes of static):
##   a voice gives a supply drop 110-220 m away, with the direction; a crate under a
##   parachute lands there (searched like any container), marked on your map, and a
##   few of the dead heard it too.
## Generators are saved with the survivor.

const GEN_FUEL_S := 360.0
const I := preload("res://scripts/items.gd")

var player
var gens: Array = []  # {pos, fuel, on, node, light, body, noise}
var drops: Array = []  # loot spots of supply crates (for the map)
var radio_t := 0.0
var act := {}
var gen_mat: StandardMaterial3D
var crate_mat: StandardMaterial3D
var chute_mat: StandardMaterial3D


func setup(p) -> void:
	player = p
	gen_mat = StandardMaterial3D.new()
	gen_mat.albedo_color = Color("#c8a12a")
	gen_mat.metallic = 0.3
	gen_mat.roughness = 0.6
	crate_mat = StandardMaterial3D.new()
	crate_mat.albedo_color = Color("#4f5e3a")
	crate_mat.roughness = 0.8
	chute_mat = StandardMaterial3D.new()
	chute_mat.albedo_color = Color("#e8e4da")
	chute_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if "--gear" in OS.get_cmdline_user_args():
		get_tree().create_timer(5.0).timeout.connect(_test)


func _say(t: String) -> void:
	player.weapons._say(t)


func _start(text: String, sec: float, done: Callable) -> void:
	act = {"t": sec, "text": text, "at": player.global_position, "done": done}
	_say(text)


func _free_at(at: Vector3, half: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var bs := BoxShape3D.new()
	bs.size = half * 2.0
	q.shape = bs
	q.transform = Transform3D(Basis(), at + Vector3(0, half.y + 0.05, 0))
	q.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# ---------- generators ----------

func place_generator() -> void:
	if player.inv.count("generator") <= 0:
		return
	var at: Vector3 = player.global_position + player.facing_dir() * 1.0
	if not _free_at(at, Vector3(0.45, 0.3, 0.35)):
		_say("No room for the generator here")
		return
	player.inv.remove("generator", 1)
	_make_gen(at, 0.0, false)
	_say("Generator placed. G: add fuel   E: switch on")


func _make_gen(at: Vector3, fuel: float, on: bool) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	root.global_position = at
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 0.55, 0.6)
	body.mesh = bm
	body.material_override = gen_mat
	body.position.y = 0.35
	root.add_child(body)
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.95, 0.06, 0.65)
	frame.mesh = fm
	var ash := StandardMaterial3D.new()
	ash.albedo_color = Color(0.2, 0.2, 0.2)
	frame.material_override = ash
	frame.position.y = 0.66
	root.add_child(frame)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.9, 0.7, 0.6)
	cs.shape = shape
	cs.position.y = 0.35
	sb.add_child(cs)
	root.add_child(sb)
	var light := OmniLight3D.new()
	light.light_color = Color("#fff2d0")
	light.omni_range = 9.0
	light.light_energy = 0.0
	light.position.y = 2.4
	root.add_child(light)
	var g := {"pos": at, "fuel": fuel, "on": on, "node": root, "light": light, "body": body, "noise": 0.0}
	gens.append(g)
	return g


func nearest_gen(maxd := 1.4):
	var best = null
	var bd := maxd
	for g in gens:
		var d: float = player.global_position.distance_to(g.pos)
		if d < bd:
			bd = d
			best = g
	return best


func toggle_gen(g: Dictionary) -> void:
	if not g.on and g.fuel <= 0.0:
		_say("No fuel. Pour in a fuel can (G)")
		return
	g.on = not g.on
	_say("Generator running. Zombies nearby can hear it" if g.on else "Generator off")


func fuel_gen(g: Dictionary) -> void:
	if player.inv.count("fuel") <= 0:
		_say("You need a fuel can")
		return
	_start("Fuelling the generator", 2.0, func():
		if player.inv.count("fuel") > 0:
			player.inv.remove("fuel", 1)
			g.fuel += GEN_FUEL_S
			_say("Fuel: %d min" % roundi(g.fuel / 60.0)))


func pack_gen(g: Dictionary) -> void:
	if g.on:
		_say("Switch it off first (E)")
		return
	if not player.inv.fits("generator"):
		_say("Too heavy: you need more room in your backpack")
		return
	g.node.queue_free()
	gens.erase(g)
	player.inv.give("generator")
	_say("Generator packed up")


# ---------- the radio ----------

func listen() -> void:
	if player.inv.count("battery") <= 0:
		_say("The radio needs AA batteries")
		return
	if radio_t > 0.0:
		_say("Only static... try again in %d s" % ceili(radio_t))
		return
	player.inv.remove("battery", 1)
	radio_t = 120.0
	var p: Vector3 = player.global_position
	var wa := get_tree().get_first_node_in_group("water")
	var at := Vector3.INF
	for i in range(60):
		var a := randf() * TAU
		var d := 110.0 + randf() * 110.0
		var q := Vector3(p.x + cos(a) * d, 0.0, p.z + sin(a) * d)
		if wa and wa.has_method("near_water") and wa.near_water(q, 3.0):
			continue
		if _free_at(q, Vector3(1.5, 0.5, 1.5)):
			at = q
			break
	if at == Vector3.INF:
		_say("Only static...")
		return
	var root := Node3D.new()
	add_child(root)
	root.global_position = at
	var crate := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.1, 0.75, 1.1)
	crate.mesh = bm
	crate.material_override = crate_mat
	crate.position.y = 0.375
	root.add_child(crate)
	var chute := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.4
	sm.height = 1.4
	sm.is_hemisphere = true
	chute.mesh = sm
	chute.material_override = chute_mat
	chute.scale = Vector3(1, 0.25, 1)
	chute.position = Vector3(1.6, 0.05, 0.8)
	chute.rotation.z = 0.3
	root.add_child(chute)
	var lt := get_tree().get_first_node_in_group("loot")
	if lt:
		var items := {}
		for id in I.roll(I.data().tables.get("airdrop", [])):
			items[id] = items.get(id, 0) + I.pack_size(id)
		var s: Dictionary = lt.add_pile(at, "Supply crate", items)
		s.kind = "airdrop"
		drops.append(s)
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm:
		zm.spawn(6, p.x, p.z, 0.0, Rect2(at.x - 9.0, at.z - 9.0, 18.0, 18.0))
	var dv := Vector2(at.x - p.x, at.z - p.z)
	_say("\"...supply drop... %s of you, about %d m...\"%s" % [_compass(dv), roundi(dv.length()), " (marked on your map)" if player.inv.count("map") > 0 else ""])
	player.weapons.msg_t = 6.0


static func _compass(d: Vector2) -> String:  # north is -z
	var a := atan2(d.x, -d.y)
	var i := roundi(a / (PI / 4.0))
	return ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"][(i + 8) % 8]


# ---------- each frame, keys ----------

func _process(dt: float) -> void:
	if player == null:
		return
	radio_t = maxf(0.0, radio_t - dt)
	var night: bool = player.surv.clock.night
	for g in gens:
		if g.on:
			g.fuel -= dt
			if g.fuel <= 0.0:
				g.fuel = 0.0
				g.on = false
				_say("The generator ran out of fuel")
		g.light.light_energy = 2.5 if g.on and night else 0.0
		if g.on:
			g.body.position.y = 0.35 + randf_range(-0.005, 0.005)  # engine shake
			g.noise -= dt
			if g.noise <= 0.0:
				g.noise = 4.0
				var zm := get_tree().get_first_node_in_group("zombies")
				if zm:
					zm.alert(g.pos, 20.0)
	if not act.is_empty():
		if player.global_position.distance_to(act.at) > 0.6 or not player.alive:
			act = {}
		else:
			act.t -= dt
			if act.t <= 0.0:
				var f: Callable = act.done
				act = {}
				f.call()


func hint() -> String:
	if not act.is_empty():
		return "%s... %d s" % [act.text, ceili(act.t)]
	var g = nearest_gen()
	if g == null:
		return ""
	return "Generator (%s, fuel %d min)   E   %s   G   fuel   P   pack up" % ["on" if g.on else "off", roundi(g.fuel / 60.0), "switch off" if g.on else "switch on"]


func _input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo) or player == null or not player.alive or player.in_car != null or not act.is_empty():
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var bp := get_tree().get_first_node_in_group("backpack")
	if bp and bp.visible:
		return
	var g = nearest_gen()
	if g == null:
		return
	var k := (e as InputEventKey).keycode
	if e.is_action_pressed("interact"):
		toggle_gen(g)
	elif k == KEY_G:
		fuel_gen(g)
	elif k == KEY_P:
		pack_gen(g)
	else:
		return
	get_viewport().set_input_as_handled()


func save_state() -> Array:
	var out: Array = []
	for g in gens:
		out.append([g.pos.x, g.pos.y, g.pos.z, g.fuel])
	return out


func load_state(s: Array) -> void:
	for v in s:
		_make_gen(Vector3(float(v[0]), float(v[1]), float(v[2])), float(v[3]), false)


func _test() -> void:
	player.inv.give("generator")
	player.inv.give("fuel")
	player.inv.give("radio")
	player.inv.give("battery")
	place_generator()
	var g = nearest_gen(2.0)
	print("GEAR placed: ", g != null, "  gens ", gens.size())
	if g != null:
		fuel_gen(g)
		act.t = 0.0
		await get_tree().process_frame
		await get_tree().process_frame
		toggle_gen(g)
		print("GEAR fuel ", roundi(g.fuel), " s, on ", g.on)
	listen()
	print("GEAR radio: ", player.weapons.msg, "  drops ", drops.size(), "  batteries left ", player.inv.count("battery"))
	print("GEAR save: ", save_state())
