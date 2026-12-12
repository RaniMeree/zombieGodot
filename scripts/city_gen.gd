extends RefCounted
## Builds the City slice: two car streets (the avenue and one cross street), four
## quarters of low residential houses cut by a maze of alleys (many dead ends),
## open yards, three towers, the police station on the corner of the avenue, a
## ring of buildings round the edge, then lamps, wrecked cars and junk.
## Everything is seeded, so the same seed always gives the same city.

const FLOOR_H := 3.2
const GROUND_H := 4.0

# The only car streets: the avenue (along x at z 0) and the cross street (along z at x 0).
const AVENUE_W := 13.0  # a small-town main street, not a boulevard
const CROSS_X := 0.0
const CROSS_W := 12.0
const RING_IN := Vector2(146.0, 116.0)  # inner edge of the outer ring of buildings
const RING_DEPTH := 20.0

var rng := RandomNumberGenerator.new()
var root: Node3D
var mat_build: Material
var mat_flat: StandardMaterial3D
var mat_road: StandardMaterial3D
var mat_walk: StandardMaterial3D
var prs := RandomNumberGenerator.new()  # props only, so the layout never moves
var props: Node3D
var lib := {}
var dead_walls: Array = []  # annex rect closing each dead end (same order as dead_ends)
var lamps := 0
var lit := 0
var alleys: Array = []     # Rect2 (x, z) of every alley gap
var dead_ends: Array = []  # Rect2 of the dead-end alleys only
var count := 0
var quarters: Array = []
var yards: Array = []
var interiors  # interiors.gd: the walk-in police station and flats
var containers: Array = []  # [position, kind, label]: places you can search (items.gd tables)
var footprints: Array = []  # [Rect2, label] of every building, for the map (map.gd)


func build(seed_val: int = 1928) -> Node3D:
	rng.seed = seed_val
	root = Node3D.new()
	root.name = "City"
	_materials()
	props = Node3D.new()
	props.name = "Props"
	root.add_child(props)
	interiors = preload("res://scripts/interiors.gd").new(self)
	_ground()
	_quarters()
	_outer_ring()
	prs.seed = seed_val + 77
	_dress()
	root.set_meta("alleys", alleys)
	root.set_meta("dead_ends", dead_ends)
	root.set_meta("yards", yards)
	root.set_meta("buildings", count)
	root.set_meta("spawns", interiors.spawns)
	root.set_meta("story", interiors.story)
	root.set_meta("interior_views", interiors.views)
	root.set_meta("interior_rects", interiors.rects)
	root.set_meta("containers", containers)
	root.set_meta("footprints", footprints)
	root.set_meta("extent", Vector2(RING_IN.x + RING_DEPTH + 20.0, RING_IN.y + RING_DEPTH + 20.0))
	return root


func _materials() -> void:
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/building.gdshader")
	sm.set_shader_parameter("tex0", load("res://assets/tex/cracked_concrete_wall_diff_1k.jpg"))
	sm.set_shader_parameter("tex1", load("res://assets/tex/brushed_concrete_diff_1k.jpg"))
	sm.set_shader_parameter("tex2", load("res://assets/tex/red_brick_diff_1k.jpg"))
	sm.set_shader_parameter("tex3", load("res://assets/tex/painted_plaster_wall_diff_1k.jpg"))
	sm.set_shader_parameter("roof", load("res://assets/tex/bitumen_diff_1k.jpg"))
	mat_build = sm
	mat_flat = StandardMaterial3D.new()
	mat_flat.vertex_color_use_as_albedo = true
	mat_flat.roughness = 0.6
	mat_road = StandardMaterial3D.new()
	mat_road.albedo_texture = load("res://assets/tex/asphalt_02_diff_1k.jpg")
	mat_road.albedo_color = Color(0.5, 0.5, 0.53)
	mat_road.roughness = 0.32  # wet
	mat_road.uv1_scale = Vector3(0.8, 0.8, 1)
	mat_walk = StandardMaterial3D.new()
	mat_walk.albedo_texture = load("res://assets/tex/pebble_embedded_concrete_diff_1k.jpg")
	mat_walk.vertex_color_use_as_albedo = true
	mat_walk.roughness = 0.55
	mat_walk.uv1_scale = Vector3(1.5, 1.5, 1)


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
	var e := Vector2(RING_IN.x + RING_DEPTH + 20.0, RING_IN.y + RING_DEPTH + 20.0)
	# Road surface in tiles of about 40 m, so each tile is lit by only the
	# few street lamps near it (the renderer caps lights per object).
	var nx := int(ceil(e.x * 2.0 / 40.0))
	var nz := int(ceil(e.y * 2.0 / 40.0))
	for i in range(nx):
		for j in range(nz):
			var x0 := -e.x + i * e.x * 2.0 / nx
			var x1 := -e.x + (i + 1) * e.x * 2.0 / nx
			var z0 := -e.y + j * e.y * 2.0 / nz
			var z1 := -e.y + (j + 1) * e.y * 2.0 / nz
			var ts := SurfaceTool.new()
			ts.begin(Mesh.PRIMITIVE_TRIANGLES)
			_quad(ts, Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3.UP, Color.WHITE, Vector3.ZERO)
			var tm := MeshInstance3D.new()
			tm.name = "Road_%d_%d" % [i, j]
			tm.mesh = ts.commit()
			tm.material_override = mat_road
			g.add_child(tm)
	# Avenue centre line, dashed, and faded stop lines.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := -RING_IN.x
	while x < RING_IN.x:
		_quad(st, Vector3(x, 0.01, -0.08), Vector3(x + 3.0, 0.01, -0.08), Vector3(x + 3.0, 0.01, 0.08), Vector3(x, 0.01, 0.08), Vector3.UP, Color(0.42, 0.40, 0.33), Vector3.ZERO)
		x += 7.0
	var mi := MeshInstance3D.new()
	mi.name = "Markings"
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
	mi.material_override = mat_walk
	parent.add_child(mi)


