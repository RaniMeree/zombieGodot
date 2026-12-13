extends Node3D
## The City's homes, dressed: a porch over some front doors (a gabled one on
## posts with a lamp, or a flat canopy on iron brackets) and a step at every
## front door. (The exported houses already have window frames, sills, gutters
## and downpipes; windows.gd breaks some of their windows.) The houses come from the
## export (export_out/doors/*.json "houses", the browser game's footprints).
## Drawn as one MultiMesh per kind and per 60 m square, so a few draw calls.

const WT = preload("res://scripts/world_tiles.gd")
const CELL := 60.0
const SHOW := 110.0
## What the people left lying on the floors (Poly Haven models, CC0; tools/assets/prep.mjs):
## [file, weight, radius, can tip over]
const CLUTTER := {"box": [0.3, 0.32, true], "trashbag": [0.2, 0.3, false], "chair": [0.2, 0.36, true],
	"bottles": [0.15, 0.2, false], "pillows": [0.15, 0.3, false]}
var aabbs := {}

var mat: StandardMaterial3D
var meshes := {}
var cells := {}   # "kind|i_j" -> Array[Transform3D]
var stats := {"homes": 0, "porches": 0, "clutter": 0}


static func in_city(x: float, z: float) -> bool:
	return absf(x - WT.CITY_AT.x) < 240.0 and absf(z - WT.CITY_AT.y) < 210.0


static func hash2(x: float, z: float, k := 0.0) -> float:
	return fposmod(sin(x * 12.9898 + z * 78.233 + k * 37.719) * 43758.5453, 1.0)


func setup() -> void:
	mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	meshes = {"gable": _gable(), "canopy": _canopy(), "step": _step()}
	var dir := WT.DIR + "doors/"
	if not DirAccess.dir_exists_absolute(dir):
		return
	var houses: Array = []
	var doors := {}
	var seen := {}
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".json"):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string(dir + f))
		if not d is Dictionary:
			continue
		for h in d.get("houses", []):
			var key := "%d_%d" % [roundi(float(h.x0) * 10.0), roundi(float(h.z0) * 10.0)]
			if str(h.label) == "" and in_city(float(h.x0), float(h.z0)) and not seen.has(key):
				seen[key] = true
				houses.append(h)
		for r in d.get("doors", []):
			doors[str(r.id)] = r
	for h in houses:
		var r := Rect2(float(h.x0), float(h.z0), float(h.w), float(h.d))
		stats.homes += 1
		var edge: Array = h.get("edge", [])
		if not edge.is_empty() and doors.has(str(edge[0])):
			var dr: Dictionary = doors[str(edge[0])]
			var p := Vector2(float(dr.x), float(dr.z))
			var nrm := _out(r, p)
			if nrm != Vector2.ZERO:
				var yaw := atan2(nrm.x, nrm.y)  # local +z points out of the wall
				var g := WT.to_godot(p.x, p.y)
				var roll := hash2(p.x, p.y, 1.0)
				_add("step", g, yaw, Vector3.ONE)
				if roll < 0.3:
					_add("gable", g, yaw, Vector3.ONE)
					stats.porches += 1
				elif roll < 0.55:
					_add("canopy", g, yaw, Vector3.ONE)
					stats.porches += 1
	_clutter(houses, doors)
	for key in cells:
		var kind: String = key.get_slice("|", 0)
		var list: Array = cells[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[kind]
		mm.use_colors = not CLUTTER.has(kind)
		mm.instance_count = list.size()
		for k in range(list.size()):
			mm.set_instance_transform(k, list[k])
			if mm.use_colors:
				var pos: Vector3 = list[k].origin
				var patina := hash2(pos.x,pos.z,4.0)
				mm.set_instance_color(k,Color(0.65,0.69,0.63).lerp(Color(1.0,0.96,0.89),patina))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		if not CLUTTER.has(kind):
			mi.material_override = mat
		mi.name = key.replace("|", "_")
		mi.visibility_range_end = 35.0 if CLUTTER.has(kind) else SHOW
		mi.visibility_range_end_margin = 10.0
		var small := kind == "step" or CLUTTER.has(kind)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if small else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
	print("City homes dressed: %d homes, %d porches, %d things left lying inside" % [stats.homes, stats.porches, stats.clutter])


## Which side of the house `p` stands on (the outward normal), or zero when it isn't on an edge.
func _out(r: Rect2, p: Vector2) -> Vector2:
	const T := 0.35
	if p.x < r.position.x - T or p.x > r.end.x + T or p.y < r.position.y - T or p.y > r.end.y + T:
		return Vector2.ZERO
	var best := T
	var n := Vector2.ZERO
	for e in [[absf(p.y - r.position.y), Vector2(0, -1)], [absf(p.y - r.end.y), Vector2(0, 1)],
			[absf(p.x - r.position.x), Vector2(-1, 0)], [absf(p.x - r.end.x), Vector2(1, 0)]]:
		if e[0] < best:
			best = e[0]
			n = e[1]
	return n


func _add(kind: String, at: Vector3, yaw: float, s: Vector3) -> void:
	var key := "%s|%d_%d" % [kind, floori(at.x / CELL), floori(at.z / CELL)]
	if not cells.has(key):
		cells[key] = []
	var b := Basis(Vector3.UP, yaw).scaled_local(s) if s != Vector3.ONE else Basis(Vector3.UP, yaw)
	# The export's doors and windows sit in the middle of a 0.2 m wall: start at its outer face.
	cells[key].append(Transform3D(b, at + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.1)))


