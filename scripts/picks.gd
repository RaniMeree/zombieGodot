extends Node3D
## Fruit, berries and mushrooms out in the countryside (the browser game's
## stream.js PICKS and main.js pickWild): E next to an apple tree, a berry bush or
## a ring of mushrooms picks them (2 s); sometimes there's a seed to plant too.
## They grow back after a few days. From export_out/o_<i>_<j>.picks.json
## (tools/export/run_outer.mjs), drawn here round you, each one on its own so it
## can go once picked. What you picked and when is saved with the survivor.

const WT = preload("res://scripts/world_tiles.gd")
const PICKS := {
	"apple": {"name": "Apple tree", "item": "apple", "n": [3, 6], "seed": "seed_apple", "regrow": 4, "tree": true},
	"pear": {"name": "Pear tree", "item": "pear", "n": [3, 6], "seed": "seed_pear", "regrow": 4, "tree": true},
	"plum": {"name": "Plum tree", "item": "plum", "n": [4, 8], "seed": "seed_plum", "regrow": 4, "tree": true},
	"cherry": {"name": "Cherry tree", "item": "cherry", "n": [5, 9], "seed": "seed_cherry", "regrow": 4, "tree": true},
	"blueberry": {"name": "Blueberry bush", "item": "berries", "n": [3, 6], "seed": "seed_berry", "regrow": 3},
	"raspberry": {"name": "Raspberry bush", "item": "berries", "n": [3, 6], "seed": "seed_berry", "regrow": 3},
	"blackberry": {"name": "Blackberry bush", "item": "berries", "n": [3, 6], "seed": "seed_berry", "regrow": 3},
	"mushroom": {"name": "Mushrooms", "item": "mushroom", "n": [2, 4], "regrow": 2},
	"chanterelle": {"name": "Chanterelles", "item": "mushroom", "n": [3, 5], "regrow": 2},
	"toadstool": {"name": "Red toadstools", "item": "toadstool", "n": [1, 3], "regrow": 2},
}

var player
var world
var tiles := {}  # key -> [pick dictionaries]
var shown := {}  # key -> true while built
var picked := {}  # id -> game time it was picked
var act := {}
var t_scan := 0.0


func setup(p) -> void:
	player = p
	world = get_tree().get_first_node_in_group("world")
	if world == null:
		world = get_parent().get_node_or_null("World")
	if "--picks" in OS.get_cmdline_user_args():
		get_tree().create_timer(8.0).timeout.connect(_test)


func _clock():
	return player.surv.clock


func gone(pk: Dictionary) -> bool:
	if not picked.has(pk.id):
		return false
	var c = _clock()
	return c.t - float(picked[pk.id]) < float(PICKS[pk.kind].regrow) * c.CYCLE


