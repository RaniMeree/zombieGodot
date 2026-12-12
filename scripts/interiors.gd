extends RefCounted
## Walk-in interiors: the ground floor of the police station and a few messy
## flats on the main street. Called by city_gen.gd while it builds the city.
##
## Everything is placed in world coordinates (meshes sit at the origin). Each
## interior is built in a local frame: u runs along the street face, v runs from
## the front wall into the building. Walls are boxes with door gaps and lintels.

const P := "res://assets/props/"

var g  # the city generator (city_gen.gd)
var irng := RandomNumberGenerator.new()  # its own sequence, so the city layout never moves
var mat_wall: StandardMaterial3D
var mat_floor: StandardMaterial3D
var mat_furn: StandardMaterial3D
var mat_panel_cold: StandardMaterial3D
var mat_panel_red: StandardMaterial3D
var mat_panel_warm: StandardMaterial3D

var rects: Array = []   # Rect2 footprint of every interior
var views: Array = []   # [name, eye, target] for the screenshot views
var spawns := {}        # name -> [position, yaw]
var flats := 0

# The interior being built.
var node: Node3D
var body: StaticBody3D
var st_w: SurfaceTool  # walls and ceilings
var st_f: SurfaceTool  # floors
var st_x: SurfaceTool  # furniture and clutter
var fx0 := 0.0         # local frame: world = (fx0 + u, y, fz0 + fs * v)
var fz0 := 0.0
var fs := 1.0


func _init(gen) -> void:
	g = gen
	irng.seed = 4242
	mat_wall = StandardMaterial3D.new()
	mat_wall.albedo_texture = load("res://assets/tex/painted_plaster_wall_diff_1k.jpg")
	mat_wall.vertex_color_use_as_albedo = true
	mat_wall.roughness = 0.85
	mat_wall.uv1_scale = Vector3(1.4, 1.4, 1)
	mat_floor = StandardMaterial3D.new()
	mat_floor.albedo_texture = load("res://assets/tex/brushed_concrete_diff_1k.jpg")
	mat_floor.vertex_color_use_as_albedo = true
	mat_floor.roughness = 0.45
	mat_floor.uv1_scale = Vector3(2, 2, 1)
	mat_furn = StandardMaterial3D.new()
	mat_furn.vertex_color_use_as_albedo = true
	mat_furn.roughness = 0.75
	mat_panel_cold = _emissive(Color(0.75, 0.85, 1.0), 2.5)
	mat_panel_red = _emissive(Color(1.0, 0.12, 0.08), 3.0)
	mat_panel_warm = _emissive(Color(1.0, 0.7, 0.4), 2.5)


func _emissive(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m


## True when p (x, z) is within d metres of an interior. Street and alley
## lamps near one stay dark: their light has no shadows and would leak in.
func near(p: Vector2, d: float) -> bool:
	for r in rects:
		if (r as Rect2).grow(d).has_point(p):
			return true
	return false


# ---------- building blocks ----------

func _begin(name: String) -> void:
	node = Node3D.new()
	node.name = name
	body = StaticBody3D.new()
	body.name = "Walls"
	node.add_child(body)
	st_w = SurfaceTool.new()
	st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_f = SurfaceTool.new()
	st_f.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_x = SurfaceTool.new()
	st_x.begin(Mesh.PRIMITIVE_TRIANGLES)


func _finish(parent: Node3D) -> void:
	for pair in [[st_w, mat_wall, "Rooms"], [st_f, mat_floor, "Floor"], [st_x, mat_furn, "Furniture"]]:
		var mi := MeshInstance3D.new()
		mi.name = pair[2]
		mi.mesh = (pair[0] as SurfaceTool).commit()
		mi.material_override = pair[1]
		mi.visibility_range_end = 50.0  # only drawn when you are close enough to look in
		node.add_child(mi)
	parent.add_child(node)


func _frame(x0: float, z0: float, s: float) -> void:
	fx0 = x0
	fz0 = z0
	fs = s


func _p(u: float, y: float, v: float) -> Vector3:
	return Vector3(fx0 + u, y, fz0 + fs * v)


func _p2(u: float, v: float) -> Vector2:
	return Vector2(fx0 + u, fz0 + fs * v)


func _col(center: Vector3, size: Vector3, basis := Basis()) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = Transform3D(basis, center)
	body.add_child(cs)


## Axis-aligned box in world space (minimum corner p).
func _ab(st: SurfaceTool, p: Vector3, s: Vector3, col: Color, collide := false) -> void:
	g._box(st, p, s, col)
	if collide:
		_col(p + s / 2.0, s)


## Axis-aligned box in the local frame: u, v, y of one corner and the sizes.
func _lb(st: SurfaceTool, u: float, y: float, v: float, su: float, sy: float, sv: float, col: Color, collide := false) -> void:
	var a := _p(u, y, v)
	var b := _p(u + su, y, v + sv)
	_ab(st, Vector3(minf(a.x, b.x), y, minf(a.z, b.z)), Vector3(absf(b.x - a.x), sy, absf(b.z - a.z)), col, collide)


## A face looking down (ceilings, the underside of lintels).
func _under(st: SurfaceTool, p: Vector3, sx: float, sz: float, col: Color) -> void:
	g._quad(st, p, p + Vector3(sx, 0, 0), p + Vector3(sx, 0, sz), p + Vector3(0, 0, sz), Vector3.DOWN, col, Vector3.ZERO)


## A box of size s turned and tilted by the transform xf (centre at xf.origin).
func _ob(st: SurfaceTool, xf: Transform3D, s: Vector3, col: Color, collide := false) -> void:
	var h := s / 2.0
	var axes := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	for ai in range(3):
		var ax: Vector3 = axes[ai]
		var u: Vector3 = axes[(ai + 1) % 3]
		var v: Vector3 = axes[(ai + 2) % 3]
		for sg in [-1.0, 1.0]:
			var pts := []
			for k in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
				pts.append(xf * ((ax * sg + u * k[0] + v * k[1]) * h))
			var n: Vector3 = (xf.basis * (ax * sg)).normalized()
			g._quad(st, pts[0], pts[1], pts[2], pts[3], n, col, Vector3.ZERO)
	if collide:
		_col(xf.origin, s, xf.basis)


## Local-frame version: centre (u, y, v), turned by yaw, tipped by tilt about its own x axis.
func _lob(st: SurfaceTool, u: float, y: float, v: float, s: Vector3, yaw: float, col: Color, collide := false, tilt := 0.0) -> void:
	var b := Basis(Vector3.UP, yaw * fs) * Basis(Vector3.RIGHT, tilt)
	_ob(st, Transform3D(b, _p(u, y, v)), s, col, collide)


## A wall from a to b (world x, z; along x or along z) centred on that line,
## t thick and h high, with door gaps [from, to] measured from a. A lintel
## closes each gap above the given height.
func _wall(a: Vector2, b: Vector2, t: float, h: float, gaps: Array, col: Color, lintel := 2.2,
		st: SurfaceTool = null, off := Vector3.ZERO, collide := true) -> void:
	if st == null:
		st = st_w
	var along_x := absf(a.y - b.y) < 0.001
	var s0 := minf(a.x, b.x) if along_x else minf(a.y, b.y)
	var s1 := maxf(a.x, b.x) if along_x else maxf(a.y, b.y)
	var flip := (b.x < a.x) if along_x else (b.y < a.y)
	var line := a.y if along_x else a.x
	var gs := []
	for gp in gaps:
		if flip:
			gs.append([s1 - float(gp[1]), s1 - float(gp[0])])
		else:
			gs.append([s0 + float(gp[0]), s0 + float(gp[1])])
	gs.sort_custom(func(p, q): return p[0] < q[0])
	var cur := s0
	for gp in gs:
		_seg(st, off, collide, along_x, line, t, cur, gp[0], 0.0, h, col)
		_seg(st, off, collide, along_x, line, t, gp[0], gp[1], lintel, h, col)
		cur = gp[1]
	_seg(st, off, collide, along_x, line, t, cur, s1, 0.0, h, col)


func _seg(st: SurfaceTool, off: Vector3, collide: bool, along_x: bool, line: float, t: float,
		r0: float, r1: float, y0: float, y1: float, col: Color) -> void:
	if r1 - r0 < 0.01 or y1 - y0 < 0.01:
		return
	var p: Vector3
	var s: Vector3
	if along_x:
		p = Vector3(r0, y0, line - t / 2.0)
		s = Vector3(r1 - r0, y1 - y0, t)
	else:
		p = Vector3(line - t / 2.0, y0, r0)
		s = Vector3(t, y1 - y0, r1 - r0)
	g._box(st, p - off, s, col, off)
	if y0 > 0.0:
		_under(st, p - off, s.x, s.z, col)
	if collide:
		_col(p + s / 2.0, s)


## An outside wall in the local frame, from (u0, v0) to (u1, v1), with its outer
## face on that line and `inward` (local u, v) pointing into the building. The
## inner part is plaster (interior mesh); a thin outer skin uses the city's
## building material so the street side looks like the rest of the town.
func _outer(u0: float, v0: float, u1: float, v1: float, inward: Vector2, t: float, h: float, gaps: Array,
		col_in: Color, lintel: float, ext: SurfaceTool, ext_off: Vector3, ext_col: Color,
		plinth := Color(0, 0, 0, 0)) -> void:
	var skin := 0.05
	var iw := Vector2(inward.x, inward.y * fs)  # world direction
	var a := _p2(u0, v0)
	var b := _p2(u1, v1)
	var din := skin + (t - skin) / 2.0
	_wall(a + iw * din, b + iw * din, t - skin, h, gaps, col_in, lintel)
	_wall(a + iw * (skin / 2.0), b + iw * (skin / 2.0), skin, h, gaps, ext_col, lintel, ext, ext_off, false)
	if plinth.a > 0.0:
		_wall(a - iw * 0.03, b - iw * 0.03, 0.1, 0.9, gaps, plinth, 2.0, ext, ext_off, false)


func _ceiling(r: Rect2, y: float, col: Color) -> void:
	_under(st_w, Vector3(r.position.x, y, r.position.y), r.size.x, r.size.y, col)


func _floor(r: Rect2, col: Color) -> void:
	_ab(st_f, Vector3(r.position.x, 0.0, r.position.y), Vector3(r.size.x, 0.15, r.size.y), col, true)


## A ceiling light with its fitting; fail > 0 makes it flicker and drop out.
func _light(u: float, v: float, y: float, col: Color, energy: float, rng_m: float, fail: float, panel: Material) -> void:
	var l: OmniLight3D = preload("res://scripts/flicker.gd").new()
	l.name = "CeilingLight"
	l.position = _p(u, y, v)
	l.light_color = col
	l.light_energy = energy
	l.set("energy", energy)
	l.set("fail", fail)
	l.omni_range = rng_m
	l.omni_attenuation = 1.2
	l.distance_fade_enabled = true
	l.distance_fade_begin = 35.0
	l.distance_fade_length = 15.0
	var fit := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.1, 0.05, 0.22) if panel != mat_panel_warm else Vector3(0.14, 0.18, 0.14)
	fit.mesh = bm
	fit.material_override = panel
	fit.position = Vector3(0, 0.08, 0)
	fit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.add_child(fit)
	node.add_child(l)
	g.lit += 1


