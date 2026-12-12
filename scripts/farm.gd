extends Node3D
## Farming (the browser game's farm.js and main.js plots): dig a plot with a
## shovel (or set down a bag of soil as a raised bed), plant seeds, water it, and
## the crop grows over a few days, only while watered (a watering lasts a day,
## dry for a day and a half and it dies). December to February nothing grows and
## the ground is frozen. Ready-dug plots by the farm fields, on the stadium
## grounds and behind some houses (export_out/plots.json).
## E at a plot: plant / water / harvest / clear. P: bag the soil (a shovel for a
## dug plot). Use the shovel or a bag of soil in the backpack: a new plot.

const WT = preload("res://scripts/world_tiles.gd")
const I = preload("res://scripts/items.gd")
const CROPS := {
	"potato": {"seed": "seed_potato", "food": "potato", "days": 4.0, "n": [3, 5]},
	"carrot": {"seed": "seed_carrot", "food": "carrot", "days": 3.0, "n": [3, 5]},
	"tomato": {"seed": "seed_tomato", "food": "tomato", "days": 3.5, "n": [3, 6]},
	"berry": {"seed": "seed_berry", "food": "berries", "days": 5.0, "n": [4, 7]},
	"apple": {"seed": "seed_apple", "food": "apple", "days": 8.0, "n": [6, 10], "tree": "#c8302a"},
	"pear": {"seed": "seed_pear", "food": "pear", "days": 8.0, "n": [6, 10], "tree": "#c2c052"},
	"plum": {"seed": "seed_plum", "food": "plum", "days": 7.0, "n": [7, 12], "tree": "#5a2a6a"},
	"cherry": {"seed": "seed_cherry", "food": "cherry", "days": 7.0, "n": [8, 14], "tree": "#8a1020"},
}
const CROP_IDS := ["potato", "carrot", "tomato", "berry", "apple", "pear", "plum", "cherry"]
const DRY_DIES := 1.5
const SIZE := 1.3
const SPOTS := [[-0.33, -0.4], [0.33, -0.4], [-0.33, 0.0], [0.33, 0.0], [-0.33, 0.4], [0.33, 0.4]]
const WATERS := ["lakewater", "boiled", "water"]
const SHOW := 70.0

var player
var clock
var plots: Array = []  # {pos, raised, crop, grown, wet, at, dead, node, look}
var t := 0.0
var mats := {}


