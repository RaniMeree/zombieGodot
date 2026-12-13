extends SceneTree
## Takes the browser game's old blocky town trees (trunks, limbs, lumpy crowns, cones)
## out of the baked squares (export_out/baked/*.scn), so scripts/near_trees.gd can
## stand the new trees in their place. The trees come from export_out/town_trees.json
## (tools/export/run_trees.mjs). A triangle goes only when all three corners are inside
## a tree's reach AND it has one of world.js tree()'s colours, so walls, lamps and
## fences beside a tree stay. The squares as they were are kept in baked_orig/ (the
## tool always starts from those, so it can run again).
## godot --headless --path . -s tools/cut_trees.gd

const DIR := "res://export_out/"
const TILE := 120.0
const GX0 := -5040.0
const GZ0 := -3240.0
const COLS := ["#4a3726", "#3e2e20", "#54402c", "#3e3024", "#5a4632", "#d8d4c8", "#2a2622",
	"#2f4a2c", "#38573a", "#40623f", "#2a4430", "#344f36",
	"#3d5a2e", "#4a6a34", "#55743a", "#3a5230", "#5f7a3c",
	"#6a8a3e", "#7a9644", "#8aa04a", "#a8a848",
	"#b8481e", "#c8642a", "#d88a2a", "#a83a22", "#c89a30", "#8a5a2a"]

var pal: Array = []
var mats := {}
var tcache := {}   # colour -> treeish
var tgrid := {}    # 4 m cell -> [[x, z, r2, h], ...] for the square being cut


