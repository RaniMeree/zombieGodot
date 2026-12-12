extends Node3D
## The browser game's world, exported in 120 m squares (tools/export): each
## square's meshes come as glTF with stub materials named m<N>; mats.json holds
## the real settings and pictures. Squares near the player are loaded on a
## worker thread and dropped when far.

const DIR := "res://export_out/"
const TILE := 120.0
const GX0 := -5040.0
const GZ0 := -3240.0
const RANGE := 1  # squares around yours (3 x 3; the fog hides what is further)
## Where the browser game's City (town B) stood: the Godot City takes its place,
## so the world is moved to put that spot on the Godot City's centre.
const CITY_AT := Vector2(-2063.0, 1163.0)
## true: the browser game's City (exported like every other town, set "tB") stands here,
## and the Godot-made City (city_gen.gd) is not used. Nothing is cut out for it.
const OLD_CITY := true
const CITY_HALF := Vector2(190.0, 160.0)  # the Godot City's own ground; the old world's things there are left out
const STOREY := 3.2

var mats_json := {}
var mats := {}         # id -> Material
var tex := {}          # file -> Texture2D
var loaded := {}       # "i_j" -> Node3D
var pending := {}      # "i_j" -> task id
var results := {}      # "i_j" -> Node (from the worker)
var lock := Mutex.new()
var sets := {}         # "i_j" -> [set names with a file there] ("w" the start, "tA".. the towns and places)
var player: Node3D


func _ready() -> void:
	load_mats()
	# The real models are loaded here, on the main thread: loading them inside the tile
	# threads waits on the renderer and stalls the squares round you.
	for r in REAL.values():
		real_mesh(r[0], r[2])
	leaves()
	fronds()
	bark()
	_kinds()  # the countryside shapes too: making them reads meshes back from the renderer
	for file in DirAccess.get_files_at(DIR):
		var base := file.get_basename()
		if file.ends_with(".inst.json") and file.begins_with("i"):  # a town's repeated things (run_inst.mjs)
			var ib := file.trim_suffix(".inst.json")
			var ic := ib.find("_")
			var il: Array = isets.get(ib.substr(ic + 1), [])
			il.append(ib.substr(1, ic - 1))
			isets[ib.substr(ic + 1)] = il
			continue
		if file.ends_with(".boxes.json"):
			base = file.trim_suffix(".boxes.json")
		elif not file.ends_with(".gltf"):
			continue
		var cut := base.find("_")
		var key := base.substr(cut + 1)
		var list: Array = sets.get(key, [])
		if not base.substr(0, cut) in list:
			list.append(base.substr(0, cut))
		sets[key] = list
	position = Vector3(-CITY_AT.x, -0.04, -CITY_AT.y)  # 4 cm down: the old ground stays under the City's own
	# The ground everywhere (the old world is flat; hills and walls come as boxes).
	var g := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	g.add_child(cs)
	add_child(g)
	_range_walls()
	# Grass under everything, a little lower than the old ground: fills what the
	# exported squares leave open (round the City, the far countryside).
	var fill := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(9000.0, 6200.0)
	fill.mesh = pm
	fill.position = Vector3(-600.0, -0.03, -245.0)
	var grass := ""
	for id in mats_json:
		if str(mats_json[id].get("color", "")) == "#a8c070" and mats_json[id].get("map") != null:
			grass = id
			break
	var gm := (material(grass, false) as StandardMaterial3D).duplicate() as StandardMaterial3D
	gm.uv1_triplanar = true
	gm.uv1_world_triplanar = true
	gm.uv1_scale = Vector3(0.25, 0.25, 0.25)
	gm.normal_enabled = false
	fill.material_override = gm
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fill)
	# Upper floors and stairs (floors.gd).
	var fl := preload("res://scripts/floors.gd").new()
	fl.name = "Floors"
	fl.world = self
	fl.player = player
	fl.add_to_group("floors")
	add_child(fl)
	# Cars, boats and bikes (cars.gd).
	var cr := preload("res://scripts/cars.gd").new()
	cr.name = "Cars"
	cr.world = self
	cr.player = player
	cr.add_to_group("cars")
	add_child(cr)


