extends Node3D
## Real scanned trees round you (Poly Haven, CC0). The countryside squares draw their
## trees as simple shapes (a trunk with lumpy crowns or fir cones); within NEAR metres
## of you those are folded away and a real tree stands in each one's place instead, a
## fir where the shape had cones, a broadleaf tree otherwise, as tall as the shape was.
## Further out the simple shapes stay: real trees everywhere would be far too much for
## a laptop. A felled tree (trees.gd) stays felled.

const PARTS := ["trunk", "stick", "crown0", "crown1", "crown2", "crown3", "cone0", "cone1", "cone2", "leaf", "needle", "fruit"]
const OFF := Vector3(2063.0, 0.0, -1163.0)
var NEAR := 30.0
const CELL := 2.0
const WT = preload("res://scripts/world_tiles.gd")
## The scanned fir thinned this far looks like a bare pole: firs keep their simple cones for now.
const MODELS := {"broad": ["tree_broad", "tree_broad2"], "fir": []}

var player: Node3D
var world: Node3D
var trees_node
var meshes := {}        # model name -> [ArrayMesh, height, base offset]
var mmi := {}           # model name -> MultiMeshInstance3D
var holders := {}       # holder instance id -> Array of trees: {pos, s, h, kind, model, yaw, parts:[[mm, i, Transform3D]]}
var shown := {}         # "hid:idx" -> true while its real tree stands
var trunk_at := {}      # "hid:idx" -> the trunk's own transform (trees.gd fells by it)
var t := 0.0
var last := Vector3(1e9, 0, 0)


func setup(p) -> void:
	player = p
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--near="):
			NEAR = float(a.substr(7))
	world = get_tree().get_first_node_in_group("world")
	trees_node = get_tree().get_first_node_in_group("trees")
	for kind in MODELS:
		for name in MODELS[kind]:
			var m: ArrayMesh = WT.real_mesh_at("res://assets/nature/", name)
			if m == null:
				continue
			for s in range(m.get_surface_count()):
				var mat := m.surface_get_material(s) as StandardMaterial3D
				if mat and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					mat = mat.duplicate()
					mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					mat.alpha_scissor_threshold = 0.5
					mat.cull_mode = BaseMaterial3D.CULL_DISABLED
					mat.backlight_enabled = true  # sun through the leaves
					mat.backlight = Color(0.25, 0.3, 0.15)
					m.surface_set_material(s, mat)
			var a := m.get_aabb()
			meshes[name] = [m, a.size.y, a.position.y, Vector2(a.get_center().x, a.get_center().z)]
			# the wood casts shadows; the leaves only when --high (a laptop cannot afford it)
			var wood := ArrayMesh.new()
			var leaf := ArrayMesh.new()
			for sidx in range(m.get_surface_count()):
				var mat := m.surface_get_material(sidx) as StandardMaterial3D
				var dst := leaf if mat and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else wood
				dst.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, m.surface_get_arrays(sidx))
				dst.surface_set_material(dst.get_surface_count() - 1, mat)
			var insts: Array = []
			for part in [[wood, true], [leaf, "--high" in OS.get_cmdline_user_args()]]:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = part[0]
				var inst := MultiMeshInstance3D.new()
				inst.name = name
				inst.multimesh = mm
				inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part[1] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(inst)
				insts.append(inst)
			mmi[name] = insts
	if "--forestcost" in OS.get_cmdline_user_args():
		forest_cost()
	if "--neartrees" in OS.get_cmdline_user_args():
		get_tree().create_timer(45.0).timeout.connect(_test)


func _process(dt: float) -> void:
	if world == null or player == null or meshes.is_empty():
		return
	t -= dt
	var g: Vector3 = player.global_position - OFF
	if t > 0.0 and g.distance_to(last) < 4.0:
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


## Every tree in a square, once: its parts (found by distance to its trunk), its kind
## and height.
func _index(h: Node) -> Array:
	var out: Array = []
	var tr := _mm(h, "trunk")
	if tr == null:
		return out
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
			continue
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
		var names: Array = MODELS["fir" if fir else "broad"].filter(func(n): return meshes.has(n))
		if names.is_empty():
			continue
		trunk_at["%d:%d" % [h.get_instance_id(), i]] = x
		out.append({"pos": x.origin, "h": maxf(hgt, 3.0), "model": names[hsh % names.size()], "yaw": float(hsh % 628) / 100.0, "parts": parts, "key": "%d:%d" % [h.get_instance_id(), i]})
	return out


func _felled(p: Vector3) -> bool:
	if trees_node == null:
		return false
	for f in trees_node.felled:
		if Vector2(f[0] - p.x, f[1] - p.z).length() < 0.45:
			return true
	return false


func _update(p: Vector2) -> void:
	var live := {}
	for h in world.get_children():
		if not h.name.begins_with("T") or h.get_child_count() == 0:
			continue
		var id := h.get_instance_id()
		if not holders.has(id):
			holders[id] = _index(h)
		for tr in holders[id]:
			var d := Vector2(tr.pos.x - p.x, tr.pos.z - p.y).length()
			var near := d < NEAR and not _felled(tr.pos)
			if near:
				live[tr.key] = tr
				if not shown.has(tr.key):
					for e in tr.parts:
						var x: Transform3D = e[2]
						x.basis = Basis().scaled(Vector3.ZERO)
						(e[0] as MultiMesh).set_instance_transform(e[1], x)
			elif shown.has(tr.key):
				if not _felled(tr.pos):
					for e in tr.parts:
						(e[0] as MultiMesh).set_instance_transform(e[1], e[2])
	# squares unloaded: forget them
	for id in holders.keys():
		if not is_instance_id_valid(id):
			holders.erase(id)
	shown = live
	var per := {}
	for k in live:
		var tr: Dictionary = live[k]
		if not per.has(tr.model):
			per[tr.model] = []
		per[tr.model].append(tr)
	for name in mmi:
		var list: Array = per.get(name, [])
		var info: Array = meshes[name]
		for inst in mmi[name]:
			var mm: MultiMesh = inst.multimesh
			mm.instance_count = list.size()
			for i in range(list.size()):
				var tr: Dictionary = list[i]
				var k: float = tr.h / float(info[1])
				var b := Basis(Vector3.UP, tr.yaw).scaled(Vector3.ONE * k)
				var c: Vector2 = info[3]
				var o: Vector3 = OFF + tr.pos - b * Vector3(c.x, info[2], c.y)
				mm.set_instance_transform(i, Transform3D(b, o))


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
