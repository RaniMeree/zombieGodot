extends Node
## Test hook (`-- --ztest [--day]`): checks the dead without anyone playing.
## Prints how long the walk grid search takes, then fires a shot into the air
## and counts who comes; shoots one in the head, one in the leg and hits a
## third, prints what happened, and saves shots/ztest_*.png from a camera
## behind and above the survivor.

var zm
var player
var cam: Camera3D
var t := 0.0
var step := 0


func _ready() -> void:
	zm = get_tree().get_first_node_in_group("zombies")
	player = get_tree().get_first_node_in_group("player")
	cam = Camera3D.new()
	cam.fov = 60.0
	get_tree().current_scene.add_child(cam)
	var t0 := Time.get_ticks_usec()
	for i in range(10):
		zm.nav.update(player.global_position.x + i * 0.3, player.global_position.z)
	print("ZTEST nav search: %.1f ms each" % ((Time.get_ticks_usec() - t0) / 10000.0))
	var reached := 0
	for v in zm.nav.dist:
		if v >= 0:
			reached += 1
	var p: Vector3 = player.global_position
	var row := ""
	for dj in range(-6, 7):
		row += "\n"
		for di in range(-10, 11):
			row += "#" if zm.nav.blocked(p.x + di * 0.5, p.z + dj * 0.5) else "."
	print("ZTEST reached %d cells; around the player:%s" % [reached, row])


func _shot(name: String) -> void:
	var p: Vector3 = player.global_position
	var f: Vector3 = player.facing_dir()
	cam.current = true
	cam.look_at_from_position(p - f * 7.0 + Vector3(0, 6.0, 0), p + f * 6.0)
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/ztest_%s.png" % name))


func _count() -> String:
	var shown := 0
	var chasing := 0
	var bodies := 0
	var eating := 0
	var crawl := 0
	var near := 0
	for z in zm.list:
		if z.alive and z.chasing:
			chasing += 1
		if z.body != null:
			bodies += 1
		if z.eating:
			eating += 1
		if z.crawler:
			crawl += 1
		if z.alive and z.position.distance_to(player.global_position) < 20.0:
			near += 1
	return "alive %d near20 %d chasing %d with body %d eating %d crawling %d hp %.0f fps %d" % [zm.list.size(), near, chasing, bodies, eating, crawl, player.hp, Engine.get_frames_per_second()]


func _process(dt: float) -> void:
	t += dt
	player.hp = 100.0  # stay alive for the test
	if step == 0 and t > 4.0:
		print("ZTEST start: ", _count())
		_shot("start")
		player.weapons._make_noise(player.global_position, 40.0)
		step = 1
	elif step == 1 and t > 12.0:
		print("ZTEST 8 s after a shot: ", _count())
		_shot("after_shot")
		var near: Array = []
		for z in zm.list:
			if z.alive and not z.crawler and z.position.distance_to(player.global_position) < 30.0:
				near.append(z)
		near.sort_custom(func(a, b): return a.position.distance_to(player.global_position) < b.position.distance_to(player.global_position))
		if near.size() >= 3:
			near[0].shot_hit(2.0, near[0].global_position + Vector3(0, near[0].h * 0.9, 0), Vector3.FORWARD)
			near[1].shot_hit(2.0, near[1].global_position + Vector3(0, 0.6, 0), Vector3.FORWARD)
			near[2].shot_hit(2.0, near[2].global_position + Vector3(0, 1.2, 0), Vector3.FORWARD)
			print("ZTEST head shot: alive=%s  leg shot: crawler=%s alive=%s  body shot (first): alive=%s hp=%.0f" % [near[0].alive, near[1].crawler, near[1].alive, near[2].alive, near[2].hp])
		step = 2
	elif step == 2 and t > 15.0:
		print("ZTEST end: ", _count())
		_shot("end")
		get_tree().quit()