func setup(p) -> void:
	player = p
	clock = p.surv.clock
	var path := WT.DIR + "plots.json"
	if FileAccess.file_exists(path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Array:
			for v in data:
				if WT.in_city(float(v[0]), float(v[1]), 2.0):
					continue
				_make(WT.to_godot(float(v[0]), float(v[1])), int(v[2]) == 1)
	print("Plots ready to farm: ", plots.size())
	if "--farm" in OS.get_cmdline_user_args():
		get_tree().create_timer(6.0).timeout.connect(_test)


func _make(at: Vector3, raised: bool) -> Dictionary:
	var p := {"pos": at, "raised": raised, "crop": "", "grown": 0.0, "wet": 0.0, "at": 0.0, "dead": false, "node": null, "look": ""}
	plots.append(p)
	return p


func _m(c: String) -> StandardMaterial3D:
	if not mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(c)
		m.roughness = 1.0
		mats[c] = m
	return mats[c]


## Days banked so far (0..1 of the way), from the clock (farm.js progress).
func _cycle() -> float:
	return clock.CYCLE


static func frozen(m: int) -> bool:
	return m >= 9


func _month(at: float) -> int:
	return int(floor(maxf(0.0, at) / _cycle() / clock.MONTH_DAYS)) % 12


func grow_time(a: float, b: float) -> float:
	var M: float = _cycle() * clock.MONTH_DAYS
	var s := 0.0
	var x := maxf(0.0, a)
	while x < b:
		var end := minf(b, (floor(x / M) + 1.0) * M)
		if not frozen(int(floor(x / M)) % 12):
			s += end - x
		x = end
	return s


func progress(p: Dictionary) -> float:
	if p.crop == "":
		return 0.0
	var g: float = p.grown + grow_time(p.at, minf(clock.t, p.wet))
	return minf(1.0, g / (CROPS[p.crop].days * _cycle()))


func is_dead(p: Dictionary) -> bool:
	return p.crop != "" and (p.dead or (progress(p) < 1.0 and (clock.t > p.wet + DRY_DIES * _cycle() or frozen(_month(clock.t)))))


func _water(p: Dictionary) -> void:
	p.grown = progress(p) * (CROPS[p.crop].days * _cycle() if p.crop != "" else 0.0)
	p.at = clock.t
	p.wet = minf(clock.t + 1.5 * _cycle(), maxf(clock.t, p.wet) + _cycle())


func _process(dt: float) -> void:
	if player == null:
		return
	t -= dt
	if t > 0.0:
		return
	t = 0.5
	var at: Vector3 = player.global_position
	for p in plots:
		var near: bool = absf(p.pos.x - at.x) < SHOW and absf(p.pos.z - at.z) < SHOW
		if near and p.node == null:
			_build(p)
		elif not near and p.node != null and (absf(p.pos.x - at.x) > SHOW + 20.0 or absf(p.pos.z - at.z) > SHOW + 20.0):
			p.node.queue_free()
			p.node = null
			p.look = ""
		if p.node != null:
			_draw(p)


func _box(parent: Node3D, c: String, at: Vector3, size: Vector3, round := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if round:
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		sm.radial_segments = 8
		sm.rings = 5
		mi.mesh = sm
	else:
		var bm := BoxMesh.new()
		mi.mesh = bm
	mi.scale = size
	mi.position = at
	mi.material_override = _m(c)
	parent.add_child(mi)
	return mi


func _build(p: Dictionary) -> void:
	var g := Node3D.new()
	g.position = p.pos
	add_child(g)
	p.node = g
	var top := 0.24 if p.raised else 0.06
	p.top = top
	p.soil = _box(g, "#7a6248", Vector3(0, top / 2.0, 0), Vector3(SIZE, top, SIZE))
	if p.raised:
		for e in [[0, -SIZE / 2, SIZE + 0.1, 0.05], [0, SIZE / 2, SIZE + 0.1, 0.05], [-SIZE / 2, 0, 0.05, SIZE], [SIZE / 2, 0, 0.05, SIZE]]:
			_box(g, "#7a5a3a", Vector3(e[0], 0.14, e[1]), Vector3(e[2], 0.28, e[3]))
	else:
		for z in [-0.4, 0.0, 0.4]:
			_box(g, "#3a2a1c", Vector3(0, top + 0.01, z), Vector3(SIZE - 0.1, 0.03, 0.12))
	p.plants = null
	p.look = ""


## The plants as they stand now (farm.js drawPlot).
func _draw(p: Dictionary) -> void:
	var wet: bool = clock.t < p.wet
	var dead := is_dead(p)
	var k := progress(p)
	var ripe := k >= 1.0
	var stage := 0 if p.crop == "" else (-1 if dead else (9 if ripe else int(floor(k * 8.0))))
	var look := "%s|%d|%d" % [p.crop, stage, 1 if wet else 0]
	if look == p.look:
		return
	p.look = look
	(p.soil as MeshInstance3D).material_override = _m("#3a2a1c" if wet else "#7a6248")
	if p.plants:
		p.plants.queue_free()
		p.plants = null
	if p.crop == "":
		return
	var pl := Node3D.new()
	p.node.add_child(pl)
	p.plants = pl
	var s := 0.6 if dead else 0.2 + 0.8 * minf(1.0, k)
	var y: float = p.top
	var c: Dictionary = CROPS[p.crop]
	if c.has("tree"):
		if dead:
			_box(pl, "#6a5236", Vector3(0, y + 0.3, 0), Vector3(0.05, 0.6, 0.05))
		else:
			_box(pl, "#8a6a44", Vector3(0, y + 0.6 * s, 0), Vector3(0.06, 1.2 * s, 0.06))
			_box(pl, "#4a8a32", Vector3(0, y + 1.3 * s, 0), Vector3(0.9, 0.75, 0.9) * s, true)
			_box(pl, "#7a8a32", Vector3(0.15 * s, y + 1.5 * s, -0.1 * s), Vector3(0.55, 0.45, 0.55) * s, true)
			if ripe:
				for i in range(8):
					var a := i * 0.785
					_box(pl, c.tree, Vector3(cos(a) * 0.42, y + 1.2 + (i % 3) * 0.15, sin(a) * 0.42), Vector3.ONE * 0.1, true)
		return
	for sp in SPOTS:
		var dx: float = sp[0]
		var dz: float = sp[1]
		if dead:
			_box(pl, "#6a5236", Vector3(dx, y + 0.06, dz), Vector3(0.18, 0.12, 0.18))
			continue
		match p.crop:
			"potato":
				var m := "#7a8a32" if ripe else "#4a8a32"
				_box(pl, m, Vector3(dx, y + 0.14 * s, dz), Vector3(0.36, 0.3, 0.36) * s, true)
				_box(pl, m, Vector3(dx + 0.08 * s, y + 0.24 * s, dz - 0.06), Vector3(0.22, 0.2, 0.22) * s, true)
			"carrot":
				for i in range(4):
					_box(pl, "#4a8a32", Vector3(dx + sin(i * 1.6) * 0.04, y + 0.17 * s, dz + cos(i * 1.6) * 0.05), Vector3(0.05, 0.38 * s, 0.05))
				if ripe:
					_box(pl, "#e07a20", Vector3(dx, y + 0.02, dz), Vector3(0.1, 0.08, 0.1), true)
			"berry":
				_box(pl, "#4a8a32", Vector3(dx, y + 0.18 * s, dz), Vector3(0.4, 0.34, 0.4) * s, true)
				if ripe:
					for i in range(4):
						_box(pl, "#3a2a6a", Vector3(dx + sin(i * 1.7) * 0.15, y + 0.2 + (i % 2) * 0.08, dz + cos(i * 1.7) * 0.15), Vector3.ONE * 0.05, true)
			_:
				_box(pl, "#8a6a44", Vector3(dx, y + 0.45, dz), Vector3(0.025, 0.9, 0.025))
				for i in range(3):
					_box(pl, "#4a8a32", Vector3(dx + (0.06 if i % 2 else -0.06), y + (0.15 + i * 0.2) * s, dz), Vector3(0.24, 0.2, 0.24) * s, true)
				if k > 0.6:
					for i in range(3):
						_box(pl, "#d83a24" if ripe else "#6a9a3a", Vector3(dx + sin(i * 2.1) * 0.1, y + (0.25 + i * 0.15) * s, dz + cos(i * 2.1) * 0.1), Vector3.ONE * 0.08, true)


func nearest(maxd := 1.4):
	var at: Vector3 = player.global_position
	var best = null
	var bd := maxd
	for p in plots:
		var d := Vector2(p.pos.x - at.x, p.pos.z - at.z).length()
		if d < bd:
			bd = d
			best = p
	return best


func _say(text: String) -> void:
	player.weapons._say(text)


func _name(id: String) -> String:
	return str(I.item(id).get("name", id))


func _has_seed() -> String:
	for c in CROP_IDS:
		if player.inv.count(CROPS[c].seed) > 0:
			return c
	return ""


## What a plot shows when you stand at it (main.js plotText).
func hint() -> String:
	var p = nearest()
	if p == null or player.in_car != null:
		return ""
	var name := "Raised bed" if p.raised else "Plot"
	if p.crop == "":
		return "E   %s, empty: plant%s   P   bag the soil" % [name, "" if _has_seed() != "" else " (needs seeds)"]
	var food := _name(CROPS[p.crop].food)
	if is_dead(p):
		return "%s: dried out and died   E   clear" % food
	var k := progress(p)
	if k >= 1.0:
		return "%s: ready!   E   harvest" % food
	return "%s %d%%   %s" % [food, roundi(k * 100.0), "watered" if clock.t < p.wet else "dry, not growing   E   water"]


func _input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo) or not player.alive or player.in_car != null:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var bp := get_tree().get_first_node_in_group("backpack")
	if bp and bp.visible:
		return
	var k := (e as InputEventKey).keycode
	var p = nearest()
	if p == null:
		return
	if e.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		tend(p)
	elif k == KEY_P:
		get_viewport().set_input_as_handled()
		bag(p)


## E at a plot (main.js tendPlot).
func tend(p: Dictionary) -> void:
	if p.crop != "" and is_dead(p):
		p.crop = ""
		p.dead = false
		p.grown = 0.0
		_say("Cleared. Plant again, and keep it watered")
		return
	if p.crop == "":
		if frozen(_month(clock.t)):
			_say("The ground is frozen. Plant again in March")
			return
		var id := _has_seed()
		if id == "":
			_say("No seeds. Look in sheds, garages, hardware stores")
			return
		if player.skills.level("farming") < 1:
			_say("You don't know how to farm yet. " + ("Read your farming handbook first (backpack, Read)" if player.inv.count("manual_farm") > 0 else "A Farmer can, or read a farming handbook (sheds, hardware stores, school lockers)"))
			return
		player.inv.remove(CROPS[id].seed, 1)
		player.skills.gain("farming", 2)
		p.crop = id
		p.grown = 0.0
		p.wet = 0.0
		p.at = clock.t
		p.dead = false
		var w := _water_item()
		if w != "":
			player.inv.remove(w, 1)
			_water(p)
		_say(("Planted and watered. Ready in about %s days if you keep it watered" % str(CROPS[id].days)) if w != "" else "Planted. It won't grow until you water it (a bucket at the lake, or a bottle)")
		return
	if progress(p) >= 1.0:
		var c: Dictionary = CROPS[p.crop]
		var n: int = int(c.n[0]) + randi() % (int(c.n[1]) - int(c.n[0]) + 1) + player.skills.level("farming") / 2  # a better farmer gets more
		player.skills.gain("farming", 3)
		var got := 0
		while got < n and player.inv.fits(c.food):
			player.inv.give(c.food)
			got += 1
		if got == 0:
			_say("Backpack full")
			return
		var seeds := randf() < 0.7
		if seeds:
			player.inv.give(c.seed)
		p.crop = ""
		p.grown = 0.0
		p.at = clock.t
		p.dead = false
		_say("+%d %s%s" % [got, _name(c.food), "   kept some seeds" if seeds else ""])
		return
	var w := _water_item()
	if w == "":
		_say("It needs water. Fill a bucket at the lake or river, or use a bottle")
		return
	if p.wet - clock.t > 0.5 * _cycle():
		_say("Already watered. Come back tomorrow")
		return
	player.inv.remove(w, 1)
	_water(p)
	_say("Watered with %s. Good for a day" % _name(w).to_lower())


func _water_item() -> String:
	for q in WATERS:
		if player.inv.count(q) > 0:
			return q
	return ""


## P at an empty plot (main.js bagSoil).
func bag(p: Dictionary) -> void:
	if p.crop != "" and not is_dead(p):
		_say("Something is growing here. Harvest it first")
		return
	if not p.raised and player.inv.count("shovel") <= 0:
		_say("You need a shovel")
		return
	if not player.inv.fits("soil"):
		_say("No room in your backpack (a bag of soil is 5 kg)")
		return
	if p.node:
		p.node.queue_free()
	plots.erase(p)
	player.inv.give("soil")
	_say("+1 Bag of soil")


## Where a new plot can go: in front of you, outside, nothing in the way.
func _spot(raised: bool):
	if player.in_car != null or player.global_position.y > 1.5:
		_say("Only outside, on the ground")
		return null
	var at: Vector3 = player.global_position + Vector3(-sin(player.model.rotation.y), 0.0, -cos(player.model.rotation.y)) * 1.1
	at.y = 0.0
	var q := PhysicsShapeQueryParameters3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.4, 1.2, 1.4)
	q.shape = bs
	q.collision_mask = 1
	q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 0.75, 0))
	q.exclude = [player.get_rid()]
	if not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
		_say("Something is in the way")
		return null
	for p in plots:
		if Vector2(p.pos.x - at.x, p.pos.z - at.z).length() < 1.45:
			_say("Too close to another plot")
			return null
	return at