## The material tables: one per export session (export_out/mats/*.json), names
## are hashes. Materials that differ only in colour and texture placement share
## a "joined" entry (b<hash>): the bake puts their colour and placement into the
## vertices, so a square needs a few dozen draw calls instead of hundreds.
func load_mats() -> void:
	if not mats_json.is_empty():
		return
	for file in DirAccess.get_files_at(DIR + "mats"):
		var part = JSON.parse_string(FileAccess.get_file_as_string(DIR + "mats/" + file))
		if part is Dictionary:
			mats_json.merge(part)
	var joined := {}
	for id in mats_json:
		var j := joined_id(id)
		if j != "" and not joined.has(j):
			var d: Dictionary = (mats_json[id] as Dictionary).duplicate()
			d.color = "#ffffff"
			d.uv = null
			d.vc = true
			joined[j] = d
	mats_json.merge(joined)


## The joined entry a material belongs to ("" when it can't join: a turned texture).
func joined_id(id: String) -> String:
	var d: Dictionary = mats_json.get(id, {})
	if d.is_empty() or id.begins_with("b"):
		return ""
	var uv = d.get("uv")
	if uv is Array and uv.size() >= 5 and absf(float(uv[4])) > 1e-6:
		return ""
	var k := d.duplicate()
	k.erase("uv")
	k.erase("color")
	k.erase("name")
	k.erase("vc")
	var keys := k.keys()
	keys.sort()
	var sig := ""
	for key in keys:
		sig += str(key) + "=" + str(k[key]) + ";"
	return "b" + sig.md5_text().left(16)


## Old-world (x, z) to Godot and back.
static func to_godot(x: float, z: float) -> Vector3:
	return Vector3(x - CITY_AT.x, 0.0, z - CITY_AT.y)


## Floor k's height (floors.js FY): the street, then 3.05 m, then 3 m a floor.
static func floor_y(k: int) -> float:
	return 0.0 if k <= 0 else 3.05 + (k - 1) * 3.0


static func in_city(x: float, z: float, pad := 0.0) -> bool:
	if OLD_CITY:
		return false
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
		# three.js uploads a flipY picture upside down (v = 0 its bottom row); Godot's v = 0 is
		# the top row: turn v round for those, or every sign and poster reads upside down.
		if uv.size() >= 7 and int(uv[6]) == 1:
			m.uv1_scale = Vector3(uv[0], -float(uv[1]), 1)
			m.uv1_offset = Vector3(uv[2], 1.0 - float(uv[3]), 0)
		else:
			m.uv1_scale = Vector3(uv[0], uv[1], 1)
			m.uv1_offset = Vector3(uv[2], uv[3], 0)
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
		# The sun coming in through home windows (sunlight.js: an added glow, see-through,
		# both sides, no depth): drawn as solid grey slabs here, so leave it out.
		if bool(d.get("transparent", false)) and d.get("depthWrite", true) == false and int(d.get("side", 0)) == 2:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color = Color(1, 0.86, 0.62, 0.0)
	mats[key] = m
	return m