# ---------- furniture ----------

func _rough(c: Color, k := 0.08) -> Color:
	var f := irng.randf_range(1.0 - k, 1.0 + k)
	return Color(c.r * f, c.g * f, c.b * f)


func _spot(u: float, v: float, kind: String, label: String) -> void:
	g.spot(_p(u, 0.0, v), kind, label)


func _desk(u: float, v: float, yaw: float, col: Color, tipped := false) -> void:
	var s := Vector3(1.6, 0.76, 0.8)
	if tipped:
		_lob(st_x, u, 0.15 + 0.4, v, s, yaw, col, true, PI / 2.0)
	else:
		_lob(st_x, u, 0.15 + 0.38, v, s, yaw, col, true)
		_lob(st_x, u, 0.15 + 0.775, v, Vector3(1.66, 0.03, 0.84), yaw, col.lightened(0.15))


func _chair(u: float, v: float, yaw: float, fallen := false) -> void:
	var col := _rough(Color(0.16, 0.15, 0.14))
	var b := Basis(Vector3.UP, yaw * fs)
	var base := _p(u, 0.15, v)
	if fallen:
		b = b * Basis(Vector3.RIGHT, -PI / 2.0)
		base.y += 0.22
	var xf := Transform3D(b, base)
	_ob(st_x, xf * Transform3D(Basis(), Vector3(0, 0.23, 0)), Vector3(0.44, 0.46, 0.44), col)
	_ob(st_x, xf * Transform3D(Basis(), Vector3(0, 0.72, -0.2)), Vector3(0.44, 0.52, 0.05), col)


func _cabinet(u: float, v: float, yaw: float, tipped := false) -> void:
	var col := _rough(Color(0.3, 0.32, 0.31))
	if tipped:
		_lob(st_x, u, 0.15 + 0.3, v, Vector3(0.5, 1.3, 0.6), yaw, col, true, PI / 2.0)
	else:
		_lob(st_x, u, 0.15 + 0.65, v, Vector3(0.5, 1.3, 0.6), yaw, col, true)


func _papers(u0: float, v0: float, u1: float, v1: float, n: int) -> void:
	for k in range(n):
		var c := Color(0.78, 0.76, 0.68) if irng.randf() < 0.8 else Color(0.62, 0.6, 0.5)
		_lob(st_x, irng.randf_range(u0, u1), 0.152 + k * 0.0004, irng.randf_range(v0, v1),
				Vector3(0.21, 0.003, 0.3), irng.randf() * TAU, c)


func _clothes(u0: float, v0: float, u1: float, v1: float, n: int) -> void:
	var cols := [Color(0.25, 0.27, 0.35), Color(0.4, 0.12, 0.1), Color(0.5, 0.48, 0.42), Color(0.12, 0.12, 0.13), Color(0.2, 0.3, 0.22)]
	for k in range(n):
		_lob(st_x, irng.randf_range(u0, u1), 0.17, irng.randf_range(v0, v1),
				Vector3(irng.randf_range(0.4, 0.7), 0.04, irng.randf_range(0.3, 0.6)), irng.randf() * TAU, cols[irng.randi_range(0, 4)])


func _prop(path: String, u: float, v: float, yaw: float, s := 1.0, collide := false) -> void:
	g._prop(path, _p(u, 0.15, v), yaw * fs, s, collide, 60.0)


func _blood(u: float, v: float) -> void:
	_prop(P + "Blood_%d.gltf" % irng.randi_range(1, 3), u, v, irng.randf() * TAU, irng.randf_range(0.6, 1.0))


# ---------- the police station ----------

