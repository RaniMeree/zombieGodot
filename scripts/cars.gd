extends Node3D
## The browser game's cars, boats and bikes (cars.js), from export_out/cars.json
## and car_<id> shapes. A child of World: positions are old-world metres.
## - F next to one: get in (or on). F again: out, when it has slowed down.
## - W throttle, S brake and reverse, A/D steer (only while rolling).
## - Fuel burns as you drive (a 50 L tank, 25 L per 100 km); G with a fuel can
##   tops it up 10 L. A dead battery or an engine fault: it won't start. A flat
##   tyre: slow, pulls to one side. Hitting walls hard costs it; it hits the dead
##   (fast: dead, slower: knocked down).
## - E at its side: the glovebox and seats; at the back: the trunk (crowbar).
## - X next to it (main.js repairCar): a mechanic looks it over first (every fault and
##   what fixing it takes), then X again does the jobs one by one: a spare wheel and a
##   jack for a flat, a car battery, a repair kit for an engine fault, screws and a
##   screwdriver (or the kit) for the body. Needs Mechanics (a Mechanic, or the manual);
##   a bike's flat only needs a patch kit, and anyone can use a repair kit on the body.

const WT = preload("res://scripts/world_tiles.gd")
const TANK := 50.0
const PER_METRE := 0.25 / 1000.0
const CAN := 10.0
const ENGINE_FAULTS := ["", "snapped fan belt", "split radiator hose", "burnt-out starter motor", "fouled spark plugs"]
const NEAR := 140.0
const FAR := 170.0

## Real cars (Sketchfab, CC BY 4.0, by Rashad Ibrahimli: see CREDITS.md), made game-sized
## by tools/assets/prep_cars.mjs: nose to +X, wheels on the ground, real size in metres.
## They take the place of the browser game's plain pickups, sports cars and trucks. A broken
## one (engine fault or dead battery) gets a wreck with its bonnet up or doors hanging open;
## one that runs gets a whole one. "" keeps the old look. Picked from the car's id, so every
## player sees the same car. LOOKS: [name, length, width, height] (the body, not open doors).
const REAL_DIR := "res://assets/vehicles/real/"
const LOOKS := {
	"sedan_a": ["rusty saloon car", 4.6, 1.72, 1.69],
	"sedan_b": ["old saloon car", 4.7, 1.74, 1.67],
	"suv_wreck": ["crashed SUV", 4.5, 1.98, 1.88],
	"pickup_wreck": ["crashed pickup truck", 5.2, 2.29, 1.85],
	"pickup_rusty": ["rusty pickup truck", 5.2, 2.19, 2.09],
	"hatch_wreck": ["old hatchback", 4.0, 1.65, 1.4],
	"van_old": ["old delivery van", 4.9, 2.6, 2.67],
}
const PICK := {
	"sports": {"broken": ["sedan_a", "sedan_b", "suv_wreck"], "runs": ["hatch_wreck", "hatch_wreck", ""]},
	"pickup": {"broken": ["pickup_wreck", "suv_wreck", "sedan_a"], "runs": ["pickup_rusty", "pickup_rusty", ""]},
	"truck": {"broken": ["van_old"], "runs": ["van_old", "van_old", ""]},
}

var world  # world_tiles.gd
var player
var list: Array = []   # car states (cars.json records + speed, hp, node, body, spots)
var t := 0.0
var drive = null       # the one you drive
var noise_t := 0.0


func _ready() -> void:
	var path := WT.DIR + "cars.json"
	if not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Array:
		return
	for r in data:
		var c: Dictionary = r
		c.speed = 0.0
		c.hp = 100.0
		c.node = null
		c.body = null
		_pick_look(c)
		c.box = {"pos": Vector3.ZERO, "kind": "car", "label": "Glovebox and seats of the " + str(c.name), "items": null, "pile": null}
		c.trunk = {"pos": Vector3.ZERO, "kind": "trunk", "label": "Trunk of the " + str(c.name), "items": null, "pile": null}
		list.append(c)
	print("Cars, boats and bikes: ", list.size())
	if "--drive" in OS.get_cmdline_user_args():
		get_tree().create_timer(12.0).timeout.connect(_test)


