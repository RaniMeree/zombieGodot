extends Node3D
## Game-ready trees in place of the countryside squares' simple tree shapes.
## The squares draw their trees as simple shapes (a trunk with lumpy crowns or fir
## cones); every one of those is folded away and a real tree stands in its place, a
## fir where the shape had cones, a broadleaf tree otherwise, as tall as the shape was.
## Within NEAR metres it is the full tree (the scan's own trunk and limbs, and a crown of
## leaf-cluster cards made in Blender by tools/blender/tree_build.py); further out it is
## the far version, two crossed pictures of the same tree (8 triangles). A felled tree
## (trees.gd) stays felled.

const PARTS := ["trunk", "stick", "crown0", "crown1", "crown2", "crown3", "cone0", "cone1", "cone2", "leaf", "needle", "fruit"]
const OFF := Vector3(2063.0, 0.0, -1163.0)
var NEAR := 30.0
const CELL := 2.0
const DIR := "res://assets/nature/trees/"
const WT = preload("res://scripts/world_tiles.gd")
const MODELS := {"broad": ["broad_a", "broad_b"], "fir": ["fir_a", "fir_b"]}
## The scanned broadleaf is a wide park tree: a little narrower suits a country lane.
const SQUASH := {"broad": 0.8, "fir": 1.0}

var player: Node3D
var world: Node3D
var trees_node
var meshes := {}        # model name -> [ArrayMesh, height, foot y]
var far_meshes := {}    # model name -> ArrayMesh (two crossed pictures)
var mmi := {}           # model name -> [wood MultiMeshInstance3D, leaves MultiMeshInstance3D]
var holders := {}       # holder instance id -> Array of trees
var shown := {}         # "hid:idx" -> tree, while its full tree stands
var trunk_at := {}      # "hid:idx" -> the trunk's own transform (trees.gd fells by it)
var t := 0.0
var last := Vector3(1e9, 0, 0)
var high := false
var town_by := {}       # "i_j" -> [[x, z, s, kind], ...]: the towns' trees (export_out/town_trees.json)


func _leafy(m: ArrayMesh, far := false) -> ArrayMesh:
	for s in range(m.get_surface_count()):
		var mat := m.surface_get_material(s) as StandardMaterial3D
		if mat == null:
			continue
		mat = mat.duplicate()
		if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_texture and mat.albedo_texture.get_image() and mat.albedo_texture.get_image().detect_alpha() != Image.ALPHA_NONE:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			mat.alpha_scissor_threshold = 0.5
			mat.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_OFF
			mat.cull_mode = BaseMaterial3D.CULL_BACK   # the cards are two-sided already
			mat.backlight_enabled = true  # sun through the leaves
			mat.backlight = Color(0.22, 0.26, 0.12)
			mat.roughness = 0.85
			mat.metallic_specular = 0.2
			if far and mat.albedo_texture:
				mat.albedo_texture = keep_cover(mat.albedo_texture.get_image())
		elif m.surface_get_format(s) & Mesh.ARRAY_FORMAT_TEX_UV == 0:
			# bark rebuilt as one skin in Blender has no UVs: the picture from three sides
			mat.uv1_triplanar = true
			mat.uv1_world_triplanar = false
			mat.uv1_scale = Vector3(0.8, 0.8, 0.8)
			mat.uv1_triplanar_sharpness = 2.0
		m.surface_set_material(s, mat)
	return m


