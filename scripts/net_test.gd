extends Node
## Test hook (`-- --nettest`, with a `--bot` game on the same relay): waits for
## the bot, then chats, teams up, gives it something, trades (a bat for its
## rounds), hits it once, prints every step and saves shots/net_view.png.

var t := 0.0
var step := 0
var heard: Array = []
var oid := 0
var ask_t := 0.0


func _ready() -> void:
	var net = get_tree().get_first_node_in_group("net")
	net.event.connect(func(m): heard.append(str(m.t)); print("NETTEST got ", m.t, " ", m.get("n", ""), " ", m.get("x", ""), m.get("get", "")))


func _process(dt: float) -> void:
	t += dt
	var net = get_tree().get_first_node_in_group("net")
	var p = get_tree().get_first_node_in_group("player")
	var so = get_tree().get_first_node_in_group("social")
	if t > 70.0:
		print("NETTEST timed out at step %d" % step)
		get_tree().quit()
		return
	if step == 0 and net.count() > 0 and t > 8.0:
		step = 1
		oid = net.others.keys()[0]
		var o: Dictionary = net.others[oid]
		print("NETTEST sees %s at (%.1f, %.1f) anim %s speed %.1f holding %s" % [o.n, o.x, o.z, o.body.current, o.sp, o.wp])
		so.mode = "t"
		so._submit("Hello from the Godot test")
		net.send({"t": "team", "to": oid})
	elif step == 1 and net.mates.has(oid):
		step = 2
		print("NETTEST teamed up: name tag green %s" % (net.others[oid].tag.modulate.g > 0.99))
		# Stand next to the bot for the give and the trade (the relay checks the distance).
		p.bot = false
		_follow(p, net)
		ask_t = 1.5
	elif step == 2:
		_follow(p, net)
		ask_t -= dt
		if ask_t <= 0.0 and so.tr.is_empty():
			ask_t = 3.0
			if p.inv.count("map") > 0:
				so._give(oid, "map")
			net.send({"t": "trade", "to": oid})
		if not so.tr.is_empty() and so.tr.mine.is_empty():
			so._trade_put("bat")
		if not so.tr.is_empty() and not so.tr.them.is_empty() and not so.tr.me_ok:
			net.send({"t": "tok", "v": so.tr.v})
		if "tdone" in heard:
			step = 3
			print("NETTEST after trade: bat %d ammo9 %d map %d" % [p.inv.count("bat"), p.inv.count("ammo9"), p.inv.count("map")])
			var o: Dictionary = net.others[oid]
			var d: Vector3 = Vector3(o.x, 0, o.z) - p.global_position
			p.yaw = atan2(-d.x, -d.z)
			p.model.rotation.y = p.yaw
	elif step == 3 and t > 0.0:
		_follow(p, net)
		step = 4
		await get_tree().create_timer(1.5).timeout
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/net_view.png"))
		print("NETTEST heard: ", heard)
		get_tree().quit()


## Stay 1.6 m from the bot, facing it.
func _follow(p, net) -> void:
	if not net.others.has(oid):
		return
	var o: Dictionary = net.others[oid]
	var c := Vector3(o.x, p.global_position.y, o.z)
	var back := Basis(Vector3.UP, o.f) * Vector3(0, 0, 1)
	p.global_position = c - Vector3(back.x, 0, back.z) * 2.2 + Vector3(0.6, 0, 0)
	var d: Vector3 = c - p.global_position
	p.yaw = atan2(-d.x, -d.z)
	p.model.rotation.y = p.yaw
	p.pitch = -0.15
