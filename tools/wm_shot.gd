extends SceneTree
## Renders each model in assets/items in a row with its size and axes printed, to
## see which way each one lies (shots/items_row.png).
func _init() -> void:
	var WT = load("res://scripts/world_tiles.gd")
	var root := Node3D.new()
	get_root().add_child.call_deferred(root)
	var files := ["rifle_bolt", "pistol", "bat", "crowbar", "hatchet", "machete"]
	var x := 0.0
	for f in files:
		var m: ArrayMesh = WT.real_mesh_at("res://assets/items/", f)
		var a := m.get_aabb()
		print("ITEM ", f, " aabb ", a)
		var mi := MeshInstance3D.new()
		mi.mesh = m
		var k := 0.9 / maxf(a.size.x, maxf(a.size.y, a.size.z))
		mi.scale = Vector3.ONE * k
		mi.position = Vector3(x, 0, 0) - a.get_center() * k
		root.add_child(mi)
		# axis markers: red +x, green +y, blue -z (forward)
		for ax in [[Vector3(0.25, 0, 0), Color.RED], [Vector3(0, 0.25, 0), Color.GREEN], [Vector3(0, 0, -0.25), Color.BLUE]]:
			var b := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.02, 0.02, 0.02) + (ax[0] as Vector3).abs()
			b.mesh = bm
			var mat := StandardMaterial3D.new()
			mat.albedo_color = ax[1]
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			b.material_override = mat
			b.position = Vector3(x, -0.6, 0) + ax[0] * 0.5
			root.add_child(b)
		x += 1.1
	var cam := Camera3D.new()
	cam.position = Vector3(x * 0.5 - 0.55, 0.4, 3.2)
	cam.look_at_from_position(cam.position, Vector3(x * 0.5 - 0.55, -0.1, 0))
	root.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0)
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.55, 0.6)
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	root.add_child(env)
	for i in range(20):
		await process_frame
	cam.make_current()
	for i in range(10):
		await process_frame
	get_root().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/items_row.png"))
	quit()