## The station on footprint r (front on the min-z side, facing the avenue):
## ground floor walk-in, the floors above a solid shell with windows.
func police(parent: Node3D, r: Rect2, h: float, wall_col: Color) -> StaticBody3D:
	g.count += 1
	_begin("PoliceStation")
	rects.append(r)
	_frame(r.position.x, r.position.y, 1.0)
	var W := r.size.x  # 48
	var D := r.size.y  # 30
	var ch := 3.6       # ground floor ceiling
	var ext := SurfaceTool.new()
	ext.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The shell above the ground floor: windows, cornice, parapet.
	g._box(ext, _p(0, ch, 0), Vector3(W, h - ch, D), g._code(wall_col, 1, true))
	g._box(ext, _p(-0.15, ch, -0.15), Vector3(W + 0.3, 0.4, D + 0.3), g._code(wall_col.lightened(0.1), 1, false))
	g._box(ext, _p(-0.1, h, -0.1), Vector3(W + 0.2, 0.9, D + 0.2), g._code(wall_col.darkened(0.1), 1, false))
	_col(_p(W / 2.0, (ch + h) / 2.0, D / 2.0), Vector3(W, h - ch, D))
	var occ := OccluderInstance3D.new()
	var bo := BoxOccluder3D.new()
	bo.size = Vector3(W - 0.4, h - ch - 0.2, D - 0.4)
	occ.occluder = bo
	occ.position = _p(W / 2.0, (ch + h) / 2.0, D / 2.0)
	node.add_child(occ)
	for sx in [0.2, W - 0.2]:  # the side walls have no doors, so they can hide what is behind
		var so := OccluderInstance3D.new()
		var sb := BoxOccluder3D.new()
		sb.size = Vector3(0.3, ch - 0.1, D - 0.4)
		so.occluder = sb
		so.position = _p(sx, ch / 2.0, D / 2.0)
		node.add_child(so)
	var band: Color = g._code(wall_col.darkened(0.3), 1, false)
	var cp := Color(0.46, 0.52, 0.47)   # institutional green-grey
	var cg := Color(0.5, 0.5, 0.5)      # cells
	var T := 0.2
	# Outside walls: front door (double, 3.6 m) and a back door to the alley.
	_outer(0, 0, W, 0, Vector2(0, 1), 0.35, ch, [[22.2, 25.8]], cp, 2.9, ext, Vector3.ZERO, band)
	_outer(0, D, W, D, Vector2(0, -1), 0.35, ch, [[30.0, 31.2]], cp, 2.2, ext, Vector3.ZERO, band)
	_outer(0, 0, 0, D, Vector2(1, 0), 0.35, ch, [], cp, 2.2, ext, Vector3.ZERO, band)
	_outer(W, 0, W, D, Vector2(-1, 0), 0.35, ch, [], cp, 2.2, ext, Vector3.ZERO, band)
	var emi := MeshInstance3D.new()
	emi.name = "Shell"
	emi.mesh = ext.commit()
	emi.material_override = g.mat_build
	node.add_child(emi)
	_floor(r, Color(0.36, 0.35, 0.33))
	_ceiling(r, ch, Color(0.55, 0.55, 0.52))
	# Rooms. Front: two offices | lobby | records. Corridor. Back: cells | squad room | armoury.
	_wall(_p2(8, 0), _p2(8, 12), T, ch, [], cp)
	_wall(_p2(16, 0), _p2(16, 12), T, ch, [[8.0, 9.2]], cp)
	_wall(_p2(32, 0), _p2(32, 12), T, ch, [[8.0, 9.2]], cp)
	_wall(_p2(0, 12), _p2(W, 12), T, ch, [[3.0, 4.2], [11.0, 12.2], [21.0, 27.0], [40.0, 41.2]], cp, 2.4)
	_wall(_p2(0, 15), _p2(W, 15), T, ch, [[6.0, 7.2], [24.0, 26.4], [41.0, 42.2]], cp, 2.4)
	_wall(_p2(15, 15), _p2(15, D), T, ch, [], cp)
	_wall(_p2(36, 15), _p2(36, D), T, ch, [[11.0, 12.2]], cp)
	_wall(_p2(5, 22), _p2(5, D), T, ch, [], cg)
	_wall(_p2(10, 22), _p2(10, D), T, ch, [], cg)
	_police_doors()
	_police_lobby()
	_police_offices()
	_police_records()
	_police_corridor()
	_police_cells()
	_police_squad()
	_police_armoury()
	_light(24.0, 6.0, ch - 0.1, Color(0.8, 0.88, 1.0), 0.9, 10.0, 0.06, mat_panel_cold)
	_light(10.0, 13.5, ch - 0.1, Color(0.8, 0.88, 1.0), 0.8, 9.0, 0.45, mat_panel_cold)
	_light(7.5, 18.5, ch - 0.1, Color(0.8, 0.88, 1.0), 0.5, 8.0, 0.25, mat_panel_cold)
	_light(26.0, 22.0, ch - 0.15, Color(1.0, 0.15, 0.1), 1.3, 12.0, 0.0, mat_panel_red)
	_finish(parent)
	spawns["police"] = [_p(24.0, 0.6, -9.0), PI]
	views.append(["police_lobby", _p(24.0, 1.7, 1.0), _p(24.0, 1.0, 12.0)])
	views.append(["police_records", _p(32.6, 1.7, 0.8), _p(46.0, 0.6, 10.0)])
	views.append(["police_corridor", _p(1.2, 1.7, 13.5), _p(47.0, 1.4, 13.5)])
	views.append(["police_cells", _p(14.2, 1.7, 16.0), _p(2.0, 1.0, 26.0)])
	views.append(["police_squad", _p(16.0, 1.8, 16.0), _p(34.0, 0.8, 28.0)])
	body.set_meta("kind", "police")
	return body


func _police_doors() -> void:
	# The glass front doors, forced open inwards.
	var col := Color(0.05, 0.055, 0.06)
	for side in [[22.2, 1.0, -1.25], [25.8, -1.0, 1.25]]:
		var hinge := _p(side[0], 0.15 + 1.42, 0.35)
		var b := Basis(Vector3.UP, side[2])
		_ob(st_x, Transform3D(b, hinge + b * Vector3(0.9 * side[1], 0, 0)), Vector3(1.8, 2.84, 0.06), col, true)


func _police_lobby() -> void:
	var wood := Color(0.24, 0.17, 0.11)
	_lb(st_x, 19.0, 0.15, 7.0, 10.0, 0.95, 0.7, wood, true)           # front desk
	_lb(st_x, 28.3, 0.15, 7.7, 0.7, 0.95, 2.5, wood, true)
	_lb(st_x, 18.9, 1.1, 6.95, 10.2, 0.05, 0.8, wood.lightened(0.2))
	_lb(st_x, 17.0, 0.15, 2.0, 0.5, 0.45, 4.0, Color(0.2, 0.2, 0.22), true)   # benches
	_lb(st_x, 30.5, 0.15, 2.0, 0.5, 0.45, 4.0, Color(0.2, 0.2, 0.22), true)
	_lb(st_x, 16.1, 1.2, 2.0, 0.04, 1.1, 2.6, Color(0.45, 0.33, 0.2))          # notice board
	for k in range(9):
		_lb(st_x, 16.14, irng.randf_range(1.3, 2.1), 2.1 + k * 0.27, 0.01, 0.28, 0.2, Color(0.75, 0.73, 0.66))
	# A barricade that did not hold: planks by the door, chairs thrown about.
	for k in range(7):
		var u := 21.0 + irng.randf_range(0.0, 1.0) if k < 4 else 26.8 + irng.randf_range(0.0, 1.0)
		_lob(st_x, u, 0.6, irng.randf_range(1.0, 2.0), Vector3(0.18, 2.0, 0.04), irng.randf_range(-0.6, 0.6), Color(0.3, 0.22, 0.14), false, irng.randf_range(-0.7, 0.7))
	_chair(20.0, 4.5, 0.4, true)
	_chair(25.5, 9.5, 2.1)
	_chair(27.0, 4.0, 1.0, true)
	_prop(P + "TrashBag_1.gltf", 18.0, 10.5, 0.3)
	_prop(P + "TrashBag_2.gltf", 30.5, 10.0, 1.2)
	_prop(P + "CinderBlock.gltf", 21.5, 2.6, 0.7)
	_blood(24.0, 5.0)
	_blood(23.0, 10.4)
	_papers(18.0, 3.0, 30.0, 11.5, 35)
	# Chapter 1 (quest.gd): the other half of the tourist map on the front desk, the duty board.
	_sp("c1_map2", 21.5, 1.17, 7.3)
	_sp("c1_duty", 16.3, 1.35, 3.3)


