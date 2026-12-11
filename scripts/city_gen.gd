extends RefCounted
## Builds the City slice (stage 1 blockout): streets, six blocks of tall packed
## buildings with alleys (through alleys and dead ends), courtyards, the police
## station plot on the main avenue, and a closed ring of buildings round the edge.
## Everything is seeded, so the same seed always gives the same city.

const FLOOR_H := 3.2
const GROUND_H := 4.0

# Street centre lines and widths. Avenue = z 0 (20 m wide).
const XS := [[-140.0, 12.0], [-46.0, 12.0], [46.0, 12.0], [140.0, 12.0]]
const ZS := [[-110.0, 12.0], [0.0, 20.0], [110.0, 12.0]]
const RING_IN := Vector2(146.0, 116.0)  # inner edge of the outer ring of buildings
const RING_DEPTH := 20.0

var rng := RandomNumberGenerator.new()
var root: Node3D
var mat_build: StandardMaterial3D
var mat_flat: StandardMaterial3D
var alleys: Array = []     # Rect2 (x, z) of every alley gap
var dead_ends: Array = []  # Rect2 of the dead-end alleys only
var count := 0


func build(seed_val: int = 1928) -> Node3D:
	rng.seed = seed_val
	root = Node3D.new()
	root.name = "City"
	_materials()
	_ground()
	for i in range(XS.size() - 1):
		for j in range(ZS.size() - 1):
			var x0: float = XS[i][0] + XS[i][1] / 2.0
			var x1: float = XS[i + 1][0] - XS[i + 1][1] / 2.0
			var z0: float = ZS[j][0] + ZS[j][1] / 2.0
			var z1: float = ZS[j + 1][0] - ZS[j + 1][1] / 2.0
			_block(Rect2(x0, z0, x1 - x0, z1 - z0), i, j)
	_outer_ring()
	root.set_meta("alleys", alleys)
	root.set_meta("dead_ends", dead_ends)
	root.set_meta("buildings", count)
	return root


func _materials() -> void:
	mat_build = StandardMaterial3D.new()
	mat_build.vertex_color_use_as_albedo = true
	mat_build.roughness = 0.95
	mat_flat = StandardMaterial3D.new()
	mat_flat.vertex_color_use_as_albedo = true
	mat_flat.roughness = 1.0


# ---------- mesh helpers ----------

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color, off: Vector3) -> void:
	# Godot draws clockwise triangles as front faces: flip when the triangle is
	# counter-clockwise seen from the side the normal points to.
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for v in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		var w: Vector3 = v + off
		var uv: Vector2
		if absf(n.y) > 0.5:
			uv = Vector2(w.x, w.z)
		elif absf(n.x) > 0.5:
			uv = Vector2(w.z, -w.y)
		else:
			uv = Vector2(w.x, -w.y)
		st.set_uv(uv / 4.0)
		st.add_vertex(v)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, off: Vector3) -> void:
	_tri(st, a, b, c, n, col, off)
	_tri(st, a, c, d, n, col, off)


## Adds a box with its minimum corner at p0. No bottom face.
func _box(st: SurfaceTool, p0: Vector3, s: Vector3, col: Color, off := Vector3.ZERO) -> void:
	var p1 := p0 + s
	var top := col.lightened(0.08)
	_quad(st, Vector3(p0.x, p1.y, p0.z), Vector3(p1.x, p1.y, p0.z), Vector3(p1.x, p1.y, p1.z), Vector3(p0.x, p1.y, p1.z), Vector3.UP, top, off)
	_quad(st, Vector3(p0.x, p0.y, p1.z), Vector3(p1.x, p0.y, p1.z), Vector3(p1.x, p1.y, p1.z), Vector3(p0.x, p1.y, p1.z), Vector3.BACK, col, off)
	_quad(st, Vector3(p0.x, p0.y, p0.z), Vector3(p1.x, p0.y, p0.z), Vector3(p1.x, p1.y, p0.z), Vector3(p0.x, p1.y, p0.z), Vector3.FORWARD, col, off)
	_quad(st, Vector3(p1.x, p0.y, p0.z), Vector3(p1.x, p0.y, p1.z), Vector3(p1.x, p1.y, p1.z), Vector3(p1.x, p1.y, p0.z), Vector3.RIGHT, col.darkened(0.06), off)
	_quad(st, Vector3(p0.x, p0.y, p0.z), Vector3(p0.x, p0.y, p1.z), Vector3(p0.x, p1.y, p1.z), Vector3(p0.x, p1.y, p0.z), Vector3.LEFT, col.darkened(0.06), off)


