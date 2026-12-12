extends SceneTree
## Graphics showcase (not the game): one abandoned street corner built the way the
## whole game could look on a computer without a graphics card. Real PBR surfaces
## (colour, bumps, roughness), scanned props, a real tree, low golden sun, soft shadows,
## ambient occlusion, bounced light, reflections in puddles, haze and clouds.
## Run: godot --path . -s res://tools/showcase.gd   (saves shots/showcase_<n>.png and
## prints the frame rate of each view).

const TEX := "res://assets/showcase/tex/"
const WT = preload("res://scripts/world_tiles.gd")
var scene: Node3D
var cam: Camera3D
var texs := {}


func _tex(f: String, srgb := true) -> Texture2D:
	if texs.has(f):
		return texs[f]
	var img := Image.load_from_file(ProjectSettings.globalize_path(TEX + f))
	if img == null:
		return null
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	texs[f] = t
	return t


func pbr(name: String, scale: float, tint := Color.WHITE, rough_default := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(name + "_diff_1k.jpg")
	m.albedo_color = tint
	var n := _tex(name + "_nor_gl_1k.jpg")
	if n:
		m.normal_enabled = true
		m.normal_texture = n
		m.normal_scale = 1.3
	var r := _tex(name + "_rough_1k.jpg")
	if r:
		m.roughness_texture = r
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.roughness = rough_default
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func box(size: Vector3, at: Vector3, m: Material, rot := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	mi.rotation.y = rot
	scene.add_child(mi)
	return mi


func model(file: String, at: Vector3, size: float, rot := 0.0, dir := "res://assets/showcase/") -> MeshInstance3D:
	var m: ArrayMesh = WT.real_mesh_at(dir, file)
	var a := m.get_aabb()
	var k := size / maxf(a.size.x, maxf(a.size.y, a.size.z))
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.scale = Vector3.ONE * k
	mi.rotation.y = rot
	mi.position = at - Vector3(a.get_center().x * k, a.position.y * k, a.get_center().z * k).rotated(Vector3.UP, rot)
	scene.add_child(mi)
	return mi


## A house: brick or plank walls, a tiled gable roof, dark windows with white frames
## and sills, a door, a concrete base.
func house(at: Vector3, w: float, d: float, wall: Material, rot: float) -> void:
	var h := Node3D.new()
	h.position = at
	h.rotation.y = rot
	scene.add_child(h)
	var add := func(size: Vector3, p: Vector3, m: Material) -> void:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = size
		mi.mesh = b
		mi.material_override = m
		mi.position = p
		h.add_child(mi)
	var wh := 3.2
	add.call(Vector3(w, wh, d), Vector3(0, wh / 2.0, 0), wall)
	add.call(Vector3(w + 0.2, 0.35, d + 0.2), Vector3(0, 0.17, 0), pbr("cracked_concrete_wall", 2.0, Color(0.8, 0.8, 0.78)))
	# gable roof: two tilted slabs
	var roof := pbr("clay_roof_tiles_02", 2.0, Color(0.75, 0.6, 0.55))
	var pitch := 0.6
	var half := d / 2.0 + 0.5
	var slab_len := half / cos(pitch)
	for s in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(w + 0.8, 0.14, slab_len)
		mi.mesh = b
		mi.material_override = roof
		mi.position = Vector3(0, wh + tan(pitch) * half / 2.0, s * half / 2.0)
		mi.rotation.x = s * pitch
		h.add_child(mi)
	# gable ends (triangles)
	var tri := PrismMesh.new()
	tri.size = Vector3(d, tan(pitch) * d / 2.0, 0.2)
	for s in [-1.0, 1.0]:
		var mi := MeshInstance3D.new()
		mi.mesh = tri
		mi.material_override = wall
		mi.position = Vector3(s * (w / 2.0 - 0.1), wh + tri.size.y / 2.0, 0)
		mi.rotation.y = PI / 2.0
		h.add_child(mi)
	# windows on the front (+z) and a door
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.05, 0.06, 0.07)
	glass.roughness = 0.05
	glass.metallic = 0.6
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color(0.85, 0.84, 0.8)
	frame.roughness = 0.6
	var n := int(w / 3.0)
	for i in range(n):
		var x := -w / 2.0 + (i + 0.5) * w / n
		if i == n / 2:
			add.call(Vector3(1.0, 2.1, 0.08), Vector3(x, 1.05 + 0.35, d / 2.0 + 0.02), pbr("brown_planks_05", 1.0, Color(0.6, 0.5, 0.45)))
			add.call(Vector3(1.2, 0.1, 0.12), Vector3(x, 2.5, d / 2.0 + 0.04), frame)
			continue
		add.call(Vector3(1.2, 1.3, 0.06), Vector3(x, 1.9, d / 2.0 + 0.01), glass)
		add.call(Vector3(1.36, 0.08, 0.1), Vector3(x, 2.58, d / 2.0 + 0.04), frame)
		add.call(Vector3(1.36, 0.08, 0.1), Vector3(x, 1.22, d / 2.0 + 0.04), frame)
		add.call(Vector3(0.08, 1.4, 0.1), Vector3(x - 0.64, 1.9, d / 2.0 + 0.04), frame)
		add.call(Vector3(0.08, 1.4, 0.1), Vector3(x + 0.64, 1.9, d / 2.0 + 0.04), frame)
		add.call(Vector3(0.06, 1.3, 0.08), Vector3(x, 1.9, d / 2.0 + 0.04), frame)
		add.call(Vector3(1.5, 0.08, 0.25), Vector3(x, 1.15, d / 2.0 + 0.1), frame)


func _init() -> void:
	scene = Node3D.new()
	get_root().add_child.call_deferred(scene)
	await process_frame
	# ---- ground, road, pavement ----
	var grass := pbr("sparse_grass", 3.0, Color(0.62, 0.72, 0.5))
	box(Vector3(80, 0.2, 80), Vector3(0, -0.1, 0), grass)
	var road := ShaderMaterial.new()
	road.shader = preload("res://shaders/street.gdshader")
	road.set_shader_parameter("tex", _tex("asphalt_02_diff_1k.jpg"))
	road.set_shader_parameter("nrm", _tex("asphalt_02_nor_gl_1k.jpg"))
	road.set_shader_parameter("has_nrm", true)
	road.set_shader_parameter("uv_scale", Vector2(20, 1.6))
	road.set_shader_parameter("wet", 0.35)
	var rd := box(Vector3(80, 0.04, 8), Vector3(0, 0.02, 0), road)
	var pave := ShaderMaterial.new()
	pave.shader = road.shader
	pave.set_shader_parameter("tex", _tex("brushed_concrete_diff_1k.jpg"))
	pave.set_shader_parameter("nrm", _tex("brushed_concrete_nor_gl_1k.jpg"))
	pave.set_shader_parameter("has_nrm", true)
	pave.set_shader_parameter("uv_scale", Vector2(20, 1.2))
	pave.set_shader_parameter("look", 1)
	pave.set_shader_parameter("wet", 0.35)
	for s in [-1.0, 1.0]:
		box(Vector3(80, 0.16, 3.0), Vector3(0, 0.08, s * 5.5), pave)
		box(Vector3(80, 0.18, 0.2), Vector3(0, 0.09, s * 4.1), pbr("cracked_concrete_wall", 1.0))
	# ---- houses ----
	house(Vector3(-9, 0.3, -13), 12, 8, pbr("red_brick", 2.5, Color(0.9, 0.85, 0.82)), 0.0)
	house(Vector3(8, 0.3, -13.5), 10, 8, pbr("weathered_plank_siding", 2.5, Color(0.62, 0.66, 0.7)), 0.0)
	house(Vector3(-4, 0.3, 14), 11, 8, pbr("weathered_plank_siding", 2.5, Color(0.85, 0.8, 0.7)), PI)
	house(Vector3(13, 0.3, 14.5), 10, 8, pbr("red_brick", 2.5, Color(0.75, 0.7, 0.68)), PI)
	# ---- props ----
	var I := "res://assets/items/"
	model("barrel", Vector3(-3.5, 0.16, -6.4), 0.9)
	model("barrel", Vector3(-2.7, 0.16, -6.8), 0.9, 1.3)
	model("trashbag", Vector3(-1.8, 0.16, -6.3), 0.7, 0.4)
	model("trashbag", Vector3(-2.2, 0.16, -5.6), 0.6, 2.0)
	model("wooden_crate", Vector3(4.0, 0.16, -6.5), 0.75, 0.3, I)
	model("wooden_crate", Vector3(4.1, 0.91, -6.5), 0.7, 0.9, I)
	model("cardboard_box", Vector3(5.0, 0.16, -6.0), 0.5, 0.5, I)
	model("tyre", Vector3(2.5, 0.08, 3.0), 0.7, 0.2, I)
	model("jerrycan", Vector3(1.0, 0.04, -2.5), 0.45, 1.1, I)
	model("lamp_post", Vector3(-6, 0.16, -5.2), 5.0)
	model("lamp_post", Vector3(12, 0.16, 5.2), 5.0, PI)
	model("dead_tree", Vector3(-14, 0, -7), 5.0, 0.7)
	model("tree", Vector3(2, 0, -8.5), 7.0, 0.3)
	model("tree", Vector3(20, 0, 9.5), 8.0, 2.0)
	# ---- light: a low warm late-afternoon sun, sky, shadows, AO, bounce, reflections, haze ----
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-22, -125, 0)
	sun.light_energy = 2.4
	sun.light_color = Color(1.0, 0.86, 0.7)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.6
	sun.directional_shadow_max_distance = 60.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	scene.add_child(sun)
	var env := Environment.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("top_color", Vector3(0.12, 0.22, 0.45))
	sky_mat.set_shader_parameter("horizon_color", Vector3(0.75, 0.68, 0.6))
	sky_mat.set_shader_parameter("ground_color", Vector3(0.2, 0.2, 0.2))
	sky_mat.set_shader_parameter("cover", 0.45)
	sky_mat.set_shader_parameter("light", 1.0)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.1
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 2.2
	env.ssil_enabled = true
	env.ssil_intensity = 1.0
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_bloom = 0.08
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.66, 0.62)
	env.fog_density = 0.005
	env.fog_sun_scatter = 0.25
	env.fog_sky_affect = 0.2
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.05
	# --low: the setting for a laptop without a graphics card: no bounced light, fewer
	# reflection steps, the 3D drawn at 70 % and sharpened back up (FSR)
	var low := "--low" in OS.get_cmdline_user_args()
	if low:
		env.ssil_enabled = false
		env.ssr_max_steps = 16
		env.ssao_radius = 1.0
		RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, true, 0.5, 2, 50, 300)
		RenderingServer.environment_set_ssr_roughness_quality(RenderingServer.ENV_SSR_ROUGHNESS_QUALITY_DISABLED)
		get_root().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
		get_root().scaling_3d_scale = 0.7
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = 40.0
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
	cam = Camera3D.new()
	cam.fov = 62.0
	scene.add_child(cam)
	cam.make_current()
	if "--cost" in OS.get_cmdline_user_args():
		cam.look_at_from_position(Vector3(-12, 1.7, 2.5), Vector3(6, 1.4, -4))
		var trees: Array = scene.get_children().filter(func(n): return n is MeshInstance3D and n.mesh is ArrayMesh and n.mesh.get_aabb().size.y > 3.0)
		var steps := [
			["everything", func(): pass],
			["no reflections", func(): env.ssr_enabled = false],
			["no bounced light", func(): env.ssil_enabled = false],
			["no ambient occlusion", func(): env.ssao_enabled = false],
			["no glow/fog", func(): env.glow_enabled = false; env.fog_enabled = false],
			["no sun shadows", func(): sun.shadow_enabled = false],
			["no scanned trees", func(): for t in trees: t.visible = false],
			["3D at 70%", func(): get_root().scaling_3d_scale = 0.7],
		]
		for st in steps:
			(st[1] as Callable).call()
			for f in range(20):
				await process_frame
			var t0 := Time.get_ticks_msec()
			for f in range(40):
				await process_frame
			print("COST %-22s %.1f fps" % [st[0], 40000.0 / maxf(1.0, Time.get_ticks_msec() - t0)])
		quit()
		return
	var views := [
		[Vector3(-12, 1.7, 2.5), Vector3(6, 1.4, -4)],
		[Vector3(9, 1.7, -2.0), Vector3(-4, 2.2, -12)],
		[Vector3(-3, 1.2, -3.2), Vector3(4, 0.6, -6.5)],
	]
	for i in range(views.size()):
		var v: Array = views[i]
		cam.look_at_from_position(v[0], v[1])
		for f in range(30):
			await process_frame
		var t0 := Time.get_ticks_msec()
		for f in range(60):
			await process_frame
		var fps := 60000.0 / maxf(1.0, Time.get_ticks_msec() - t0)
		print("SHOWCASE%s view %d: %.1f fps at %s" % [" LOW" if low else "", i + 1, fps, get_root().size])
		get_root().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/showcase%s_%d.png" % ["_low" if low else "", i + 1]))
	quit()