## A real model for this car (PICK), with its name and size.
func _pick_look(c: Dictionary) -> void:
	if not PICK.has(str(c.kind)):
		return
	var broken := int(c.eng) > 0 or int(c.dead) > 0
	var opts: Array = PICK[str(c.kind)]["broken" if broken else "runs"]
	var look: String = opts[absi(str(c.id).hash()) % opts.size()]
	if look == "" or not FileAccess.file_exists(REAL_DIR + look + ".glb"):
		return
	var l: Array = LOOKS[look]
	c.look = look
	c.name = l[0]
	c.L = l[1]
	c.W = l[2]
	c.H = l[3]


func fwd(c: Dictionary) -> Vector2:
	var f := float(c.front)
	return Vector2(cos(float(c.rot)) * f, -sin(float(c.rot)) * f)


func _here() -> Vector3:
	return world.to_local(player.global_position)


var act := {}  # a repair under way: {t, text, at, done}


func _start(text: String, sec: float, done: Callable) -> void:
	act = {"t": sec, "text": text, "at": player.global_position, "done": done}
	_say(text)


func _tick_act(dt: float) -> void:
	if act.is_empty():
		return
	if player.global_position.distance_to(act.at) > 0.6 or not player.alive:
		act = {}
		_say("Stopped")
		return
	act.t -= dt
	if act.t <= 0.0:
		var f: Callable = act.done
		act = {}
		f.call()


func _have(id: String) -> String:
	return ("[x] " if player.inv.count(id) > 0 else "[ ] ") + preload("res://scripts/items.gd").item_name(id)


func _knows() -> bool:
	if player.skills.level("mechanics") >= 1:
		return true
	if player.inv.count("manual_mech") > 0:
		_say("You don't know how yet. Read your car manual first (backpack, Read)")
	else:
		_say("You don't know how. A Mechanic can, or read a car manual (auto shops, garages)")
	return false


func examine(c: Dictionary) -> void:
	var jobs: Array = []
	if c.flat:
		jobs.append("flat tyre: " + (_have("patchkit") if c.two else _have("sparewheel") + ", " + _have("jack")))
	if int(c.dead) > 0:
		jobs.append("battery dead: " + _have("carbattery"))
	if int(c.eng) > 0:
		jobs.append(ENGINE_FAULTS[int(c.eng)] + ": " + _have("repairkit"))
	if float(c.hp) < 100.0:
		jobs.append("body %d%%: %s" % [roundi(float(c.hp)), _have("repairkit") if player.inv.count("repairkit") > 0 else _have("screwdriver") + ", " + _have("screws")])
	var fix := jobs.size()
	jobs.append("tank empty: " + _have("fuel") + " (G)" if float(c.fuel) <= 0.0 else fuel_text(c))
	_say("%s: %s\n%s" % [c.name, "It can be fixed: %d job%s. X to start" % [fix, "s" if fix > 1 else ""] if fix > 0 else "It runs. Nothing to fix", "\n".join(jobs)])
	player.weapons.msg_t = 8.0
	player.skills.gain("mechanics", 1)