# ---------- buildings ----------

func _floors_h(floors: int) -> float:
	return GROUND_H + (floors - 1) * FLOOR_H


## One building: a merged mesh, a box collider and a box occluder.
func _building(parent: Node3D, r: Rect2, h: float, col: Color, label: String) -> StaticBody3D:
	count += 1
	footprints.append([r, label])
	var body := StaticBody3D.new()
	body.name = "%s_%d" % [label, count]
	var c := Vector3(r.position.x + r.size.x / 2.0, 0, r.position.y + r.size.y / 2.0)
	body.position = c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := r.size.x / 2.0
	var hz := r.size.y / 2.0
	# Wall texture by a hash of the position (no random draw, so nothing moves):
	# 0 cracked concrete, 1 brushed concrete, 2 red brick, 3 painted plaster.
	var hsh := fposmod(sin(c.x * 12.9898 + c.z * 78.233) * 43758.5453, 1.0)
	var ti := 0 if hsh < 0.35 else (1 if hsh < 0.65 else (2 if hsh < 0.8 else 3))
	if label == "PoliceStation":
		ti = 1
	var wall := col
	if ti == 2:
		wall = Color(col.r * 1.15, col.g * 0.82, col.b * 0.72)
	_box(st, Vector3(-hx, 0, -hz), Vector3(r.size.x, h, r.size.y), _code(wall, ti, true), c)
	if h > 6.0:
		# Ground-floor band (metal shutters or darker wall), cornice, roof parapet.
		var shutters := fposmod(hsh * 7.31, 1.0) < 0.6 and label != "PoliceStation"
		var band := _code(col.darkened(0.25), 7, false) if shutters else _code(wall.darkened(0.3), ti, false)
		_box(st, Vector3(-hx - 0.08, 0, -hz - 0.08), Vector3(r.size.x + 0.16, GROUND_H - 0.4, r.size.y + 0.16), band, c)
		_box(st, Vector3(-hx - 0.15, GROUND_H - 0.4, -hz - 0.15), Vector3(r.size.x + 0.3, 0.4, r.size.y + 0.3), _code(wall.lightened(0.1), 1, false), c)
		_box(st, Vector3(-hx - 0.1, h, -hz - 0.1), Vector3(r.size.x + 0.2, 0.9, r.size.y + 0.2), _code(wall.darkened(0.1), ti, false), c)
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


## Packs the wall shader's code into the vertex colour's alpha.
func _code(col: Color, tex: int, windows: bool) -> Color:
	return Color(col.r, col.g, col.b, float(tex + (8 if windows else 0)) / 15.0)


func _hits(r: Rect2, reserved: Array) -> bool:
	for q in reserved:
		if r.intersects(q):
			return true
	return false


## The car streets: the avenue (east-west, z 0) and one cross street (north-south,
## x 0). Everything else is a residential maze. Each quarter is cut again and
## again by narrow alleys (binary splits), the pieces between them are filled
## shoulder to shoulder with narrow 2-4 floor houses (one or two rows back to
## back), a few pieces stay open as yards, and a third of the inner alleys are
## walled off at one end (dead ends). Three pieces become tall towers.
func _quarters() -> void:
	var xs := [[-RING_IN.x, -CROSS_W / 2.0], [CROSS_W / 2.0, RING_IN.x]]
	var zs := [[-RING_IN.y, -AVENUE_W / 2.0], [AVENUE_W / 2.0, RING_IN.y]]
	var leaves: Array = []  # [rect, quarter node, depth]
	for i in range(2):
		for j in range(2):
			var q := Rect2(xs[i][0], zs[j][0], xs[i][1] - xs[i][0], zs[j][1] - zs[j][0])
			var node := Node3D.new()
			node.name = "Quarter_%d_%d" % [i, j]
			root.add_child(node)
			quarters.append(q)
			_slab(node, q, 0.12, Color(0.34, 0.34, 0.33), "Paving")
			var r := q.grow(-3.0)  # pavement on the street sides, a back lane on the outer sides
			# the back lanes along the outer ring are alleys too
			alleys.append(Rect2(q.position.x, q.position.y if j == 0 else r.end.y, q.size.x, 3.0))
			alleys.append(Rect2(q.position.x if i == 0 else r.end.x, q.position.y, 3.0, q.size.y))
			if i == 1 and j == 1:
				# Police station on the corner of the avenue and the cross street.
				var w := 4.0
				var right := Rect2(r.position.x + 52.0 + w, r.position.y, r.size.x - 52.0 - w, r.size.y)
				var left := Rect2(r.position.x, r.position.y, 52.0, r.size.y)
				alleys.append(Rect2(r.position.x + 52.0, r.position.y, w, r.size.y))
				var plot := Rect2(left.position.x, left.position.y, 52.0, 44.0)
				var below := Rect2(left.position.x, left.position.y + 44.0 + w, 52.0, left.size.y - 44.0 - w)
				alleys.append(Rect2(left.position.x, left.position.y + 44.0, 52.0, w))
				_police(node, plot)
				_split(right, 1, node, leaves)
				_split(below, 1, node, leaves)
			elif STORY.has(Vector2i(i, j)):
				# Chapter 1's buildings on the other three corners of the crossroads,
				# like the police station: the plot, an alley beside it and behind it.
				var spec: Array = STORY[Vector2i(i, j)]
				var pw: float = spec[1]
				var pd: float = spec[2] + 4.0  # a 4 m forecourt on the street
				var w2 := 4.0
				var px: float = r.position.x if i == 1 else r.end.x - pw
				var pz: float = r.position.y if j == 1 else r.end.y - pd
				var side := Rect2(r.position.x + pw + w2, r.position.y, r.size.x - pw - w2, r.size.y) if i == 1 else Rect2(r.position.x, r.position.y, r.size.x - pw - w2, r.size.y)
				alleys.append(Rect2(px + pw if i == 1 else px - w2, r.position.y, w2, r.size.y))
				var below := Rect2(px, pz + pd + w2, pw, r.size.y - pd - w2) if j == 1 else Rect2(px, r.position.y, pw, r.size.y - pd - w2)
				alleys.append(Rect2(px, pz + pd if j == 1 else pz - w2, pw, w2))
				_story(node, Rect2(px, pz, pw, pd), str(spec[0]), j == 1)
				_split(side, 1, node, leaves)
				_split(below, 1, node, leaves)
			else:
				_split(r, 0, node, leaves)
	# Three towers: the biggest piece in each of three quarters.
	var best := {}
	for lf in leaves:
		var key: String = (lf[1] as Node3D).name
		if key == "Quarter_1_1":
			continue
		var r: Rect2 = lf[0]
		if not best.has(key) or r.get_area() > (best[key][0] as Rect2).get_area():
			best[key] = lf
	var towers: Array = best.values()
	for lf in leaves:
		var r: Rect2 = lf[0]
		if lf in towers:
			var t := _building(lf[1], r, _floors_h(rng.randi_range(5, 7)), _grey().darkened(0.1), "Tower")
			t.set_meta("kind", "tower")
		elif lf[2] >= 2 and rng.randf() < 0.12 and r.get_area() < 320.0:
			yards.append(r)
		else:
			_houses(lf[1], r)