## Load one square's set (worker thread): the baked square if there is one
## (tools/bake_world.gd), else built from the glTF. Each mesh carries the ids
## of its surfaces' materials (meta "mats"); the real materials go on here.
func _load(name: String) -> Node3D:
	var root: Node3D = null
	var baked := DIR + "baked/" + name + ".scn"
	if FileAccess.file_exists(baked):
		var ps := ResourceLoader.load(baked, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		if ps:
			root = ps.instantiate() as Node3D
	if root == null:
		root = build(name)
	if root == null:
		return null
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ids: Array = m.get_meta("mats", [])
		for s in range(mini(ids.size(), m.mesh.get_surface_count())):
			lock.lock()
			var mat := material(str(ids[s][0]), bool(ids[s][1]))
			lock.unlock()
			m.set_surface_override_material(s, mat)
	return root


## One square's set from its glTF: the old City cut out, then every mesh with
## the same material joined into one (a few dozen draw calls a square instead
## of hundreds). Materials are left off: meta "mats" names them.
func build(name: String) -> Node3D:
	var path := DIR + name + ".gltf"
	if not FileAccess.file_exists(path):
		return null
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(path), st) != OK:
		return null
	var src := doc.generate_scene(st) as Node3D
	load_mats()
	var groups := {}  # "id|c" -> {v, n, uv, c, t, i}
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := _xf(m)
		var box := xf * m.get_aabb()
		if _inside(box):
			continue
		if _overlaps(box):
			_clip(m)
		var nx := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
		for s in range(m.mesh.get_surface_count()):
			var stub := m.mesh.surface_get_material(s)
			var arr := m.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			if v.is_empty():
				continue
			var cols = arr[Mesh.ARRAY_COLOR]
			var has_c: bool = cols != null and (cols as PackedColorArray).size() == v.size()
			var id := stub.resource_name if stub else ""
			var join := joined_id(id)
			var key := (join + "|1") if join != "" else (id + "|" + ("1" if has_c else "0"))
			if not groups.has(key):
				groups[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "c": PackedColorArray(), "t": PackedFloat32Array(), "i": PackedInt32Array()}
			var g: Dictionary = groups[key]
			var base: int = (g.v as PackedVector3Array).size()
			g.v.append_array(xf * v)
			var n = arr[Mesh.ARRAY_NORMAL]
			if n != null and (n as PackedVector3Array).size() == v.size():
				g.n.append_array(nx * (n as PackedVector3Array))
			else:
				var up := PackedVector3Array()
				up.resize(v.size())
				up.fill(Vector3.UP)
				g.n.append_array(up)
			var uv = arr[Mesh.ARRAY_TEX_UV]
			var tr = (mats_json.get(id, {}) as Dictionary).get("uv") if join != "" else null
			if uv != null and (uv as PackedVector2Array).size() == v.size():
				if tr is Array and tr.size() >= 4:  # the texture's placement, as material() would set it
					var sc := Vector2(float(tr[0]), float(tr[1]))
					var of := Vector2(float(tr[2]), -float(tr[3]))
					var u2 := (uv as PackedVector2Array).duplicate()
					for k in range(u2.size()):
						u2[k] = u2[k] * sc + of
					g.uv.append_array(u2)
				else:
					g.uv.append_array(uv)
			else:
				var z2 := PackedVector2Array()
				z2.resize(v.size())
				g.uv.append_array(z2)
			if join != "":  # the material's colour times the vertex colours (the same space the renderer used for each)
				var mc := Color(str((mats_json.get(id, {}) as Dictionary).get("color", "#ffffff")))
				var cc := PackedColorArray()
				cc.resize(v.size())
				for k in range(v.size()):
					cc[k] = (cols as PackedColorArray)[k] * mc if has_c else mc
					cc[k].a = 1.0
				g.c.append_array(cc)
			elif has_c:
				g.c.append_array(cols)
			var t = arr[Mesh.ARRAY_TANGENT]
			if t != null and (t as PackedFloat32Array).size() == v.size() * 4:
				var tt := t as PackedFloat32Array
				for k in range(v.size()):  # tangents turn with the mesh
					var tv := xf.basis * Vector3(tt[k * 4], tt[k * 4 + 1], tt[k * 4 + 2])
					g.t.append_array([tv.x, tv.y, tv.z, tt[k * 4 + 3]])
			else:
				var tf := PackedFloat32Array()
				tf.resize(v.size() * 4)
				for k in range(v.size()):
					tf[k * 4] = 1.0
					tf[k * 4 + 3] = 1.0
				g.t.append_array(tf)
			var idx = arr[Mesh.ARRAY_INDEX]
			if idx == null or (idx as PackedInt32Array).is_empty():
				for k in range(v.size()):
					g.i.append(base + k)
			else:
				var ii := idx as PackedInt32Array
				var off := ii.size()
				var at: int = (g.i as PackedInt32Array).size()
				g.i.resize(at + off)
				for k in range(off):
					g.i[at + k] = ii[k] + base
	src.free()
	if groups.is_empty():
		return null
	var root := Node3D.new()
	root.name = name
	for key in groups:
		var g: Dictionary = groups[key]
		if (g.i as PackedInt32Array).is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = g.v
		arr[Mesh.ARRAY_NORMAL] = g.n
		arr[Mesh.ARRAY_TANGENT] = g.t
		arr[Mesh.ARRAY_TEX_UV] = g.uv
		if (g.c as PackedColorArray).size() == (g.v as PackedVector3Array).size():
			arr[Mesh.ARRAY_COLOR] = g.c
		arr[Mesh.ARRAY_INDEX] = g.i
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "m_" + str(key).replace("|", "_")
		mi.mesh = am
		var parts := str(key).split("|")
		mi.set_meta("mats", [[parts[0], parts[1] == "1"]])
		root.add_child(mi)
		mi.owner = root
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
		var h: float = b[4] if float(b[4]) > 0.0 else 2.95  # one floor: up to the floor above (its slab is floors.gd's)
		var y0: float = floor_y(int(b[5]))
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(maxf(0.05, x1 - x0), h, maxf(0.05, z1 - z0))
		cs.shape = bs
		cs.position = Vector3((x0 + x1) * 0.5, y0 + h * 0.5, (z0 + z1) * 0.5)
		body.add_child(cs)
	return body