## Use the shovel (dig a plot) or a bag of soil (a raised bed).
func dig() -> void:
	var at = _spot(false)
	if at == null:
		return
	_make(at, false)
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm:
		zm.alert(player.global_position, 5.0)
	_say("Plot dug. E here to plant seeds, P bags up the soil")


func place_soil() -> void:
	var at = _spot(true)
	if at == null:
		return
	player.inv.remove("soil", 1)
	_make(at, true)
	_say("Raised bed set down. E here to plant seeds")


func save_state() -> Array:
	var out: Array = []
	for p in plots:
		out.append([snappedf(p.pos.x, 0.01), snappedf(p.pos.z, 0.01), 1 if p.raised else 0, p.crop, roundi(p.grown), roundi(p.wet), roundi(p.at), 1 if p.dead else 0])
	return out


func load_state(list: Array) -> void:
	for v in list:
		var p = null
		for q in plots:
			if absf(q.pos.x - float(v[0])) < 0.05 and absf(q.pos.z - float(v[1])) < 0.05:
				p = q
				break
		if p == null:
			p = _make(Vector3(float(v[0]), 0.0, float(v[1])), int(v[2]) == 1)
		p.crop = str(v[3])
		p.grown = float(v[4])
		p.wet = float(v[5])
		p.at = float(v[6])
		p.dead = int(v[7]) == 1
		p.look = ""


## Test hook (--farm): dig, plant, water, let 5 days pass (watering each day), harvest.
func _test() -> void:
	player.inv.give("shovel")
	player.skills.lv["farming"] = 1
	player.inv.give("seed_potato")
	player.inv.give("water", 6)
	var n0 := plots.size()
	dig()
	print("FARM dug: ", plots.size() > n0)
	if plots.size() == n0:
		return
	var p: Dictionary = plots[plots.size() - 1]
	tend(p)
	print("FARM planted ", p.crop, " wet for ", snappedf((p.wet - clock.t) / _cycle(), 0.01), " days")
	for d in range(5):
		clock.t += _cycle()
		if progress(p) < 1.0:
			tend(p)
	print("FARM after 5 days: ", snappedf(progress(p) * 100.0, 0.1), "% dead ", is_dead(p))
	var before: int = player.inv.count("potato")
	tend(p)
	print("FARM harvested ", player.inv.count("potato") - before, " potatoes")