func _split(r: Rect2, depth: int, node: Node3D, leaves: Array) -> void:
	var long_x := r.size.x >= r.size.y
	var length := r.size.x if long_x else r.size.y
	if length <= 26.0 or depth >= 8:
		leaves.append([r, node, depth])
		return
	var w := rng.randf_range(3.4, 4.6) if depth < 2 else rng.randf_range(2.4, 3.3)
	var at := length * rng.randf_range(0.38, 0.62)
	var a: Rect2
	var b: Rect2
	var gap: Rect2
	if long_x:
		a = Rect2(r.position.x, r.position.y, at, r.size.y)
		gap = Rect2(r.position.x + at, r.position.y, w, r.size.y)
		b = Rect2(gap.end.x, r.position.y, r.end.x - gap.end.x, r.size.y)
	else:
		a = Rect2(r.position.x, r.position.y, r.size.x, at)
		gap = Rect2(r.position.x, r.position.y + at, r.size.x, w)
		b = Rect2(r.position.x, gap.end.y, r.size.x, r.end.y - gap.end.y)
	alleys.append(gap)
	var glen := maxf(gap.size.x, gap.size.y)
	if depth >= 1 and glen > 10.0 and rng.randf() < 0.35:
		# Wall one end off: still reachable from the other end.
		var plug: Rect2
		var far := rng.randf() < 0.5
		if long_x:  # gap runs along z
			plug = Rect2(gap.position.x, gap.end.y - 0.5 if far else gap.position.y, gap.size.x, 0.5)
		else:
			plug = Rect2(gap.end.x - 0.5 if far else gap.position.x, gap.position.y, 0.5, gap.size.y)
		dead_ends.append(gap)
		dead_walls.append(plug)
		_building(node, plug, 3.2, _grey().darkened(0.25), "DeadEndWall")
	_split(a, depth + 1, node, leaves)
	_split(b, depth + 1, node, leaves)


## Narrow houses shoulder to shoulder, each with its own width, height and wall.
## One merged mesh per piece (few draw calls), one collider box per house.
func _houses(node: Node3D, r: Rect2) -> void:
	var long_x := r.size.x >= r.size.y
	var length := maxf(r.size.x, r.size.y)
	var short := minf(r.size.x, r.size.y)
	var rows := 2 if short >= 15.0 else 1
	var body := StaticBody3D.new()
	body.name = "Houses_%d" % count
	var c := Vector3(r.get_center().x, 0, r.get_center().y)
	body.position = c
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(rows):
		var d0 := short * row / rows
		var d1 := short * (row + 1) / rows
		var t := 0.0
		while length - t > 0.05:
			var f := rng.randf_range(5.0, 9.0)
			if length - (t + f) < 4.5:
				f = length - t
			var hr: Rect2
			if long_x:
				hr = Rect2(r.position.x + t, r.position.y + d0, f, d1 - d0)
			else:
				hr = Rect2(r.position.x + d0, r.position.y + t, d1 - d0, f)
			var roll := rng.randf()
			var floors := 2 if roll < 0.15 else (3 if roll < 0.55 else (4 if roll < 0.85 else 5))
			_house(st, body, hr, _floors_h(floors), _grey(), c, _flat_front(hr))
			t += f
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat_build
	body.add_child(mi)
	node.add_child(body)


## Three houses on the avenue, west of the crossroads, get a walk-in flat on
## the ground floor: +1 front door on the min-z side, -1 on the max-z side.
func _flat_front(hr: Rect2) -> int:
	if interiors.flats >= 3 or hr.position.x > -40.0 or hr.size.x < 6.0 or hr.size.x > 12.0 or hr.size.y < 7.0 or hr.size.y > 14.0:
		return 0
	var f := 0
	if absf(hr.position.y - (AVENUE_W / 2.0 + 3.0)) < 0.05:
		f = 1
	elif absf(hr.end.y + AVENUE_W / 2.0 + 3.0) < 0.05:
		f = -1
	if f == 0:
		return 0
	for r in interiors.rects:
		if (r as Rect2).get_center().distance_to(hr.get_center()) < 25.0:
			return 0
	return f