## The countryside's shared shapes (okinds.gltf, one mesh per kind, in the
## order of okinds.json), made once: kind -> [Mesh, [material per surface]].
var kinds := {}
var kinds_tried := false
var isets := {}        # "i_j" -> [set names with repeated things there] (i<set>_<i>_<j>.inst.json)
var ikinds := {}       # set -> {kind -> [Mesh, mats]} (ik_<set>.gltf)


func _kinds() -> Dictionary:
	if kinds_tried:
		return kinds
	kinds_tried = true
	kinds = _kinds_from("okinds")
	return kinds


func _kinds_from(base: String) -> Dictionary:
	var out := {}
	var order = JSON.parse_string(FileAccess.get_file_as_string(DIR + base + ".json")) if FileAccess.file_exists(DIR + base + ".json") else null
	if not order is Array:
		return out
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(DIR + base + ".gltf"), st) != OK:
		return out
	var src := doc.generate_scene(st) as Node3D
	var list := src.find_children("*", "MeshInstance3D", true, false)
	for i in range(mini(list.size(), order.size())):
		var m := list[i] as MeshInstance3D
		var kind := str(order[i])
		if kind == "leaf" and leaves() != null:
			for s in range(m.mesh.get_surface_count()):
				m.mesh.surface_set_material(s, leaves())
			out[order[i]] = [m.mesh, [leaves()]]
			continue
		if kind == "needle" and fronds() != null:
			for s in range(m.mesh.get_surface_count()):
				m.mesh.surface_set_material(s, fronds())
			out[order[i]] = [m.mesh, [fronds()]]
			continue
		if (kind == "trunk" or kind == "stick") and bark() != null:
			var tm := _smoothed(m.mesh)
			for s in range(tm.get_surface_count()):
				tm.surface_set_material(s, bark())
			out[order[i]] = [tm, [bark()]]
			continue
		if REAL.has(kind) or kind.begins_with("crown") or kind.begins_with("cone"):
			var real := _real_kind(kind, m.mesh.get_aabb())
			if real != null:
				var rms: Array = []
				for s in range(real.get_surface_count()):
					rms.append(real.surface_get_material(s))
				out[order[i]] = [real, rms]
				continue
		if SMOOTH_KINDS.has(kind):
			m.mesh = _smoothed(m.mesh)
		var ms: Array = []
		for s in range(m.mesh.get_surface_count()):
			var stub := m.mesh.surface_get_material(s)
			var base_mat = material(stub.resource_name if stub else "", false)
			var mat := (base_mat.duplicate() as StandardMaterial3D) if base_mat is StandardMaterial3D else StandardMaterial3D.new()
			mat.vertex_color_use_as_albedo = true  # the instance colours (leaf shades, rock tones)
			mat.vertex_color_is_srgb = false
			ms.append(mat)
			m.mesh.surface_set_material(s, mat)
		out[order[i]] = [m.mesh, ms]
	src.free()
	return out


## Real models (Poly Haven, CC0; tools/assets/prep.mjs makes them game-sized) in
## place of the browser game's plain shapes: [file in assets/nature, tinted by the
## instance colour]. Tree crowns are built from cards of real leaves round a core.
## [file, tinted, cluster]: cluster puts a set's variants (Poly Haven ships them in a
## row) round one centre, turned, so a bush or a tuft is full from every side.
const REAL := {"rock": ["rock_07", false, false], "lump": ["shrub_03", true, true], "tuft": ["grass_medium_02", true, true]}
const NATURE := "res://assets/nature/"
static var real_cache := {}
static var real_lock := Mutex.new()


## A model from assets/nature as one mesh (its parts moved into place), cached.
## Any glb as one mesh: real_mesh_at("res://assets/items/", "pistol").
static func real_mesh_at(dir: String, file: String) -> ArrayMesh:
	return real_mesh(file, false, dir)


