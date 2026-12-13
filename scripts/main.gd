extends Node3D
## Entry point: loads the baked City (or builds it if no bake exists), sets up
## light and fog, then starts either the player or the fps benchmark
## (run with `-- --bench`, optionally `--no-occ` to switch occlusion culling off).

const WT = preload("res://scripts/world_tiles.gd")
const CITY_SCENE := "res://scenes/city.scn"

var city: Node3D
var clock  # world_clock.gd
var env: Environment
var sun: DirectionalLight3D
var rain
var street_lights: Array = []
var wx_light := 1.0
var zm
var player_start := Vector3(-120.0, 0.0, 0.0)
const TESTS := ["--shot", "--skipmenu", "--pose", "--ztest", "--loottest", "--survtest", "--nettest", "--looktest", "--bot", "--skipmenu"]


func _ready() -> void:
	_setup_input()
	var t0 := Time.get_ticks_usec()
	var source := "baked"
	if WT.OLD_CITY:
		source = "browser game's City"
		city = _old_city()
	elif ResourceLoader.exists(CITY_SCENE):
		city = (load(CITY_SCENE) as PackedScene).instantiate()
	else:
		source = "generated"
		city = preload("res://scripts/city_gen.gd").new().build()
	add_child(city)
	var city_ms := (Time.get_ticks_usec() - t0) / 1000.0
	get_tree().set_meta("city_ms", city_ms)
	get_tree().set_meta("city_source", source)
	print("City %s in %.0f ms, %d buildings" % [source, city_ms, city.get_meta("buildings", 0)])
	clock = preload("res://scripts/world_clock.gd").new()
	add_child(clock)
	_environment()
	var args := OS.get_cmdline_user_args()
	if "--no-occ" in args:
		get_viewport().use_occlusion_culling = false
	if "--bench" in args:
		add_child(preload("res://scripts/bench.gd").new())
	else:
		# The start screen (sign in, your survivor), unless a test runs.
		var profile := {}
		var testing := false
		for a in args:
			if a in TESTS:
				testing = true
		if not testing:
			var menu := preload("res://scripts/menu.gd").new()
			add_child(menu)
			if "--menutest" in args:
				add_child(preload("res://scripts/menu_test.gd").new())
			profile = await menu.done
		var player := preload("res://scripts/player.gd").new()
		if profile.has("name"):
			player.look = profile
		player.position = Vector3(-120.0, 0.5, 0.0)
		player.yaw = -PI / 2.0
		for a in args:
			# --at=police, --at=flat (or flat1..flat3): start at a walk-in building.
			# --old=x,z: start at a spot of the browser game's map (its own coordinates).
			if a.begins_with("--old="):
				var xz := a.substr(6).split(",")
				player.position = preload("res://scripts/world_tiles.gd").to_godot(float(xz[0]), float(xz[1])) + Vector3(0, 0.5, 0)
			if a.begins_with("--yaw="):  # test pictures: which way the survivor faces (degrees)
				player.yaw = deg_to_rad(float(a.substr(6)))
			if a.begins_with("--at=") and city.get_meta("spawns", {}).has(a.substr(5)):
				var sp: Array = city.get_meta("spawns")[a.substr(5)]
				player.position = sp[0]
				player.yaw = sp[1]
		add_child(player)
		player.surv.setup(player, clock, city)
		var sv := preload("res://scripts/save.gd").new()
		sv.add_to_group("save")
		add_child(sv)
		sv.setup(player, clock, str(profile.get("account", "")))
		if testing:  # a test never touches your real survivor
			sv.file = "user://survivor_test.json"
		if not testing:
			sv.go_online(str(profile.get("account", "")))
			if not sv.load_into():
				player.new_survivor(str(profile.get("persona", "survivor")))
		var net := preload("res://scripts/net.gd").new()
		net.player = player
		if profile.has("name"):
			net.my_name = str(profile.name)
			net.look = preload("res://scripts/look.gd").code(profile)
		elif "--bot" in args:
			net.look = [3, 4, 5, 2, 8, 2, 6, 8]  # the test bot: Adam in a beanie
		add_child(net)
		var soc := preload("res://scripts/social.gd").new()
		soc.player = player
		soc.net = net
		soc.add_to_group("social")
		add_child(soc)
		var btl := preload("res://scripts/bottles.gd").new()
		btl.add_to_group("bottles")
		add_child(btl)
		btl.setup(player)
		var stt := preload("res://scripts/statue.gd").new()
		add_child(stt)
		stt.setup(player)
		var shr := preload("res://scripts/share.gd").new()
		add_child(shr)
		shr.setup(net, player)
		var adm := preload("res://scripts/admin.gd").new()
		add_child(adm)
		adm.setup(net, player)
		if "--nettest" in args:
			add_child(preload("res://scripts/net_test.gd").new())
		# The rest of the browser game's world round the City (exported squares, loaded as you go).
		if not "--noworld" in args and DirAccess.dir_exists_absolute("res://export_out/mats"):
			var wt := preload("res://scripts/world_tiles.gd").new()
			wt.name = "World"
			wt.add_to_group("world")
			wt.player = player
			add_child(wt)
		var lt := preload("res://scripts/loot.gd").new()
		lt.add_to_group("loot")
		add_child(lt)
		lt.setup(city, player)
		if not "--no-zombies" in args:
			zm = preload("res://scripts/zombies.gd").new()
			zm.add_to_group("zombies")
			zm.night = clock.night
			add_child(zm)
			zm.setup(city, player)
			clock.nightfall.connect(func(): zm.on_nightfall(clock.day_no()))
			clock.daybreak.connect(zm.on_daybreak)
			if "--ztest" in args:
				add_child(preload("res://scripts/zombie_test.gd").new())
		var fm := preload("res://scripts/farm.gd").new()
		fm.add_to_group("farm")
		add_child(fm)
		fm.setup(player)
		if sv.loaded_data.has("plots"):
			fm.load_state(sv.loaded_data.plots)
		var an := preload("res://scripts/animals.gd").new()
		an.add_to_group("animals")
		add_child(an)
		an.setup(player)
		if sv.loaded_data.has("animals"):
			an.load_state(sv.loaded_data.animals)
		var dr := preload("res://scripts/doors.gd").new()
		dr.add_to_group("doors")
		add_child(dr)
		dr.setup(player)
		if sv.loaded_data.has("doors"):
			dr.load_state(sv.loaded_data.doors)
		var hms := preload("res://scripts/homes.gd").new()
		hms.add_to_group("homes")
		add_child(hms)
		hms.setup(player, dr)
		if sv.loaded_data.has("homes"):
			hms.load_state(sv.loaded_data.homes)
		var qu := preload("res://scripts/quest.gd").new()
		qu.add_to_group("quest")
		add_child(qu)
		qu.city_story = city.get_meta("story", {})
		qu.setup(player, dr)
		var stg := preload("res://scripts/story.gd").new()
		stg.add_to_group("story")
		add_child(stg)
		stg.setup(player, qu)
		qu.story = stg
		qu.city_story.merge(stg.spots)
		var crs := get_tree().get_first_node_in_group("cars")
		if crs and sv.loaded_data.has("cars"):
			crs.load_state(sv.loaded_data.cars)
		if sv.loaded_data.has("quest"):
			qu.load_state(sv.loaded_data.quest)
		else:
			qu.attach()
		if bool(profile.get("story", false)) or "--newstory" in args:
			qu.start_chapter(1)
		var pk := preload("res://scripts/picks.gd").new()
		pk.add_to_group("picks")
		add_child(pk)
		pk.setup(player)
		if sv.loaded_data.has("picks"):
			pk.load_state(sv.loaded_data.picks)
		var tre := preload("res://scripts/trees.gd").new()
		tre.add_to_group("trees")
		add_child(tre)
		tre.setup(player)
		if sv.loaded_data.has("felled"):
			tre.load_state(sv.loaded_data.felled)
		if not "--simple-trees" in args:
			var nt := preload("res://scripts/near_trees.gd").new()
			nt.add_to_group("near_trees")
			add_child(nt)
			nt.setup(player)
		if not "--nograss" in args:
			var gr := preload("res://scripts/grass.gd").new()
			gr.name = "Grass"
			add_child(gr)
			gr.setup(player)
		var bu := preload("res://scripts/build.gd").new()
		bu.add_to_group("build")
		add_child(bu)
		bu.setup(player)
		if sv.loaded_data.has("built"):
			bu.load_state(sv.loaded_data.built)
		var gr := preload("res://scripts/gear.gd").new()
		gr.add_to_group("gear")
		add_child(gr)
		gr.setup(player)
		if sv.loaded_data.has("gens"):
			gr.load_state(sv.loaded_data.gens)
		var mp := preload("res://scripts/map.gd").new()
		add_child(mp)
		add_child(preload("res://scripts/sound.gd").new())
		var brd := preload("res://scripts/birds.gd").new()
		brd.add_to_group("birds")
		add_child(brd)
		brd.setup(player)
		if "--birds" in args:
			brd.t = 0.0
			for _i in range(3):
				brd._spawn(player.global_position.x, player.global_position.z)
			for f in brd.flocks:  # close by and landing, for the screenshot
				f.x = player.global_position.x + randf_range(-25.0, 25.0)
				f.z = player.global_position.z - randf_range(15.0, 30.0)
				f.y = 6.0
		mp.add_to_group("map")
		mp.setup(player)
		if preload("res://scripts/admin.gd").is_admin(profile):
			mp.admin = true  # right-click the big map: go there
			preload("res://scripts/admin.gd").kit(player)
		# Town maps you have and where you walked (minimap.js): saved; for an older
		# survivor Hometown and the town they are in; a new one knows where they start.
		if sv.loaded_data.has("maps"):
			mp.load_state(sv.loaded_data)
		elif not sv.loaded_data.is_empty():
			mp.learn("main")
			var yo: Vector2 = mp._you()
			var rr = mp.region_at(yo.x, yo.y)
			if rr != null:
				mp.learn(str(rr.id))
		var reg := str(profile.get("region", ""))
		if reg != "" and not bool(profile.get("story", false)):
			for r in mp.regions:
				if str(r.id) == reg:
					if reg == "B" and city.get_meta("spawns", {}).has("police"):
						player.global_position = city.get_meta("spawns").police[0]
					else:
						player.global_position = preload("res://scripts/world_tiles.gd").to_godot(float(r.spawn.x), float(r.spawn.z)) + Vector3(0, 0.6, 0)
					mp.learn(reg)
		elif sv.loaded_data.is_empty():
			mp.learn("B")  # a new survivor starts in the City
		var bo := preload("res://scripts/boom.gd").new()
		bo.add_to_group("boom")
		add_child(bo)
		bo.setup(player)
		for k in sv.loaded_data.get("tanks", []):
			bo.tanks_gone[str(k)] = true
		var wn := preload("res://scripts/windows.gd").new()
		wn.add_to_group("windows")
		add_child(wn)
		wn.setup(player)
		if not "--nodress" in args:
			var hd := preload("res://scripts/house_dress.gd").new()
			hd.name = "HouseDress"
			add_child(hd)
			hd.setup()
		if sv.loaded_data.has("windows"):
			wn.load_state(sv.loaded_data.windows)
		var wa := preload("res://scripts/water.gd").new()
		wa.add_to_group("water")
		add_child(wa)
		wa.setup(player)
		if sv.loaded_data.has("traps"):
			wa.load_state(sv.loaded_data.traps)
		var hud := preload("res://scripts/hud.gd").new()
		hud.player = player
		if "--pose" in args:
			add_child(preload("res://scripts/pose_test.gd").new())
		add_child(hud)
		var bp := preload("res://scripts/backpack.gd").new()
		bp.add_to_group("backpack")
		bp.player = player
		bp.loot = lt
		add_child(bp)
		if "--survtest" in args:
			add_child(preload("res://scripts/surv_test.gd").new())
		for a in args:
			if a.begins_with("--shot2="):
				add_child(preload("res://scripts/shot_test.gd").new())
		if "--looktest" in args:
			add_child(preload("res://scripts/look_test.gd").new())
		if "--loottest" in args:
			add_child(preload("res://scripts/loot_test.gd").new())