func _police_offices() -> void:
	var wood := Color(0.27, 0.2, 0.13)
	_desk(4.0, 4.0, 0.0, wood)
	_spot(4.0, 4.0, "office", "Desk")
	_chair(4.0, 5.0, PI + 0.3)
	_cabinet(0.75, 8.0, PI / 2.0)
	_cabinet(0.75, 9.0, PI / 2.0)
	_spot(0.75, 8.5, "office", "Filing cabinets")
	_cabinet(1.5, 10.6, 0.3, true)
	_desk(12.0, 4.6, 0.35, wood)
	_spot(12.0, 4.6, "office", "Desk")
	_spot(15.25, 2.5, "office", "Filing cabinets")
	_chair(11.0, 6.4, 0.0, true)
	_cabinet(15.25, 2.0, -PI / 2.0)
	_cabinet(15.25, 3.0, -PI / 2.0, false)
	_prop(P + "TrashBag_1.gltf", 9.2, 10.8, 0.0)
	# Chapter 1: Chief Ward's computer on the first desk, Sgt. Hale's lighter on the second.
	_lob(st_x, 4.0, 0.15 + 0.79 + 0.2, 3.8, Vector3(0.5, 0.36, 0.06), 0.0, Color(0.1, 0.1, 0.11))
	_lob(st_x, 4.0, 0.15 + 0.8, 4.1, Vector3(0.45, 0.02, 0.16), 0.0, Color(0.15, 0.15, 0.16))
	_sp("c1_chief", 4.0, 0.95, 4.0)
	_sp("c1_lighter", 12.3, 0.95, 4.4)
	_blood(12.5, 9.0)
	_papers(0.6, 0.6, 7.7, 11.6, 28)
	_papers(8.3, 0.6, 15.7, 11.6, 28)


func _police_records() -> void:
	var col := Color(0.28, 0.3, 0.3)
	for v in [2.2, 5.0, 7.8]:
		if v == 5.0:
			_lb(st_x, 34.5, 0.15, v, 6.0, 2.2, 0.45, col, true)
			# The rest of this row came down across the aisle.
			_lob(st_x, 43.75, 0.15 + 0.23, v + 1.1, Vector3(5.5, 2.2, 0.45), 0.04, col, true, -PI / 2.0 + 0.05)
		else:
			_lb(st_x, 34.5, 0.15, v, 12.0, 2.2, 0.45, col, true)
		# Boxes of files on the shelves.
		for u in range(0, 24):
			if irng.randf() < 0.55 and not (v == 5.0 and u >= 12):
				_lb(st_x, 34.55 + u * 0.5, 0.15 + irng.randi_range(0, 2) * 0.72 + 0.05, v - 0.05, 0.42, 0.3, 0.12, Color(0.5, 0.42, 0.3))
	for k in range(6):
		_lob(st_x, irng.randf_range(34.0, 46.5), 0.3, irng.randf_range(3.0, 11.0), Vector3(0.42, 0.3, 0.32), irng.randf() * TAU, Color(0.5, 0.42, 0.3))
	_papers(32.6, 0.6, 47.4, 11.6, 90)


func _police_corridor() -> void:
	_cabinet(19.0, 14.4, 0.2, true)
	_prop(P + "TrashBag_2.gltf", 33.0, 13.8, 0.5)
	_prop(P + "Barrel.gltf", 46.6, 13.5, 0.0, 1.0, true)
	_blood(9.0, 13.4)
	_blood(15.5, 13.6)
	_blood(29.0, 13.3)
	_papers(0.6, 12.2, 47.4, 14.8, 25)


func _police_cells() -> void:
	var metal := Color(0.17, 0.18, 0.19)
	# Bars along the front of the three cells; the third cell door hangs open.
	var u := 0.45
	while u < 14.9:
		if u < 11.5 or u > 12.5:
			_lb(st_x, u, 0.15, 21.98, 0.04, 3.3, 0.04, metal)
		u += 0.17
	for run in [[0.35, 11.5], [12.5, 14.9]]:
		for y in [0.2, 1.2, 3.35]:
			_lb(st_x, run[0], y, 21.97, run[1] - run[0], 0.06, 0.06, metal)
		_col(_p((run[0] + run[1]) / 2.0, 1.8, 22.0), Vector3(run[1] - run[0], 3.6, 0.12))
	var hinge := _p(12.5, 0.15, 22.0)
	var b := Basis(Vector3.UP, -1.75)
	for k in range(6):
		_ob(st_x, Transform3D(b, hinge + b * Vector3(-0.1 - k * 0.17, 1.6, 0)), Vector3(0.04, 3.1, 0.04), metal)
	for y in [0.3, 1.6, 3.0]:
		_ob(st_x, Transform3D(b, hinge + b * Vector3(-0.5, y, 0)), Vector3(1.0, 0.06, 0.06), metal)
	for c in range(3):
		var cu := c * 5.0
		_lb(st_x, cu + 0.6, 0.15, 28.8, 2.0, 0.45, 0.8, Color(0.22, 0.22, 0.23), true)   # bunk
		_lb(st_x, cu + 0.62, 0.6, 28.85, 1.96, 0.12, 0.7, Color(0.42, 0.38, 0.3))       # mattress
		_lb(st_x, cu + 4.05, 0.15, 29.0, 0.4, 0.45, 0.55, Color(0.55, 0.56, 0.55), true) # toilet
	_blood(7.5, 25.5)
	_blood(12.0, 27.0)
	_clothes(10.5, 23.0, 14.5, 28.5, 3)
	_prop(P + "TrashBag_1.gltf", 2.0, 17.0, 0.0)


