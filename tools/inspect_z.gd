extends SceneTree
## Prints the node tree, skeleton and animation track paths of the survivor files.

func _init() -> void:
	for f in ["zombiegirl", "copzombie", "anim_walk", "z_crawl", "z_eat"]:
		var s: Node = (load("res://assets/zombies/%s.glb" % f) as PackedScene).instantiate()
		print("== ", f)
		_tree(s, s, 0)
		for ap in s.find_children("*", "AnimationPlayer", true, false):
			for an in (ap as AnimationPlayer).get_animation_list():
				var a := (ap as AnimationPlayer).get_animation(an)
				print("  anim ", an, " len ", a.length, " tracks ", a.get_track_count(), " root ", (ap as AnimationPlayer).root_node)
				for t in range(mini(4, a.get_track_count())):
					print("    ", a.track_get_type(t), " ", a.track_get_path(t))
		for sk in s.find_children("*", "Skeleton3D", true, false):
			var k := sk as Skeleton3D
			print("  skeleton bones ", k.get_bone_count(), " first ", k.get_bone_name(0), " hips rest y ", k.get_bone_rest(0).origin.y, " global scale ", k.global_transform.basis.get_scale() if k.is_inside_tree() else "n/a")
		s.free()
	quit()


func _tree(n: Node, top: Node, d: int) -> void:
	if d > 4:
		return
	var extra := ""
	if n is Node3D:
		extra = " scale %s" % (n as Node3D).scale
	print("  ".repeat(d + 1), n.name, " <", n.get_class(), ">", extra)
	for c in n.get_children():
		if not (c is Skeleton3D and d > 2):
			_tree(c, top, d + 1)