var sky_mat: ShaderMaterial
var cloud_drift := 0.0
var street_wet := -1.0


var graphics := 1
var video_path := "user://video.cfg"

func choose_graphics(index: int) -> void:
	graphics = clampi(index, 0, 2)
	var cfg := ConfigFile.new()
	cfg.set_value("video", "preset", graphics)
	if cfg.save(video_path) != OK:
		push_warning("Video settings could not be saved")
	_apply_graphics()

func _apply_graphics() -> void:
	get_tree().root.set_meta("graphics", graphics)
	var high := graphics == 2
	var low := graphics == 0
	env.ssil_enabled = high
	env.ssao_enabled = not low
	env.ssr_enabled = not low
	env.ssr_max_steps = 48 if high else 16
	env.glow_enabled = not low and not "--no-glow" in OS.get_cmdline_user_args()
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM if high else RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, not high, 0.5, 2, 50, 300)

	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if high else Viewport.SCALING_3D_MODE_FSR
	get_viewport().scaling_3d_scale = [0.60, 0.75, 1.0][graphics]
	get_viewport().mesh_lod_threshold = [2.4,1.4,1.0][graphics]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scale="):
			get_viewport().scaling_3d_scale = clampf(float(a.substr(8)), 0.4, 1.5)
	sun.directional_shadow_max_distance = [30.0,45.0,90.0][graphics]
	sun.directional_shadow_fade_start = 0.78
	sun.shadow_enabled = not low or clock.kind not in ["storm", "blizzard"]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if low else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	print("Video preset ", graphics, " scale ", get_viewport().scaling_3d_scale)