func _police_squad() -> void:
	var wood := Color(0.25, 0.19, 0.13)
	for i in range(4):
		for row in range(2):
			var u := 18.5 + i * 4.2
			var v := 19.5 + row * 5.0
			if i == 2 and row == 1:
				_desk(u, v, 0.5, wood, true)
				_chair(u + 1.0, v + 1.2, 2.5, true)
			else:
				_desk(u, v, irng.randf_range(-0.15, 0.15), wood)
				_spot(u, v, "office", "Desk")
				_chair(u + irng.randf_range(-0.4, 0.4), v + 0.9, PI + irng.randf_range(-0.6, 0.6), irng.randf() < 0.3)
	_lb(st_x, 15.12, 1.0, 18.0, 0.04, 1.2, 4.0, Color(0.72, 0.73, 0.7))   # whiteboard
	for k in range(6):  # lockers along the armoury wall
		_lb(st_x, 35.35, 0.15, 16.0 + k * 0.62, 0.5, 1.9, 0.58, _rough(Color(0.26, 0.3, 0.33)), true)
		_spot(35.6, 16.29 + k * 0.62, "police", "Locker")
	_prop(P + "Couch.gltf", 33.0, 28.6, PI, 1.0, true)
	_desk(29.2, 29.3, 0.0, wood, true)   # shoved against the back wall by the door
	_prop(P + "TrashBag_1.gltf", 17.0, 28.8, 0.4)
	_prop(P + "TrashBag_2.gltf", 16.4, 28.0, 2.0)
	_blood(25.0, 22.5)
	_blood(31.0, 27.5)
	_papers(15.5, 15.6, 35.5, 29.5, 45)


func _police_armoury() -> void:
	var dark := Color(0.14, 0.15, 0.15)
	for k in range(4):  # empty gun racks on the far wall
		var v := 16.5 + k * 3.2
		_lb(st_x, 47.3, 0.7, v, 0.05, 1.6, 2.6, dark, true)
		_spot(47.0, v + 1.3, "gunrack", "Gun rack")
		for y in [1.0, 1.7]:
			_lb(st_x, 46.95, y, v, 0.35, 0.04, 2.6, dark)
	_lb(st_x, 39.0, 0.15, 20.5, 3.0, 0.85, 1.2, Color(0.3, 0.31, 0.3), true)   # metal table
	for k in range(5):
		_lob(st_x, irng.randf_range(37.0, 46.0), 0.3, irng.randf_range(17.0, 29.0), Vector3(0.5, 0.3, 0.3), irng.randf() * TAU, Color(0.22, 0.25, 0.16))
	for k in range(5):  # lockers by the corridor wall
		_lb(st_x, 36.6 + k * 0.62, 0.15, 15.3, 0.58, 1.9, 0.5, _rough(Color(0.24, 0.27, 0.3)), true)
		_spot(36.89 + k * 0.62, 15.55, "police", "Locker")
	_blood(42.0, 25.0)


# ---------- flats ----------

## A ground-floor flat inside house hr: the front door faces the avenue.
## ext/ext_off: the street block's building mesh; codes: wall and plinth colours.
func flat(parent: Node3D, hr: Rect2, h: float, front_min_z: bool, ext: SurfaceTool, ext_off: Vector3,
		wall_code: Color, plinth_code: Color) -> void:
	flats += 1
	var k := flats
	_begin("Flat_%d" % k)
	rects.append(hr)
	if front_min_z:
		_frame(hr.position.x, hr.position.y, 1.0)
	else:
		_frame(hr.position.x, hr.end.y, -1.0)
	var W := hr.size.x
	var D := hr.size.y
	var ch := 3.0
	# Upper floors: solid, with windows.
	g._box(ext, Vector3(hr.position.x, ch, hr.position.y) - ext_off, Vector3(W, h - ch, D), wall_code, ext_off)
	_col(Vector3(hr.get_center().x, (ch + h) / 2.0, hr.get_center().y), Vector3(W, h - ch, D))
	var occ := OccluderInstance3D.new()
	var bo := BoxOccluder3D.new()
	bo.size = Vector3(maxf(W - 0.3, 0.5), h - ch - 0.2, maxf(D - 0.3, 0.5))
	occ.occluder = bo
	occ.position = Vector3(hr.get_center().x, (ch + h) / 2.0, hr.get_center().y)
	node.add_child(occ)
	var paper: Color = [Color(0.55, 0.5, 0.38), Color(0.42, 0.47, 0.44), Color(0.5, 0.42, 0.4)][k % 3]  # old wallpaper
	var door := W * 0.7
	_outer(0, 0, W, 0, Vector2(0, 1), 0.25, ch, [[door, door + 1.0]], paper, 2.2, ext, ext_off, wall_code, plinth_code)
	_outer(0, D, W, D, Vector2(0, -1), 0.25, ch, [], paper, 2.2, ext, ext_off, wall_code, plinth_code)
	_outer(0, 0, 0, D, Vector2(1, 0), 0.25, ch, [], paper, 2.2, ext, ext_off, wall_code, plinth_code)
	_outer(W, 0, W, D, Vector2(-1, 0), 0.25, ch, [], paper, 2.2, ext, ext_off, wall_code, plinth_code)
	_floor(hr, Color(0.36, 0.27, 0.19))
	_ceiling(hr, ch, Color(0.6, 0.58, 0.52))
	var dm := clampf(D * 0.55, 3.5, D - 3.0)  # living room depth
	var wb := W * 0.6                          # bedroom | bathroom
	_wall(_p2(0, dm), _p2(W, dm), 0.15, ch, [[W * 0.25 - 0.5, W * 0.25 + 0.5], [wb + 0.35, wb + 1.15]], paper)
	_wall(_p2(wb, dm), _p2(wb, D), 0.15, ch, [], Color(0.58, 0.62, 0.64))
	# Living room and kitchen.
	_prop(P + "Couch.gltf", 1.0, dm * 0.45, PI / 2.0 + irng.randf_range(-0.3, 0.3), 1.0, true)
	_lob(st_x, 2.3, 0.15 + 0.2, dm * 0.45, Vector3(0.6, 0.4, 1.1), irng.randf_range(-0.4, 0.4), Color(0.3, 0.22, 0.15), true)
	_lb(st_x, 1.2, 0.15, 0.3, 1.2, 0.5, 0.4, Color(0.2, 0.15, 0.1), true)     # TV stand
	if k % 2 == 0:
		_lob(st_x, 1.8, 0.15 + 0.06, 1.2, Vector3(0.9, 0.6, 0.12), 0.4, Color(0.06, 0.06, 0.07), false, PI / 2.0)  # TV on the floor
	else:
		_lb(st_x, 1.35, 0.65, 0.4, 0.9, 0.55, 0.12, Color(0.06, 0.06, 0.07))
	var cu := W - 0.85
	_lb(st_x, cu, 0.15, 1.5, 0.6, 0.85, dm - 2.4, Color(0.42, 0.4, 0.36), true)         # kitchen counter
	_spot(cu + 0.3, 1.5 + (dm - 2.4) / 2.0, "kitchen", "Kitchen cupboards")
	_lb(st_x, cu - 0.02, 1.0, 1.48, 0.64, 0.04, dm - 2.36, Color(0.3, 0.3, 0.3))
	_lb(st_x, W - 0.6, 1.6, 1.5, 0.35, 0.7, dm - 2.4, Color(0.45, 0.42, 0.38))         # wall cupboards
	_lb(st_x, cu - 0.1, 0.15, dm - 0.85, 0.7, 1.8, 0.7, Color(0.6, 0.6, 0.58), true)    # fridge
	_spot(cu + 0.25, dm - 0.5, "fridge", "Fridge")
	_lob(st_x, W * 0.5, 0.15 + 0.375, dm * 0.6, Vector3(1.2, 0.75, 0.8), irng.randf_range(-0.3, 0.3), Color(0.3, 0.21, 0.14), true)
	_chair(W * 0.5 - 0.3, dm * 0.6 + 0.7, PI)
	_chair(W * 0.5 + 0.5, dm * 0.6 - 0.8, 0.3, true)
	_papers(0.4, 0.4, W - 1.0, dm - 0.3, 10)
	_clothes(0.4, 0.5, W - 1.0, dm - 0.3, 4)
	_prop(P + "TrashBag_%d.gltf" % (1 + k % 2), W - 1.2, 0.8, irng.randf() * TAU)
	_prop(P + "TrashBag_1.gltf", 0.8, dm - 0.6, irng.randf() * TAU)
	# Bedroom.
	var bv := D - 2.3
	_lb(st_x, 0.4, 0.15, bv, 1.6, 0.35, 2.0, Color(0.25, 0.18, 0.12), true)            # bed
	_lb(st_x, 0.42, 0.5, bv + 0.02, 1.56, 0.2, 1.96, Color(0.55, 0.53, 0.47))          # mattress
	_spot(1.2, bv + 1.0, "bed", "Bed")
	_lob(st_x, 1.3, 0.73, bv + 0.9, Vector3(1.4, 0.06, 1.2), irng.randf_range(-0.4, 0.4), [Color(0.3, 0.12, 0.1), Color(0.2, 0.25, 0.35), Color(0.35, 0.33, 0.2)][k % 3])
	_lb(st_x, wb - 0.7, 0.15, dm + 0.5, 0.6, 2.0, 1.2, Color(0.28, 0.2, 0.13), true)    # wardrobe
	_spot(wb - 0.4, dm + 1.1, "wardrobe", "Wardrobe")
	_spot(0.6, dm + 0.9, "wardrobe", "Chest of drawers")
	_lob(st_x, 0.6, 0.15 + 0.25, dm + 0.9, Vector3(1.0, 0.8, 0.5), 0.2, Color(0.3, 0.22, 0.14), true, PI / 2.0)  # chest of drawers, knocked over
	_clothes(0.4, dm + 0.3, wb - 0.3, D - 0.3, 6)
	# Bathroom.
	_lb(st_x, W - 0.95, 0.15, D - 1.95, 0.75, 0.55, 1.7, Color(0.7, 0.7, 0.68), true)  # bath
	_lb(st_x, wb + 0.3, 0.15, D - 0.75, 0.4, 0.45, 0.55, Color(0.72, 0.72, 0.7), true)  # toilet
	_lb(st_x, wb + 0.25, 0.15, dm + 1.4, 0.45, 0.85, 0.5, Color(0.7, 0.7, 0.68), true)  # basin
	_spot(wb + 0.47, dm + 1.65, "medcab", "Bathroom cabinet")
	if k != 2:
		_blood(wb + 0.9, dm + 1.0)
	if k == 1:
		_blood(W * 0.4, dm * 0.4)
		_light(W * 0.45, dm * 0.5, ch - 0.25, Color(1.0, 0.72, 0.45), 0.7, 7.0, 0.3, mat_panel_warm)
	elif k == 3:
		_light(W * 0.3, (dm + D) / 2.0, ch - 0.25, Color(1.0, 0.72, 0.45), 0.5, 6.0, 0.0, mat_panel_warm)
	_finish(parent)
	var yaw := PI if fs > 0.0 else 0.0
	spawns["flat%d" % k] = [_p(door + 0.5, 0.6, -2.5), yaw]
	if k == 1:
		spawns["flat"] = spawns["flat1"]
	views.append(["flat%d_living" % k, _p(door + 0.5, 1.7, 0.35), _p(W * 0.25, 0.7, dm - 0.4)])
	views.append(["flat%d_bedroom" % k, _p(W * 0.25, 1.7, dm - 0.5), _p(W * 0.3, 0.6, D - 0.8)])