func _init() -> void:
	for c in COLS:
		pal.append(Color(c))
		pal.append(Color(c).srgb_to_linear())  # joined materials keep their colour in the vertices, linear
	for f in DirAccess.get_files_at(DIR + "mats"):
		var part = JSON.parse_string(FileAccess.get_file_as_string(DIR + "mats/" + f))
		if part is Dictionary:
			mats.merge(part)
	var list = JSON.parse_string(FileAccess.get_file_as_string(DIR + "town_trees.json"))
	# trees by square: "i_j" -> [[x, z, s, kind], ...] (a tree near an edge goes to the squares it reaches)
	var by := {}
	for t in list:
		if str(t[4]) == "dead" or str(t[4]) == "burnt":
			continue  # bare trees stay as they were
		var x := float(t[1])
		var z := float(t[2])
		var s := float(t[3])
		for dx in [-4.0, 4.0]:
			for dz in [-4.0, 4.0]:
				var key := "%d_%d" % [floori((x + dx * s - GX0) / TILE), floori((z + dz * s - GZ0) / TILE)]
				if not by.has(key):
					by[key] = {}
				by[key]["%.2f_%.2f" % [x, z]] = [x, z, s, str(t[4])]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR + "baked_orig"))
	var donef := DIR + "baked_orig/done.txt"
	var done := {}
	if FileAccess.file_exists(donef):
		for l in FileAccess.get_file_as_string(donef).split("\n"):
			done[l] = true
	var log := FileAccess.open(donef, FileAccess.READ_WRITE if FileAccess.file_exists(donef) else FileAccess.WRITE)
	log.seek_end()
	var t0 := Time.get_ticks_msec()
	var files := 0
	var cut := 0
	for file in DirAccess.get_files_at(DIR + "baked"):
		if not file.ends_with(".scn"):
			continue
		var name := file.get_basename()
		var p := name.rfind("_")
		var q := name.rfind("_", p - 1)
		if q < 0:
			continue
		var key := name.substr(q + 1)
		if not by.has(key) or done.has(file):
			continue
		var orig := DIR + "baked_orig/" + file
		if not FileAccess.file_exists(orig):
			DirAccess.copy_absolute(ProjectSettings.globalize_path(DIR + "baked/" + file), ProjectSettings.globalize_path(orig))
		var ps := ResourceLoader.load(orig, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		if ps == null:
			continue
		var root := ps.instantiate() as Node3D
		var trees: Array = (by[key] as Dictionary).values()
		tgrid.clear()
		for t in trees:
			var r := _reach(t)
			for i in range(floori((t[0] - r.x) / 4.0), floori((t[0] + r.x) / 4.0) + 1):
				for j in range(floori((t[1] - r.x) / 4.0), floori((t[1] + r.x) / 4.0) + 1):
					var c := Vector2i(i, j)
					if not tgrid.has(c):
						tgrid[c] = []
					tgrid[c].append([t[0], t[1], r.x * r.x, r.y])
		var n := 0
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			n += _cut(mi as MeshInstance3D, trees)
		if n > 0:
			var out := PackedScene.new()
			out.pack(root)
			ResourceSaver.save(out, DIR + "baked/" + file, ResourceSaver.FLAG_COMPRESS)
			files += 1
			cut += n
		root.free()
		log.store_line(file)
		log.flush()
	print("CUT trees: %d triangles out of %d squares in %d s" % [cut, files, (Time.get_ticks_msec() - t0) / 1000])
	quit()


func _reach(t: Array) -> Vector2:  # [radius, height] of a tree's shapes
	var s: float = t[2]
	match str(t[3]):
		"pine", "spruce":
			return Vector2(1.6 * s, 9.5 * s)
		"birch":
			return Vector2(2.0 * s, 7.0 * s)
		"dead", "burnt":
			return Vector2(2.4 * s, 4.6 * s)
	return Vector2(3.4 * s, 6.5 * s)


func _treeish(c: Color) -> bool:
	var k := c.to_rgba32()
	if tcache.has(k):
		return tcache[k]
	var yes := false
	for p in pal:
		if absf(c.r - p.r) < 0.012 and absf(c.g - p.g) < 0.012 and absf(c.b - p.b) < 0.012:
			yes = true
			break
	tcache[k] = yes
	return yes


func _cut(m: MeshInstance3D, trees: Array) -> int:
	var mesh := m.mesh as ArrayMesh
	if mesh == null:
		return 0
	var ids: Array = m.get_meta("mats", [])
	var xf := m.global_transform if m.is_inside_tree() else _xf(m)
	var out := ArrayMesh.new()
	var removed := 0
	var changed := false
	var new_surfs: Array = []
	for s in range(mesh.get_surface_count()):
		var arr := mesh.surface_get_arrays(s)
		var fmt := mesh.surface_get_format(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cols = arr[Mesh.ARRAY_COLOR]
		var has_c: bool = cols != null and (cols as PackedColorArray).size() == v.size()
		var whole := Color(-1, -1, -1)
		if s < ids.size():
			var d: Dictionary = mats.get(str(ids[s][0]), {})
			if not has_c and d.has("color"):
				whole = Color(str(d.color))
		var whole_ok := whole.r >= 0.0 and _treeish(whole)
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty() or (not has_c and not whole_ok):
			new_surfs.append([arr, fmt, mesh.surface_get_material(s), mesh.surface_get_name(s)])
			continue
		# which corners lie inside a tree's reach
		var inside := PackedByteArray()
		inside.resize(v.size())
		var any := false
		for k in range(v.size()):
			var w := xf * v[k]
			if has_c and not _treeish((cols as PackedColorArray)[k]):
				continue
			if w.y < -0.05:
				continue
			for t in tgrid.get(Vector2i(floori(w.x / 4.0), floori(w.z / 4.0)), []):
				var dx: float = w.x - t[0]
				var dz: float = w.z - t[1]
				if w.y < t[3] and dx * dx + dz * dz < t[2]:
					inside[k] = 1
					any = true
					break
		if not any:
			new_surfs.append([arr, fmt, mesh.surface_get_material(s), mesh.surface_get_name(s)])
			continue
		var keep := PackedInt32Array()
		for k in range(0, idx.size(), 3):
			if inside[idx[k]] == 1 and inside[idx[k + 1]] == 1 and inside[idx[k + 2]] == 1:
				removed += 1
				continue
			keep.append_array([idx[k], idx[k + 1], idx[k + 2]])
		changed = true
		if keep.is_empty():  # keep the surface (meta "mats" counts them): one empty triangle
			keep.append_array([idx[0], idx[0], idx[0]])
		arr[Mesh.ARRAY_INDEX] = keep
		new_surfs.append([arr, fmt, mesh.surface_get_material(s), mesh.surface_get_name(s)])
	if not changed:
		return 0
	for e in new_surfs:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, e[0])
		out.surface_set_material(out.get_surface_count() - 1, e[2])
		out.surface_set_name(out.get_surface_count() - 1, e[3])
	m.mesh = out
	return removed


func _xf(n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t
