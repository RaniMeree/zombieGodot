extends Node
## Every bottle and glass can be smashed (bottles.js): a bullet bursts the ones in its
## way (up to 2, it goes on through), a swing that meets no one smashes up to 3 in
## front of you. The bottles stay inside the map's tile meshes (export_out/bottles.json
## says where each one stands: [x, y, z, r, half height, colour] in old-world metres);
## a broken one's triangles are folded away there, glass flies and the dead come to
## the sound (8 m). Broken bottles stay broken while you play (the browser game
## doesn't keep them either).

const WT = preload("res://scripts/world_tiles.gd")
const CELL := 4.0
const MAX := 240

var player
var list: Array = []     # [Vector3 godot, r, h, Color, broken]
var grid := {}           # Vector2i -> [index]
var broken: Array = []   # indices, to fold again when a tile is loaded afresh
var folded := {}         # mesh instance id -> {index: true}
var shards: Array = []
var mm: MultiMesh
var t_fold := 0.0


func setup(p) -> void:
	player = p
	var path := WT.DIR + "bottles.json"
	if FileAccess.file_exists(path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Array:
			for r in data:
				if WT.in_city(float(r[0]), float(r[2]), 0.0):
					continue
				var g := WT.to_godot(float(r[0]), float(r[2]))
				var b := [Vector3(g.x, float(r[1]), g.z), float(r[3]), float(r[4]), Color(str(r[5])), false]
				var c := _cell(b[0])
				if not grid.has(c):
					grid[c] = []
				grid[c].append(list.size())
				list.append(b)
	print("Bottles: ", list.size())
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	var pm := PrismMesh.new()
	pm.size = Vector3(0.03, 0.008, 0.045)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.1
	mat.metallic = 0.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1, 1, 1, 0.85)
	pm.material = mat
	mm.mesh = pm
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
	add_child(mi)
	if "--bottles" in OS.get_cmdline_user_args():
		get_tree().create_timer(16.0).timeout.connect(_test)


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


func _near(p: Vector3, r: float) -> Array:
	var out := []
	for i in range(floori((p.x - r) / CELL), floori((p.x + r) / CELL) + 1):
		for j in range(floori((p.z - r) / CELL), floori((p.z + r) / CELL) + 1):
			for k in grid.get(Vector2i(i, j), []):
				if not list[k][4]:
					out.append(k)
	return out


## The bottles a shot passes through before `max_t` (nearest first, up to n).
func on_ray(start: Vector3, dir: Vector3, max_t: float, n := 2) -> Array:
	var found := []
	var seen := {}
	var t := 0.0
	while t <= max_t + CELL:
		var at := start + dir * minf(t, max_t)
		for k in _near(at, 1.0):
			if seen.has(k):
				continue
			seen[k] = true
			var b: Array = list[k]
			var bp: Vector3 = b[0]
			var tt: float = (bp - start).dot(dir)
			if tt <= 0.2 or tt >= max_t + 0.3:
				continue
			var p: Vector3 = start + dir * tt
			if Vector2(p.x - b[0].x, p.z - b[0].z).length() > b[1] + 0.02 or absf(p.y - b[0].y) > b[2] + 0.03:
				continue
			found.append([tt, k])
		t += CELL * 0.5
	found.sort_custom(func(a, b): return a[0] < b[0])
	return found.slice(0, n)


## Bottles a swing reaches: in front (within ~55°), knee to above the head; nearest first.
func in_swing(at: Vector3, fwd: Vector3, reach: float, n := 3) -> Array:
	var out := []
	for k in _near(at, reach + 0.3):
		var b: Array = list[k]
		var dv: Vector3 = b[0] - at
		var y := dv.y
		dv.y = 0.0
		var d := dv.length()
		if d > reach + 0.25 or y < 0.35 or y > 2.2:
			continue
		if d > 0.15 and dv.normalized().dot(fwd) < 0.57:
			continue
		out.append([d, k])
	out.sort_custom(func(a, b): return a[0] < b[0])
	var ks := []
	for o in out.slice(0, n):
		ks.append(o[1])
	return ks


## Smash it: gone from the tile mesh, shards fly along `push`, the dead hear it.
func smash(k: int, push: Vector3, vol := 1.0) -> void:
	var b: Array = list[k]
	if b[4]:
		return
	b[4] = true
	broken.append(k)
	_fold_one(k)
	var floor_y: float = player.global_position.y if player and b[0].y > player.global_position.y else b[0].y - b[2]
	var n := 14 + randi() % 8
	for i in range(n):
		if shards.size() >= MAX:
			shards.pop_front()
		var a := randf() * TAU
		var sp := 0.6 + randf() * 2.2
		shards.append({"p": b[0] + Vector3(0, (randf() - 0.5) * b[2] * 2.0, 0),
			"v": Vector3(cos(a) * sp + push.x * 2.5, 0.5 + randf() * 2.4, sin(a) * sp + push.z * 2.5),
			"r": Vector3(randf() * 6.0, randf() * 6.0, 0), "spin": (randf() - 0.5) * 25.0, "floor": floor_y + 0.01, "t": 0.0,
			"c": b[3] if i % 3 != 0 else Color("#e8f0f0")})
	var snd := get_tree().get_first_node_in_group("sound")
	if snd:
		snd.play("bottle", b[0], vol)
	var zs := get_tree().get_first_node_in_group("zombies")
	if zs and zs.has_method("alert"):
		zs.alert(b[0], 8.0)
	var bd := get_tree().get_first_node_in_group("birds")
	if bd:
		bd.noise(b[0], 8.0)


