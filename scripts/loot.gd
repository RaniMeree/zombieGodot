extends Node3D
## Things in the world: the places you can search (desks, lockers, gun racks,
## kitchen cupboards, fridges, wardrobes, dumpsters, trash bags, cars) and the
## piles on the ground (what the dead carried, what you dropped). What is in a
## place is decided the first time someone looks (items.gd fill). A car boot
## only opens with a crowbar. E within 2.2 m opens it in the backpack window.

const I := preload("res://scripts/items.gd")
const REACH := 2.2

var player
var spots: Array = []  # {"pos", "kind", "label", "items" (null until searched), "pile" (node or null)}
var grid := {}  # Vector2i (8 m cells) -> [spots]: the old world's places (export_out/containers.json)
const GCELL := 8.0


func setup(city: Node, p) -> void:
	player = p
	for c in city.get_meta("containers", []):
		if c[1] == "bed":
			continue  # beds are for sleeping (survival.gd)
		spots.append({"pos": c[0], "kind": c[1], "label": c[2], "items": null, "pile": null})
	var n := _world_spots()
	print("Places to search: %d in the City, %d in the rest of the world" % [spots.size(), n])
	if "--piletest" in OS.get_cmdline_user_args():
		get_tree().create_timer(25.0).timeout.connect(_pile_test)
	if "--reachtest" in OS.get_cmdline_user_args():
		get_tree().create_timer(25.0).timeout.connect(_reach_test)


## The browser game's places to search out in the world (its loot.js
## containers: [x, z, floor, kind, label], old-world metres), ground floors.
func _world_spots() -> int:
	var path := "res://export_out/containers.json"
	if not FileAccess.file_exists(path) or get_parent().get_node_or_null("World") == null:
		return 0
	var list = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not list is Array:
		return 0
	var WT = preload("res://scripts/world_tiles.gd")
	var n := 0
	for c in list:
		if WT.in_city(float(c[0]), float(c[1]), 4.0):
			continue
		var p: Vector3 = WT.to_godot(float(c[0]), float(c[1]))
		p.y = WT.floor_y(int(c[2]))  # upstairs: on that floor
		var k := Vector2i(floori(p.x / GCELL), floori(p.z / GCELL))
		if not grid.has(k):
			grid[k] = []
		grid[k].append({"pos": p, "kind": str(c[3]), "label": str(c[4]), "items": null, "pile": null})
		n += 1
	return n


## The nearest place or pile within reach of `at`, or {}.
func nearest(at: Vector3, reach := REACH) -> Dictionary:
	var best := {}
	var bd := reach
	var near: Array = spots
	if not grid.is_empty():
		near = spots.duplicate()
		var k := Vector2i(floori(at.x / GCELL), floori(at.z / GCELL))
		for dj in range(-1, 2):
			for di in range(-1, 2):
				near.append_array(grid.get(k + Vector2i(di, dj), []))
	# What the centre dot points at wins (the camera's aim, flat); else the nearest.
	var aim := Vector3.ZERO
	if player != null and player.cam != null:
		aim = -player.cam.global_basis.z
		aim.y = 0.0
		aim = aim.normalized()
	var best_score := INF
	for s in near:
		var d: float = Vector2(s.pos.x - at.x, s.pos.z - at.z).length()
		if d < reach and absf(s.pos.y - at.y) < 1.6 and s.kind != "bed" and (s.items == null or not s.items.is_empty() or s.pile == null):
			var score := d
			if aim != Vector3.ZERO and d > 0.3:
				var to := Vector3(s.pos.x - at.x, 0.0, s.pos.z - at.z) / d
				var ang := acos(clampf(to.dot(aim), -1.0, 1.0))
				if ang > deg_to_rad(50.0):
					score += 10.0  # behind or to the side: only when nothing is in front
				score += ang * 1.5
			if score < best_score and _reachable(at, s):
				best_score = score
				best = s
	return best


## Only what you can really reach: no wall in between and not through a window
## (inside things are searched from inside).
func _reachable(at: Vector3, s: Dictionary) -> bool:
	if s.get("pile") != null:
		return true  # on the ground beside you
	# Looked for from the thing back to your chest at 1.3 m: from inside its own box
	# (the box itself does not count, its faces point away), over counters and tables,
	# so only a wall between you stops you.
	var from := Vector3(s.pos.x, at.y + 1.3, s.pos.z)
	var to := Vector3(at.x, at.y + 1.3, at.z)
	var wn := get_tree().get_first_node_in_group("windows")
	if wn and wn.crosses(to, from):
		return false
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.hit_back_faces = false
	if player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Test hook (--reachtest): for every window near you with something searchable just
