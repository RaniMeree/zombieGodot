extends Node
## Test hook (`-- --nettest`): waits until another player shows up through the
## relay, says something, prints what arrived, saves shots/net_view.png and quits.

var t := 0.0
var done := false
var heard: Array = []


func _ready() -> void:
	var net = get_tree().get_first_node_in_group("net")
	net.event.connect(func(m): heard.append(m))


func _process(dt: float) -> void:
	t += dt
	var net = get_tree().get_first_node_in_group("net")
	if done:
		return
	if t > 40.0:
		print("NETTEST nobody came; online %s" % net.online())
		get_tree().quit()
		done = true
		return
	if net.count() > 0 and t > 12.0:
		done = true
		var o: Dictionary = net.others.values()[0]
		print("NETTEST online %s, others %d: %s at (%.1f, %.1f) anim %s speed %.1f holding %s" % [net.online(), net.count(), o.n, o.x, o.z, o.body.current, o.sp, o.wp])
		net.send({"t": "chat", "m": "t", "x": "Hello from the Godot test"})
		await get_tree().create_timer(2.0).timeout
		var p = get_tree().get_first_node_in_group("player")
		var cam: Camera3D = get_viewport().get_camera_3d()
		print("NETTEST heard: ", heard)
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/net_view.png"))
		get_tree().quit()