# ---------- chapter 1's buildings in the City (quest.js: The Broadcast) ----------
# Each records where its story things sit (`story`: pickup id -> world position, the
# height being the top of the desk or table) for quest.gd, and the hotel bed is where
# the chapter starts.

var story := {}


func _sp(id: String, u: float, y: float, v: float) -> void:
	story[id] = _p(u, y, v)


## The common shell: a walk-in ground floor ch high under solid floors to h, outside
## walls with the given door gaps (front: v = 0, back: v = D).
func _shell(name: String, parent_r: Rect2, front_min_z: bool, h: float, ch: float, wall_col: Color, inner: Color,
		front_gaps: Array, back_gaps: Array, lintel := 2.4) -> SurfaceTool:
	g.count += 1
	_begin(name)
	rects.append(parent_r)
	if front_min_z:
		_frame(parent_r.position.x, parent_r.position.y, 1.0)
	else:
		_frame(parent_r.position.x, parent_r.end.y, -1.0)
	var W := parent_r.size.x
	var D := parent_r.size.y
	var ext := SurfaceTool.new()
	ext.begin(Mesh.PRIMITIVE_TRIANGLES)
	if h > ch + 0.1:
		var c := parent_r.get_center()
		g._box(ext, Vector3(parent_r.position.x, ch, parent_r.position.y), Vector3(W, h - ch, D), g._code(wall_col, 1, true))
		g._box(ext, Vector3(parent_r.position.x - 0.15, ch, parent_r.position.y - 0.15), Vector3(W + 0.3, 0.4, D + 0.3), g._code(wall_col.lightened(0.1), 1, false))
		_col(Vector3(c.x, (ch + h) / 2.0, c.y), Vector3(W, h - ch, D))
		var occ := OccluderInstance3D.new()
		var bo := BoxOccluder3D.new()
		bo.size = Vector3(W - 0.4, h - ch - 0.2, D - 0.4)
		occ.occluder = bo
		occ.position = Vector3(c.x, (ch + h) / 2.0, c.y)
		node.add_child(occ)
	else:  # one storey: a flat roof
		g._box(ext, Vector3(parent_r.position.x - 0.1, ch, parent_r.position.y - 0.1), Vector3(W + 0.2, 0.35, D + 0.2), g._code(wall_col.darkened(0.15), 1, false))
	var band: Color = g._code(wall_col.darkened(0.3), 1, false)
	_outer(0, 0, W, 0, Vector2(0, 1), 0.35, ch, front_gaps, inner, lintel, ext, Vector3.ZERO, band)
	_outer(0, D, W, D, Vector2(0, -1), 0.35, ch, back_gaps, inner, 2.2, ext, Vector3.ZERO, band)
	_outer(0, 0, 0, D, Vector2(1, 0), 0.35, ch, [], inner, 2.2, ext, Vector3.ZERO, band)
	_outer(W, 0, W, D, Vector2(-1, 0), 0.35, ch, [], inner, 2.2, ext, Vector3.ZERO, band)
	_floor(parent_r, Color(0.36, 0.35, 0.33))
	_ceiling(parent_r, ch, Color(0.58, 0.57, 0.53))
	return ext


func _shell_done(ext: SurfaceTool, parent: Node3D) -> void:
	var emi := MeshInstance3D.new()
	emi.name = "Shell"
	emi.mesh = ext.commit()
	emi.material_override = g.mat_build
	node.add_child(emi)
	_finish(parent)


