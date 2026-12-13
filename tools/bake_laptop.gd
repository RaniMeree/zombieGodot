extends SceneTree
# Bake alternative dense meshes only. Full detail scenes and collision data remain intact.
const SRC := "res://export_out/baked/"
const DST := "res://export_out/laptop/"
const FIELDS := [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX]
func _init() -> void:
	DirAccess.make_dir_recursive_absolute(DST)
	var tmp := ProjectSettings.globalize_path(DST + "buffers.tmp")
	for name in DirAccess.get_files_at(SRC):
		if not name.begins_with("tB_") or not name.ends_with(".scn"):
			continue
		if FileAccess.get_modified_time(DST+name) >= maxi(FileAccess.get_modified_time(SRC+name),FileAccess.get_modified_time("res://tools/assets/laptop_mesh.mjs")):
			continue
		var scene := ResourceLoader.load(SRC+name, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		var tile := scene.instantiate()
		var dense := []
		var f := FileAccess.open(tmp,FileAccess.WRITE)
		var total := 0
		for m in tile.find_children("*","MeshInstance3D",true,false):
			if m.mesh.get_surface_count() != 1 or m.mesh.surface_get_array_index_len(0) < 30000:
				continue
			dense.append(m)
			var a: Array = m.mesh.surface_get_arrays(0)
			total += a[Mesh.ARRAY_INDEX].size()/3
			for i in FIELDS:
				var bytes: PackedByteArray = a[i].to_byte_array() if a[i] != null else PackedByteArray()
				f.store_32(bytes.size())
				f.store_buffer(bytes)
		f.close()
		if dense.is_empty():
			tile.free()
			continue
		var output := []
		if OS.execute("node", [ProjectSettings.globalize_path("res://tools/assets/laptop_mesh.mjs"), tmp],output,true) != 0:
			printerr(output)
			quit(1)
			return
		f = FileAccess.open(tmp,FileAccess.READ)
		var reduced := 0
		for m in dense:
			var count := f.get_32()
			for part in count:
				var target = m
				if part > 0:
					target = MeshInstance3D.new()
					target.transform = m.transform
					target.set_meta("mats",m.get_meta("mats"))
					tile.add_child(target)
					target.owner = tile
				reduced += _part(f,target)
		f.close()
		var ps := PackedScene.new()
		if ps.pack(tile) != OK or ResourceSaver.save(ps,DST+name,ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
		print(name," ",total," -> ",reduced)
		tile.free()
	DirAccess.remove_absolute(tmp)
	quit()

func _part(f: FileAccess, m: MeshInstance3D) -> int:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	for i in FIELDS:
		var size := f.get_32()
		if size == 0:
			continue
		var b := f.get_buffer(size)
		match i:
			Mesh.ARRAY_INDEX: a[i] = b.to_int32_array()
			Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL: a[i] = b.to_vector3_array()
			Mesh.ARRAY_COLOR: a[i] = b.to_color_array()
			Mesh.ARRAY_TEX_UV: a[i] = b.to_vector2_array()
			Mesh.ARRAY_TANGENT: a[i] = b.to_float32_array()
	var lods := {}
	var size := f.get_32()
	if size > 0:
		var far := f.get_buffer(size).to_int32_array()
		if far.size() < a[Mesh.ARRAY_INDEX].size() * 0.9:
			lods[0.075] = far
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],lods)
	m.mesh = mesh
	return a[Mesh.ARRAY_INDEX].size()/3