## inside it, stand outside the window and inside next to the thing, and see what E
## would open. Outside must reach nothing through the window or the wall.
func _reach_test() -> void:
	var wn := get_tree().get_first_node_in_group("windows")
	var me: Vector3 = player.global_position
	var out_ok := 0
	var out_bad := 0
	var in_ok := 0
	var in_bad := 0
	var tried := 0
	for w in wn.list:
		if (w.pos as Vector3).distance_to(me) > 90.0 or w.pos.y > 2.5:
			continue
		var nv: Vector3 = wn._n(w)
		for s in _near(w.pos, 2.6):
			if s.get("pile") != null or absf(s.pos.y - (float(w.pos.y) - 1.45)) > 1.0:
				continue
			var side := signf((s.pos - w.pos).dot(nv))
			if side == 0.0 or absf((s.pos - w.pos).dot(nv)) < 0.4:
				continue
			var floor_y := float(w.pos.y) - 1.45
			var outside: Vector3 = w.pos - nv * side * 0.9
			outside.y = floor_y
			var got := nearest(outside)
			tried += 1
			if got.is_empty() or (got.pos as Vector3).distance_to(outside) > 0.0 and _same_side(wn, w, got.pos, outside):
				out_ok += 1
			else:
				out_bad += 1
				if out_bad <= 5:
					print("REACH through window: ", got.label, " at ", got.pos, " from ", outside)
			var inside: Vector3 = s.pos + (w.pos - s.pos) * 0.35
			inside.y = floor_y
			var got2 := nearest(inside)
			if not got2.is_empty():
				in_ok += 1
			else:
				in_bad += 1
				var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(inside + Vector3(0, 1.95, 0), Vector3(s.pos.x, inside.y + 1.95, s.pos.z), 1))
				print("REACH inside missed: ", s.label, " at ", s.pos, " from ", inside, " hit ", hit.get("position"), " ", hit.get("collider"))
	print("REACH tried %d: outside reached nothing inside %d, reached inside %d; inside found something %d, nothing %d" % [tried, out_ok, out_bad, in_ok, in_bad])
	get_tree().quit()


func _near(p: Vector3, r: float) -> Array:
	var out: Array = []
	var k := Vector2i(floori(p.x / GCELL), floori(p.z / GCELL))
	for dj in range(-1, 2):
		for di in range(-1, 2):
			for s in grid.get(k + Vector2i(di, dj), []):
				if Vector2(s.pos.x - p.x, s.pos.z - p.z).length() < r:
					out.append(s)
	return out


func _same_side(wn, w, a: Vector3, b: Vector3) -> bool:
	var nv: Vector3 = wn._n(w)
	return signf((a - w.pos).dot(nv)) == signf((b - w.pos).dot(nv))



## Open it: fill it the first time. Returns false when it stays shut.
## The TEST ARMS room across from Hometown's stadium gate (world.js): its racks and
## crates are full every time you open them.
const TEST_ARMS := {"gun rack": [["pistol", 10], ["shotgun", 10]], "rifle rack": [["rifle", 10], ["sniper50", 10]],
	"launcher case": [["rpg", 10], ["esaw", 10], ["axe", 10], ["bat", 10], ["knife", 10], ["crowbar", 10], ["devrpg", 2]],
	"shotgun shells crate": [["shells", 100]], "rifle ammo crate": [["ammo556", 100], ["ammo50", 100]], "pistol ammo crate": [["ammo9", 100]],
	"rocket crate": [["rocket", 100]], "grenade crate": [["grenade", 10], ["pipebomb", 10], ["dynamite", 10], ["molotov", 10], ["timerbomb", 10], ["lighter", 3]]}


func _test_arms(s: Dictionary) -> bool:
	if s.kind != "armory" or not TEST_ARMS.has(s.label):
		return false
	var o: Vector3 = preload("res://scripts/world_tiles.gd").to_godot(26.0, -92.0)
	return s.pos.x > o.x - 1.0 and s.pos.x < o.x + 13.0 and s.pos.z > o.z - 1.0 and s.pos.z < o.z + 9.0


func open(s: Dictionary) -> bool:
	if _test_arms(s):
		s.items = {}
		for e in TEST_ARMS[s.label]:
			if I.has(str(e[0])):
				s.items[str(e[0])] = int(e[1])
		return true
	if s.kind == "trunk" and s.items == null and player.inv.count("crowbar") <= 0:
		return false
	if s.items == null:
		s.items = {}
		for id in I.fill(s.kind):
			s.items[id] = s.items.get(id, 0) + I.pack_size(id)
		for id in s.get("extra", {}):  # a gun that came back here
			s.items[id] = int(s.items.get(id, 0)) + int(s.extra[id])
		s.erase("extra")
	return true