## Cut-out leaves thin away to nothing at a distance: each smaller copy of the picture
## (mipmap) averages leaf and gap, and less and less of it passes the cut. Here every
## smaller copy gets its alpha raised until as much of it is leaf as in the full-size
## picture, so a tree 150 m away is as full as one beside you.
static func keep_cover(src: Image) -> ImageTexture:
	var img := src.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	var base_cov := _cover(img, 1.0)
	var data := img.get_data()
	var w := img.get_width()
	var h := img.get_height()
	var lv := img
	while w > 1 or h > 1:
		w = maxi(1, w / 2)
		h = maxi(1, h / 2)
		lv = lv.duplicate() as Image
		lv.resize(w, h, Image.INTERPOLATE_BILINEAR)
		var lo := 1.0
		var hi := 8.0
		for i in range(10):  # the alpha scale that gives the same leaf share
			var mid := (lo + hi) * 0.5
			if _cover(lv, mid) < base_cov:
				lo = mid
			else:
				hi = mid
		var b := lv.get_data()
		for i in range(3, b.size(), 4):
			b[i] = mini(255, int(b[i] * hi))
		data.append_array(b)
	var out := Image.create_from_data(img.get_width(), img.get_height(), true, Image.FORMAT_RGBA8, data)
	return ImageTexture.create_from_image(out)


static func _cover(img: Image, k: float) -> float:
	var b := img.get_data()
	var n := 0
	var step := maxi(4, (b.size() / 4 / 4096) * 4)  # a sample of the pixels is enough
	var c := 0
	for i in range(3, b.size(), step):
		c += 1
		if b[i] * k >= 128.0:
			n += 1
	return float(n) / maxf(1.0, float(c))


func setup(p) -> void:
	player = p
	var preset := int(get_tree().root.get_meta("graphics", 1))
	high = preset == 2
	NEAR = [12.0, 30.0, 45.0][preset]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--near="):
			NEAR = float(a.substr(7))
	world = get_tree().get_first_node_in_group("world")
	trees_node = get_tree().get_first_node_in_group("trees")
	for kind in MODELS:
		for name in MODELS[kind]:
			var m: ArrayMesh = WT.real_mesh_at(DIR, name)
			var f: ArrayMesh = WT.real_mesh_at(DIR, name + "_far")
			if m == null or f == null:
				push_warning("near_trees: missing " + name)
				continue
			_leafy(m)
			_leafy(f, true)
			var a := m.get_aabb()
			meshes[name] = [m, a.end.y, a.position.y]
			far_meshes[name] = f
			# The wood casts its own shadow. The crown's shadow comes from the far version's
			# two crossed pictures (8 triangles, shadow only): a full crown of cards in the
			# sun's shadow pass cost the laptop more than the trees themselves (--high: real).
			var wood := ArrayMesh.new()
			var leaf := ArrayMesh.new()
			for sidx in range(m.get_surface_count()):
				var mat := m.surface_get_material(sidx) as StandardMaterial3D
				var dst := leaf if mat and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else wood
				dst.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(sidx))
				dst.surface_set_material(dst.get_surface_count() - 1, mat)
			var insts: Array = []
			var parts := [[wood, GeometryInstance3D.SHADOW_CASTING_SETTING_ON],
				[leaf, GeometryInstance3D.SHADOW_CASTING_SETTING_ON if high else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF]]
			if not high:
				parts.append([f, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY])
			for part in parts:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = part[0]
				var inst := MultiMeshInstance3D.new()
				inst.name = name
				inst.multimesh = mm
				inst.cast_shadow = part[1]
				add_child(inst)
				insts.append(inst)
			mmi[name] = insts
	# The towns' and the City's trees: their old shapes are cut out of the baked squares
	# (tools/cut_trees.gd); here they get the same new trees. Dead and burnt ones stay as they were.
	var tp := WT.DIR + "town_trees.json"
	if FileAccess.file_exists(tp):
		var tl = JSON.parse_string(FileAccess.get_file_as_string(tp))
		if tl is Array:
			for e in tl:
				if str(e[4]) == "dead" or str(e[4]) == "burnt":
					continue
				var c := WT.tile_of(float(e[1]), float(e[2]))
				var key := "%d_%d" % [c.x, c.y]
				if not town_by.has(key):
					town_by[key] = []
				town_by[key].append([float(e[1]), float(e[2]), float(e[3]), str(e[4])])
	if "--forestcost" in OS.get_cmdline_user_args():
		forest_cost()
	if "--neartrees" in OS.get_cmdline_user_args():
		get_tree().create_timer(45.0).timeout.connect(_test)


