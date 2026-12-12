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