func _grey() -> Color:
	var v := rng.randf_range(0.30, 0.52)
	var tint := rng.randf_range(-0.03, 0.03)
	return Color(v + tint, v, v - tint)


# ---------- ground ----------

func _ground() -> void:
	var g := StaticBody3D.new()
	g.name = "Ground"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var e := Vector2(RING_IN.x + RING_DEPTH + 20.0, RING_IN.y + RING_DEPTH + 20.0)
	_quad(st, Vector3(-e.x, 0, -e.y), Vector3(e.x, 0, -e.y), Vector3(e.x, 0, e.y), Vector3(-e.x, 0, e.y), Vector3.UP, Color(0.16, 0.16, 0.17), Vector3.ZERO)
	# Avenue centre line, dashed.
	var x := -RING_IN.x
	while x < RING_IN.x:
		_quad(st, Vector3(x, 0.01, -0.08), Vector3(x + 3.0, 0.01, -0.08), Vector3(x + 3.0, 0.01, 0.08), Vector3(x, 0.01, 0.08), Vector3.UP, Color(0.55, 0.52, 0.42), Vector3.ZERO)
		x += 7.0
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat_flat
	g.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(e.x * 2.0, 1.0, e.y * 2.0)
	cs.shape = bs
	cs.position.y = -0.5
	g.add_child(cs)
	root.add_child(g)


## A flat slab (pavement, plaza). Visual only: the player walks over it.
func _slab(parent: Node3D, r: Rect2, h: float, col: Color, label: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(r.position.x, 0, r.position.y), Vector3(r.size.x, h, r.size.y), col)
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = st.commit()
	mi.material_override = mat_flat
	parent.add_child(mi)


# ---------- buildings ----------

func _floors_h(floors: int) -> float:
	return GROUND_H + (floors - 1) * FLOOR_H


## One building: a merged mesh, a box collider and a box occluder.
func _building(parent: Node3D, r: Rect2, h: float, col: Color, label: String) -> StaticBody3D:
	count += 1
	var body := StaticBody3D.new()
	body.name = "%s_%d" % [label, count]
	var c := Vector3(r.position.x + r.size.x / 2.0, 0, r.position.y + r.size.y / 2.0)
	body.position = c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := r.size.x / 2.0
	var hz := r.size.y / 2.0
	_box(st, Vector3(-hx, 0, -hz), Vector3(r.size.x, h, r.size.y), col, c)
	if h > 6.0:
		# Darker ground-floor band (shop fronts) and a roof parapet, for scale.
		_box(st, Vector3(-hx - 0.08, 0, -hz - 0.08), Vector3(r.size.x + 0.16, GROUND_H - 0.4, r.size.y + 0.16), col.darkened(0.35), c)
		_box(st, Vector3(-hx - 0.15, GROUND_H - 0.4, -hz - 0.15), Vector3(r.size.x + 0.3, 0.4, r.size.y + 0.3), col.lightened(0.1), c)
		_box(st, Vector3(-hx - 0.1, h, -hz - 0.1), Vector3(r.size.x + 0.2, 0.9, r.size.y + 0.2), col.darkened(0.1), c)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat_build
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(r.size.x, h, r.size.y)
	cs.shape = bs
	cs.position.y = h / 2.0
	body.add_child(cs)
	if h > 6.0:
		var occ := OccluderInstance3D.new()
		var bo := BoxOccluder3D.new()
		bo.size = Vector3(maxf(r.size.x - 0.4, 0.5), h - 0.2, maxf(r.size.y - 0.4, 0.5))
		occ.occluder = bo
		occ.position.y = h / 2.0
		body.add_child(occ)
	parent.add_child(body)
	return body


