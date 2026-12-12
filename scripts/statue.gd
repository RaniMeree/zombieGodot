extends Node3D
## The bronze statue in Hometown's square (square.js): the browser game built it
## out of boxes, which looked like a toy. The boxes are taken out of the square's
## meshes once they are loaded and a real statue stands on the plinth instead
## ("Gothic Statue", Poly Haven, CC0: assets/props/statue).

const WT := preload("res://scripts/world_tiles.gd")
const SPOTS := [  # old-world x, z of the plinth, the plinth's top, how high the figure reached, which way it faces
	[-31.5, 30.0, 1.85, 5.3, PI / 2.0],
]
const R := 1.45   # the old figure's reach round the plinth's middle (its raised sword)

var player
var done := {}    # loaded square (holder) id -> true (looked through)
var placed := {}  # spot index -> the statue
var t := 0.0
var model: Node3D


func setup(p) -> void:
	player = p


func _process(dt: float) -> void:
	t -= dt
	if t > 0.0 or player == null:
		return
	t = 1.0
	for i in range(SPOTS.size()):
		var s: Array = SPOTS[i]
		var at := WT.to_godot(float(s[0]), float(s[1]))
		if Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length() > 220.0:
			continue
		_carve(at, float(s[2]), float(s[3]))
		if not placed.has(i):
			var m := _statue()
			if m:
				add_child(m)
				m.global_position = Vector3(at.x, float(s[2]), at.z)
				m.rotation.y = float(s[4])
				placed[i] = m


func _statue() -> Node3D:
	if model == null:
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(ProjectSettings.globalize_path("res://assets/props/statue/gothic_statue_1k.gltf"), st) != OK:
			return null
		model = doc.generate_scene(st) as Node3D
		if model == null:
			return null
	var root := Node3D.new()
	var m := model.duplicate() as Node3D
	root.add_child(m)
	# Stand it on the plinth, its middle over the plinth's middle, about 2.4 m tall.
	var box := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var mm := mi as MeshInstance3D
		var bb: AABB = mm.transform * mm.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
		for s in range(mm.mesh.get_surface_count()):
			var mat := mm.mesh.surface_get_material(s)
			if mat is StandardMaterial3D:
				var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				sm.albedo_color = Color(0.78, 0.8, 0.74)  # weathered, a little greened
				mm.set_surface_override_material(s, sm)
	if first:
		return null
	var k := 2.4 / maxf(0.1, box.size.y)
	m.scale = Vector3.ONE * k
	var c := box.get_center()
	m.position = Vector3(-c.x * k, -box.position.y * k, -c.z * k)
	return root


## Take the old box figure out of every loaded mesh round the plinth: each
## triangle wholly above the plinth's top and inside its reach is folded away.
func _carve(at: Vector3, y0: float, y1: float) -> void:
	var world := get_tree().get_first_node_in_group("world")
	if world == null:
		return
	var gp := Vector3(at.x, (y0 + y1) * 0.5, at.z)
	var half := (y1 - y0) * 0.5
	var meshes: Array = []
	for holder in world.get_children():  # each loaded square once (a square loaded again is new)
		if not holder is Node3D or not str(holder.name).begins_with("T") or done.has(holder.get_instance_id()):
			continue
		done[holder.get_instance_id()] = true
		meshes.append_array(holder.find_children("*", "MeshInstance3D", true, false))
	for mi in meshes:
		var m := mi as MeshInstance3D
		var lp := m.global_transform.affine_inverse() * gp
		if not m.get_aabb().grow(0.1).intersects(AABB(lp - Vector3(R, half, R), Vector3(R, half, R) * 2.0)):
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
			var hit := false
			for tri in range(0, ii.size() - 2, 3):
				var ok := true
				for e in range(3):
					var q := v[ii[tri + e]]
					if Vector2(q.x - lp.x, q.z - lp.z).length() > R or q.y < lp.y - half + 0.03 or q.y > lp.y + half:
						ok = false
						break
				if ok and ii[tri] != ii[tri + 1]:
					ii[tri + 1] = ii[tri]
					ii[tri + 2] = ii[tri]
					hit = true
			if hit:
				arr[Mesh.ARRAY_INDEX] = ii
				changed = true
			surfs.append([arr, am.surface_get_material(s)])
		if not changed:
			continue
		var fresh := ArrayMesh.new()  # a new mesh: the loaded one may be shared
		for sm in surfs:
			fresh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sm[0])
			fresh.surface_set_material(fresh.get_surface_count() - 1, sm[1])
		m.mesh = fresh