func repair() -> void:
	var nc = nearest()
	if nc != null:
		nc.touched = true
	var c = nearest()
	if c == null:
		_say("Stand next to a car to repair it")
		return
	var lv: int = player.skills.level("mechanics")
	var fast := 1.0 - 0.1 * lv
	if not c.get("looked", false) and lv >= 1 and (c.flat or int(c.dead) > 0 or int(c.eng) > 0 or float(c.hp) < 100.0):
		c.looked = true
		examine(c)
		return
	if c.flat and c.two:  # a bike: patch the inner tube and pump it up
		if player.inv.count("patchkit") <= 0:
			_say("Flat tyre on the %s. You need a tyre patch kit (garages, sheds, auto shops)" % c.name)
			return
		_start("Patching the tyre on the " + str(c.name), 6.0 * fast, func():
			if player.inv.count("patchkit") > 0 and c.flat:
				player.inv.remove("patchkit", 1)
				c.flat = 0
				player.skills.gain("mechanics", 2)
				_say("Patched and pumped up. The %s rolls properly again" % c.name))
		return
	if int(c.eng) > 0 and not c.flat and int(c.dead) == 0:
		if not _knows():
			return
		if player.inv.count("repairkit") <= 0:
			_say("%s: %s. You need a car repair kit (auto shops, garages)" % [c.name, ENGINE_FAULTS[int(c.eng)]])
			return
		_start("Fixing the " + ENGINE_FAULTS[int(c.eng)], 12.0 * fast, func():
			if player.inv.count("repairkit") > 0 and int(c.eng) > 0:
				player.inv.remove("repairkit", 1)
				c.eng = 0
				c.hp = 100.0
				player.skills.gain("mechanics", 6)
				_say("Fixed. The %s will run%s" % [c.name, "" if float(c.fuel) > 0.0 else " once it has fuel"]))
		return
	if (c.flat or int(c.dead) > 0 or (player.inv.count("repairkit") <= 0 and not c.flat)) and not _knows():
		return
	if c.flat:
		var miss: Array = []
		for id in ["sparewheel", "jack"]:
			if player.inv.count(id) <= 0:
				miss.append(preload("res://scripts/items.gd").item_name(id))
		if not miss.is_empty():
			_say("Flat tyre. To change it you need: %s (trunks, auto shops, wrecks)" % ", ".join(miss))
			return
		_start("Changing the wheel on the " + str(c.name), 10.0 * fast, func():
			if player.inv.count("sparewheel") > 0 and c.flat:
				player.inv.remove("sparewheel", 1)
				c.flat = 0
				player.skills.gain("mechanics", 3)
				player.skills.gain("strength", 1)
				_say("New wheel on. The %s drives properly again" % c.name))
		return
	if int(c.dead) > 0:
		if player.inv.count("carbattery") <= 0:
			_say("Dead battery: the engine won't start. You need a car battery (auto shops, wrecks)")
			return
		_start("Fitting a battery in the " + str(c.name), 6.0 * fast, func():
			if player.inv.count("carbattery") > 0 and int(c.dead) > 0:
				player.inv.remove("carbattery", 1)
				c.dead = 0
				player.skills.gain("mechanics", 3)
				_say("The %s starts again" % c.name))
		return
	if float(c.hp) >= 100.0:
		_say("The %s needs no repair" % c.name)
		return
	if player.inv.count("repairkit") > 0:
		_start("Repairing the %s with the kit" % c.name, 8.0, func():
			if player.inv.count("repairkit") > 0:
				player.inv.remove("repairkit", 1)
				c.hp = 100.0
				player.skills.gain("carpentry", 5)
				_say("%s: body 100%%" % c.name))
		return
	var miss2: Array = []
	for id in ["screwdriver", "screws"]:
		if player.inv.count(id) <= 0:
			miss2.append(preload("res://scripts/items.gd").item_name(id))
	if not miss2.is_empty():
		_say("To patch up the body you need: " + ", ".join(miss2))
		return
	_start("Patching up the " + str(c.name), 6.0 * fast, func():
		if player.inv.count("screws") > 0:
			player.inv.remove("screws", 1)
			c.hp = minf(100.0, float(c.hp) + 25.0 + 5.0 * lv)
			player.skills.gain("mechanics", 2)
			_say("%s: body %d%%" % [c.name, roundi(float(c.hp))]))


func _process(dt: float) -> void:
	_tick_act(dt)
	if list.is_empty() or player == null:
		return
	t -= dt
	if t <= 0.0:
		t = 0.5
		var p := _here()
		for c in list:
			var d := Vector2(float(c.x) - p.x, float(c.z) - p.z).length()
			if d < NEAR and c.node == null:
				_show(c)
			elif d > FAR and c.node != null and c != drive:
				_hide(c)