static func real_mesh(file: String, cluster := false, dir := NATURE) -> ArrayMesh:
	real_lock.lock()
	var ck := dir + file + ("#c" if cluster else "")
	if real_cache.has(ck):
		real_lock.unlock()
		return real_cache[ck]
	var out: ArrayMesh = null
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(dir + file + ".glb"), st) == OK:
		var root := doc.generate_scene(st) as Node3D
		out = ArrayMesh.new()
		var parts := root.find_children("*", "MeshInstance3D", true, false)
		for pi in range(parts.size()):
			var m := parts[pi] as MeshInstance3D
			var xf := _xf_in(root, m)
			if cluster and parts.size() > 1:
				var ang := TAU * pi / parts.size()
				xf.origin = Vector3.ZERO
				xf = Transform3D(Basis(Vector3.UP, ang), Vector3(cos(ang), 0, sin(ang)) * 0.06) * xf
			for sidx in range(m.mesh.get_surface_count()):
				var stl := SurfaceTool.new()
				stl.create_from(m.mesh, sidx)
				var arr := stl.commit_to_arrays()
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var nrm = arr[Mesh.ARRAY_NORMAL]
				for k in range(v.size()):
					v[k] = xf * v[k]
					if nrm != null:
						nrm[k] = (xf.basis * (nrm[k] as Vector3)).normalized()
				arr[Mesh.ARRAY_VERTEX] = v
				if nrm != null:
					arr[Mesh.ARRAY_NORMAL] = nrm
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				out.surface_set_material(out.get_surface_count() - 1, m.get_active_material(sidx))
		root.free()
	real_cache[ck] = out
	real_lock.unlock()
	return out