## Fold the bottle's triangles away in the tile meshes round it (all three corners
## inside its cylinder: nothing else is touched).
func _fold_one(k: int) -> void:
	var world := get_tree().get_first_node_in_group("world")
	if world == null:
		return
	var b: Array = list[k]
	var gp: Vector3 = b[0]
	var r: float = b[1] + 0.01
	var h: float = b[2] + 0.01
	for holder in world.get_children():
		if not holder is Node3D or not str(holder.name).begins_with("T"):
			continue
		for mi in holder.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var done: Dictionary = folded.get(m.get_instance_id(), {})
			if done.has(k):
				continue
			var lp := m.global_transform.affine_inverse() * gp
			if not m.get_aabb().grow(0.05).has_point(lp):
				continue
			var am := m.mesh as ArrayMesh
			if am == null:
				continue
			var changed := false
			var surfs := []
			for s in range(am.get_surface_count()):
				var arr := am.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var idx = arr[Mesh.ARRAY_INDEX]
				if idx == null or (idx as PackedInt32Array).is_empty():
					surfs.append([arr, am.surface_get_material(s)])
					continue
				var ii := idx as PackedInt32Array
				var inside := func(q: Vector3) -> bool:
					return Vector2(q.x - lp.x, q.z - lp.z).length() <= r and absf(q.y - lp.y) <= h
				var hit := false
				for tri in range(0, ii.size() - 2, 3):
					if ii[tri] == ii[tri + 1] and ii[tri] == ii[tri + 2]:
						continue
					if inside.call(v[ii[tri]]) and inside.call(v[ii[tri + 1]]) and inside.call(v[ii[tri + 2]]):
						ii[tri + 1] = ii[tri]
						ii[tri + 2] = ii[tri]
						hit = true
				if hit:
					arr[Mesh.ARRAY_INDEX] = ii
					changed = true
				surfs.append([arr, am.surface_get_material(s)])
			done[k] = true
			folded[m.get_instance_id()] = done
			if not changed:
				continue
			var fresh := ArrayMesh.new()  # a new mesh: the loaded one may be shared with the cache
			for sm in surfs:
				fresh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sm[0])
				fresh.surface_set_material(fresh.get_surface_count() - 1, sm[1])
			m.mesh = fresh


func _process(dt: float) -> void:
	t_fold -= dt
	if t_fold <= 0.0 and not broken.is_empty() and player:  # a tile loaded again: fold its broken bottles again
		t_fold = 2.0
		var at: Vector3 = player.global_position
		for k in broken:
			if absf(list[k][0].x - at.x) < 150.0 and absf(list[k][0].z - at.z) < 150.0:
				_fold_one(k)
	var i := shards.size() - 1
	while i >= 0:
		var s: Dictionary = shards[i]
		s.t += dt
		if s.t > 6.0:
			shards.remove_at(i)
		elif s.p.y > s.floor:
			s.v.y -= 9.8 * dt
			s.p += s.v * dt
			s.r += Vector3(s.spin, s.spin * 0.7, 0) * dt
			if s.p.y <= s.floor:
				s.p.y = s.floor
				s.v = Vector3.ZERO
				s.spin = 0.0
		i -= 1
	for j in range(shards.size()):
		var s: Dictionary = shards[j]
		var fade: float = 1.0 - (float(s.t) - 5.0) if float(s.t) > 5.0 else 1.0
		var xf := Transform3D(Basis.from_euler(s.r).scaled(Vector3.ONE * maxf(fade, 0.01)), s.p)
		mm.set_instance_transform(j, xf)
		mm.set_instance_color(j, s.c)
	mm.visible_instance_count = shards.size()


## Test hook (--bottles): the nearest bottle, shot; then a swing at the next ones.
func _test() -> void:
	var at: Vector3 = player.global_position
	var near := _near(at, 40.0)
	print("BOTTLES near you: ", near.size(), " of ", list.size())
	if near.is_empty():
		return
	near.sort_custom(func(a, b): return list[a][0].distance_to(at) < list[b][0].distance_to(at))
	var k: int = near[0]
	var b: Array = list[k]
	var from: Vector3 = b[0] + Vector3(2.0, 0.0, 0.0)
	var hits := on_ray(from, (b[0] - from).normalized(), 3.0)
	print("BOTTLES ray from 2 m finds ", hits.size(), " (first is it: ", not hits.is_empty() and hits[0][1] == k, ")")
	var tris_before := _tris_near(b[0])
	smash(k, Vector3(-1, 0, 0))
	print("BOTTLES smashed: broken ", list[k][4], "  triangles round it ", tris_before, " -> ", _tris_near(b[0]), "  shards ", shards.size())
	player.global_position = b[0] + Vector3(0.0, -1.0, 0.0) - Vector3(0.6, 0, 0)
	var sw := in_swing(player.global_position, Vector3(1, 0, 0), 1.2)
	print("BOTTLES a swing there would smash ", sw.size())


func _tris_near(gp: Vector3) -> int:
	var world := get_tree().get_first_node_in_group("world")
	var n := 0
	for mi in world.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var lp := m.global_transform.affine_inverse() * gp
		if not m.get_aabb().grow(0.05).has_point(lp) or not m.mesh is ArrayMesh:
			continue
		for s in range(m.mesh.get_surface_count()):
			var arr := (m.mesh as ArrayMesh).surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ii = arr[Mesh.ARRAY_INDEX]
			if ii == null:
				continue
			for tri in range(0, (ii as PackedInt32Array).size() - 2, 3):
				if ii[tri] != ii[tri + 1] and Vector2(v[ii[tri]].x - lp.x, v[ii[tri]].z - lp.z).length() < 0.15 and absf(v[ii[tri]].y - lp.y) < 0.3:
					n += 1
	return n