func _show(c: Dictionary) -> void:
	var n := Node3D.new()
	var shape: Node3D = null
	if c.has("look"):
		var mesh := WT.real_mesh_at(REAL_DIR, str(c.look))
		if mesh != null and mesh.get_surface_count() > 0:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			if float(c.front) < 0.0:
				mi.rotation.y = PI  # the model's nose is +X; this car faces -X
			shape = mi
	if shape == null:
		shape = world._load("car_" + str(c.id))
	if shape:
		n.add_child(shape)
	add_child(n)
	c.node = n
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(float(c.L), float(c.H) if not c.two else 1.1, float(c.W))
	cs.shape = bs
	cs.position.y = bs.size.y * 0.5
	body.add_child(cs)
	n.add_child(body)
	body.set_meta("roof", bs.size.y)  # Space in front of it climbs onto the roof (player.gd)
	c.body = body
	_place(c)
	_spots(c, true)


func _hide(c: Dictionary) -> void:
	_spots(c, false)
	c.node.queue_free()
	c.node = null
	c.body = null


## The glovebox and the trunk as places to search (loot.gd), where the car stands.
func _spots(c: Dictionary, on: bool) -> void:
	var lt := get_tree().get_first_node_in_group("loot")
	if lt == null or c.boat:
		return
	for s in [c.box, c.trunk]:
		lt.spots.erase(s)
	if not on or c == drive:
		return
	var f := fwd(c)
	var left := Vector2(f.y, -f.x)
	var side := Vector2(float(c.x), float(c.z)) + left * (float(c.W) * 0.5 + 0.3)
	c.box.pos = world.to_global(Vector3(side.x, 0.0, side.y))
	lt.spots.append(c.box)
	if not c.two:
		var back := Vector2(float(c.x), float(c.z)) - f * (float(c.L) * 0.5 + 0.3)
		c.trunk.pos = world.to_global(Vector3(back.x, 0.0, back.y))
		lt.spots.append(c.trunk)


func _place(c: Dictionary) -> void:
	if c.node == null:
		return
	c.node.position = Vector3(float(c.x), 0.0, float(c.z))
	c.node.rotation.y = float(c.rot)
	if c.body:
		(c.body.get_child(0) as CollisionShape3D).disabled = c == drive


## Distance from you to its body outline (cars.js reach).
func reach(c: Dictionary, x: float, z: float) -> float:
	var f := fwd(c)
	var dx := x - float(c.x)
	var dz := z - float(c.z)
	var a := dx * f.x + dz * f.y
	var s := dx * f.y - dz * f.x
	return Vector2(maxf(0.0, absf(a) - float(c.L) * 0.5), maxf(0.0, absf(s) - float(c.W) * 0.5)).length()


func nearest(maxd := 1.2):
	var p := _here()
	var best = null
	var bd := maxd
	for c in list:
		if c.node == null:
			continue
		var d := reach(c, p.x, p.z)
		if d < bd:
			bd = d
			best = c
	return best


func wrecked(c: Dictionary) -> bool:
	return float(c.hp) <= 0.0


func fuel_text(c: Dictionary) -> String:
	if c.pedal:
		return "pedal with W"
	if float(c.fuel) <= 0.0:
		return "no fuel"
	var km := float(c.fuel) / (PER_METRE * 1000.0)
	return "fuel %d%% (about %s km)" % [roundi(float(c.fuel) / TANK * 100.0), str(snappedf(km, 0.1)) if km < 10.0 else str(roundi(km))]


func hint() -> String:
	if drive != null:
		return ""
	var c = nearest()
	if c == null:
		return ""
	if not act.is_empty():
		return "%s... %d s" % [act.text, ceili(act.t)]
	return "F   " + ("Get on the " if c.two else "Get in the ") + str(c.name) + ("   X   look it over / repair" if (c.flat or int(c.dead) > 0 or int(c.eng) > 0 or float(c.hp) < 100.0) else "")


func hud_line() -> String:
	if drive == null:
		return ""
	var c: Dictionary = drive
	var s := "%s   %d km/h   %s   body %d%%" % [str(c.name).capitalize(), roundi(absf(float(c.speed)) * 3.6), fuel_text(c), roundi(float(c.hp))]
	if c.flat:
		s += "   flat tyre"
	return s + "   (F out)"


func _say(text: String) -> void:
	if player.weapons:
		player.weapons._say(text)


