extends RefCounted
## Fire, explosions, smoke and scorch marks made of particles (boom.gd uses them):
## soft billboard puffs whose colour runs from white-hot through orange to soot,
## dark smoke that rolls up and spreads, flying debris and sparks, and a ragged
## scorch decal pressed onto whatever lies under a blast. The pictures are drawn
## once, in code (no files).

static var _tex := {}
static var _mats := {}


## A soft round puff, its edge broken up by noise (fire and smoke).
static func puff_tex() -> Texture2D:
	if _tex.has("puff"):
		return _tex.puff
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.08
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		for x in range(s):
			var d := Vector2(x - s / 2.0 + 0.5, y - s / 2.0 + 0.5).length() / (s / 2.0)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (0.65 + 0.35 * (n.get_noise_2d(x, y) * 0.5 + 0.5))
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_tex.puff = ImageTexture.create_from_image(img)
	return _tex.puff


## A ragged scorch: dark in the middle, streaks thrown out, a burnt rim that fades.
static func scorch_tex(v: int) -> Texture2D:
	var key := "scorch%d" % v
	if _tex.has(key):
		return _tex[key]
	var n := FastNoiseLite.new()
	n.seed = 31 + v * 17
	n.frequency = 0.05
	var rays := FastNoiseLite.new()
	rays.seed = 99 + v
	rays.frequency = 1.2
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		for x in range(s):
			var p := Vector2(x - s / 2.0, y - s / 2.0)
			var d := p.length() / (s / 2.0)
			var ang := p.angle()
			var streak := 0.55 + 0.45 * (rays.get_noise_1d(ang * 3.0) * 0.5 + 0.5)  # longer reach along some directions
			var edge := d / (0.55 + 0.45 * streak + 0.15 * n.get_noise_2d(x, y))
			var a := clampf(1.15 - edge, 0.0, 1.0)
			a = pow(a, 0.7) * (0.75 + 0.25 * n.get_noise_2d(x * 2.0, y * 2.0))
			var c := lerpf(0.02, 0.12, clampf(d, 0.0, 1.0))
			img.set_pixel(x, y, Color(c, c * 0.92, c * 0.8, clampf(a, 0.0, 0.92)))
	_tex[key] = ImageTexture.create_from_image(img)
	return _tex[key]