func _environment() -> void:
	var cfg := ConfigFile.new()
	var args := OS.get_cmdline_user_args()
	if RenderingServer.get_video_adapter_name().contains("Intel(R) UHD"):
		graphics = 0
	if "--skipmenu" in args:
		video_path = "user://video_test.cfg"
	elif cfg.load(video_path) == OK:
		graphics = clampi(int(cfg.get_value("video", "preset", 1)), 0, 2)
	if "--high" in args:
		graphics = 2
	elif "--performance" in args:
		graphics = 0
	elif "--balanced" in args:
		graphics = 1
	# The look slides between a grey overcast day and a near-black night
	# (cold dim moonlight, dark fog) as the clock turns: see _process.
	var day: bool = not clock.night
	env = Environment.new()
	# An overcast sky that also lights the world (ambient from the sky), shadows from the sun,
	# and ambient occlusion in corners and under things (Forward+; the browser game's post.js AO).
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = preload("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.process_mode = Sky.PROCESS_MODE_REALTIME  # the clouds move: redrawn cheaply every frame
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.sky_material = sky_mat
	env.sky = sky
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.0
	env.adjustment_enabled = true
	env.ssil_intensity = 0.8
	env.background_mode = Environment.BG_SKY
	env.fog_sky_affect = 0.3  # the clouds stay visible through the haze
	env.background_color = Color(0.42, 0.44, 0.47) if day else Color(0.025, 0.03, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.55, 0.57, 0.6) if day else Color(0.38, 0.42, 0.52)
	env.ambient_light_energy = 0.7 if day else 0.16
	env.tonemap_mode = Environment.TONE_MAPPER_ACES  # the browser game's ACES look
	env.tonemap_white = 6.0
	env.tonemap_exposure = 1.0 if day else 1.25
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.42, 0.44, 0.47) if day else Color(0.03, 0.035, 0.045)
	env.fog_density = 0.008 if day else 0.03
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	sun.light_energy = 0.55 if day else 0.07
	sun.light_color = Color(0.85, 0.88, 0.95) if day else Color(0.6, 0.7, 1.0)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	add_child(sun)
	_apply_graphics()
	rain = preload("res://scripts/rain.gd").new()
	add_child(rain)
	# Street and alley lamps come on at dusk (lights inside the walk-in rooms stay on).
	var rects: Array = city.get_meta("interior_rects", [])
	for l in city.find_children("*", "OmniLight3D", true, false):
		var p: Vector3 = (l as Node3D).global_position
		var inside := false
		for r in rects:
			if (r as Rect2).grow(0.5).has_point(Vector2(p.x, p.z)):
				inside = true
		if not inside:
			street_lights.append(l)
	_sky(0.0)