# ---------- the pieces (local: the wall at z 0, out is +z, the door's foot at 0) ----------

func _box(st: SurfaceTool, a: Vector3, b: Vector3, col: Color) -> void:
	var p := [Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z),
		Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]
	_quad(st, p[4], p[5], p[6], p[7], col)  # +z
	_quad(st, p[1], p[0], p[3], p[2], col)  # -z
	_quad(st, p[5], p[1], p[2], p[6], col)  # +x
	_quad(st, p[0], p[4], p[7], p[3], col)  # -x
	_quad(st, p[7], p[6], p[2], p[3], col)  # top
	_quad(st, p[0], p[1], p[5], p[4], col)  # bottom


## a b c d counter-clockwise seen from outside.
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	st.set_normal(n)
	for v in [a, c, b, a, d, c]:  # Godot: clockwise is the front
		var wear := smoothstep(0.0, 0.36, v.y)
		st.set_color(col * Color(0.55,0.57,0.49).lerp(Color.WHITE,wear))
		st.add_vertex(v)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.set_normal((b - a).cross(c - a).normalized())
	for v in [a, c, b]:
		st.add_vertex(v)


func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


const PAINT := Color(0.8, 0.79, 0.74)
const SLATE := Color(0.2, 0.21, 0.23)
const STONE := Color(0.62, 0.6, 0.55)