func _house(st: SurfaceTool, body: StaticBody3D, r: Rect2, h: float, col: Color, c: Vector3, flat := 0) -> void:
	count += 1
	var p0 := Vector3(r.position.x - c.x, 0, r.position.y - c.z)
	var hsh := fposmod(sin(r.position.x * 12.9898 + r.position.y * 78.233) * 43758.5453, 1.0)
	var ti := 0 if hsh < 0.3 else (1 if hsh < 0.55 else (2 if hsh < 0.8 else 3))
	# Residential colours: mostly grey, some dull brick, ochre, green or blue render.
	var tint: Color = [Color(1, 1, 1), Color(1.12, 0.96, 0.82), Color(0.92, 1.02, 0.95), Color(0.9, 0.96, 1.1)][int(hsh * 37.0) % 4]
	var wall := Color(col.r * tint.r, col.g * tint.g, col.b * tint.b)
	if ti == 2:
		wall = Color(col.r * 1.15, col.g * 0.82, col.b * 0.72)
	if flat != 0:
		interiors.flat(root, r, h, flat > 0, st, c, _code(wall, ti, true), _code(wall.darkened(0.35), ti, false))
		_box(st, p0 + Vector3(-0.1, h, -0.1), Vector3(r.size.x + 0.2, 0.5 + fposmod(hsh * 3.7, 1.0) * 0.6, r.size.y + 0.2), _code(wall.darkened(0.15), 1, false), c)
		return
	_box(st, p0, Vector3(r.size.x, h, r.size.y), _code(wall, ti, true), c)
	var shop := fposmod(hsh * 7.31, 1.0) < 0.25
	var band := _code(col.darkened(0.25), 7, false) if shop else _code(wall.darkened(0.35), ti, false)
	_box(st, p0 - Vector3(0.06, 0, 0.06), Vector3(r.size.x + 0.12, (GROUND_H - 0.4) if shop else 0.9, r.size.y + 0.12), band, c)
	_box(st, p0 + Vector3(-0.1, h, -0.1), Vector3(r.size.x + 0.2, 0.5 + fposmod(hsh * 3.7, 1.0) * 0.6, r.size.y + 0.2), _code(wall.darkened(0.15), 1, false), c)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(r.size.x, h, r.size.y)
	cs.shape = bs
	cs.position = p0 + bs.size / 2.0
	body.add_child(cs)
	var occ := OccluderInstance3D.new()
	var bo := BoxOccluder3D.new()
	bo.size = Vector3(maxf(r.size.x - 0.3, 0.5), h - 0.2, maxf(r.size.y - 0.3, 0.5))
	occ.occluder = bo
	occ.position = cs.position
	body.add_child(occ)


func _police(blk: Node3D, plot: Rect2) -> void:
	# Corner plot on the avenue: a 12 m plaza in front, a big 4-floor station.
	_slab(blk, Rect2(plot.position.x, plot.position.y, plot.size.x, 12.0), 0.18, Color(0.42, 0.41, 0.39), "PolicePlaza")
	# Walk-in ground floor (interiors.gd), solid floors with windows above.
	interiors.police(blk, Rect2(plot.position.x + 2.0, plot.position.y + 12.0, 48.0, 30.0), _floors_h(4), Color(0.27, 0.30, 0.36))
	# Sign over the entrance (front faces the avenue, -z), door, blue lamps.
	var front_z := plot.position.y + 12.0
	var cx := plot.position.x + 26.0
	var sign_box := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(9.0, 1.1, 0.25)
	sign_box.mesh = sb
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.05, 0.1, 0.28)
	sign_box.material_override = sm
	sign_box.position = Vector3(cx, 5.0, front_z - 0.25)
	blk.add_child(sign_box)
	var lab := Label3D.new()
	lab.text = "POLICE"
	lab.font_size = 160
	lab.pixel_size = 0.005
	lab.modulate = Color(0.92, 0.94, 1.0)
	lab.rotation.y = PI
	lab.position = Vector3(cx, 5.0, front_z - 0.4)
	blk.add_child(lab)
	for sx in [-3.0, 3.0]:
		var lamp := MeshInstance3D.new()
		var lb := BoxMesh.new()
		lb.size = Vector3(0.35, 0.5, 0.35)
		lamp.mesh = lb
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(0.1, 0.25, 1.0)
		lm.emission_enabled = true
		lm.emission = Color(0.15, 0.35, 1.0)
		lm.emission_energy_multiplier = 2.0
		lamp.material_override = lm
		lamp.position = Vector3(cx + sx, 3.4, front_z - 0.3)
		blk.add_child(lamp)
	root.set_meta("police_front", Vector3(cx, 0.0, front_z))


## Chapter 1's buildings: [kind, width, depth] for the quarters (i, j) other than the police's.
const STORY := {
	Vector2i(0, 1): ["hotel", 30.0, 20.0],
	Vector2i(0, 0): ["hall", 34.0, 22.0],
	Vector2i(1, 0): ["tyres", 22.0, 16.0],
}