func _bed(u: float, v: float, yaw: float, slept := false) -> void:
	var frame := Color(0.3, 0.22, 0.15)
	_lob(st_x, u, 0.15 + 0.22, v, Vector3(1.5, 0.44, 2.05), yaw, frame, true)
	_lob(st_x, u, 0.15 + 0.5, v, Vector3(1.42, 0.14, 1.95), yaw, Color(0.78, 0.76, 0.7))
	var b := Basis(Vector3.UP, yaw * fs)
	_ob(st_x, Transform3D(b, _p(u, 0.15 + 0.62, v) + b * Vector3(0, 0, -0.75)), Vector3(1.1, 0.12, 0.4), Color(0.85, 0.85, 0.82))
	if slept:  # the duvet thrown back
		_ob(st_x, Transform3D(b * Basis(Vector3.UP, 0.3), _p(u, 0.15 + 0.62, v) + b * Vector3(0.2, 0, 0.45)), Vector3(1.3, 0.08, 1.0), Color(0.55, 0.12, 0.12))
	else:
		_ob(st_x, Transform3D(b, _p(u, 0.15 + 0.62, v) + b * Vector3(0, 0, 0.3)), Vector3(1.44, 0.08, 1.3), Color(0.55, 0.12, 0.12))
	_ob(st_x, Transform3D(b, _p(u, 0.15 + 0.6, v) + b * Vector3(0, 0, -1.04)), Vector3(1.6, 1.2, 0.08), frame.darkened(0.2))  # the headboard


func _table(u: float, v: float, su: float, sv: float, col: Color) -> void:
	_lb(st_x, u - su / 2.0, 0.15 + 0.72, v - sv / 2.0, su, 0.04, sv, col, true)
	for k in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
		_lb(st_x, u + k[0] * (su / 2.0 - 0.06) - 0.03, 0.15, v + k[1] * (sv / 2.0 - 0.06) - 0.03, 0.06, 0.72, 0.06, col.darkened(0.2))


## PREMIER HOTEL: the lobby (reception desk, sofas) at the front, a corridor, and
## three guest rooms at the back. Room 12 is yours: you barricaded it last night
## and woke there (the chapter's start); the emergency radio is on its table.
func hotel(parent: Node3D, r: Rect2, h: float, wall_col: Color, front_min_z: bool) -> void:
	var W := r.size.x  # 30
	var D := r.size.y  # 20
	var ch := 3.6
	var paper := Color(0.55, 0.48, 0.38)
	var ext := _shell("PremierHotel", r, front_min_z, h, ch, wall_col, paper, [[W / 2.0 - 1.6, W / 2.0 + 1.6]], [[W - 3.0, W - 1.8]])
	var T := 0.18
	var wood := Color(0.3, 0.19, 0.12)
	_wall(_p2(0, 10), _p2(W, 10), T, ch, [[W / 2.0 - 2.0, W / 2.0 + 2.0]], paper, 2.6)  # lobby | corridor
	_wall(_p2(0, 12.4), _p2(W, 12.4), T, ch, [[4.0, 5.0], [14.0, 15.0], [24.0, 25.0], [W - 3.0, W - 1.8]], paper)  # the room doors
	_wall(_p2(10, 12.4), _p2(10, D), T, ch, [], paper)
	_wall(_p2(20, 12.4), _p2(20, D), T, ch, [], paper)
	# Lobby: the reception desk on the left, sofas on the right, a rug, the lift (dead).
	_lb(st_x, 3.0, 0.15, 5.5, 7.0, 1.05, 0.8, wood, true)
	_lb(st_x, 2.9, 1.2, 5.45, 7.2, 0.05, 0.9, wood.lightened(0.25))
	_lb(st_x, 2.0, 0.15, 8.6, 9.0, 2.2, 0.5, wood.darkened(0.2), true)  # key boxes on the wall behind
	for k in range(14):
		_lb(st_x, 2.3 + k * 0.6, 1.4, 8.55, 0.4, 0.4, 0.04, Color(0.5, 0.4, 0.25))
	_sp("c1_map1", 5.0, 1.25, 5.85)
	_spot(6.0, 6.3, "office", "Reception desk")
	_prop(P + "Couch.gltf", 21.0, 3.0, PI, 1.0, true)
	_prop(P + "Couch.gltf", 26.0, 6.0, -PI / 2.0, 1.0, true)
	_lb(st_x, 19.0, 0.152, 4.0, 7.0, 0.01, 5.0, Color(0.38, 0.12, 0.12))  # rug
	_table(22.5, 5.0, 1.2, 0.7, wood)
	_lb(st_x, W - 3.2, 0.15, 7.6, 2.6, 2.4, 0.2, Color(0.55, 0.52, 0.45), true)  # lift doors
	_chair(14.0, 4.0, 1.2, true)
	_papers(2.0, 1.0, W - 2.0, 9.5, 18)
	_blood(17.0, 7.5)
	# The corridor: a trolley on its side, towels.
	_lob(st_x, 8.0, 0.55, 11.2, Vector3(1.0, 0.8, 0.5), 0.2, Color(0.6, 0.6, 0.62), true, PI / 2.0)
	_clothes(6.0, 10.6, 10.0, 12.0, 4)
	# Room 11 (left): ransacked.
	_bed(5.0, 17.8, PI)
	_spot(8.5, 18.8, "wardrobe", "Wardrobe")
	_lb(st_x, 7.8, 0.15, 18.6, 1.6, 2.0, 0.6, wood, true)
	_clothes(1.0, 13.0, 9.0, 19.5, 6)
	# Room 12 (middle): yours. The bed slept in, the radio on the table, the chair and
	# the wardrobe you dragged across the door pulled back.
	_bed(15.0, 17.8, PI, true)
	_table(18.2, 14.6, 1.0, 0.7, wood)
	_sp("c1_radio", 18.2, 0.92, 14.6)
	_chair(17.0, 13.6, 2.2, true)
	_lob(st_x, 12.4, 0.15 + 1.0, 13.4, Vector3(0.6, 2.0, 1.4), 0.5, wood, true)  # the wardrobe you moved
	for k in range(3):
		_lob(st_x, 14.4 + k * 0.3, 0.2, 13.0 + k * 0.2, Vector3(0.18, 0.04, 1.8), 0.3 + k * 0.4, Color(0.32, 0.23, 0.15), true)  # the planks
	_spot(11.2, 18.9, "bed", "Bed")
	spawns["hotel"] = [_p(15.0, 0.6, 15.0), PI if front_min_z else 0.0]
	story["hotelBed"] = _p(15.0, 0.6, 15.2)
	# Room 13 (right): something happened here.
	_bed(25.0, 17.8, PI)
	_blood(25.0, 15.0)
	_blood(23.0, 17.0)
	_spot(28.5, 18.8, "wardrobe", "Wardrobe")
	_light(9.0, 5.0, ch - 0.1, Color(1.0, 0.82, 0.6), 0.8, 9.0, 0.1, mat_panel_warm)
	_light(22.0, 5.0, ch - 0.1, Color(1.0, 0.82, 0.6), 0.7, 9.0, 0.4, mat_panel_warm)
	_light(15.0, 11.2, ch - 0.1, Color(1.0, 0.82, 0.6), 0.5, 7.0, 0.5, mat_panel_warm)
	_light(15.0, 16.0, ch - 0.1, Color(1.0, 0.85, 0.65), 0.6, 6.0, 0.0, mat_panel_warm)
	views.append(["hotel_lobby", _p(W / 2.0, 1.7, 1.0), _p(4.0, 1.0, 7.0)])
	views.append(["hotel_room", _p(12.0, 1.7, 13.0), _p(18.0, 0.8, 18.0)])
	_shell_done(ext, parent)