## A gabled porch on two posts: posts, plates, a slate roof, a white gable board.
func _gable() -> Mesh:
	var st := _begin()
	var w := 1.05   # half width at the posts
	var dz := 1.15  # depth
	var y0 := 2.35  # under the beams
	for sx in [-1.0, 1.0]:
		_box(st, Vector3(sx * w - 0.05, 0.0, dz - 0.1), Vector3(sx * w + 0.05, y0, dz), PAINT)             # post
		_box(st, Vector3(sx * w - 0.08, 0.0, dz - 0.13), Vector3(sx * w + 0.08, 0.12, dz + 0.03), STONE)   # its foot
		_box(st, Vector3(sx * w - 0.05, y0, 0.0), Vector3(sx * w + 0.05, y0 + 0.14, dz), PAINT)            # side plate
		# a knee brace from the post to the wall plate
		_box(st, Vector3(sx * w - 0.03, y0 - 0.45, dz - 0.4), Vector3(sx * w + 0.03, y0 - 0.39, dz - 0.1), PAINT)
	_box(st, Vector3(-w - 0.05, y0, dz - 0.12), Vector3(w + 0.05, y0 + 0.16, dz + 0.02), PAINT)  # front beam
	_box(st, Vector3(-w, y0, 0.0), Vector3(w, y0 + 0.14, 0.08), PAINT)                           # wall plate
	# The roof: two slopes with a little thickness, overhanging.
	var e := w + 0.2
	var ye := y0 + 0.16
	var yr := ye + 0.62
	var z1 := dz + 0.18
	for sx in [-1.0, 1.0]:
		var a := Vector3(sx * e, ye, 0.0)
		var b := Vector3(sx * e, ye, z1)
		var c := Vector3(0.0, yr, z1)
		var d := Vector3(0.0, yr, 0.0)
		if sx > 0:
			_quad(st, a, d, c, b, SLATE)
			_quad(st, a + Vector3(0, -0.05, 0), b + Vector3(0, -0.05, 0), c + Vector3(0, -0.05, 0), d + Vector3(0, -0.05, 0), SLATE.lightened(0.15))
		else:
			_quad(st, a, b, c, d, SLATE)
			_quad(st, a + Vector3(0, -0.05, 0), d + Vector3(0, -0.05, 0), c + Vector3(0, -0.05, 0), b + Vector3(0, -0.05, 0), SLATE.lightened(0.15))
	# The gable board (front triangle) and the ridge tile.
	_tri(st, Vector3(-w - 0.05, ye, dz + 0.02), Vector3(w + 0.05, ye, dz + 0.02), Vector3(0, yr - 0.08, dz + 0.02), PAINT)
	_tri(st, Vector3(w + 0.05, ye, dz - 0.0), Vector3(-w - 0.05, ye, dz - 0.0), Vector3(0, yr - 0.08, dz - 0.0), PAINT.darkened(0.2))
	_box(st, Vector3(-0.06, yr - 0.03, 0.0), Vector3(0.06, yr + 0.05, z1 + 0.02), SLATE.darkened(0.2))
	# A lamp beside the door.
	_box(st, Vector3(0.78, 1.95, 0.0), Vector3(0.92, 2.2, 0.14), Color(0.12, 0.12, 0.12))
	_box(st, Vector3(0.8, 1.98, 0.02), Vector3(0.9, 2.16, 0.12), Color(0.85, 0.8, 0.6))
	st.index()
	return st.commit()


## A flat canopy over the door on two iron brackets, lead on top.
func _canopy() -> Mesh:
	var st := _begin()
	var w := 0.95
	var y := 2.32
	_box(st, Vector3(-w, y, 0.0), Vector3(w, y + 0.12, 0.85), PAINT)
	_box(st, Vector3(-w + 0.02, y + 0.12, 0.0), Vector3(w - 0.02, y + 0.16, 0.83), Color(0.32, 0.33, 0.34))
	for sx in [-0.8, 0.8]:
		_box(st, Vector3(sx - 0.025, y - 0.5, 0.0), Vector3(sx + 0.025, y, 0.06), Color(0.1, 0.1, 0.1))
		for k in range(5):  # the diagonal of the bracket, in steps
			var f := float(k) / 5.0
			_box(st, Vector3(sx - 0.02, y - 0.5 + f * 0.45, 0.04 + f * 0.6), Vector3(sx + 0.02, y - 0.42 + f * 0.45, 0.16 + f * 0.6), Color(0.1, 0.1, 0.1))
	st.index()
	return st.commit()


func _step() -> Mesh:
	var st := _begin()
	_box(st, Vector3(-0.75, -0.04, 0.0), Vector3(0.75, 0.1, 0.42), Color(0.5, 0.49, 0.46))
	_box(st, Vector3(-0.6, -0.04, 0.0), Vector3(0.6, 0.11, 0.08), Color(0.42, 0.41, 0.38))  # the threshold
	st.index()
	return st.commit()



# ---------- what was left on the floors ----------