## A story building on its plot: a 4 m forecourt on the street side, the walk-in
## building (interiors.gd), its sign.
func _story(blk: Node3D, plot: Rect2, kind: String, front_min_z: bool) -> void:
	var fc := Rect2(plot.position.x, plot.position.y if front_min_z else plot.end.y - 4.0, plot.size.x, 4.0)
	_slab(blk, fc, 0.18, Color(0.42, 0.41, 0.39), "Forecourt")
	var b := Rect2(plot.position.x, plot.position.y + (4.0 if front_min_z else 0.0), plot.size.x, plot.size.y - 4.0)
	var text := ""
	var sign_col := Color()
	var h := 0.0
	match kind:
		"hotel":
			h = _floors_h(5)
			interiors.hotel(blk, b, h, Color(0.42, 0.36, 0.3), front_min_z)
			text = "PREMIER HOTEL"
			sign_col = Color(0.32, 0.06, 0.08)
		"hall":
			h = _floors_h(3) + 0.6
			interiors.city_hall(blk, b, h, Color(0.5, 0.48, 0.42), front_min_z)
			text = "CITY HALL"
			sign_col = Color(0.12, 0.12, 0.1)
		"tyres":
			h = 4.6
			interiors.tyres(blk, b, h, Color(0.38, 0.38, 0.4), front_min_z)
			text = "TYRES & EXHAUSTS"
			sign_col = Color(0.75, 0.42, 0.05)
	footprints.append([b, text])
	var front_z := b.position.y if front_min_z else b.end.y
	var out := -1.0 if front_min_z else 1.0
	var cx := b.get_center().x
	var sign_box := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(minf(b.size.x - 2.0, 1.0 + text.length() * 0.75), 1.1, 0.25)
	sign_box.mesh = sb
	var sm := StandardMaterial3D.new()
	sm.albedo_color = sign_col
	sign_box.material_override = sm
	var sy := minf(h, 4.6) - 0.2 if kind == "tyres" else 4.6
	sign_box.position = Vector3(cx, sy, front_z + out * 0.25)
	blk.add_child(sign_box)
	var lab := Label3D.new()
	lab.text = text
	lab.font_size = 150
	lab.pixel_size = 0.005
	lab.modulate = Color(0.95, 0.92, 0.85)
	lab.rotation.y = PI if front_min_z else 0.0
	lab.position = Vector3(cx, sy, front_z + out * 0.4)
	blk.add_child(lab)


func _sub(r: Rect2, ax: int, t0: float, t1: float) -> Rect2:
	if ax == 0:
		return Rect2(r.position.x + t0, r.position.y, t1 - t0, r.size.y)
	return Rect2(r.position.x, r.position.y + t0, r.size.x, t1 - t0)


func _outer_ring() -> void:
	var ring := Node3D.new()
	ring.name = "OuterRing"
	root.add_child(ring)
	var ox := RING_IN.x + RING_DEPTH
	var oz := RING_IN.y + RING_DEPTH
	# The main street and the cross street run on through the ring: the four
	# ways out of the City into the rest of the world.
	var cx := CROSS_W / 2.0
	var az := AVENUE_W / 2.0
	var sides := [
		Rect2(-ox, -oz, ox - cx, RING_DEPTH), Rect2(cx, -oz, ox - cx, RING_DEPTH),
		Rect2(-ox, RING_IN.y, ox - cx, RING_DEPTH), Rect2(cx, RING_IN.y, ox - cx, RING_DEPTH),
		Rect2(-ox, -RING_IN.y, RING_DEPTH, RING_IN.y - az), Rect2(-ox, az, RING_DEPTH, RING_IN.y - az),
		Rect2(RING_IN.x, -RING_IN.y, RING_DEPTH, RING_IN.y - az), Rect2(RING_IN.x, az, RING_DEPTH, RING_IN.y - az),
	]
	for k in range(sides.size()):
		var r: Rect2 = sides[k]
		var ax := 0 if k < 4 else 1
		var length := r.size.x if ax == 0 else r.size.y
		var t := 0.0
		while length - t > 0.05:
			var w := rng.randf_range(12.0, 24.0)
			if length - (t + w) < 8.0:
				w = length - t
			_building(ring, _sub(r, ax, t, t + w), _floors_h(rng.randi_range(3, 6)), _grey().darkened(0.05), "Ring")
			t += w


# ---------- dressing: lamps, wrecked cars, alley junk (own random sequence) ----------

const P := "res://assets/props/"
const V := "res://assets/vehicles/"


func _dress() -> void:
	for q in quarters:
		_street_edges(q)
	for k in range(alleys.size()):
		var r: Rect2 = alleys[k]
		var di: int = dead_ends.find(r)
		_alley_props(r, dead_walls[di] if di >= 0 else null)
	for y in yards:
		_yard_props(y)
	_cars(18)
	_plaza()
	root.set_meta("lamps", lamps)
	root.set_meta("lit_lamps", lit)