func _process(dt: float) -> void:
	_sky(dt)


## The browser game's City is part of the exported world: this node only holds what the
## rest of the game asks the City for (where to start, the story's first room) and its
## street lamps (export_out/lights_B.json), amber pools at night.
func _old_city() -> Node3D:
	var c := Node3D.new()
	c.name = "City"
	var start := WT.to_godot(-2096.0, 1196.0)
	c.set_meta("spawns", {"police": [start], "hotel": [WT.to_godot(-2239.0, 1176.0)], "flat": [start]})
	c.set_meta("story", {"hotelBed": WT.to_godot(-2239.0, 1176.0)})
	c.set_meta("interior_rects", [])
	c.set_meta("containers", [])
	var path := WT.DIR + "lights_B.json"
	var data = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var fallback: bool = not data is Array or data.is_empty()
	if fallback:
		data = JSON.parse_string(FileAccess.get_file_as_string("res://data/avenue_lights.json"))
	if data is Array:
		for l in data:
			var o := OmniLight3D.new()
			var g := WT.to_godot(float(l[0]), float(l[2]))
			o.position = Vector3(g.x, float(l[1]), g.z)
			o.light_color = Color(str(l[3])).lerp(Color("#ffb060"), 0.5)  # the grim City's amber
			o.light_energy = float(l[4]) if fallback else clampf(float(l[4]), 0.4, 2.5)
			o.distance_fade_enabled = true
			o.distance_fade_begin = 32.0
			o.distance_fade_length = 14.0
			o.omni_range = clampf(float(l[5]) if float(l[5]) > 0.0 else 12.0, 6.0, 18.0)
			o.shadow_enabled = false
			c.add_child(o)
	return c


