extends Node3D
## The browser game's world, exported in 120 m squares (tools/export): each
## square's meshes come as glTF with stub materials named m<N>; mats.json holds
## the real settings and pictures. Squares near the player are loaded on a
## worker thread and dropped when far.

const DIR := "res://export_out/"
const TILE := 120.0
const GX0 := -5040.0
const GZ0 := -3240.0
const RANGE := 2  # squares around yours (5 x 5: 240 m each way)
## Where the browser game's City (town B) stood: the Godot City takes its place,
## so the world is moved to put that spot on the Godot City's centre.
const CITY_AT := Vector2(-2063.0, 1163.0)
const CITY_HALF := Vector2(190.0, 160.0)  # the Godot City's own ground; the old world's things there are left out
const STOREY := 3.2

var mats_json := {}
var mats := {}         # id -> Material
var tex := {}          # file -> Texture2D
var loaded := {}       # "i_j" -> Node3D
var pending := {}      # "i_j" -> task id
var results := {}      # "i_j" -> Node (from the worker)
var lock := Mutex.new()
var sets: Array = ["w"]
var player: Node3D


func _ready() -> void:
	var f := FileAccess.open(DIR + "mats.json", FileAccess.READ)
	if f:
		mats_json = JSON.parse_string(f.get_as_text())
	position = Vector3(-CITY_AT.x, -0.04, -CITY_AT.y)  # 4 cm down: the old ground stays under the City's own
	# The ground everywhere (the old world is flat; hills and walls come as boxes).
	var g := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	g.add_child(cs)
	add_child(g)
	# Grass under everything, a little lower than the old ground: fills what the
	# exported squares leave open (round the City, the far countryside).
	var fill := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(9000.0, 6200.0)
	fill.mesh = pm
	fill.position = Vector3(-600.0, -0.03, -245.0)
	var gm := (material("m61", false) as StandardMaterial3D).duplicate() as StandardMaterial3D
	gm.uv1_triplanar = true
	gm.uv1_world_triplanar = true
	gm.uv1_scale = Vector3(0.25, 0.25, 0.25)
	gm.normal_enabled = false
	fill.material_override = gm
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fill)


## Old-world (x, z) to Godot and back.
static func to_godot(x: float, z: float) -> Vector3:
	return Vector3(x - CITY_AT.x, 0.0, z - CITY_AT.y)


static func in_city(x: float, z: float, pad := 0.0) -> bool:
	return absf(x - CITY_AT.x) < CITY_HALF.x + pad and absf(z - CITY_AT.y) < CITY_HALF.y + pad


static func tile_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x - GX0) / TILE), floori((z - GZ0) / TILE))


func _texture(file) -> Texture2D:
	if file == null or str(file) == "":
		return null
	var key := str(file)
	if tex.has(key):
		return tex[key]
	var img := Image.load_from_file(ProjectSettings.globalize_path(DIR + "tex/" + key))
	var t: Texture2D = null
	if img:
		img.generate_mipmaps()
		t = ImageTexture.create_from_image(img)
	tex[key] = t
	return t


## The real material for a stub (made once, shared).
func material(id: String, has_colors: bool) -> Material:
	var key := id + ("c" if has_colors else "")
	if mats.has(key):
		return mats[key]
	var d: Dictionary = mats_json.get(id, {})
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(str(d.get("color", "#ffffff")))
	m.albedo_texture = _texture(d.get("map"))
	var uv = d.get("uv")
	if uv is Array and uv.size() >= 4:
		m.uv1_scale = Vector3(uv[0], uv[1], 1)
		m.uv1_offset = Vector3(uv[2], -uv[3], 0)
	var n := _texture(d.get("normal"))
	if n:
		m.normal_enabled = true
		m.normal_texture = n
	if d.get("emissive") != null and str(d.emissive) != "#000000":
		m.emission_enabled = true
		m.emission = Color(str(d.emissive))
		m.emission_energy_multiplier = float(d.get("ei", 1.0))
		m.emission_texture = _texture(d.get("emap"))
	m.roughness = float(d.get("rough", 1.0))
	m.metallic = float(d.get("metal", 0.0))
	if bool(d.get("transparent", false)) and float(d.get("opacity", 1.0)) < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = float(d.get("opacity", 1.0))
	elif float(d.get("alphaTest", 0.0)) > 0.0 or (m.albedo_texture and str(d.get("map", "")).ends_with(".png")):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = maxf(0.3, float(d.get("alphaTest", 0.5)))
	var side := int(d.get("side", 0))
	if side == 2:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	elif side == 1:
		m.cull_mode = BaseMaterial3D.CULL_FRONT
	if has_colors:
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = false
	if bool(d.get("shader", false)) and m.albedo_texture == null:
		m.albedo_color = Color(str(d.get("color", "#9aa0a0")))
	mats[key] = m
	return m