## 2-4 things on the floor of every home, clear of its furniture and walls (the
## export's solid boxes) and of its doors. Seeded by the house, so they never move.
func _clutter(houses: Array, doors: Dictionary) -> void:
	for kind in CLUTTER:
		var m := WT.real_mesh_at("res://assets/props/home/", kind)
		if m == null:
			push_warning("no clutter model " + kind)
			return
		meshes[kind] = m
		aabbs[kind] = m.get_aabb()
	# The solid boxes of the City's squares (walls, furniture), ground floor only, by 2 m square.
	var grid := {}
	for f in DirAccess.get_files_at(WT.DIR):
		if not (f.begins_with("tB_") and f.ends_with(".boxes.json")):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string(WT.DIR + f))
		var list: Array = d if d is Array else (d.get("boxes", []) if d is Dictionary else [])
		for b in list:
			if int(b[5]) != 0:
				continue
			var r := Rect2(float(b[0]), float(b[1]), float(b[2]) - float(b[0]), float(b[3]) - float(b[1]))
			for i in range(floori(r.position.x / 2.0), floori(r.end.x / 2.0) + 1):
				for j in range(floori(r.position.y / 2.0), floori(r.end.y / 2.0) + 1):
					var c := Vector2i(i, j)
					if not grid.has(c):
						grid[c] = []
					grid[c].append(r)
	var total := 0.0
	for k in CLUTTER:
		total += float(CLUTTER[k][0])
	for h in houses:
		var r := Rect2(float(h.x0), float(h.z0), float(h.w), float(h.d)).grow(-0.35)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%d_%d" % [roundi(float(h.x0) * 10.0), roundi(float(h.z0) * 10.0)])
		var dps: Array = []
		for id in h.get("doors", []):
			if doors.has(str(id)):
				dps.append(Vector2(float(doors[str(id)].x), float(doors[str(id)].z)))
		var placed: Array = []
		# Clusters suggest a hurried move, an improvised bed or a drinking spot.
		var motif: Array = [["box","box","trashbag"],["pillows","chair"],["bottles","chair"],[]][rng.randi_range(0,3)]
		var want := rng.randi_range(2, 4)
		for t in range(30):
			if placed.size() >= want:
				break
			var pick := rng.randf() * total
			var kind := ""
			for k in CLUTTER:
				pick -= float(CLUTTER[k][0])
				if pick <= 0.0:
					kind = k
					break
			if placed.size() < motif.size() and t < 14:
				kind = motif[placed.size()]
			if kind == "":
				kind = "box"
			var rad: float = CLUTTER[kind][1]
			var p := Vector2(rng.randf_range(r.position.x + rad, r.end.x - rad), rng.randf_range(r.position.y + rad, r.end.y - rad))
			if _blocked(p, rad, grid, dps, placed):
				continue
			placed.append([p, rad])
			var b := Basis(Vector3.UP, rng.randf() * TAU)
			if CLUTTER[kind][2] and rng.randf() < 0.5:
				b = b * Basis(Vector3.RIGHT, PI / 2.0 * (1.0 if rng.randf() < 0.5 else -1.0))  # knocked over
			var bb: AABB = Transform3D(b, Vector3.ZERO) * (aabbs[kind] as AABB)
			var g := WT.to_godot(p.x, p.y)
			g.y = 0.02 - bb.position.y
			var key := "%s|%d_%d" % [kind, floori(g.x / CELL), floori(g.z / CELL)]
			if not cells.has(key):
				cells[key] = []
			cells[key].append(Transform3D(b, g))
			stats.clutter += 1


func _blocked(p: Vector2, rad: float, grid: Dictionary, dps: Array, placed: Array) -> bool:
	for dp in dps:
		if p.distance_to(dp) < 1.4:
			return true
	for q in placed:
		if p.distance_to(q[0]) < rad + float(q[1]) + 0.15:
			return true
	var c := Vector2i(floori(p.x / 2.0), floori(p.y / 2.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for br in grid.get(c + Vector2i(i, j), []):
				if (br as Rect2).grow(rad + 0.05).has_point(p):
					return true
	return false