func _process(dt: float) -> void:
	if world == null or player == null or meshes.is_empty():
		return
	t -= dt
	var g: Vector3 = player.global_position - OFF
	if t > 0.0 and g.distance_to(last) < 3.0:
		return
	t = 0.5
	last = g
	_update(Vector2(g.x, g.z))


func _mm(h: Node, kind: String) -> MultiMesh:
	for root in h.get_children():
		var mi := root.get_node_or_null(kind) as MultiMeshInstance3D
		if mi:
			return mi.multimesh
	return null


func _xf(tr: Dictionary) -> Transform3D:
	var info: Array = meshes[tr.model]
	var k: float = tr.h / float(info[1])
	var sq: float = SQUASH[tr.kind] * tr.wide
	var b := Basis(Vector3.UP, tr.yaw).scaled(Vector3(k * sq, k, k * sq))
	return Transform3D(b, OFF + tr.pos - Vector3(0, float(info[2]) * k, 0))


## Every tree in a square, once: its parts (found by distance to its trunk), its kind
## and height. The simple shapes are folded away, and the square gets the far trees.
func _index(h: Node) -> Array:
	var out: Array = []
	_town(h, out)
	var tr := _mm(h, "trunk")
	if tr == null:
		return _fars(h, out)
	var grid := {}
	for kind in PARTS:
		var mm := _mm(h, kind)
		if mm == null:
			continue
		var top := mm.mesh.get_aabb().end.y
		for i in range(mm.instance_count):
			var x := mm.get_instance_transform(i)
			var key := Vector2i(floori(x.origin.x / CELL), floori(x.origin.z / CELL))
			if not grid.has(key):
				grid[key] = []
			grid[key].append([kind, mm, i, x, top])
	for i in range(tr.instance_count):
		var x := tr.get_instance_transform(i)
		var s := x.basis.y.length()
		if s < 0.01:
			var o = trunk_at.get("%d:%d" % [h.get_instance_id(), i])
			if o == null:
				continue  # felled before we came
			x = o
			s = x.basis.y.length()
		var p := Vector2(x.origin.x, x.origin.z)
		var k0 := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
		var parts: Array = []
		var fir := false
		var hgt := 0.0
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for e in grid.get(k0 + Vector2i(dx, dz), []):
					var o: Transform3D = e[3]
					var kind: String = e[0]
					var r: float = 0.35 if kind == "trunk" else 2.2 * maxf(1.0, s)
					if Vector2(o.origin.x - p.x, o.origin.z - p.y).length() < r:
						parts.append([e[1], e[2], o])
						if kind.begins_with("cone") or kind == "needle":
							fir = true
						hgt = maxf(hgt, o.origin.y - x.origin.y + float(e[4]) * o.basis.y.length())
		var hsh := int(absf(p.x * 73.1 + p.y * 19.7))
		var kind := "fir" if fir else "broad"
		var names: Array = MODELS[kind].filter(func(n): return meshes.has(n))
		if names.is_empty():
			continue
		trunk_at["%d:%d" % [h.get_instance_id(), i]] = x
		for e in parts:
			var z: Transform3D = e[2]
			z.basis = Basis().scaled(Vector3.ZERO)
			(e[0] as MultiMesh).set_instance_transform(e[1], z)
		out.append({"pos": x.origin, "h": _height(hgt, fir, hsh), "kind": kind, "model": names[hsh % names.size()],
			"yaw": float(hsh % 628) / 100.0, "wide": 0.9 + float(hsh % 23) / 100.0, "key": "%d:%d" % [h.get_instance_id(), i], "near": false})
	return _fars(h, out)