## Street lamps, hydrants, rubbish and cones along the edges of a quarter that
## face a car street (the avenue or the cross street).
func _street_edges(br: Rect2) -> void:
	# [start, along, outward normal, length]
	var edges := [
		[br.position, Vector2(1, 0), Vector2(0, -1), br.size.x],
		[Vector2(br.position.x, br.end.y), Vector2(1, 0), Vector2(0, 1), br.size.x],
		[br.position, Vector2(0, 1), Vector2(-1, 0), br.size.y],
		[Vector2(br.end.x, br.position.y), Vector2(0, 1), Vector2(1, 0), br.size.y],
	]
	for e in edges:
		var start: Vector2 = e[0]
		var along: Vector2 = e[1]
		var nrm: Vector2 = e[2]
		var length: float = e[3]
		var line := start.y if along.x != 0.0 else start.x
		var street := absf(absf(line) - AVENUE_W / 2.0) < 0.1 if along.x != 0.0 else absf(absf(line) - CROSS_W / 2.0) < 0.1
		if not street:
			continue
		var t := 9.0
		while t < length - 6.0:
			_lamp(start + along * t - nrm * 0.6, nrm)
			t += 22.0
		# Shop fronts on the building faces (3 m in from the kerb): awning and sign.
		t = prs.randf_range(4.0, 10.0)
		while t < length - 5.0:
			var face := start + along * t - nrm * 3.0
			var free := true
			for a in alleys:
				if (a as Rect2).grow(2.2).has_point(face - nrm * 0.5):
					free = false
			if free:
				_shop(face, along, nrm)
			t += prs.randf_range(11.0, 20.0)
		t = prs.randf_range(14.0, 30.0)
		while t < length - 4.0:
			var p := start + along * t
			var roll := prs.randf()
			if roll < 0.25:
				_prop(P + "FireHydrant.gltf", Vector3(p.x - nrm.x * 0.8, 0.12, p.y - nrm.y * 0.8), prs.randf() * TAU, 1.0, true)
			elif roll < 0.75:
				var q := p - nrm * 2.55
				for b in range(prs.randi_range(1, 4)):
					var f := P + ("TrashBag_1.gltf" if prs.randf() < 0.5 else "TrashBag_2.gltf")
					_prop(f, Vector3(q.x + along.x * b * 0.6, 0.12, q.y + along.y * b * 0.6), prs.randf() * TAU, prs.randf_range(0.9, 1.2))
			elif roll < 0.85:
				_prop(P + "TrafficCone_1.gltf", Vector3(p.x + nrm.x * 1.0, 0.0, p.y + nrm.y * 1.0), prs.randf() * TAU)
			t += prs.randf_range(10.0, 24.0)


## Open yards between the houses: whatever people dumped there.
const SHOPS := ["PHARMACY", "BAKERY", "LAUNDRY", "HARDWARE", "DINER", "BOOKS", "PAWN SHOP", "BAR", "GROCERY",
	"GUN SHOP", "CLINIC", "TAILOR", "CAFE", "BARBER", "LIQUOR", "PHOTO", "FLOWERS", "SHOES", "VIDEO RENTAL", "DELI"]


## A small shop front: a faded awning over the door and a sign board above it.
func _shop(face: Vector2, along: Vector2, nrm: Vector2) -> void:
	var yaw := atan2(nrm.x, nrm.y)
	var basis := Basis(Vector3.UP, yaw)  # local +z points out to the street
	var base := Vector3(face.x, 0, face.y)
	var cols := [Color(0.35, 0.08, 0.07), Color(0.1, 0.22, 0.14), Color(0.1, 0.14, 0.3), Color(0.32, 0.26, 0.1), Color(0.2, 0.2, 0.2)]
	var awn := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(4.2, 0.12, 1.3)
	awn.mesh = am
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cols[prs.randi_range(0, cols.size() - 1)]
	mat.roughness = 0.9
	awn.material_override = mat
	awn.transform = Transform3D(basis * Basis(Vector3.RIGHT, 0.35), base + basis * Vector3(0, 3.05, 0.65))
	awn.visibility_range_end = 80.0
	props.add_child(awn)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.6, 0.75, 0.12)
	board.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.06, 0.06, 0.07)
	board.material_override = bmat
	board.transform = Transform3D(basis, base + basis * Vector3(0, 4.25, 0.1))
	board.visibility_range_end = 80.0
	props.add_child(board)
	var lab := Label3D.new()
	lab.text = SHOPS[prs.randi_range(0, SHOPS.size() - 1)]
	lab.font_size = 96
	lab.pixel_size = 0.005
	lab.outline_size = 0
	var neon := prs.randf() < 0.2
	lab.modulate = Color(2.2, 0.5, 0.35) if neon else Color(0.72, 0.7, 0.62)
	lab.shaded = not neon
	lab.transform = Transform3D(basis, base + basis * Vector3(0, 4.25, 0.18))
	lab.visibility_range_end = 70.0
	props.add_child(lab)


func _yard_props(r: Rect2) -> void:
	var inner := r.grow(-1.2)
	if inner.size.x < 2.0 or inner.size.y < 2.0:
		return
	var files := ["Barrel.gltf", "Pallet.gltf", "Pallet_Broken.gltf", "Wheels_Stack.gltf", "TrashBag_2.gltf", "CinderBlock.gltf", "Pipes.gltf"]
	for k in range(prs.randi_range(4, 9)):
		var p := Vector3(prs.randf_range(inner.position.x, inner.end.x), 0.12, prs.randf_range(inner.position.y, inner.end.y))
		var f: String = files[prs.randi_range(0, files.size() - 1)]
		_prop(P + f, p, prs.randf() * TAU, 1.0, f in ["Barrel.gltf", "Wheels_Stack.gltf"])
	if prs.randf() < 0.5:
		_prop(P + "Couch.gltf", Vector3(r.get_center().x, 0.12, r.get_center().y), prs.randf() * TAU, 0.75, true)
	if prs.randf() < 0.5:
		var c := r.get_center()
		_prop(P + ("Container_Green.gltf" if prs.randf() < 0.5 else "Container_Red.gltf"), Vector3(c.x + 1.5, 0.12, c.y + 1.5), prs.randf() * TAU, 0.45, true)
		spot(Vector3(c.x + 1.5, 0.0, c.y + 1.5), "dumpster", "Dumpster")


func spot(at: Vector3, kind: String, label: String) -> void:
	containers.append([Vector3(at.x, 0.0, at.z), kind, label])


