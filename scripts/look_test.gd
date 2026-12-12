extends Node
## Test hook (`-- --looktest --day --no-zombies`): the ten bodies side by side
## in the street, each in its own look (some with hats), then
## shots/look_row.png.

const L := preload("res://scripts/look.gd")


func _ready() -> void:
	await get_tree().create_timer(1.0).timeout
	var p = get_tree().get_first_node_in_group("player")
	var at: Vector3 = p.global_position + Vector3(6.0, 0.0, 0.0)
	for i in range(L.BODIES.size()):
		var look := {"skin": i % 10, "hair": (i * 3) % 10, "top": i % 12, "bottom": (i + 4) % 12, "shoes": (i + 7) % 12, "hat": i % 4, "hatc": (i * 5) % 12, "body": i}
		var ch = preload("res://scripts/character.gd").new()
		ch.model_path = L.model_path(look)
		ch.height = L.body_of(look).h
		ch.hip_ref = 209.15
		get_parent().add_child(ch)
		ch.global_position = at + Vector3(0.0, 0.0, (i - 4.5) * 0.9)
		ch.rotation.y = PI / 2.0
		L.apply(ch, look)
		ch.play("Walk" if i % 2 == 0 else "Idle")
	p.visible = false
	var cam := Camera3D.new()
	get_parent().add_child(cam)
	cam.global_position = at + Vector3(-6.5, 1.3, 0.0)
	cam.look_at(at + Vector3(0, 0.9, 0))
	cam.fov = 55.0
	cam.current = true
	await get_tree().create_timer(2.0).timeout
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/look_row.png"))
	get_tree().quit()