func _hits(r: Rect2, reserved: Array) -> bool:
	for q in reserved:
		if r.intersects(q):
			return true
	return false


func _block(br: Rect2, bi: int, bj: int) -> void:
	var blk := Node3D.new()
	blk.name = "Block_%d_%d" % [bi, bj]
	root.add_child(blk)
	_slab(blk, br, 0.12, Color(0.34, 0.34, 0.33), "Pavement")
	var L := br.grow(-3.0)
	var D := rng.randf_range(14.0, 18.0)
	var reserved: Array = []
	if bi == 1 and bj == 1:
		_police(blk, L, reserved)
	# Perimeter strips: north and south run the full width, west and east fill between.
	var strips := [
		{"r": Rect2(L.position.x, L.position.y, L.size.x, D), "ax": 0, "side": -1},
		{"r": Rect2(L.position.x, L.end.y - D, L.size.x, D), "ax": 0, "side": 1},
		{"r": Rect2(L.position.x, L.position.y + D, D, L.size.y - 2.0 * D), "ax": 1, "side": -1},
		{"r": Rect2(L.end.x - D, L.position.y + D, D, L.size.y - 2.0 * D), "ax": 1, "side": 1},
	]
	# Two sides always get an alley right through to the courtyard.
	var order := [0, 1, 2, 3]
	for k in range(3, 0, -1):
		var m := rng.randi_range(0, k)
		var t = order[k]
		order[k] = order[m]
		order[m] = t
	for si in range(4):
		_strip(blk, strips[si], si == order[0] or si == order[1], reserved)
	# Courtyard: one or two low sheds/garages, leaving 4 m lanes round them.
	var inner := Rect2(L.position.x + D, L.position.y + D, L.size.x - 2.0 * D, L.size.y - 2.0 * D).grow(-4.0)
	for n in range(rng.randi_range(1, 2)):
		if inner.size.x < 8.0 or inner.size.y < 8.0:
			break
		var w := rng.randf_range(6.0, minf(12.0, inner.size.x))
		var d := rng.randf_range(6.0, minf(14.0, inner.size.y))
		var r := Rect2(rng.randf_range(inner.position.x, inner.end.x - w), rng.randf_range(inner.position.y, inner.end.y - d), w, d)
		if _hits(r, reserved):
			continue
		reserved.append(r.grow(3.0))
		_building(blk, r, _floors_h(rng.randi_range(1, 2)), _grey().darkened(0.1), "Shed")


func _strip(blk: Node3D, s: Dictionary, force: bool, reserved: Array) -> void:
	var r: Rect2 = s.r
	var ax: int = s.ax
	var side: int = s.side
	var length := r.size.x if ax == 0 else r.size.y
	var depth := r.size.y if ax == 0 else r.size.x
	var lo := (depth + 2.0) if ax == 0 else 2.0  # keep gaps out of the corner buildings
	var hi := length - lo - 4.5
	var gaps: Array = []
	if hi > lo:
		if force:
			gaps.append({"t": rng.randf_range(lo, hi), "w": rng.randf_range(3.4, 4.5), "dead": false})
		for k in range(rng.randi_range(0, 2)):
			var t := rng.randf_range(lo, hi)
			var ok := true
			for g in gaps:
				if absf(g.t - t) < 12.0:
					ok = false
			if ok:
				gaps.append({"t": t, "w": rng.randf_range(2.8, 4.0), "dead": rng.randf() < 0.7})
	gaps.sort_custom(func(a, b): return a.t < b.t)
	var a := 0.0
	for g in gaps:
		_fill(blk, r, ax, a, g.t, reserved)
		_gap(blk, r, ax, side, g, reserved)
		a = g.t + g.w
	_fill(blk, r, ax, a, length, reserved)