## Move `n` of `id` from the place into the backpack, as much as fits.
## A bag is put on if it is bigger than yours (yours stays here); a smaller one stays.
## Returns how many were taken (-1: a bag that was not worth taking).
func take(s: Dictionary, id: String, n: int) -> int:
	var have: int = s.items.get(id, 0)
	n = mini(n, have)
	if n <= 0:
		return 0
	var inv = player.inv
	var it := I.item(id)
	if it.has("bag"):
		if float(it.bag) <= inv.capacity():
			return -1
		_put(s, id, -1)
		_put(s, inv.bag, 1)
		inv.bag = id
		inv.changed.emit()
		return 1
	var k := 0
	while k < n and inv.fits(id):
		k += 1
		inv.items[id] = inv.items.get(id, 0) + 1
	if k > 0:
		inv.changed.emit()
		if player.weapons.DATA.has(id):
			player.weapons._fresh(id)
		_put(s, id, -k)
	return k


## Take everything that fits. Returns [taken ids, left ids].
func take_all(s: Dictionary) -> Array:
	var taken: Array = []
	var left: Array = []
	for id in s.items.keys():
		var n := take(s, id, s.items[id])
		if n > 0:
			taken.append(id)
		if s.items.has(id):
			left.append(id)
	return [taken, left]


func _put(s: Dictionary, id: String, n: int) -> void:
	s["touched"] = _now()
	var v: int = s.items.get(id, 0) + n
	if v <= 0:
		s.items.erase(id)
	else:
		s.items[id] = v
	if s.pile != null:
		_draw_pile(s)


## A pile on the ground at `at` (a dead one's things, what you dropped).
func add_pile(at: Vector3, label: String, items: Dictionary) -> Dictionary:
	var s := {"pos": Vector3(at.x, 0.0, at.z), "kind": "pile", "label": label, "items": items, "pile": Node3D.new(), "touched": _now()}
	add_child(s.pile)
	s.pile.position = s.pos
	spots.append(s)
	_draw_pile(s)
	return s


## Drop `n` of `id` from the backpack onto the pile at your feet (or a new one).
func drop(id: String, n: int) -> void:
	var inv = player.inv
	n = inv.remove(id, n)
	if n <= 0:
		return
	var at: Vector3 = player.global_position + player.facing_dir() * 0.6
	var s := {}
	for p in spots:
		if p.kind == "pile" and Vector2(p.pos.x - at.x, p.pos.z - at.z).length() < 1.2:
			s = p
			break
	if s.is_empty():  # a new pile starts with what you drop (an empty one would be cleared at once)
		add_pile(at, "On the ground", {id: n})
		return
	_put(s, id, n)


func _draw_pile(s: Dictionary) -> void:
	for c in s.pile.get_children():
		c.queue_free()
	var k := 0
	for id in s.items:
		if k >= 5:
			break
		var real: Node3D = preload("res://scripts/item_models.gd").make(id)
		if real != null:  # the real thing lying there
			real.rotation.y = randf() * TAU
			real.position = Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3))
			s.pile.add_child(real)
			k += 1
			continue
		var sp := Sprite3D.new()
		sp.texture = I.icon(id, 64)
		sp.pixel_size = 0.32 / 64.0
		sp.rotation = Vector3(-PI / 2.0, randf() * TAU, 0.0)
		sp.position = Vector3(randf_range(-0.35, 0.35), 0.03 + k * 0.004, randf_range(-0.35, 0.35))
		sp.modulate = Color(0.85, 0.85, 0.85)
		sp.shaded = false
		s.pile.add_child(sp)
		k += 1
	if s.items.is_empty():
		s.pile.queue_free()
		s.pile = null
		spots.erase(s)


# ---------- piles don't stay forever (expire.js) ----------
# A pile nobody touched (took or added anything) for 15 minutes is cleared. What a
# lock or a story pickup needs (the crowbar...) stays. A gun is not lost: it goes back
# into a box somewhere at least 200 m away, 30 to 60 minutes later. The rest is gone.

const PILE_LIFE := 15.0 * 60.0
var returns: Array = []  # [due, id, n]
var t_expire := 10.0
var mission := {}


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func touch(s: Dictionary) -> void:
	s["touched"] = _now()