func _input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	if get_viewport().gui_get_focus_owner() is LineEdit or not player.alive:
		return
	var k := (e as InputEventKey).keycode
	if k == KEY_F:
		if drive != null:
			get_out()
			get_viewport().set_input_as_handled()
		else:
			var c = nearest()
			if c != null:
				get_in(c)
				get_viewport().set_input_as_handled()
	elif k == KEY_X and drive == null and act.is_empty() and player.in_car == null:
		if nearest() != null:
			get_viewport().set_input_as_handled()
			repair()
	elif k == KEY_G and drive == null:
		var c = nearest()
		if c != null and not c.pedal:
			get_viewport().set_input_as_handled()
			if player.inv.count("fuel") <= 0:
				_say("You need a fuel can")
			elif float(c.fuel) >= TANK - 0.5:
				_say("The tank is full")
			else:
				player.inv.remove("fuel", 1)
				c.fuel = minf(TANK, float(c.fuel) + CAN)
				c.touched = true
				_say("%s: %s" % [c.name, fuel_text(c)])


## Get in (main.js getIn).
func get_in(c: Dictionary) -> void:
	drive = c
	player.in_car = c
	player.model.visible = false
	player.velocity = Vector3.ZERO
	player.hvel = Vector3.ZERO
	_spots(c, false)
	_place(c)
	_seat()
	if wrecked(c):
		_say("The %s is wrecked: it won't drive. F to get out" % c.name)
	elif int(c.eng) > 0 and int(c.dead) == 0:
		_say("%s: the engine turns but won't start. Something's wrong under the bonnet" % c.name)
	elif int(c.dead) > 0 and not c.pedal:
		_say("%s: dead battery, it won't start" % c.name)
	else:
		_say("%s: %s" % [c.name, fuel_text(c)] if not c.pedal else "On the %s: W pedal, S brake, A/D steer, F get off" % c.name)


## Get out (main.js getOut): slowed down, and room beside it.
func get_out() -> void:
	var c: Dictionary = drive
	if absf(float(c.speed)) > 1.5:
		_say("Slow down first")
		return
	var spot = _exit_spot(c)
	if spot == null:
		_say("No room to get out")
		return
	c.speed = 0.0
	drive = null
	player.in_car = null
	player.model.visible = true
	player.global_position = world.to_global(Vector3(spot.x, 0.05, spot.y))
	_place(c)
	_spots(c, true)