## Abandoned cars on the two car streets only.
func _cars(n: int) -> void:
	var files := [V + "Vehicle_Pickup.gltf", V + "Vehicle_Sports.gltf", V + "Vehicle_Truck.gltf"]
	var placed: Array = []
	var tries := 0
	while placed.size() < n and tries < 600:
		tries += 1
		var pos: Vector2
		var yaw: float
		if prs.randf() < 0.65:
			pos = Vector2(prs.randf_range(-RING_IN.x + 6.0, RING_IN.x - 6.0), (3.2 if prs.randf() < 0.5 else -3.2) + prs.randf_range(-0.6, 0.6))
			yaw = PI / 2.0
		else:
			pos = Vector2(CROSS_X + (2.8 if prs.randf() < 0.5 else -2.8), prs.randf_range(-RING_IN.y + 6.0, RING_IN.y - 6.0))
			yaw = 0.0
		var bad := pos.distance_to(Vector2(-120, 0)) < 10.0
		if absf(pos.x - CROSS_X) < CROSS_W / 2.0 + 3.0 and absf(pos.y) < AVENUE_W / 2.0 + 3.0:
			bad = true  # keep the crossroads open
		for c in placed:
			if pos.distance_to(c) < 6.5:
				bad = true
		if bad:
			continue
		if prs.randf() < 0.5:
			yaw += PI
		yaw += prs.randf_range(-0.3, 0.3)
		if prs.randf() < 0.15:
			yaw += prs.randf_range(-1.2, 1.2)
		placed.append(pos)
		_prop(files[prs.randi_range(0, 2)], Vector3(pos.x, 0.0, pos.y), yaw, 1.0, true, 160.0)
		var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
		spot(Vector3(pos.x, 0.0, pos.y) + fwd * 0.6, "car", "Car")
		spot(Vector3(pos.x, 0.0, pos.y) - fwd * 2.1, "trunk", "Car boot")


## A dim lamp over a back door, now and then: the only light in most alleys.
func _wall_lamp(p: Vector3, out: Vector3) -> void:
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.3, 0.22, 0.3)
	box.mesh = bm
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.85, 0.65, 0.4)
	lm.emission_enabled = true
	lm.emission = Color(1.0, 0.6, 0.28)
	lm.emission_energy_multiplier = 1.5
	box.material_override = lm
	box.position = p
	box.visibility_range_end = 90.0
	props.add_child(box)
	if interiors.near(Vector2(p.x, p.z), 8.0):
		return
	var light := OmniLight3D.new()
	light.position = p + out * 0.5 - Vector3(0, 0.2, 0)
	light.light_color = Color(1.0, 0.62, 0.32)
	light.light_energy = 1.3
	light.omni_range = 8.0
	light.omni_attenuation = 1.4
	light.distance_fade_enabled = true
	light.distance_fade_begin = 45.0
	light.distance_fade_length = 15.0
	props.add_child(light)
	lit += 1


func _xf(m: Node3D, top: Node3D) -> Transform3D:
	var t := m.transform
	var p := m.get_parent()
	while p != top and p != null:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


## Meshes of a model file with their transforms, loaded once.
func _model(path: String) -> Dictionary:
	if lib.has(path):
		return lib[path]
	var n: Node3D = (load(path) as PackedScene).instantiate()
	var parts := []
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var xf := _xf(mi, n)
		parts.append([_grimy((mi as MeshInstance3D).mesh), xf])
		var b: AABB = xf * (mi as MeshInstance3D).mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	n.free()
	lib[path] = {"parts": parts, "aabb": box}
	return lib[path]


## The props are bright, clean low-poly colours: dull them down to the city's
## grime (darker, greyer, matt). Done once per model.
func _grimy(src: Mesh) -> Mesh:
	var m: Mesh = src.duplicate()
	for s in range(m.get_surface_count()):
		var mat := m.surface_get_material(s)
		if mat is BaseMaterial3D:
			var d: BaseMaterial3D = mat.duplicate()
			var c := d.albedo_color
			var grey := c.get_luminance()
			c = c.lerp(Color(grey, grey, grey), 0.45).darkened(0.4)
			d.albedo_color = Color(c.r, c.g, c.b, d.albedo_color.a)
			d.roughness = maxf(d.roughness, 0.75)
			m.surface_set_material(s, d)
	return m


func _prop(path: String, pos: Vector3, yaw: float, s := 1.0, collide := false, vis := 70.0) -> Node3D:
	var info := _model(path)
	var n := Node3D.new()
	n.name = path.get_file().get_basename()
	n.position = pos
	n.rotation.y = yaw
	n.scale = Vector3.ONE * s
	for p in info.parts:
		var mi := MeshInstance3D.new()
		mi.mesh = p[0]
		mi.transform = p[1]
		mi.visibility_range_end = vis
		n.add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		var a: AABB = info.aabb
		bs.size = a.size
		cs.shape = bs
		cs.position = a.get_center()
		body.add_child(cs)
		n.add_child(body)
	props.add_child(n)
	return n


func _lamp(p: Vector2, nrm: Vector2) -> void:
	lamps += 1
	var yaw := atan2(nrm.x, nrm.y)  # the arm (model +Z) reaches over the road
	var base := Vector3(p.x, 0.12, p.y)
	var n := _prop(P + "StreetLights.gltf", base, yaw, 1.0, false, 140.0)
	var body := StaticBody3D.new()  # just the pole, so you can walk under the arm
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.15
	cyl.height = 6.0
	cs.shape = cyl
	cs.position.y = 3.0
	body.add_child(cs)
	n.add_child(body)
	if prs.randf() >= 0.25:
		return
	if interiors.near(p, 14.0):
		return  # no shadows on these lights: keep them away from the walk-in rooms
	lit += 1
	var head := base + Basis(Vector3.UP, yaw) * Vector3(0, 6.25, 2.5)
	var light := OmniLight3D.new()
	light.position = head - Vector3(0, 0.35, 0)
	light.light_color = Color(1.0, 0.66, 0.36)
	light.light_energy = 2.6
	light.omni_range = 15.0
	light.omni_attenuation = 1.3
	light.distance_fade_enabled = true
	light.distance_fade_begin = 70.0
	light.distance_fade_length = 20.0
	props.add_child(light)
	var glow := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(2.2, 2.2)
	glow.mesh = q
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/lamp_glow.gdshader")
	glow.material_override = gm
	glow.position = head - Vector3(0, 0.2, 0)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visibility_range_end = 120.0
	props.add_child(glow)