static func _mat(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = puff_tex()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if kind == "fire" or kind == "spark":
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if kind == "smoke":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		m.disable_receive_shadows = true
	if kind == "debris":
		m = StandardMaterial3D.new()
		m.albedo_color = Color(0.13, 0.12, 0.11)
		m.roughness = 1.0
	_mats[kind] = m
	return m


static func _ramp(stops: Array) -> Gradient:
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for st in stops:
		offs.append(float(st[0]))
		cols.append(st[1])
	var g := Gradient.new()
	g.offsets = offs
	g.colors = cols
	return g


static func _curve(points: Array) -> Curve:
	var c := Curve.new()
	for p in points:
		c.add_point(Vector2(p[0], p[1]))
	return c


static func _quad(kind: String) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.material = _mat(kind)
	return q


## Flames licking up from a point (a burning patch, a burning body, a rocket's exhaust).
static func flame(w: float, h: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 22
	p.lifetime = 0.55 + 0.25 * h
	p.mesh = _quad("fire")
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.12 * w
	p.direction = Vector3.UP
	p.spread = 14.0
	p.initial_velocity_min = 0.9 * h
	p.initial_velocity_max = 1.7 * h
	p.gravity = Vector3(0, 1.4, 0)
	p.damping_min = 0.5
	p.damping_max = 1.0
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.scale_amount_min = 0.45 * w
	p.scale_amount_max = 0.8 * w
	p.scale_amount_curve = _curve([[0.0, 0.6], [0.25, 1.0], [1.0, 0.15]])
	p.color_ramp = _ramp([[0.0, Color(1.0, 0.92, 0.65, 0.9)], [0.25, Color(1.0, 0.55, 0.12, 0.85)], [0.6, Color(0.75, 0.18, 0.04, 0.5)], [1.0, Color(0.12, 0.08, 0.06, 0.0)]])
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## A column of dark smoke over a fire, rolling and spreading as it rises.
static func smoke_column(size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 18
	p.lifetime = 5.0
	p.mesh = _quad("smoke")
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.4 * size
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0.25, 0.35, 0.1)
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -20.0
	p.angular_velocity_max = 20.0
	p.scale_amount_min = 0.9 * size
	p.scale_amount_max = 1.5 * size
	p.scale_amount_curve = _curve([[0.0, 0.4], [1.0, 2.6]])
	p.color_ramp = _ramp([[0.0, Color(0.16, 0.15, 0.14, 0.0)], [0.1, Color(0.16, 0.15, 0.14, 0.55)], [0.6, Color(0.32, 0.31, 0.3, 0.32)], [1.0, Color(0.45, 0.45, 0.45, 0.0)]])
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## An explosion at `at` (r: the blast radius): a fireball that bursts out and burns
## down to soot, a mushroom of dark smoke, debris, sparks. Added under `parent`;
## each part frees itself when it is done.
static func explosion(parent: Node, at: Vector3, r: float) -> void:
	var k := clampf(r / 6.0, 0.4, 2.0)
	var ball := CPUParticles3D.new()
	ball.one_shot = true
	ball.explosiveness = 0.92
	ball.amount = int(46 * k) + 10
	ball.lifetime = 1.1
	ball.mesh = _quad("fire")
	ball.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	ball.emission_sphere_radius = 0.6 * k
	ball.direction = Vector3.UP
	ball.spread = 180.0
	ball.initial_velocity_min = 3.0 * k
	ball.initial_velocity_max = 9.0 * k
	ball.damping_min = 6.0
	ball.damping_max = 10.0
	ball.gravity = Vector3(0, 2.5, 0)
	ball.angle_min = -180.0
	ball.angle_max = 180.0
	ball.scale_amount_min = 1.4 * k
	ball.scale_amount_max = 3.0 * k
	ball.scale_amount_curve = _curve([[0.0, 0.5], [0.15, 1.0], [1.0, 1.4]])
	ball.color_ramp = _ramp([[0.0, Color(1.0, 0.97, 0.85, 1.0)], [0.12, Color(1.0, 0.75, 0.3, 0.95)], [0.35, Color(0.95, 0.35, 0.07, 0.8)], [0.7, Color(0.3, 0.1, 0.04, 0.4)], [1.0, Color(0.05, 0.04, 0.04, 0.0)]])
	_add(parent, ball, at + Vector3(0, 0.6, 0), 2.0)

	var smoke := CPUParticles3D.new()
	smoke.one_shot = true
	smoke.explosiveness = 0.75
	smoke.amount = int(30 * k) + 8
	smoke.lifetime = 6.0
	smoke.mesh = _quad("smoke")
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.9 * k
	smoke.direction = Vector3.UP
	smoke.spread = 70.0
	smoke.initial_velocity_min = 1.5 * k
	smoke.initial_velocity_max = 5.0 * k
	smoke.damping_min = 1.2
	smoke.damping_max = 2.0
	smoke.gravity = Vector3(0.2, 0.9, 0.05)
	smoke.angle_min = -180.0
	smoke.angle_max = 180.0
	smoke.angular_velocity_min = -15.0
	smoke.angular_velocity_max = 15.0
	smoke.scale_amount_min = 2.0 * k
	smoke.scale_amount_max = 3.6 * k
	smoke.scale_amount_curve = _curve([[0.0, 0.5], [1.0, 2.2]])
	smoke.color_ramp = _ramp([[0.0, Color(0.1, 0.09, 0.08, 0.0)], [0.08, Color(0.12, 0.1, 0.09, 0.75)], [0.5, Color(0.25, 0.24, 0.23, 0.45)], [1.0, Color(0.42, 0.42, 0.42, 0.0)]])
	_add(parent, smoke, at + Vector3(0, 0.8, 0), 7.0)

	var debris := CPUParticles3D.new()
	debris.one_shot = true
	debris.explosiveness = 1.0
	debris.amount = int(26 * k) + 6
	debris.lifetime = 2.2
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.04, 0.09)
	bm.material = _mat("debris")
	debris.mesh = bm
	debris.direction = Vector3.UP
	debris.spread = 65.0
	debris.initial_velocity_min = 5.0 * k
	debris.initial_velocity_max = 13.0 * k
	debris.gravity = Vector3(0, -9.8, 0)
	debris.angular_velocity_min = -720.0
	debris.angular_velocity_max = 720.0
	debris.scale_amount_min = 0.6
	debris.scale_amount_max = 2.2
	_add(parent, debris, at + Vector3(0, 0.3, 0), 2.5)

	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = int(50 * k) + 10
	sparks.lifetime = 0.9
	sparks.mesh = _quad("spark")
	sparks.direction = Vector3.UP
	sparks.spread = 90.0
	sparks.initial_velocity_min = 8.0 * k
	sparks.initial_velocity_max = 20.0 * k
	sparks.gravity = Vector3(0, -9.8, 0)
	sparks.scale_amount_min = 0.05
	sparks.scale_amount_max = 0.12
	sparks.color_ramp = _ramp([[0.0, Color(1.0, 0.9, 0.6, 1.0)], [1.0, Color(1.0, 0.4, 0.1, 0.0)]])
	_add(parent, sparks, at + Vector3(0, 0.5, 0), 1.5)


static func _add(parent: Node, p: CPUParticles3D, at: Vector3, life: float) -> void:
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	parent.get_tree().create_timer(life + p.lifetime).timeout.connect(p.queue_free)


## A ragged black scorch pressed onto the ground (and anything low) under a blast,
## only when there is ground close under it: a rocket bursting in the air leaves none.
static func scorch(parent: Node, at: Vector3, r: float, space: PhysicsDirectSpaceState3D) -> Decal:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.5, 0), at - Vector3(0, 2.0, 0), 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return null
	var d := Decal.new()
	var s := r * randf_range(1.0, 1.35)
	d.size = Vector3(s, 1.6, s)
	d.texture_albedo = scorch_tex(randi() % 3)
	d.albedo_mix = 1.0
	d.upper_fade = 0.3
	d.lower_fade = 0.3
	d.cull_mask = 1
	parent.add_child(d)
	d.global_position = hit.position
	d.rotation.y = randf() * TAU
	return d