## The towns' trees in this square, and their old leaf cards (the town's repeated
## things, MultiMeshes named k<N>) folded away.
func _town(h: Node, out: Array) -> void:
	var list: Array = town_by.get(str(h.name).substr(1), [])
	if list.is_empty():
		return
	for e in list:
		var s: float = e[2]
		var fir: bool = e[3] == "pine" or e[3] == "spruce"
		var shape_h: float = (7.5 if e[3] == "spruce" else 5.5) * s if fir else (5.5 if e[3] == "birch" else 4.6) * s
		var hsh := int(absf(e[0] * 73.1 + e[1] * 19.7))
		var kind := "fir" if fir else "broad"
		var names: Array = MODELS[kind].filter(func(n): return meshes.has(n))
		if names.is_empty():
			continue
		out.append({"pos": Vector3(e[0], 0.0, e[1]), "h": maxf(shape_h * 1.35, 6.0 + float(hsh % 7) * 0.5), "kind": kind,
			"model": names[hsh % names.size()], "yaw": float(hsh % 628) / 100.0, "wide": 0.85 + float(hsh % 23) / 100.0,
			"key": "town:%.1f:%.1f" % [e[0], e[1]], "near": false})
	for root in h.get_children():
		for mi in root.get_children():
			if not (mi is MultiMeshInstance3D and str(mi.name).begins_with("k")):
				continue
			var mm := (mi as MultiMeshInstance3D).multimesh
			if mm.mesh == null or mm.mesh.get_aabb().size.length() > 3.0:
				continue
			for i in range(mm.instance_count):
				var x := mm.get_instance_transform(i)
				if x.origin.y < 1.0:
					continue
				for e in list:
					var r: float = (1.7 if e[3] == "pine" or e[3] == "spruce" else 3.4) * float(e[2])
					if Vector2(x.origin.x - e[0], x.origin.z - e[1]).length() < r and x.origin.y < 10.0 * float(e[2]):
						mm.set_instance_transform(i, ZERO)
						break


func _fars(h: Node, out: Array) -> Array:
	# the far trees of this square, one MultiMesh per model, freed with the square
	var per := {}
	for tre in out:
		if not per.has(tre.model):
			per[tre.model] = []
		per[tre.model].append(tre)
	var fars := Node3D.new()
	fars.name = "FarTrees"
	h.add_child(fars)
	for name in per:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = far_meshes[name]
		mm.instance_count = per[name].size()
		for j in range(per[name].size()):
			var tre: Dictionary = per[name][j]
			tre.far = mm
			tre.fi = j
			mm.set_instance_transform(j, _xf(tre))
		var inst := MultiMeshInstance3D.new()
		inst.name = name
		inst.multimesh = mm
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if high else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fars.add_child(inst)
	return out


func _felled(p: Vector3) -> bool:
	if trees_node == null:
		return false
	for f in trees_node.felled:
		if Vector2(f[0] - p.x, f[1] - p.z).length() < 0.45:
			return true
	return false


const ZERO := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

func _update(p: Vector2) -> void:
	var live := {}
	var changed := false
	var nfell: int = trees_node.felled.size() if trees_node else 0
	for h in world.get_children():
		if not h.name.begins_with("T") or h.get_child_count() == 0:
			continue
		var id := h.get_instance_id()
		if not holders.has(id):
			holders[id] = _index(h)
		for tr in holders[id]:
			var d := Vector2(tr.pos.x - p.x, tr.pos.z - p.y).length()
			var gone: bool = nfell > 0 and d < 200.0 and _felled(tr.pos)
			var near: bool = d < NEAR and not gone
			if near:
				live[tr.key] = tr
			var state := 2 if gone else (1 if near else 0)
			if tr.get("state", -1) != state:
				tr.state = state
				changed = true
				if tr.has("far"):
					(tr.far as MultiMesh).set_instance_transform(tr.fi, ZERO if state > 0 else _xf(tr))
	# squares unloaded: forget them
	for id in holders.keys():
		if not is_instance_id_valid(id):
			holders.erase(id)
	if not changed and live.size() == shown.size():
		return
	shown = live
	var per := {}
	for k in live:
		var tr: Dictionary = live[k]
		if not per.has(tr.model):
			per[tr.model] = []
		per[tr.model].append(tr)
	for name in mmi:
		var list: Array = per.get(name, [])
		for inst in mmi[name]:
			var mm: MultiMesh = inst.multimesh
			mm.instance_count = list.size()
			for i in range(list.size()):
				mm.set_instance_transform(i, _xf(list[i]))


