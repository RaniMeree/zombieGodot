extends SceneTree
## Bakes the exported squares (export_out/*.gltf) into export_out/baked/*.scn:
## the old City cut out, meshes joined per material, compressed. Resumes:
## squares already baked are skipped. -- --budget=seconds to stop early.

func _init() -> void:
	var budget := 1e9
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--budget="):
			budget = float(a.substr(9))
	var wt = load("res://scripts/world_tiles.gd").new()
	var dir := "res://export_out/"
	var t0 := Time.get_ticks_msec()
	var done := 0
	var left := 0
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".gltf"):
			continue
		var name := file.get_basename()
		var out := dir + "baked/" + name + ".scn"
		if FileAccess.file_exists(out):
			continue
		if (Time.get_ticks_msec() - t0) / 1000.0 > budget:
			left += 1
			continue
		var root: Node3D = wt.build(name)
		if root == null:
			root = Node3D.new()  # nothing left (all in the City): an empty marker
			root.name = name
		var ps := PackedScene.new()
		ps.pack(root)
		ResourceSaver.save(ps, out, ResourceSaver.FLAG_COMPRESS)
		root.free()
		done += 1
		if done % 50 == 0:
			print("baked ", done, " in ", (Time.get_ticks_msec() - t0) / 1000, " s")
	print("BAKE done ", done, " left ", left, " in ", (Time.get_ticks_msec() - t0) / 1000, " s")
	wt.free()
	quit()