static func _xf_in(root: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var p: Node = n
	while p != null and p != root:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


## The same mesh moved and scaled into a box (the plain shape's box, so the browser
## game's instance sizes still hold).
static func fit(mesh: ArrayMesh, box: AABB) -> ArrayMesh:
	var a := mesh.get_aabb()
	var k := Vector3(box.size.x / maxf(a.size.x, 1e-4), box.size.y / maxf(a.size.y, 1e-4), box.size.z / maxf(a.size.z, 1e-4))
	var out := ArrayMesh.new()
	for sidx in range(mesh.get_surface_count()):
		var arr := mesh.surface_get_arrays(sidx)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm = arr[Mesh.ARRAY_NORMAL]
		for i in range(v.size()):
			v[i] = box.position + (v[i] - a.position) * k
			if nrm != null:
				nrm[i] = ((nrm[i] as Vector3) / k).normalized()
		arr[Mesh.ARRAY_VERTEX] = v
		if nrm != null:
			arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(sidx, mesh.surface_get_material(sidx))
	return out


## Leaves (shrub_04's leaf sheet, alpha cut): lit from both sides, tinted by the instance.
static var leaf_mat: StandardMaterial3D = null


static func leaves() -> StandardMaterial3D:
	if leaf_mat == null:
		var sh := real_mesh("shrub_04")
		if sh == null:
			return null
		var src := sh.surface_get_material(0) as StandardMaterial3D
		leaf_mat = src.duplicate() as StandardMaterial3D
		leaf_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		leaf_mat.alpha_scissor_threshold = 0.5
		leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		leaf_mat.vertex_color_use_as_albedo = true
		leaf_mat.vertex_color_is_srgb = false
		leaf_mat.albedo_color = Color(1.9, 1.9, 1.7)
		leaf_mat.backlight_enabled = true  # light through the leaves from behind, not black
		leaf_mat.backlight = Color(0.35, 0.4, 0.25)
		leaf_mat.roughness = 0.85
	return leaf_mat


## A tree crown as a game draws one: a dark core and cards of leaves all round it,
## each card's light bent like the round crown's (soft, not faceted).
static func crown_mesh(box: AABB, seed_i: int) -> ArrayMesh:
	var lm := leaves()
	if lm == null:
		return null
	var c := box.get_center()
	var r := box.size * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 + seed_i
	var n := 34
	for i in range(n):
		# spread over the sphere (golden spiral), a little jitter
		var y := 1.0 - 2.0 * (i + 0.5) / n
		var rr := sqrt(1.0 - y * y)
		var th := i * 2.39996 + rng.randf() * 0.4
		var dir := Vector3(cos(th) * rr, y, sin(th) * rr).normalized()
		var at := c + dir * r * rng.randf_range(0.55, 0.85)
		var up := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
		var t1 := dir.cross(up).normalized().rotated(dir, rng.randf() * TAU)
		var t2 := dir.cross(t1).normalized()
		var sz := r.length() * rng.randf_range(0.5, 0.7)
		var corners := [at + (-t1 - t2) * sz, at + (t1 - t2) * sz, at + (t1 + t2) * sz, at + (-t1 + t2) * sz]
		# the left two thirds of the sheet are loose leaves (the right third is the twig, solid)
		var u0 := rng.randf_range(0.0, 0.3)
		var uvs := [Vector2(u0, 1), Vector2(u0 + 0.36, 1), Vector2(u0 + 0.36, 0), Vector2(u0, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			var p: Vector3 = corners[k]
			st.set_normal(((p - c) / r).normalized())
			st.set_uv(uvs[k])
			st.add_vertex(p)
	st.set_material(lm)
	var out := st.commit()
	# the core: the same round shape, smaller, so you never see through to the sky
	var core := SphereMesh.new()
	core.radius = 0.5
	core.height = 1.0
	core.radial_segments = 12
	core.rings = 6
	var carr := core.get_mesh_arrays()
	var cv: PackedVector3Array = carr[Mesh.ARRAY_VERTEX]
	for i in range(cv.size()):
		cv[i] = c + cv[i] * r * 2.0 * 0.62
	carr[Mesh.ARRAY_VERTEX] = cv
	carr[Mesh.ARRAY_TANGENT] = null
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, carr)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.55, 0.6, 0.45)
	cm.vertex_color_use_as_albedo = true
	cm.vertex_color_is_srgb = false
	cm.roughness = 1.0
	out.surface_set_material(1, cm)
	return out


## Fir fronds (fern_02's sheet): fir layers and the needle cards.
static var frond_mat: StandardMaterial3D = null


static func fronds() -> StandardMaterial3D:
	if frond_mat == null:
		var img := Image.load_from_file(ProjectSettings.globalize_path(NATURE + "tex/fern.png"))
		if img == null:
			return null
		img.generate_mipmaps()
		frond_mat = StandardMaterial3D.new()
		frond_mat.albedo_texture = ImageTexture.create_from_image(img)
		frond_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		frond_mat.alpha_scissor_threshold = 0.45
		frond_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		frond_mat.vertex_color_use_as_albedo = true
		frond_mat.vertex_color_is_srgb = false
		frond_mat.albedo_color = Color(2.3, 2.4, 2.1)
		frond_mat.backlight_enabled = true
		frond_mat.backlight = Color(0.25, 0.35, 0.2)
		frond_mat.roughness = 0.9
	return frond_mat


## Bark (bark_brown_02, CC0) for trunks and branches, tinted by the instance (birch white).
static var bark_mat: StandardMaterial3D = null


static func bark() -> StandardMaterial3D:
	if bark_mat == null:
		var tex := func(f: String) -> Texture2D:
			var img := Image.load_from_file(ProjectSettings.globalize_path(NATURE + "tex/" + f))
			if img == null:
				return null
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
		bark_mat = StandardMaterial3D.new()
		bark_mat.albedo_texture = tex.call("bark_diff.jpg")
		bark_mat.normal_enabled = true
		bark_mat.normal_texture = tex.call("bark_nor.jpg")
		bark_mat.normal_scale = 1.2
		bark_mat.roughness_texture = tex.call("bark_rough.jpg")
		bark_mat.vertex_color_use_as_albedo = true
		bark_mat.vertex_color_is_srgb = false
		bark_mat.albedo_color = Color(3.0, 2.8, 2.6)
		bark_mat.uv1_scale = Vector3(2.0, 3.0, 1.0)
	return bark_mat


## A fir's layer of branches: fronds from the trunk out and down to the layer's rim,
## two rings of them, round a dark core.
static func cone_mesh(box: AABB, seed_i: int) -> ArrayMesh:
	var fm := fronds()
	if fm == null:
		return null
	var c := box.get_center()
	var top := box.end.y
	var bot := box.position.y
	var rad := Vector2(box.size.x, box.size.z) * 0.5
	var h := top - bot
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 + seed_i
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fr := [[0.065, 0.2], [0.33, 0.46], [0.54, 0.66], [0.73, 0.83]]  # the fronds' columns in the sheet
	for ring in range(2):
		var n := 14 if ring == 0 else 10
		for i in range(n):
			var a := TAU * (i + 0.5 * ring + rng.randf() * 0.3) / n
			var out := Vector3(cos(a) * rad.x, 0, sin(a) * rad.y) * (1.0 if ring == 0 else 0.7)
			var p0 := Vector3(c.x, top - h * (0.05 + 0.25 * ring), c.z)
			var p1 := Vector3(c.x, bot + h * (0.05 + 0.2 * ring), c.z) + out
			var side := Vector3(-sin(a), 0, cos(a)) * out.length() * 0.38
			var col: Array = fr[rng.randi() % fr.size()]
			var nrm := (out.normalized() + Vector3.UP * 1.2).normalized()
			var quad := [[p0 - side * 0.3, Vector2(col[0], 0.78)], [p0 + side * 0.3, Vector2(col[1], 0.78)], [p1 + side, Vector2(col[1], 0.04)], [p1 - side, Vector2(col[0], 0.04)]]
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(nrm)
				st.set_uv(quad[k][1])
				st.add_vertex(quad[k][0])
	st.set_material(fm)
	var out_m := st.commit()
	var core := CylinderMesh.new()
	core.top_radius = 0.0
	core.bottom_radius = 0.5
	core.height = 1.0
	core.radial_segments = 10
	core.rings = 1
	var carr := core.get_mesh_arrays()
	var cv: PackedVector3Array = carr[Mesh.ARRAY_VERTEX]
	for i in range(cv.size()):
		cv[i] = Vector3(c.x + cv[i].x * rad.x * 1.2, bot + h * 0.15 + (cv[i].y + 0.5) * h * 0.8, c.z + cv[i].z * rad.y * 1.2)
	carr[Mesh.ARRAY_VERTEX] = cv
	carr[Mesh.ARRAY_TANGENT] = null
	out_m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, carr)
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.4, 0.5, 0.35)
	cm.vertex_color_use_as_albedo = true
	cm.vertex_color_is_srgb = false
	cm.roughness = 1.0
	out_m.surface_set_material(1, cm)
	return out_m


