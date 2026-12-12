extends SceneTree
func _init() -> void:
	var WT = load("res://scripts/world_tiles.gd")
	print("FR ", WT.fronds(), " BARK ", WT.bark())
	var c = WT.cone_mesh(AABB(Vector3(-1, -0.5, -1), Vector3(2, 1, 2)), 3)
	print("CONE ", c)
	var w = WT.new()
	var k = w._kinds_from("okinds")
	print("KINDS ", k.keys())
	quit()
