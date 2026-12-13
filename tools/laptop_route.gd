extends SceneTree

func _initialize() -> void:
	call_deferred("_route")

func _route() -> void:
	var args := OS.get_cmdline_user_args()
	if not ("--skipmenu" in args and "--offline" in args):
		quit(2)
		return
	seed(4242)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await create_timer(5.0).timeout
	var world = get_first_node_in_group("world")
	if world == null or world.loaded.is_empty():
		printerr("No world loaded")
		quit(3)
		return
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp,true)
	var p = world.player
	var start := Vector3(-120.0,-0.039978,0.0)
	if "--checks" in args:
		start = p.global_position
	else:
		p.global_position = start
		p.yaw = -PI / 2.0
		p.pitch = -0.12
		await process_frame
		await RenderingServer.frame_post_draw
	print("WEATHER ",game.clock.kind," time ",game.clock.clock_text()," viewport ",root.size," args ",args)
	print("START ", start, " tiles ",world.loaded.keys()," draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var tag := "before" if "--before" in args else str(game.graphics)
	if "--checks" in args:
		await _checks(game,p,world)
		return
	root.get_texture().get_image().save_png("res://shots/laptop_"+tag+".png")
	if "--probe" in args:
		while not world.pending.is_empty():
			await process_frame
		paused = true
		for mode in ["base", "shadowless", "no actors", "near", "no sky", "no world"]:
			match mode:
				"shadowless": game.sun.shadow_enabled = false
				"no actors": game.zm.visible = false
				"near": p.cam.far = 60.0
				"no sky": game.env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
				"no world": world.visible = false
			var total := 0.0
			for i in 32:
				await process_frame
				if i >= 16:
					total += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			print(mode," ms ",total/16," triangles ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		quit()
		return
	for i in 3:
		p.global_position = start
		await create_timer(1.0).timeout
		var samples := PackedFloat64Array()
		var t0 := Time.get_ticks_usec()
		var last := t0
		var slow := 0
		var initial_cell: Vector2i = world.stream_center
		while last - t0 < 10000000:
			await process_frame
			var now := Time.get_ticks_usec()
			var ms := (now-last)/1000.0
			samples.append(ms)
			if ms > 33.0:
				slow += 1
			last = now
			# Sweep across the nearest street tile seam independently of collision stalls.
			p.global_position = start + Vector3((now-t0)*0.000007,0,0)
		samples.sort()
		print("triangles ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," GPU ms ",RenderingServer.viewport_get_measured_render_time_gpu(vp)," CPU render ms ",RenderingServer.viewport_get_measured_render_time_cpu(vp)," physics ms ",Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000," draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var n := samples.size()
		print("RUN %d fps %.2f median %.2f p95 %.2f p99 %.2f slow %.2f%% changed tiles %s end %s" % [i,n*1000000.0/(last-t0),samples[n/2],samples[int(n*.95)],samples[int(n*.99)],100.0*slow/n,world.stream_center != initial_cell,p.global_position])
	world.player = null
	while not world.pending.is_empty():
		await process_frame
	if "--lighting" in args:
		game.clock.set_process(false)
		for child in game.get_children():
			if child.get_script() and child.get_script().resource_path == "res://scripts/hud.gd":
				child.stats.visible = false
		for view in [["day",12.0],["sunset",17.6],["night",22.0]]:
			game.clock.kind = "clear"
			game.clock.t = game.clock.hour_to_t(view[1])
			game.clock.night = game.clock.darkness() > 0.5
			game.street_wet = 0.0
			game._sky(0)
			await create_timer(1.0).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://shots/laptop_"+view[0]+".png")
	print("ROUTE DONE")
	quit()

var failures := 0

func _expect(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
	print("PASS " if condition else "FAIL ", label)

func _checks(game, p, world) -> void:
	while not world.pending.is_empty():
		await process_frame
	_expect(get_first_node_in_group("net").off, "network disabled")
	_expect(get_first_node_in_group("save").file == "user://survivor_test.json", "disposable survivor")
	_expect(p.body.anim.has_animation("AimWalk"), "moving pose baked")
	game.zm.set_process(false)
	var saved := int(game.graphics)
	for id in 3:
		game.graphics = id
		game._apply_graphics()
		_expect(is_equal_approx(root.scaling_3d_scale,[0.6,0.75,1.0][id]) and game.env.ssr_enabled == (id != 0) and game.env.ssil_enabled == (id == 2), "video "+str(id))
	game.graphics = saved
	game._apply_graphics()
	game.choose_graphics(1)
	var cfg := ConfigFile.new()
	_expect(game.video_path == "user://video_test.cfg" and cfg.load(game.video_path) == OK and cfg.get_value("video","preset") == 1, "preset persistence in test file")
	game.graphics = saved
	game._apply_graphics()
	for group in ["doors","windows"]:
		var manager = get_first_node_in_group(group)
		manager.t_show = 0.0
		manager._process(0.0)
		var matches := true
		for entry in manager.list:
			var diff: Vector3 = entry.pos - p.global_position
			if absf(diff.x) < manager.SHOW and absf(diff.z) < manager.SHOW:
				if entry.node == null or not manager.view.active.has(entry.id):
					matches = false
					break
		_expect(matches and manager.view.active.size() > 0, group+" match full scan")
		var initial := manager.view.active.keys() as Array
		manager.view.update(p.global_position+Vector3(500,0,500),manager.grid,manager.GRID,manager.SHOW,manager._build)
		var gone := true
		for id in initial:
			if manager.view.active.has(id):
				gone = false
		manager.view.update(p.global_position,manager.grid,manager.GRID,manager.SHOW,manager._build)
		var restored := true
		for id in initial:
			if not manager.view.active.has(id):
				restored = false
		_expect(gone and restored, group+" unload and re-entry")
	var scene = load("res://scenes/main.tscn").instantiate()
	var menu = load("res://scripts/menu.gd").new()
	scene.add_child(menu)
	var v := VBoxContainer.new()
	menu.add_child(v)
	menu._graphics_row(v)
	_expect(v.get_child(0).get_child(1).item_count == 3, "menu choices")
	scene.free()
	var serial: int = p.step_serial
	for j in 18:
		await physics_frame
	_expect(p.step_serial == serial, "idle silence")
	for key in ["sneak","walk","sprint"]:
		if key != "walk":
			Input.action_press(key)
		Input.action_press("move_forward")
		serial = p.step_serial
		for j in 65:
			await physics_frame
			if p.step_serial > serial:
				break
		_expect(p.step_serial > serial and is_equal_approx(p.step_radius_mul,{"sneak":0.45,"walk":1.0,"sprint":1.35}[key]), key+" footfall")
		Input.action_release("move_forward")
		if key != "walk":
			Input.action_release(key)
		for j in 30:
			await physics_frame
	var water: float = p.water
	p.surv.tick(1.0,true,true,false)
	_expect(is_equal_approx(water - p.water,0.035),"sprint water drain")
	var home = get_first_node_in_group("homes").list[0].rect.get_center()
	var origin: Vector3 = p.global_position
	p.global_position = Vector3(home.x,0,home.y)
	p.surv._cold(0.5)
	_expect(p.surv.under_roof,"house shelter")
	p.global_position = origin
	p.surv._cold(0.5)
	_expect(not p.surv.under_roof,"outside storm")
	var snd = get_first_node_in_group("sound")
	_expect(snd.is_ready and snd.wind_player.playing,"wind loop active")
	# Force a walker to rely on sound for this short test by delaying its next sight sample.
	var zm = game.zm
	var z = zm.list[0]
	z.alive = true
	z.sleep = false
	z.fresh = false
	z.crawler = false
	z.lv = 0
	z.seen = false
	z.los_t = 5.0
	z.mem_t = 0.0
	z.hit_t = 0.0
	z.alert_t = 0.0
	z.position = p.global_position + Vector3(6,0,0)
	zm.nav.update(p.global_position.x,p.global_position.z)
	zm.step_seen = p.step_serial
	zm._process(0.016)
	_expect(z.mem_t == 0.0, "walker ignores idle player outside sight")
	p.step_serial += 1
	p.step_radius_mul = 1.0
	zm._process(0.016)
	_expect(z.mem_t > 0.0 and z.chasing, "walker investigates a nearby step")
	var memory: float = z.mem_t
	zm._process(0.016)
	_expect(z.mem_t < memory, "silence does not refresh memory")
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.14,2.4,4.0)
	shape.shape = box
	wall.add_child(shape)
	wall.position = p.global_position + Vector3(1,1,0)
	game.add_child(wall)
	await physics_frame
	await physics_frame
	_expect(zm._wall_between(z,p.global_position,true), "ankle-height barrier blocks crawler")
	Input.action_press("move_forward")
	for j in 35:
		await physics_frame
	var stopped: Vector3 = p.global_position
	serial = p.step_serial
	for j in 30:
		await physics_frame
	Input.action_release("move_forward")
	_expect(stopped.distance_to(p.global_position)<0.02 and serial == p.step_serial, "blocked movement makes no steps")
	print("CHECK FAILURES ",failures)
	quit(failures)