func _real_kind(kind: String, box: AABB) -> ArrayMesh:
	if kind.begins_with("crown"):
		return crown_mesh(box, kind.hash() & 255)
	if kind.begins_with("cone"):
		return cone_mesh(box, kind.hash() & 255)
	if kind == "leaf":
		return null  # the plain leaf cards keep theirs (set below)
	var r: Array = REAL[kind]
	var m := real_mesh(r[0], bool(r[2]))
	if m == null:
		return null
	var out := fit(m, box)
	for sidx in range(out.get_surface_count()):
		var mat := (out.surface_get_material(sidx) as StandardMaterial3D).duplicate() as StandardMaterial3D
		if bool(r[1]):
			mat.vertex_color_use_as_albedo = true
			mat.vertex_color_is_srgb = false
			mat.albedo_color = Color(1.8, 1.8, 1.6)
			mat.backlight_enabled = true
			mat.backlight = Color(0.3, 0.35, 0.2)
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		out.surface_set_material(sidx, mat)
	return out


## Round things drawn with smooth shading, not as sharp-edged facets: tree crowns,
## fir layers, rocks, bushes, fruit, mushroom caps, hay bales.
const SMOOTH_KINDS := {"crown0": 1, "crown1": 1, "crown2": 1, "crown3": 1, "cone0": 1, "cone1": 1, "cone2": 1,
	"rock": 1, "lump": 1, "fruit": 1, "cap": 1, "hay": 1, "log": 1, "trunk": 1, "stick": 1}


## The same shape with its corners shared, so the light bends smoothly over it.
func _smoothed(mesh: Mesh) -> Mesh:
	var out := ArrayMesh.new()
	for s in range(mesh.get_surface_count()):
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx = arr[Mesh.ARRAY_INDEX]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := (idx as PackedInt32Array).size() if idx != null and (idx as PackedInt32Array).size() > 0 else v.size()
		var uvs = arr[Mesh.ARRAY_TEX_UV]
		var has_idx: bool = idx != null and (idx as PackedInt32Array).size() > 0
		for k in range(n):
			var j: int = idx[k] if has_idx else k
			if uvs != null and (uvs as PackedVector2Array).size() > j:
				st.set_uv((uvs as PackedVector2Array)[j])
			st.add_vertex(v[j].snapped(Vector3.ONE * 0.0005))  # same corner, same point
		st.index()
		st.generate_normals()
		st.commit(out)
		out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(s))
	return out


## The countryside in a square: trees, bushes, rocks, fields as MultiMeshes.
## With iset: a town's repeated things there (grass, trees, kerbs, pots...).
func _instances(key: String, iset := "") -> Node3D:
	var path := DIR + ("o_" + key if iset == "" else "i" + iset + "_" + key) + ".inst.json"
	if not FileAccess.file_exists(path):
		return null
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		return null
	lock.lock()
	var ks: Dictionary
	if iset == "":
		ks = _kinds()
	else:
		if not ikinds.has(iset):
			ikinds[iset] = _kinds_from("ik_" + iset)
		ks = ikinds[iset]
	lock.unlock()
	var root := Node3D.new()
	for kind in d:
		if not ks.has(kind):
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = ks[kind][0]
		mm.instance_count = int(d[kind][0])
		mm.buffer = Marshalls.base64_to_raw(str(d[kind][1])).to_float32_array()
		var mi := MultiMeshInstance3D.new()
		mi.name = kind  # trees.gd finds the trunks by name
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if SHADOW_KINDS.has(kind) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		if iset == "" and SOLID_KINDS.has(kind):
			_solids(root, mm, kind)
	return root