func _sub(r: Rect2, ax: int, t0: float, t1: float) -> Rect2:
	if ax == 0:
		return Rect2(r.position.x + t0, r.position.y, t1 - t0, r.size.y)
	return Rect2(r.position.x, r.position.y + t0, r.size.x, t1 - t0)


func _fill(blk: Node3D, r: Rect2, ax: int, a: float, b: float, reserved: Array) -> void:
	var t := a
	while b - t > 0.05:
		var w := rng.randf_range(10.0, 22.0)
		if b - (t + w) < 8.0:
			w = b - t
		var br := _sub(r, ax, t, t + w)
		var floors := rng.randi_range(5, 12)
		if not _hits(br, reserved):
			_building(blk, br, _floors_h(floors), _grey(), "Bldg")
		t += w


func _gap(blk: Node3D, r: Rect2, ax: int, side: int, g: Dictionary, reserved: Array) -> void:
	var gr := _sub(r, ax, g.t, g.t + g.w)
	if _hits(gr, reserved):
		return
	alleys.append(gr)
	if not g.dead:
		return
	dead_ends.append(gr)
	# A one-floor annex closes the courtyard end of the alley.
	var wall: Rect2
	if ax == 0:
		wall = Rect2(gr.position.x, gr.end.y - 4.0, gr.size.x, 4.0) if side < 0 else Rect2(gr.position.x, gr.position.y, gr.size.x, 4.0)
	else:
		wall = Rect2(gr.end.x - 4.0, gr.position.y, 4.0, gr.size.y) if side < 0 else Rect2(gr.position.x, gr.position.y, 4.0, gr.size.y)
	_building(blk, wall, 4.6, _grey().darkened(0.2), "DeadEnd")


func _police(blk: Node3D, L: Rect2, reserved: Array) -> void:
	# Corner plot on the avenue: a 12 m plaza in front, a big 4-floor station.
	var plot := Rect2(L.position.x, L.position.y, 50.0, 46.0)
	reserved.append(plot)
	_slab(blk, Rect2(plot.position.x, plot.position.y, plot.size.x, 12.0), 0.18, Color(0.42, 0.41, 0.39), "PolicePlaza")
	var st := _building(blk, Rect2(plot.position.x + 2.0, plot.position.y + 12.0, 46.0, 32.0), _floors_h(4), Color(0.27, 0.30, 0.36), "PoliceStation")
	st.set_meta("kind", "police")


func _outer_ring() -> void:
	var ring := Node3D.new()
	ring.name = "OuterRing"
	root.add_child(ring)
	var ox := RING_IN.x + RING_DEPTH
	var oz := RING_IN.y + RING_DEPTH
	var sides := [
		Rect2(-ox, -oz, ox * 2.0, RING_DEPTH),
		Rect2(-ox, RING_IN.y, ox * 2.0, RING_DEPTH),
		Rect2(-ox, -RING_IN.y, RING_DEPTH, RING_IN.y * 2.0),
		Rect2(RING_IN.x, -RING_IN.y, RING_DEPTH, RING_IN.y * 2.0),
	]
	for k in range(4):
		var r: Rect2 = sides[k]
		var ax := 0 if k < 2 else 1
		var length := r.size.x if ax == 0 else r.size.y
		var t := 0.0
		while length - t > 0.05:
			var w := rng.randf_range(12.0, 24.0)
			if length - (t + w) < 8.0:
				w = length - t
			_building(ring, _sub(r, ax, t, t + w), _floors_h(rng.randi_range(6, 14)), _grey().darkened(0.05), "Ring")
			t += w