func _free_at(x: float, z: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.3
	q.shape = sp
	q.collision_mask = 1
	q.transform = Transform3D(Basis.IDENTITY, world.to_global(Vector3(x, 1.0, z)))
	q.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _exit_spot(c: Dictionary):
	var f := fwd(c)
	var left := Vector2(f.y, -f.x)
	var side := float(c.W) * 0.5 + 0.5
	var back := float(c.L) * 0.5 + 0.6
	var at := Vector2(float(c.x), float(c.z))
	for d in [left * side, -left * side, -f * back, f * back]:
		var p: Vector2 = at + d
		if _free_at(p.x, p.y):
			return p
	var r := maxf(side, 1.2)
	while r <= 6.0:
		for k in range(16):
			var a := k / 16.0 * TAU
			var p := at + Vector2(sin(a), cos(a)) * r
			if _free_at(p.x, p.y):
				return p
		r += 0.5
	return null


## You sit where the car is (the camera follows you).
func _seat() -> void:
	var c: Dictionary = drive
	player.global_position = world.to_global(Vector3(float(c.x), 0.4, float(c.z)))
	player.velocity = Vector3.ZERO


func _blocked(c: Dictionary, x: float, z: float, rot: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(float(c.L) * 0.95, 0.9, float(c.W) * 0.9)
	q.shape = bs
	q.collision_mask = 1
	q.transform = Transform3D(Basis(Vector3.UP, rot), world.to_global(Vector3(x, 0.95, z)))
	q.exclude = [player.get_rid(), c.body.get_rid()] if c.body else [player.get_rid()]
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Drive (cars.js drive): throttle +1 / -1, steer +1 left / -1 right.
func _physics_process(dt: float) -> void:
	if drive == null:
		return
	var c: Dictionary = drive
	c.touched = true
	var throttle := 0.0
	var steer := 0.0
	if player.alive and get_viewport().gui_get_focus_owner() == null:
		throttle = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
		steer = Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
	var can_go: bool = not wrecked(c) and (c.pedal or float(c.fuel) > 0.0) and int(c.dead) == 0 and int(c.eng) == 0
	var top: float = (float(c.max) * 0.35 if c.flat else float(c.max)) * (0.45 + float(c.hp) / 55.0 if float(c.hp) < 30.0 else 1.0)
	var sp := float(c.speed)
	if throttle > 0.0 and can_go:
		sp = minf(top, sp + float(c.accel) * (0.5 if c.flat else 1.0) * dt)
	elif throttle < 0.0:
		if sp > 0.5:
			sp = maxf(0.0, sp - 14.0 * dt)
		elif can_go:
			sp = maxf(-5.0, sp - 4.0 * dt)
	else:
		var fr := 3.0 * dt
		sp = 0.0 if absf(sp) < fr else sp - signf(sp) * fr
	if throttle != 0.0 and can_go and not c.pedal:
		c.fuel = maxf(0.0, float(c.fuel) - absf(sp) * dt * PER_METRE)
	var roll := minf(1.0, absf(sp) / 4.0) * signf(sp)
	var rot := float(c.rot) + steer * float(c.grip) * roll * dt
	if c.flat:
		rot += 0.12 * roll * dt  # pulls toward the flat side
	var f := Vector2(cos(rot) * float(c.front), -sin(rot) * float(c.front))
	var nx := float(c.x) + f.x * sp * dt
	var nz := float(c.z) + f.y * sp * dt
	# Walls, trees, other cars: slide along them; hard into them costs the car.
	if _blocked(c, nx, nz, rot):
		var hit := true
		if not _blocked(c, nx, float(c.z), rot):
			nz = float(c.z)
			hit = false
			sp *= 0.97
		elif not _blocked(c, float(c.x), nz, rot):
			nx = float(c.x)
			hit = false
			sp *= 0.97
		if hit:
			nx = float(c.x)
			nz = float(c.z)
			if _blocked(c, nx, nz, rot):
				rot = float(c.rot)  # the turn itself was into the wall
			if absf(sp) > 6.0:
				c.hp = maxf(0.0, float(c.hp) - (absf(sp) - 6.0) * 2.5)
				_say("Crash! The %s is at %d%%" % [c.name, roundi(float(c.hp))])
			sp *= -0.2
	c.x = nx
	c.z = nz
	c.rot = rot
	c.speed = sp
	_hit_dead(c)
	_place(c)
	_seat()
	# Engine noise draws them (as loud as a shot, close by).
	noise_t -= dt
	if absf(sp) > 1.0 and not c.pedal and player.weapons and noise_t <= 0.0:
		noise_t = 0.5
		player.weapons.noise_t = Time.get_ticks_msec() / 1000.0
		player.weapons.noise_pos = player.global_position
		player.weapons.noise_r = 10.0 + absf(sp)


## Run into the dead (cars.js hitZombies): fast: dead; slower: knocked flat.
func _hit_dead(c: Dictionary) -> void:
	var f := fwd(c)
	var an := get_tree().get_first_node_in_group("animals")
	if an:
		var gp: Vector3 = world.to_global(Vector3(float(c.x), 0.0, float(c.z)))
		an.run_over(gp, Vector3(f.x, 0.0, f.y), float(c.L), float(c.W), float(c.speed))
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm == null:
		return
	var sp := absf(float(c.speed))
	var pad := 0.3
	for z in zm.list:
		if not z.alive or z.lv != 0:
			continue
		var o: Vector3 = world.to_local(z.global_position)
		var dx := o.x - float(c.x)
		var dz := o.z - float(c.z)
		if absf(dx) > 8.0 or absf(dz) > 8.0:
			continue
		var a := dx * f.x + dz * f.y
		var s := dx * f.y - dz * f.x
		if absf(a) > float(c.L) * 0.5 + pad or absf(s) > float(c.W) * 0.5 + pad:
			continue
		if sp < 2.5 or z.hit_t > 0.5:
			continue
		var dir := Vector2(f.x, f.y) * signf(float(c.speed))
		if sp > 8.0 or z.hp <= 1.0:
			zm.wound(z, 99.0, dir, sp * 0.7, "")
			c.hp = maxf(0.0, float(c.hp) - 0.8)
			c.speed = float(c.speed) * 0.9
		else:
			zm.wound(z, 1.0, dir, sp * 0.7, "")
			z.hit_t = 3.0
			c.hp = maxf(0.0, float(c.hp) - 0.25)
			c.speed = float(c.speed) * 0.94


## Test hook (--drive): into the nearest car that runs, 4 s of throttle, report.
func _test() -> void:
	var p := _here()
	var best = null
	var bd := INF
	for c in list:
		if c.two or c.boat or int(c.dead) > 0 or int(c.eng) > 0 or float(c.fuel) <= 0.0:
			continue
		var d := Vector2(float(c.x) - p.x, float(c.z) - p.z).length()
		if d < bd:
			bd = d
			best = c
	if best == null:
		print("DRIVE none")
		return
	if best.node == null:
		_show(best)
	var at := Vector2(float(best.x), float(best.z))
	print("DRIVE ", best.name, " at ", at, " ", bd, " m, fuel ", best.fuel)
	get_in(best)
	player.yaw = atan2(-fwd(best).x, -fwd(best).y)
	Input.action_press("move_forward")
	await get_tree().create_timer(4.0).timeout
	Input.action_release("move_forward")
	print("DRIVE after 4 s: speed ", snappedf(float(best.speed) * 3.6, 0.1), " km/h, moved ", snappedf(Vector2(float(best.x), float(best.z)).distance_to(at), 0.1), " m, fuel ", snappedf(float(best.fuel), 0.001), ", body ", best.hp)
	var sv := save_state()
	var x0: float = best.x
	best.x = 0.0
	load_state(JSON.parse_string(JSON.stringify(sv)))
	print("DRIVE saved cars ", sv.size(), "  back where it was: ", is_equal_approx(snappedf(float(best.x), 0.01), snappedf(x0, 0.01)))
	# Repairs: a flat and a dead battery, as a mechanic with the parts.
	await get_tree().create_timer(2.0).timeout
	get_out()
	await get_tree().create_timer(1.0).timeout
	best.flat = 1
	best.dead = 1
	best.looked = false
	player.skills.lv["mechanics"] = 1
	player.inv.give("sparewheel")
	player.inv.give("jack")
	player.inv.give("carbattery")
	var where: Vector3 = player.global_position
	repair()
	print("REPAIR look: ", player.weapons.msg.split("\n")[0])
	for i in range(2):
		repair()
		print("REPAIR job: ", act.get("text", "none"))
		act.t = 0.0
		act.at = player.global_position
		await get_tree().process_frame
		await get_tree().process_frame
	print("REPAIR flat ", best.flat, " dead ", best.dead, "  spare left ", player.inv.count("sparewheel"), "  mechanics xp ", player.skills.xp["mechanics"], "  near ", nearest() != null, " ", where.distance_to(player.global_position))


# ---------- saved with your survivor ----------
# The cars you moved, fuelled, mended or searched keep that (by their id); the rest
# stay as the map has them.

func save_state() -> Dictionary:
	var out := {}
	for c in list:
		if not c.get("touched", false) and c.box.items == null and c.trunk.items == null:
			continue
		out[str(c.id)] = {"x": snappedf(float(c.x), 0.01), "z": snappedf(float(c.z), 0.01), "rot": snappedf(float(c.rot), 0.001),
			"fuel": float(c.fuel), "hp": float(c.hp), "flat": int(c.flat), "dead": int(c.dead), "eng": int(c.eng),
			"box": c.box.items, "trunk": c.trunk.items}
	return out


func load_state(d: Dictionary) -> void:
	for c in list:
		if not d.has(str(c.id)):
			continue
		var s: Dictionary = d[str(c.id)]
		for k in ["x", "z", "rot", "fuel", "hp"]:
			c[k] = float(s.get(k, c[k]))
		for k in ["flat", "dead", "eng"]:
			c[k] = int(s.get(k, c[k]))
		c.box.items = s.get("box")
		c.trunk.items = s.get("trunk")
		c.touched = true
		if c.node != null:
			_place(c)