## The trunk list trees.gd uses (for felling) sees the folded trees too.
func original(h: Node, i: int):
	return trunk_at.get("%d:%d" % [h.get_instance_id(), i])


## Look again now (a tree was felled).
func refresh() -> void:
	t = 0.0
	last = Vector3(1e9, 0, 0)


func _test() -> void:
	var n := 0
	for name in mmi:
		n += mmi[name][0].multimesh.instance_count
		print("NEARTREES %s: %d standing" % [name, mmi[name][0].multimesh.instance_count])
	print("NEARTREES real trees round you: ", n)
	var nf := 0
	var nh := 0
	for id in holders:
		nh += 1
		for tr in holders[id]:
			if tr.get("state", 0) == 0:
				nf += 1
	print("NEARTREES squares %d, far trees %d" % [nh, nf])
	var t0 := Time.get_ticks_msec()
	for i in range(60):
		await get_tree().process_frame
	print("NEARTREES frame rate: %.1f fps" % (60000.0 / maxf(1.0, Time.get_ticks_msec() - t0)))
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/neartrees.png"))
	get_tree().quit()


## --forestcost: what makes the forest slow, one thing switched off at a time.
func _fps() -> float:
	for i in range(15):
		await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	for i in range(40):
		await get_tree().process_frame
	return 40000.0 / maxf(1.0, Time.get_ticks_msec() - t0)


func forest_cost() -> void:
	await get_tree().create_timer(40.0).timeout
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	print("COST start: %.1f fps" % await _fps())
	print("COST cpu: script %.1f ms, physics %.1f ms, render cpu %.1f ms, render gpu %.1f ms, draw calls %d, triangles %d" % [
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(),
		RenderingServer.viewport_get_measured_render_time_gpu(vp),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	var env: Environment = get_tree().current_scene.get("env")
	print("COST gpu now: ", await _gpu(vp))
	get_viewport().scaling_3d_scale = 0.5
	print("COST gpu at half size: ", await _gpu(vp))
	get_viewport().scaling_3d_scale = 0.75
	env.ssao_enabled = false
	print("COST gpu no AO: ", await _gpu(vp))
	env.ssr_enabled = false
	print("COST gpu no AO, no reflections: ", await _gpu(vp))
	env.glow_enabled = false
	env.fog_enabled = false
	print("COST gpu also no glow, fog: ", await _gpu(vp))
	get_tree().current_scene.get("sun").shadow_enabled = false
	print("COST gpu also no shadows: ", await _gpu(vp))
	get_tree().quit()
	return
	var sun = get_tree().current_scene.get("sun")
	var kinds := ["leaf", "needle", "tuft", "bloom", "lump", "stick", "crown0", "cone0", "trunk", "wheat"]
	if sun:
		sun.shadow_enabled = false
		print("COST no sun shadows: %.1f fps" % await _fps())
		sun.shadow_enabled = true
	for k in kinds:
		var n := 0
		for h in world.get_children():
			for root in h.get_children():
				for mi in root.get_children():
					if mi is MultiMeshInstance3D and (mi.name == k or (k.ends_with("0") and mi.name.begins_with(k.trim_suffix("0")))):
						mi.visible = false
						n += mi.multimesh.instance_count
		print("COST without %s (%d): %.1f fps" % [k, n, await _fps()])
	get_tree().quit()


func _gpu(vp: RID) -> String:
	await _fps()
	return "%.1f ms" % RenderingServer.viewport_get_measured_render_time_gpu(vp)


## The browser game's trees were small shapes (often 4-6 m). Real ones are taller, and
## a broadleaf crown has to start above your head: broadleaf trees 8-13 m, firs 10-17 m,
## taller shapes stay taller.
static func _height(shape_h: float, fir: bool, hsh: int) -> float:
	var vary := float(hsh % 41) / 40.0
	if fir:
		return maxf(shape_h * 1.3, 10.0 + vary * 7.0)
	return maxf(shape_h * 1.3, 8.0 + vary * 5.0)