func _mission_items() -> void:
	var q := get_tree().get_first_node_in_group("quest")
	if q == null:
		return
	for r in q.locks + q.picks:
		if r.has("tool"):
			mission[str(r.tool)] = true
		for n in r.get("needs", []):
			mission[str(n)] = true


func _process(dt: float) -> void:
	t_expire -= dt
	if t_expire > 0.0:
		return
	t_expire = 10.0
	if mission.is_empty():
		_mission_items()
	var now := _now()
	for s in spots.duplicate():
		if s.kind != "pile" or s.pile == null or now - float(s.get("touched", now)) < PILE_LIFE:
			continue
		var hm := get_tree().get_first_node_in_group("homes")
		if hm and hm.in_my_home(s.pos):  # your storage: it never goes
			continue
		for id in s.items.keys():
			if mission.has(id):
				continue
			if I.item(id).has("gun") and not str(id).begins_with("dev"):
				returns.append([now + randf_range(1800.0, 3600.0), id, int(s.items[id])])
			s.items.erase(id)
		s["touched"] = now
		_draw_pile(s)
	for r in returns.duplicate():
		if now >= float(r[0]):
			returns.erase(r)
			_return_gun(str(r[1]), int(r[2]))


func _return_gun(id: String, n: int) -> void:
	var g: Vector3 = player.global_position
	var far: Array = []
	for s in spots:
		if s.kind != "pile" and s.kind != "bed" and s.kind != "trunk" and Vector2(s.pos.x - g.x, s.pos.z - g.z).length() > 200.0:
			far.append(s)
	for k in grid:
		if far.size() > 40:
			break
		for s in grid[k]:
			if Vector2(s.pos.x - g.x, s.pos.z - g.z).length() > 200.0:
				far.append(s)
	if far.is_empty():
		returns.append([_now() + 600.0, id, n])
		return
	var s: Dictionary = far[randi() % far.size()]
	if s.items is Dictionary:
		s.items[id] = int(s.items.get(id, 0)) + n
	else:  # not searched yet: it is in there when someone first looks
		if not s.has("extra"):
			s["extra"] = {}
		s.extra[id] = int(s.extra.get(id, 0)) + n


func _ready() -> void:
	if "--expire" in OS.get_cmdline_user_args():
		get_tree().create_timer(8.0).timeout.connect(_test_expire)


func _test_expire() -> void:
	for id in ["pistol", "crowbar", "water"]:
		player.inv.give(id)
		drop(id, 1)
	var pile: Dictionary = {}
	for s in spots:
		if s.kind == "pile":
			pile = s
	print("EXPIRE pile before: ", pile.items.keys())
	pile.touched = _now() - PILE_LIFE - 1.0
	t_expire = 0.0
	await get_tree().create_timer(0.5).timeout
	print("EXPIRE pile after: ", pile.items.keys(), "  guns on their way back: ", returns.size())
	returns[0][0] = 0.0
	t_expire = 0.0
	await get_tree().create_timer(0.5).timeout
	print("EXPIRE returned: ", returns.is_empty())


## Test hook (--piletest): one of each item with a real model laid out on the ground
## in front of you in rows, seen from above (shots/piles_<n>.png).
func _pile_test() -> void:
	var IM = preload("res://scripts/item_models.gd")
	var ids: Array = IM.MAP.keys() + ["pistol", "sniper50", "bat", "crowbar", "axe", "knife", "shotgun", "rifle"]
	var f: Vector3 = player.facing_dir()
	var r := f.cross(Vector3.UP)
	var p: Vector3 = player.global_position
	var cam := Camera3D.new()
	cam.fov = 50.0
	get_tree().current_scene.add_child(cam)
	var per := 16
	for b in range(0, ids.size(), per):
		for c in get_children():
			if c is Node3D and c.has_meta("test"):
				c.queue_free()
		for i in range(b, mini(b + per, ids.size())):
			var j := i - b
			var at: Vector3 = p + f * (1.6 + (j / 4) * 0.7) + r * ((j % 4) - 1.5) * 0.7
			var sp := add_pile(at, "test", {ids[i]: 1})
			sp.pile.position.y = p.y
			sp.pile.set_meta("test", true)
			print("PILE %s: %s" % [ids[i], "model" if IM.make(ids[i]) != null else "picture"])
		var mid: Vector3 = p + f * 2.65
		cam.look_at_from_position(mid - f * 1.2 + Vector3(0, 2.4, 0), mid)
		cam.current = true
		await get_tree().create_timer(3.0).timeout
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/piles_%d.png" % (b / per)))
	get_tree().quit()