func _alley_pt(r: Rect2, long_x: bool, a: float, b: float) -> Vector3:
	if long_x:
		return Vector3(r.position.x + a, 0.0, r.position.y + b)
	return Vector3(r.position.x + b, 0.0, r.position.y + a)


func _alley_props(r: Rect2, wall) -> void:
	var long_x := r.size.x > r.size.y
	var length := maxf(r.size.x, r.size.y)
	var width := minf(r.size.x, r.size.y)
	var along_yaw := 0.0 if long_x else PI / 2.0
	var a := prs.randf_range(1.5, 3.0)
	while a < length - 1.0:
		var side := 0.45 if prs.randf() < 0.5 else width - 0.45
		var p := _alley_pt(r, long_x, a, side)
		if wall != null and (wall as Rect2).grow(0.8).has_point(Vector2(p.x, p.z)):
			a += 1.5
			continue
		var roll := prs.randf()
		var step := 1.6
		if roll < 0.18 and width >= 3.2:
			# dumpster (the container model at roughly dumpster size), against the wall
			var off := 0.62 if side < width / 2.0 else -0.62
			var q := _alley_pt(r, long_x, a + 1.3, side + off - (0.45 if off > 0 else -0.45))
			_prop(P + ("Container_Green.gltf" if prs.randf() < 0.5 else "Container_Red.gltf"), q, along_yaw, 0.45, true)
			spot(q, "dumpster", "Dumpster")
			step = 3.2
		elif roll < 0.55:
			if int(absf(p.x * 7.0 + p.z * 13.0)) % 4 == 0:  # one pile in four is worth a look (no extra random draws)
				spot(p, "trash", "Trash bags")
			for b in range(prs.randi_range(2, 5)):
				var f := P + ("TrashBag_1.gltf" if prs.randf() < 0.55 else "TrashBag_2.gltf")
				var jitter := Vector3(prs.randf_range(-0.3, 0.3), 0, prs.randf_range(-0.3, 0.3))
				_prop(f, p + jitter + _alley_pt(Rect2(), long_x, b * 0.45, 0.0), prs.randf() * TAU, prs.randf_range(0.9, 1.3))
		elif roll < 0.67:
			_prop(P + "Barrel.gltf", p, prs.randf() * TAU, 1.0, true)
		elif roll < 0.77:
			_prop(P + ("Pallet.gltf" if prs.randf() < 0.5 else "Pallet_Broken.gltf"), p, along_yaw + prs.randf_range(-0.4, 0.4))
		elif roll < 0.85:
			for b in range(prs.randi_range(2, 4)):
				_prop(P + "CinderBlock.gltf", p + Vector3(prs.randf_range(-0.4, 0.4), 0, prs.randf_range(-0.4, 0.4)), prs.randf() * TAU)
		elif roll < 0.92:
			_prop(P + "Wheels_Stack.gltf", p, prs.randf() * TAU, 1.0, true)
		a += step + prs.randf_range(0.5, 2.5)
	if prs.randf() < 0.22 and length > 8.0:
		var left := prs.randf() < 0.5
		var lp := _alley_pt(r, long_x, prs.randf_range(2.0, length - 2.0), 0.12 if left else width - 0.12)
		var across := _alley_pt(Rect2(), long_x, 0.0, 1.0) * (1.0 if left else -1.0)
		_wall_lamp(lp + Vector3(0, 3.1, 0), across)
	if prs.randf() < 0.4:
		var c := r.get_center()
		var f: String = P + ["Blood_1.gltf", "Blood_2.gltf", "Blood_3.gltf"][prs.randi_range(0, 2)]
		_prop(f, Vector3(c.x, 0.13, c.y), prs.randf() * TAU, 0.6)
	if wall != null:
		# An old couch dumped at the closed end.
		var w: Rect2 = wall
		var wc := w.get_center()
		var rc := r.get_center()
		var toward := Vector2(wc.x - rc.x, wc.y - rc.y).normalized()
		var at := wc - toward * (2.0 + 1.2)
		_prop(P + "Couch.gltf", Vector3(at.x, 0.12, at.y), along_yaw + prs.randf_range(-0.3, 0.3), 0.75, true)


func _plaza() -> void:
	if not root.has_meta("police_front"):
		return
	var f: Vector3 = root.get_meta("police_front")
	# A police cordon that failed: barriers across the plaza, gaps, cones.
	var x := f.x - 22.0
	while x < f.x + 22.0:
		if prs.randf() < 0.75:
			_prop(P + "TrafficBarrier_1.gltf", Vector3(x, 0.18, f.z - 9.0), prs.randf_range(-0.25, 0.25), 1.0, true)
		x += 2.2
	for k in range(8):
		_prop(P + "PlasticBarrier.gltf", Vector3(f.x + prs.randf_range(-14, 14), 0.18, f.z - prs.randf_range(2.0, 7.0)), prs.randf() * TAU, 1.0, true)
	for k in range(6):
		_prop(P + "TrafficCone_1.gltf", Vector3(f.x + prs.randf_range(-20, 20), 0.18, f.z - prs.randf_range(1.0, 11.0)), prs.randf() * TAU)
	_prop(P + "Blood_1.gltf", Vector3(f.x + 2.0, 0.19, f.z - 3.5), 0.7, 0.8)