func _load(key: String) -> Array:
	if tiles.has(key):
		return tiles[key]
	var out: Array = []
	var path := WT.DIR + "o_" + key + ".picks.json"
	if FileAccess.file_exists(path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Array:
			for r in d:
				if PICKS.has(str(r.kind)):
					var g := WT.to_godot(float(r.x), float(r.z))
					out.append({"id": str(r.id), "kind": str(r.kind), "pos": Vector3(g.x, 0, g.z), "inst": r.inst, "node": null, "key": key})
	tiles[key] = out
	return out


func _build(pk: Dictionary) -> void:
	if world == null or not world.has_method("_kinds"):
		return
	var ks: Dictionary = world._kinds()
	var root := Node3D.new()
	add_child(root)
	root.global_position = world.global_position  # the instances are in old-world metres, like the squares
	for kind in pk.inst:
		if not ks.has(kind):
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = ks[kind][0]
		mm.instance_count = int(pk.inst[kind][0])
		mm.buffer = Marshalls.base64_to_raw(str(pk.inst[kind][1])).to_float32_array()
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	pk.node = root


func _process(dt: float) -> void:
	if player == null:
		return
	t_scan -= dt
	if t_scan <= 0.0:
		t_scan = 1.0
		var g: Vector3 = player.global_position
		var t := WT.tile_of(g.x - 2063.0, g.z + 1163.0)
		var want := {}
		for i in range(-1, 2):
			for j in range(-1, 2):
				want["%d_%d" % [t.x + i, t.y + j]] = true
		for key in shown.keys():
			if not want.has(key):
				for pk in tiles.get(key, []):
					if pk.node != null:
						pk.node.queue_free()
						pk.node = null
				shown.erase(key)
		for key in want:
			shown[key] = true
			for pk in _load(key):
				var g2 := gone(pk)
				if pk.node == null and not g2:
					_build(pk)
				elif pk.node != null and g2:
					pk.node.queue_free()
					pk.node = null
	if not act.is_empty():
		if player.global_position.distance_to(act.at) > 0.6 or not player.alive:
			act = {}
		else:
			act.t -= dt
			if act.t <= 0.0:
				var f: Callable = act.done
				act = {}
				f.call()


func nearest(r := 1.6):
	var at: Vector3 = player.global_position
	var best = null
	var bd := r
	for key in shown:
		for pk in tiles.get(key, []):
			if pk.node == null:
				continue
			var d := Vector2(pk.pos.x - at.x, pk.pos.z - at.z).length() - (1.2 if PICKS[pk.kind].get("tree", false) else 0.5)  # trees reach out further
			if d < bd:
				bd = d
				best = pk
	return best


func hint() -> String:
	if not act.is_empty():
		return "%s... %d s" % [act.text, ceili(act.t)]
	if player.in_car != null:
		return ""
	var pk = nearest()
	return "" if pk == null else "%s   E   pick" % PICKS[pk.kind].name


func pick(pk: Dictionary) -> void:
	var P: Dictionary = PICKS[pk.kind]
	act = {"t": 2.0, "text": "Picking " + str(P.name).to_lower(), "at": player.global_position, "done": func():
		if gone(pk):
			return
		picked[pk.id] = _clock().t
		if pk.node != null:
			pk.node.queue_free()
			pk.node = null
		var n: int = int(P.n[0]) + randi() % (int(P.n[1]) - int(P.n[0]) + 1)
		var got := 0
		for i in range(n):
			if player.inv.fits(P.item):
				player.inv.give(P.item)
				got += 1
		var seed := ""
		if P.has("seed") and randf() < 0.35 and player.inv.fits(P.seed):
			seed = P.seed
			player.inv.give(seed)
		if got == 0:
			player.weapons._say("Backpack full")
		else:
			player.weapons._say("+%d %s%s%s" % [got, preload("res://scripts/items.gd").item_name(P.item), "  and a seed to plant" if seed != "" else "", " (poisonous!)" if P.item == "toadstool" else ""])}


func _input(e: InputEvent) -> void:
	if not e.is_action_pressed("interact") or not act.is_empty() or player == null or not player.alive or player.in_car != null:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var bp := get_tree().get_first_node_in_group("backpack")
	if bp and bp.visible:
		return
	var pk = nearest()
	if pk != null:
		get_viewport().set_input_as_handled()
		pick(pk)


func save_state() -> Dictionary:
	var out := {}
	for id in picked:
		var pk_kind := str(id).split("@")[0]
		if PICKS.has(pk_kind) and _clock().t - float(picked[id]) < float(PICKS[pk_kind].regrow) * _clock().CYCLE:
			out[id] = picked[id]
	return out


func load_state(s: Dictionary) -> void:
	picked = s.duplicate()


func _test() -> void:
	var all: Array = []
	for key in shown:
		for pk in tiles.get(key, []):
			if pk.node != null:
				all.append(pk)
	print("PICKS shown round you: ", all.size())
	if all.is_empty():
		return
	var pk: Dictionary = all[0]
	player.global_position = Vector3(pk.pos.x + 0.8, pk.pos.y + 0.5, pk.pos.z)
	await get_tree().physics_frame
	print("PICKS hint: ", hint())
	var n0: int = player.inv.items.size()
	pick(nearest())
	act.t = 0.01
	await get_tree().create_timer(0.3).timeout
	print("PICKS picked: ", picked.size(), "  gone: ", pk.node == null, "  bag kinds ", n0, " -> ", player.inv.items.size())
