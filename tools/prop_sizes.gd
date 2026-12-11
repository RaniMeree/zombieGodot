extends SceneTree
## Prints the size of every prop and vehicle model (to pick scales and offsets).


func _init() -> void:
	for dir in ["res://assets/props/", "res://assets/vehicles/"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gltf"):
				continue
			var n: Node3D = (load(dir + f) as PackedScene).instantiate()
			var box := AABB()
			var first := true
			var parts := 0
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				var xf := _xf(m, n)
				var b := xf * m.mesh.get_aabb()
				box = b if first else box.merge(b)
				first = false
				parts += m.mesh.get_surface_count()
			print("%s  size %s  min %s  surfaces %d" % [f, box.size, box.position, parts])
			n.free()
	quit()


func _xf(m: Node3D, root: Node3D) -> Transform3D:
	var t := m.transform
	var p := m.get_parent()
	while p != root and p != null:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t