## Rocks, logs, hay bales, fence posts and rails out in the country are solid: you
## no longer stand inside a boulder (bushes, grass and crops you still walk through).
const SHADOW_KINDS := {"trunk": 1, "crown0": 1, "crown1": 1, "crown2": 1, "crown3": 1, "cone0": 1, "cone1": 1, "cone2": 1, "rock": 1}
const SOLID_KINDS := {"rock": "ball", "log": "box", "hay": "box", "post": "box", "rail": "box"}


func _solids(root: Node3D, mm: MultiMesh, kind: String) -> void:
	var body := StaticBody3D.new()
	body.name = "solid_" + kind
	var ab: AABB = mm.mesh.get_aabb()
	for i in range(mm.instance_count):
		var t := mm.get_instance_transform(i)
		var bb: AABB = t * ab
		if bb.size.x < 0.15 and bb.size.z < 0.15:
			continue
		var cs := CollisionShape3D.new()
		if SOLID_KINDS[kind] == "ball":
			if bb.size.y < 0.3:
				continue  # pebbles: stepped over
			var sp := SphereShape3D.new()
			sp.radius = 0.42 * (bb.size.x + bb.size.z) * 0.5
			cs.shape = sp
			cs.position = bb.get_center()
		else:
			var bs := BoxShape3D.new()  # turned with the thing (a fence along a slant)
			var sc := t.basis.get_scale()
			bs.size = (ab.size * sc.abs()).max(Vector3(0.05, 0.05, 0.05))
			cs.shape = bs
			cs.transform = Transform3D(t.basis.orthonormalized(), t * ab.get_center())
		body.add_child(cs)
	if body.get_child_count() > 0:
		root.add_child(body)
	else:
		body.free()


func _work(key: String) -> void:
	var holder := Node3D.new()
	holder.name = "T" + key
	var inst := _instances(key)
	if inst:
		holder.add_child(inst)
	for s in isets.get(key, []):
		var ti := _instances(key, s)
		if ti:
			holder.add_child(ti)
	for s in sets.get(key, []):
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
	var need: Array = []
	for i in range(c.x - RANGE, c.x + RANGE + 1):
		for j in range(c.y - RANGE, c.y + RANGE + 1):
			var key := "%d_%d" % [i, j]
			keep[key] = true
			if not loaded.has(key) and not pending.has(key):
				need.append([absi(i - c.x) + absi(j - c.y), key])
	need.sort()  # the square you are in first, then the ones round it
	for n in need:
		pending[n[1]] = WorkerThreadPool.add_task(_work.bind(n[1]))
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


## The hills and mountains are too steep to climb (wild.js): walls round each
## hill's foot and along each mountain range's winding foot (data/ranges.json,
## worked out from land.js). The export left these out, so you walked into them.
func _range_walls() -> void:
	var path := "res://data/ranges.json"
	if not FileAccess.file_exists(path):
		return
	var list = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not list is Array:
		return
	var body := StaticBody3D.new()
	body.name = "RangeWalls"
	var faces := PackedVector3Array()
	var H := 9.0
	for r in list:
		if r.has("hill"):
			var h: Array = r.hill
			var cx := float(h[0])
			var cz := float(h[1])
			var rx := float(h[2]) + 1.0
			var rz := float(h[3]) + 1.0
			var n := int(clampf((rx + rz) * 0.6, 48, 220))
			for i in range(n):
				var a0 := TAU * i / n
				var a1 := TAU * (i + 1) / n
				var p0 := Vector3(cx + cos(a0) * rx, 0, cz + sin(a0) * rz)
				var p1 := Vector3(cx + cos(a1) * rx, 0, cz + sin(a1) * rz)
				var up := Vector3(0, H, 0)
				faces.append_array([p0, p1, p1 + up, p0, p1 + up, p0 + up])
		else:
			for b in r.boxes:
				var cs := CollisionShape3D.new()
				var bs := BoxShape3D.new()
				bs.size = Vector3(maxf(0.5, float(b[2]) - float(b[0])), H, maxf(0.5, float(b[3]) - float(b[1])))
				cs.shape = bs
				cs.position = Vector3((float(b[0]) + float(b[2])) * 0.5, H * 0.5, (float(b[1]) + float(b[3])) * 0.5)
				body.add_child(cs)
	if faces.size() > 0:
		var cp := ConcavePolygonShape3D.new()
		cp.backface_collision = true
		cp.set_faces(faces)
		var cs2 := CollisionShape3D.new()
		cs2.shape = cp
		body.add_child(cs2)
	add_child(body)
