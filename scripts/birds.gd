extends Node3D
## Birds (birds.js): a few flocks around you. Crows over the land, gulls by the sea.
## A flock circles, then lands somewhere open to peck at the ground, and takes off
## again when you come close or a loud noise goes off near it. Only for looks: two
## MultiMeshes (bodies, wings) for all of them.

const MAX := 40
const SEA_X := 3040.0  # old-world x where the sea starts
const TYPES := {
	"crow": {"color": Color("#1c1c20"), "size": 0.24, "span": 0.55, "speed": 9.0},
	"gull": {"color": Color("#e8e8e4"), "size": 0.28, "span": 0.7, "speed": 8.0},
}

var player
var flocks: Array = []
var t := 0.0
var bodies: MultiMeshInstance3D
var wings: MultiMeshInstance3D
var startle := {}  # a loud noise: {pos, t}


func setup(p) -> void:
	player = p
	var bm := SphereMesh.new()
	bm.radius = 1.0
	bm.height = 2.0
	bm.radial_segments = 6
	bm.rings = 4
	var wm := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, -0.5), Vector3(1, 0, 0.1), Vector3(0, 0, 0.5)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
	wm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	bodies = _mm(bm, mat, MAX)
	wings = _mm(wm, mat, MAX * 2)


func _mm(mesh: Mesh, mat: Material, n: int) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1e5, -100, -1e5), Vector3(2e5, 400, 2e5))
	add_child(mi)
	return mi


## A loud noise (a shot, a blast) sends the birds near it up.
func noise(at: Vector3, r: float) -> void:
	startle = {"pos": at, "r": r}


func _spawn(px: float, pz: float) -> void:
	var a := randf() * TAU
	var d := randf_range(70.0, 140.0)
	var x := px + sin(a) * d
	var z := pz + cos(a) * d
	var type := "gull" if x - 2063.0 > SEA_X - 350.0 else "crow"
	var f := {"type": type, "x": x, "z": z, "y": randf_range(14.0, 24.0), "state": "fly", "t": randf_range(15.0, 40.0), "heading": randf() * TAU, "birds": [], "lx": 0.0, "lz": 0.0}
	for i in range(5 + randi() % 6):
		f.birds.append({"a": randf() * TAU, "r": randf_range(4.0, 13.0), "h": randf_range(-2.0, 2.0), "flap": randf() * 6.0, "rate": randf_range(9.0, 13.0), "gx": 0.0, "gz": 0.0, "peck": randf() * 3.0})
	flocks.append(f)


## Somewhere open to land: the ground (not a roof, not water) with nothing on it.
func _open_ground(x: float, z: float) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 40, z), Vector3(x, -5, z), 1 | 8)
	var r := space.intersect_ray(q)
	if r.is_empty():
		return 0.0
	if r.position.y > 0.6 or (r.collider is CollisionObject3D and (r.collider as CollisionObject3D).collision_layer & 8):
		return -1.0
	return r.position.y


func _process(dt: float) -> void:
	if player == null:
		return
	var g: Vector3 = player.global_position
	var px := g.x
	var pz := g.z
	t -= dt
	if t <= 0.0:
		t = 3.0
		flocks = flocks.filter(func(f): return absf(f.x - px) < 220.0 and absf(f.z - pz) < 220.0)
		var n := 0
		for f in flocks:
			n += f.birds.size()
		if flocks.size() < 3 and n < MAX - 11:
			_spawn(px, pz)
	var nb := 0
	var nw := 0
	var B := bodies.multimesh
	var W := wings.multimesh
	for f in flocks:
		var T: Dictionary = TYPES[f.type]
		var near := Vector2(f.x - px, f.z - pz).length()
		var loud := false
		if not startle.is_empty():
			loud = Vector2(f.x - startle.pos.x, f.z - startle.pos.z).length() < startle.r
		f.t -= dt
		if f.state == "ground" and (near < 14.0 or loud or f.t <= 0.0):  # startled
			f.state = "fly"
			f.t = randf_range(20.0, 50.0)
			f.heading = atan2(f.x - px, f.z - pz)
		elif f.state == "fly" and f.t <= 0.0:
			var a: float = f.heading + randf_range(-1.0, 1.0)
			var d := randf_range(30.0, 70.0)
			var x: float = f.x + sin(a) * d
			var z: float = f.z + cos(a) * d
			var gy := _open_ground(x, z)
			if Vector2(x - px, z - pz).length() > 25.0 and gy >= 0.0:
				f.state = "land"
				f.lx = x
				f.lz = z
				f.gy = gy
			else:
				f.t = 5.0
		if f.state == "fly":
			f.heading += dt * 0.25
			f.x += sin(f.heading) * T.speed * 0.6 * dt
			f.z += cos(f.heading) * T.speed * 0.6 * dt
			f.y += (16.0 - f.y) * dt * 0.5
		elif f.state == "land":
			var dx: float = f.lx - f.x
			var dz: float = f.lz - f.z
			var d := Vector2(dx, dz).length()
			f.heading = atan2(dx, dz)
			if d > 1.0:
				var k := minf(1.0, T.speed * dt / d)
				f.x += dx * k
				f.z += dz * k
			f.y = maxf(0.0, minf(f.y, d * 0.35))
			if d < 1.0 and f.y < 0.3:
				f.state = "ground"
				f.y = 0.0
				f.t = randf_range(30.0, 70.0)
				for b in f.birds:
					b.gx = randf_range(-4.0, 4.0)
					b.gz = randf_range(-4.0, 4.0)
		var base: float = f.get("gy", 0.0)
		for b in f.birds:
			if nb >= MAX:
				break
			var x: float
			var y: float
			var z: float
			var yaw: float
			var flap: float
			if f.state == "ground":
				b.peck += dt
				x = f.x + b.gx
				z = f.z + b.gz
				y = base + 0.12 * T.size / 0.24 + (-0.03 if sin(b.peck * 3.0) > 0.8 else 0.0)
				yaw = b.a + sin(b.peck * 0.4) * 0.8
				flap = 1.35  # wings folded along the body
				if randf() < dt * 0.3:
					b.gx += randf_range(-0.6, 0.6)
					b.gz += randf_range(-0.6, 0.6)
			else:
				b.a += dt * (T.speed / b.r) * 0.35
				b.flap += dt * b.rate
				x = f.x + cos(b.a) * b.r
				z = f.z + sin(b.a) * b.r
				y = maxf(0.3, base + f.y + b.h * (f.y / 16.0))
				yaw = -b.a
				flap = sin(b.flap) * 0.7 * (1.0 if sin(b.flap * 0.13) > 0.3 else 0.15)  # flaps, then glides
			var basis := Basis(Vector3.UP, yaw)
			B.set_instance_transform(nb, Transform3D(basis.scaled_local(Vector3(T.size * 0.45, T.size * 0.4, T.size)), Vector3(x, y, z)))
			B.set_instance_color(nb, T.color)
			nb += 1
			for side in [-1.0, 1.0]:
				var wb := basis * Basis(Vector3.BACK, side * flap) * Basis.from_scale(Vector3(side * T.span, 1.0, T.size * 0.9))
				W.set_instance_transform(nw, Transform3D(wb, Vector3(x, y + 0.02, z)))
				W.set_instance_color(nw, T.color)
				nw += 1
	B.visible_instance_count = nb
	W.visible_instance_count = nw
	startle = {}