## Day and night colours mixed by how dark it is, dimmed by the weather.
func _sky(dt: float) -> void:
	var d: float = clock.darkness()
	var w: Dictionary = clock.wx()
	wx_light += (float(w.light) - wx_light) * (1.0 if dt == 0.0 else minf(1.0, dt * 0.3))
	var l := wx_light
	var phase := fposmod(clock.t, clock.CYCLE) / float(clock.DAY_LEN)
	var dawn := (1.0 - smoothstep(0.0, 0.22, phase)) * (1.0 - d)
	var dusk := smoothstep(0.76, 1.0, phase) * (1.0 - d) * l
	env.adjustment_contrast = lerpf(1.11, 0.97, d)
	env.adjustment_saturation = lerpf(0.79 + 0.24 * l, 0.84, d)
	var day_bg := Color(0.55, 0.6, 0.66) * (0.55 + 0.45 * l)
	env.background_color = day_bg.lerp(Color(0.025, 0.03, 0.04), d)
	if sky_mat:  # the sky darkens with the night and the weather
		var sk := (1.0 - d) * (0.55 + 0.45 * l)
		var top := Color(0.02, 0.025, 0.035).lerp(Color(0.16, 0.29, 0.52).lerp(Color(0.34, 0.38, 0.44), 1.0 - l), sk)
		var hor := Color(0.03, 0.035, 0.045).lerp(Color(0.42, 0.55, 0.72).lerp(Color(0.5, 0.52, 0.55), 1.0 - l), sk)
		cloud_drift += dt * (0.004 + (1.0 - l) * 0.01)
		sky_mat.set_shader_parameter("top_color", Vector3(top.r, top.g, top.b))
		sky_mat.set_shader_parameter("horizon_color", Vector3(hor.r, hor.g, hor.b))
		sky_mat.set_shader_parameter("ground_color", Vector3(hor.r, hor.g, hor.b) * 0.3)
		sky_mat.set_shader_parameter("cover", clampf(0.3 + (1.0 - l) * 0.9, 0.0, 1.0))
		sky_mat.set_shader_parameter("light", 1.0 - d)
		sky_mat.set_shader_parameter("drift", cloud_drift)
	env.fog_light_color = env.background_color.lerp(Color(0.54,0.65,0.76), dawn * 0.55).lerp(Color(0.94,0.55,0.34), dusk * 0.42)
	# Day as the browser game lit it: a bright sky light from above (its hemisphere light,
	# warm-grey ground bounce) and a strong warm sun; grey and flat only when it is overcast.
	env.ambient_light_sky_contribution = lerpf(1.0,0.22,d)
	env.ambient_light_color = Color(0.84, 0.88, 0.93).lerp(Color(0.46, 0.54, 0.69), d)
	env.ambient_light_energy = lerpf(0.72 * (0.6 + 0.4 * l), 0.34, d)  # deeper shade: more contrast, less flat
	env.tonemap_exposure = lerpf(0.95 + 0.1 * l, 1.35, d)  # a rainy day is a dim one
	env.glow_intensity = lerpf(0.0, 0.6, d)
	env.fog_density = lerpf(0.006 + 0.012 * (1.0 - l), 0.03, d)  # haze softens the distance
	sun.light_energy = lerpf(2.1 * (0.12 + 0.88 * l * l), 0.07, d)  # under rain clouds the sun is weak: soft, faint shadows
	sun.light_color = Color(1.0, 0.945, 0.86).lerp(Color(1.0,0.61,0.36), dusk).lerp(Color(0.85,0.91,1.0),dawn).lerp(Color(0.6, 0.7, 1.0), d)
	var on := d > 0.35
	if street_lights.size() > 0 and (street_lights[0] as Light3D).visible != on:
		for s in street_lights:
			(s as Light3D).visible = on
	if graphics == 0:
		sun.shadow_enabled = clock.kind not in ["storm","blizzard"]
	rain.set_kind(clock.kind)
	# the streets get wet in the rain (puddles spread, darker and shinier) and dry slowly after
	var wet_to := 1.0 if clock.kind == "storm" else (0.8 if clock.kind == "rain" else 0.0)
	if street_wet < 0.0:
		street_wet = wet_to
	street_wet = move_toward(street_wet, wet_to, dt * (0.02 if wet_to > street_wet else 0.004)) if dt > 0.0 else wet_to
	preload("res://scripts/world_tiles.gd").set_wet(street_wet)
	if zm:
		zm.night = clock.night


func _key(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)


func _setup_input() -> void:
	_key("move_forward", [KEY_W, KEY_UP])
	_key("move_back", [KEY_S, KEY_DOWN])
	_key("move_left", [KEY_A, KEY_LEFT])
	_key("move_right", [KEY_D, KEY_RIGHT])
	_key("sprint", [KEY_SHIFT])
	_key("toggle_stats", [KEY_F3])
	_key("flashlight", [KEY_F])
	_key("switch_weapon", [KEY_Q])
	_key("reload", [KEY_R])
	_key("sneak", [KEY_ALT])
	_key("jump", [KEY_SPACE])
	_key("interact", [KEY_E])
	_key("backpack", [KEY_TAB])
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack")
		var lm := InputEventMouseButton.new()
		lm.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", lm)
	if not InputMap.has_action("aim"):
		InputMap.add_action("aim")
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("aim", m)
