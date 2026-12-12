extends Node
## Test hook (`-- --shot2=name --old=x,z`): waits for the world round you to
## load, then saves shots/<name>.png and quits.

func _ready() -> void:
	var name := "shot"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot2="):
			name = a.substr(8)
	if "--noocc" in OS.get_cmdline_user_args():
		get_viewport().use_occlusion_culling = false
	await get_tree().create_timer(24.0 if "--long" in OS.get_cmdline_user_args() else 14.0).timeout
	var w = get_parent().get_node_or_null("World")
	if w:
		print("SHOT tiles loaded ", w.loaded.size(), " pending ", w.pending.size(), " world at ", w.global_position)
		var meshes := w.find_children("*", "MeshInstance3D", true, false)
		print("SHOT meshes ", meshes.size())
		for m in meshes.slice(0, 3):
			print("SHOT mesh ", m.name, " aabb ", m.global_transform * m.get_aabb(), " visible ", m.is_visible_in_tree())
	if w:
		print("SHOT shapes ", w.find_children("*", "CollisionShape3D", true, false).size())
		var p: Vector3 = w.player.global_position + Vector3(0, 1.0, 0)
		var space: PhysicsDirectSpaceState3D = w.player.get_world_3d().direct_space_state
		for d in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			var q := PhysicsRayQueryParameters3D.create(p, p + d * 40.0)
			q.exclude = [w.player.get_rid()]
			var hit := space.intersect_ray(q)
			print("SHOT ray ", d, " -> ", (str(snappedf(p.distance_to(hit.position), 0.1)) + " m") if hit else "nothing")
	var zm = get_tree().get_first_node_in_group("zombies")
	if zm:
		var near := 0
		for z in zm.list:
			if z.position.distance_to(zm.player.global_position) < 100.0:
				near += 1
		print("SHOT zombies ", zm.list.size(), " within 100 m ", near, " grid ", zm.nav.nx, "x", zm.nav.nz)
	var cam := get_viewport().get_camera_3d()
	print("SHOT cam ", cam.global_position, " far ", cam.far)
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/%s.png" % name))
	get_tree().quit()
