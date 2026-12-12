extends Node3D
## Felling trees (the browser game's chopTree / treeWood): E at a countryside tree
## with an axe chops it down (5 s, quicker with strength), or with the electric saw
## (1.8 s, loud: the dead 22 m round hear it, and it uses some battery). The tree
## goes and you get 2 to 4 planks (on the ground when the backpack is full).
## The trees are the countryside squares' MultiMeshes (world_tiles.gd names each by
## kind); a felled one's instances are folded away to nothing. Saved with the survivor.

const PARTS := ["trunk", "stick", "crown0", "crown1", "crown2", "crown3", "cone0", "cone1", "cone2", "leaf", "needle", "fruit"]
const OFF := Vector3(2063.0, 0.0, -1163.0)  # the World node: old coordinates = Godot - this

var player
var world: Node3D
var felled: Array = []  # [x, z] in old coordinates
var seen := {}  # tile holder instance id -> true once the felled trees are folded away there
var trunks: Array = []  # [Vector2 old xz, scale, holder]
var t_scan := 0.0
var act := {}


func setup(p) -> void:
	player = p
	world = get_tree().get_first_node_in_group("world")
	if world == null:
		world = get_parent().get_node_or_null("World")
	if "--trees" in OS.get_cmdline_user_args():
		get_tree().create_timer(8.0).timeout.connect(_test)


func _say(t: String) -> void:
	player.weapons._say(t)


func _holders() -> Array:
	var out: Array = []
	if world == null:
		return out
	for h in world.get_children():
		if h.name.begins_with("T") and h.get_child_count() > 0:
			out.append(h)
	return out


func _mm(h: Node, kind: String) -> MultiMesh:
	for root in h.get_children():
		var mi := root.get_node_or_null(kind) as MultiMeshInstance3D
		if mi:
			return mi.multimesh
	return null


## Fold away everything of the tree standing at old (x, z) in one square.
func _fold(h: Node, at: Vector2, s: float) -> void:
	for body in h.get_children():  # and its trunk stops blocking the way
		if body is StaticBody3D:
			for cs in body.get_children():
				if cs is CollisionShape3D and Vector2(cs.position.x - at.x, cs.position.z - at.y).length() < 0.45:
					(cs as CollisionShape3D).disabled = true
	for kind in PARTS:
		var mm := _mm(h, kind)
		if mm == null:
			continue
		var r: float = 0.35 if kind == "trunk" else (0.8 if kind.begins_with("crown") or kind.begins_with("cone") else 1.6 * maxf(1.0, s))
		for i in range(mm.instance_count):
			var t := mm.get_instance_transform(i)
			if Vector2(t.origin.x - at.x, t.origin.z - at.y).length() < r:
				t.basis = Basis().scaled(Vector3.ZERO)
				mm.set_instance_transform(i, t)


func _scan() -> void:
	trunks.clear()
	for h in _holders():
		var mm := _mm(h, "trunk")
		if mm == null:
			continue
		var id: int = h.get_instance_id()
		if not seen.has(id):
			seen[id] = true
			for f in felled:
				_fold(h, Vector2(f[0], f[1]), 1.0)
		for i in range(mm.instance_count):
			var t := mm.get_instance_transform(i)
			var s: float = t.basis.y.length()
			if s > 0.01:
				trunks.append([Vector2(t.origin.x, t.origin.z), s, h])


func nearest(r := 1.5):
	var g: Vector3 = player.global_position - OFF
	var p := Vector2(g.x, g.z)
	var best = null
	var bd := r
	for tr in trunks:
		var d: float = (tr[0] as Vector2).distance_to(p)
		if d < bd:
			bd = d
			best = tr
	return best


func _saw_ok() -> bool:
	var w = player.weapons
	return player.inv.count("esaw") > 0 and w.wear.get("esaw", 120) > 0


func _use_saw() -> bool:
	return _saw_ok() and (player.weapons.current == "esaw" or player.inv.count("axe") <= 0)


func hint() -> String:
	if not act.is_empty():
		return "%s... %d s" % [act.text, ceili(act.t)]
	if nearest() == null:
		return ""
	if player.inv.count("axe") <= 0 and not _saw_ok():
		return "Tree   (an axe or an electric saw cuts it down)"
	return "E   Saw the tree down (loud)" if _use_saw() else "E   Chop the tree down"


func chop(tr) -> void:
	if player.inv.count("axe") <= 0 and not _saw_ok():
		return
	var saw := _use_saw()
	var lv: int = player.skills.level("strength")
	if saw:
		var zm := get_tree().get_first_node_in_group("zombies")
		if zm:
			zm.alert(player.global_position, 22.0)
	act = {"t": 1.8 if saw else 5.0 - 0.4 * lv, "text": "Sawing the tree down" if saw else "Chopping the tree", "at": player.global_position, "done": func():
		if saw:
			var left: int = maxi(0, int(player.weapons.wear.get("esaw", 120)) - 6)
			player.weapons.wear["esaw"] = left
			if left == 0:
				_say("The electric saw's battery is flat")
		fell(tr)}
	_say(act.text)


func fell(tr) -> void:
	var at: Vector2 = tr[0]
	felled.append([snappedf(at.x, 0.01), snappedf(at.y, 0.01)])
	for h in _holders():
		_fold(h, at, tr[1])
	trunks.erase(tr)
	var n: int = 2 + (1 if randf() < 0.5 else 0) + roundi(clampf(float(tr[1]) - 1.0, 0.0, 1.0))
	var got := 0
	var loot := get_tree().get_first_node_in_group("loot")
	for i in range(n):
		player.inv.give("plank")
		if player.inv.fits("plank", 0) or loot == null:
			got += 1
		else:
			loot.drop("plank", 1)
	_say("Timber! +%d planks" % got + ("  (%d left on the ground)" % (n - got) if got < n else ""))
	player.skills.gain("strength", 4)


func _process(dt: float) -> void:
	if player == null:
		return
	t_scan -= dt
	if t_scan <= 0.0:
		t_scan = 1.0
		_scan()
	if not act.is_empty():
		if player.global_position.distance_to(act.at) > 0.6 or not player.alive:
			act = {}
		else:
			act.t -= dt
			if act.t <= 0.0:
				var f: Callable = act.done
				act = {}
				f.call()


func _input(e: InputEvent) -> void:
	if player == null or not player.alive or not act.is_empty() or player.in_car != null:
		return
	if not e.is_action_pressed("interact") or e.is_echo():
		return
	var pk := get_tree().get_first_node_in_group("picks")
	if pk and pk.nearest() != null:
		return
	var tr = nearest()
	if tr != null and (player.inv.count("axe") > 0 or _saw_ok()):
		chop(tr)
		get_viewport().set_input_as_handled()


func save_state() -> Array:
	return felled


func load_state(s: Array) -> void:
	felled = s.duplicate()


func _test() -> void:
	_scan()
	print("TREES trunks near: ", trunks.size())
	if trunks.is_empty():
		return
	var tr = trunks[0]
	var at: Vector2 = tr[0]
	player.global_position = Vector3(at.x, player.global_position.y - OFF.y, at.y) + OFF + Vector3(0.9, 0, 0)
	player.inv.give("axe")
	await get_tree().process_frame
	print("TREES hint: ", hint())
	var p0: int = player.inv.count("plank")
	chop(nearest())
	act.t = 0.01
	await get_tree().create_timer(0.3).timeout
	print("TREES planks +", player.inv.count("plank") - p0, "  felled ", felled.size(), "  still there: ", nearest(0.3) != null)
