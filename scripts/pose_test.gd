extends Node
## Test hook (`-- --pose --day`): the survivor holding each weapon, seen from the
## front-right, standing and aiming; saves shots/pose_<weapon>[_aim].png and quits.

var player
var cam: Camera3D
var steps: Array = []
var i := 0
var wait := 0


func _ready() -> void:
	player = get_tree().get_first_node_in_group("player")
	cam = Camera3D.new()
	cam.fov = 40.0
	get_tree().current_scene.add_child(cam)
	for w in ["bat", "axe", "pistol", "shotgun", "rifle", "sniper50"]:
		steps.append([w, false])
		if w in ["pistol", "shotgun", "rifle", "sniper50"]:
			steps.append([w, true])


func _process(_dt: float) -> void:
	if i >= steps.size():
		get_tree().quit()
		return
	var s: Array = steps[i]
	if wait == 0:
		while player.weapons.current != s[0]:
			player.weapons.cool = 0.0
			player.weapons.switch(1)
		player.force_aim = s[1]
	player.pitch = 0.0  # the real mouse must not tilt the aim in these shots
	var p: Vector3 = player.global_position
	var f: Vector3 = player.facing_dir()
	var right := f.cross(Vector3.UP)
	cam.current = true
	var fs: float = 2.2 if s[1] else -2.2  # aiming: from the front; else from behind (the sling)
	cam.look_at_from_position(p + f * fs + right * 1.2 + Vector3(0, 1.5, 0), p + Vector3(0, 1.2, 0))
	wait += 1
	if wait > 40:
		var name := "pose_%s%s.png" % [s[0], "_aim" if s[1] else ""]
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/" + name))
		wait = 0
		i += 1