## Load one square's set (worker thread): the scene with real materials.
func _load(name: String) -> Node3D:
	var path := DIR + name + ".gltf"
	if not FileAccess.file_exists(path):
		return null
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(path), st) != OK:
		return null
	var root := doc.generate_scene(st) as Node3D
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var box := m.global_transform * m.get_aabb() if m.is_inside_tree() else _xf(m) * m.get_aabb()
		if _inside(box):
			m.free()
			continue
		if _overlaps(box):
			_clip(m)
		if m.mesh.get_surface_count() == 0:
			m.free()
			continue
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in range(m.mesh.get_surface_count()):
			var stub := m.mesh.surface_get_material(s)
			var id := stub.resource_name if stub else ""
			var arr := m.mesh.surface_get_arrays(s)
			var has_c: bool = arr[Mesh.ARRAY_COLOR] != null and (arr[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0
			lock.lock()
			var mat := material(id, has_c)
			lock.unlock()
			m.set_surface_override_material(s, mat)
	return root


## The mesh's transform from the scene root (not in the tree yet).
func _xf(n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


func _inside(b: AABB) -> bool:
	return in_city(b.position.x, b.position.z, 2.0) and in_city(b.end.x, b.end.z, 2.0)


func _overlaps(b: AABB) -> bool:
	return b.end.x > CITY_AT.x - CITY_HALF.x - 2.0 and b.position.x < CITY_AT.x + CITY_HALF.x + 2.0 \
		and b.end.z > CITY_AT.y - CITY_HALF.y - 2.0 and b.position.z < CITY_AT.y + CITY_HALF.y + 2.0


## A mesh crossing the City's edge: drop its triangles that lie in the City
## (the old City's buildings and streets), keep the rest (fields, roads out).
func _clip(m: MeshInstance3D) -> void:
	var xf := _xf(m)
	var src := m.mesh
	var out := ArrayMesh.new()
	for s in range(src.get_surface_count()):
		var arr := src.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(v.size())
			for i in range(v.size()):
				idx[i] = i
		var keep := PackedInt32Array()
		for t in range(0, idx.size() - 2, 3):
			var c := xf * ((v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0)
			if not in_city(c.x, c.z, 1.0):
				keep.append(idx[t])
				keep.append(idx[t + 1])
				keep.append(idx[t + 2])
		if keep.is_empty():
			continue
		arr[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(s))
	m.mesh = out


## The solid boxes of a square ([x0, z0, x1, z1, h, lv, flags], old-world metres).
func _boxes(name: String) -> StaticBody3D:
	var path := DIR + name + ".boxes.json"
	if not FileAccess.file_exists(path):
		return null
	var list = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not list is Array:
		return null
	var body := StaticBody3D.new()
	for b in list:
		var flags := int(b[6])
		if flags & (1 | 16):
			continue  # doors (open or shut: you walk through for now) 
		var x0: float = b[0]
		var z0: float = b[1]
		var x1: float = b[2]
		var z1: float = b[3]
		if in_city((x0 + x1) * 0.5, (z0 + z1) * 0.5, 2.0):
			continue
		var h: float = b[4] if float(b[4]) > 0.0 else STOREY + 0.8
		var y0: float = float(b[5]) * STOREY
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(maxf(0.05, x1 - x0), h, maxf(0.05, z1 - z0))
		cs.shape = bs
		cs.position = Vector3((x0 + x1) * 0.5, y0 + h * 0.5, (z0 + z1) * 0.5)
		body.add_child(cs)
	return body


func _work(key: String) -> void:
	var holder := Node3D.new()
	holder.name = "T" + key
	for s in sets:
		var n := _load("%s_%s" % [s, key])
		if n:
			holder.add_child(n)
		var b := _boxes("%s_%s" % [s, key])
		if b:
			holder.add_child(b)
	lock.lock()
	results[key] = holder
	lock.unlock()


func _exit_tree() -> void:
	for key in pending:
		WorkerThreadPool.wait_for_task_completion(pending[key])
	pending.clear()


## Load what is round a Godot position.
func want(at: Vector3) -> void:
	var c := tile_of(at.x + CITY_AT.x, at.z + CITY_AT.y)
	var keep := {}
	for i in range(c.x - RANGE, c.x + RANGE + 1):
		for j in range(c.y - RANGE, c.y + RANGE + 1):
			var key := "%d_%d" % [i, j]
			keep[key] = true
			if not loaded.has(key) and not pending.has(key):
				pending[key] = WorkerThreadPool.add_task(_work.bind(key))
	for key in loaded.keys():
		if not keep.has(key):
			loaded[key].queue_free()
			loaded.erase(key)


func _process(_dt: float) -> void:
	if player:
		want(player.global_position)
		# The City's box occluders hide the exported squares too (Godot's occlusion
		# buffer ignores them as nothing near the old world is an occluder), so
		# occlusion culling only runs while you are inside the City.
		var p := player.global_position
		get_viewport().use_occlusion_culling = absf(p.x) < CITY_HALF.x - 30.0 and absf(p.z) < CITY_HALF.y - 30.0
	lock.lock()
	var done := results.duplicate()
	results.clear()
	lock.unlock()
	for key in done:
		WorkerThreadPool.wait_for_task_completion(pending[key])
		pending.erase(key)
		add_child(done[key])
		loaded[key] = done[key]