## CITY HALL: a hall with columns and an information desk; the army liaison office
## (Col. Reed: his locked desk, his steel strongbox) on the right, the clerks' offices
## on the left.
func city_hall(parent: Node3D, r: Rect2, h: float, wall_col: Color, front_min_z: bool) -> void:
	var W := r.size.x  # 34
	var D := r.size.y  # 22
	var ch := 4.2
	var cream := Color(0.6, 0.57, 0.5)
	var ext := _shell("CityHall", r, front_min_z, h, ch, wall_col, cream, [[W / 2.0 - 2.0, W / 2.0 + 2.0]], [[3.0, 4.2]], 3.2)
	var T := 0.2
	var wood := Color(0.26, 0.17, 0.1)
	_wall(_p2(11, 0), _p2(11, D), T, ch, [[6.0, 7.2], [15.0, 16.2]], cream)  # clerks | hall
	_wall(_p2(23, 0), _p2(23, D), T, ch, [[8.0, 9.2]], cream)  # hall | Reed's office
	_wall(_p2(0, 11), _p2(11, 11), T, ch, [], cream)
	_wall(_p2(23, 13), _p2(W, 13), T, ch, [[3.0, 4.2]], cream)
	# The hall: four columns, the information desk, the council's board.
	for c in [Vector2(14, 5), Vector2(20, 5), Vector2(14, 14), Vector2(20, 14)]:
		_lb(st_w, c.x - 0.35, 0.15, c.y - 0.35, 0.7, ch - 0.15, 0.7, cream.lightened(0.15), true)
	_lb(st_x, 14.5, 0.15, 9.0, 5.0, 1.0, 0.8, wood, true)
	_spot(17.0, 9.6, "office", "Information desk")
	_lb(st_x, 11.15, 1.1, 2.0, 0.04, 1.4, 3.0, Color(0.2, 0.25, 0.3))
	_chair(16.0, 11.0, 2.6, true)
	_papers(11.5, 0.8, 22.5, 20.5, 30)
	_blood(18.5, 17.0)
	# The clerks' offices.
	_desk(4.0, 4.0, 0.0, wood)
	_spot(4.0, 4.0, "office", "Desk")
	_desk(8.0, 7.5, 0.2, wood, true)
	_cabinet(0.75, 9.5, PI / 2.0)
	_spot(0.75, 9.5, "office", "Filing cabinets")
	_desk(5.0, 17.0, 0.0, wood)
	_spot(5.0, 17.0, "office", "Desk")
	_chair(5.0, 18.0, PI)
	_papers(0.5, 0.5, 10.5, 21.5, 26)
	# Col. Reed's liaison office (front right): his desk with its locked drawer, the
	# army strongbox on the floor beside it, a map of the region on the wall.
	_desk(28.5, 5.0, 0.0, Color(0.2, 0.18, 0.15))
	_chair(28.5, 6.0, PI)
	_sp("c1_reed", 28.5, 0.93, 5.0)
	_lob(st_x, 31.6, 0.15 + 0.25, 4.5, Vector3(0.7, 0.5, 0.45), 0.1, Color(0.24, 0.27, 0.22), true)  # the strongbox
	_sp("c1_toolbox", 31.6, 0.67, 4.5)
	_lb(st_x, 26.0, 1.3, 0.24, 5.0, 1.5, 0.03, Color(0.55, 0.6, 0.45))  # the map on the wall
	_cabinet(33.2, 10.5, -PI / 2.0)
	_spot(33.2, 10.5, "army", "Army filing cabinet")
	# Back right: the records store.
	for v in [15.0, 18.0]:
		_lb(st_x, 24.5, 0.15, v, 8.0, 2.0, 0.45, Color(0.3, 0.3, 0.3), true)
	_light(17.0, 5.0, ch - 0.1, Color(0.85, 0.9, 1.0), 0.8, 11.0, 0.15, mat_panel_cold)
	_light(17.0, 15.0, ch - 0.1, Color(0.85, 0.9, 1.0), 0.6, 11.0, 0.5, mat_panel_cold)
	_light(28.5, 5.5, ch - 0.1, Color(1.0, 0.85, 0.65), 0.7, 7.0, 0.0, mat_panel_warm)
	_light(5.0, 6.0, ch - 0.1, Color(0.85, 0.9, 1.0), 0.5, 8.0, 0.3, mat_panel_cold)
	views.append(["city_hall", _p(W / 2.0, 1.7, 1.0), _p(28.5, 1.0, 5.0)])
	_shell_done(ext, parent)


## TYRES & EXHAUSTS: one storey, a wide bay door, a car on the lift, tyres stacked,
## the workbench and the big red toolbox (the crowbar).
func tyres(parent: Node3D, r: Rect2, h: float, wall_col: Color, front_min_z: bool) -> void:
	var W := r.size.x  # 22
	var D := r.size.y  # 16
	var ch := 4.6
	var grey := Color(0.5, 0.5, 0.48)
	var ext := _shell("TyresExhausts", r, front_min_z, ch, ch, wall_col, grey, [[3.0, 10.0], [W - 3.0, W - 2.0]], [[W - 3.0, W - 1.8]], 4.0)
	var T := 0.2
	_wall(_p2(W - 6, 0), _p2(W - 6, D), T, ch, [[10.0, 11.2]], grey)  # the bay | the office
	# The bay: the lift with a car up on it, tyres, an oil drum.
	for u in [4.0, 9.0]:
		_lb(st_x, u - 0.2, 0.15, 6.0, 0.4, 2.0, 0.4, Color(0.15, 0.3, 0.6), true)
	_lb(st_x, 3.6, 1.7, 5.4, 5.8, 0.15, 3.6, Color(0.2, 0.2, 0.22), true)
	_lb(st_x, 4.0, 1.85, 5.6, 5.0, 1.1, 3.2, Color(0.45, 0.1, 0.08))  # the car (a shell)
	_prop(P + "Wheels_Stack.gltf", 1.5, 13.0, 0.0, 1.0, true)
	_prop(P + "Wheels_Stack.gltf", 3.0, 14.5, 1.0, 1.0, true)
	_prop(P + "Wheels_Stack.gltf", 13.0, 14.0, 0.5, 1.0, true)
	_prop(P + "Barrel.gltf", 14.6, 1.5, 0.0, 1.0, true)
	_spot(8.0, 14.5, "autoshop", "Shelves")
	_lb(st_x, 6.0, 0.15, 14.6, 5.0, 2.0, 0.6, Color(0.3, 0.32, 0.3), true)
	# The workbench and the big red toolbox.
	_lb(st_x, 11.0, 0.15, 0.6, 4.0, 0.9, 0.8, Color(0.35, 0.28, 0.2), true)
	_spot(13.0, 1.4, "tools", "Workbench")
	_lb(st_x, 15.2, 0.15, 6.0, 0.6, 1.1, 1.0, Color(0.7, 0.08, 0.06), true)
	_sp("c1_crowbar", 15.2, 1.3, 6.5)
	_blood(10.0, 9.0)
	# The office: a desk, a calendar, the till.
	_desk(W - 3.0, 4.0, 0.0, Color(0.3, 0.25, 0.2))
	_spot(W - 3.0, 4.0, "office", "Desk")
	_chair(W - 3.0, 5.0, PI, true)
	_papers(W - 5.8, 0.5, W - 0.5, 9.5, 14)
	_light(7.0, 8.0, ch - 0.1, Color(0.85, 0.9, 1.0), 0.9, 12.0, 0.3, mat_panel_cold)
	_light(W - 3.0, 6.0, ch - 0.1, Color(0.85, 0.9, 1.0), 0.5, 6.0, 0.6, mat_panel_cold)
	views.append(["tyres", _p(6.5, 1.7, 0.5), _p(15.0, 1.0, 6.5)])
	_shell_done(ext, parent)
