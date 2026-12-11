extends Node3D
## Entry point: loads the baked City (or builds it if no bake exists), sets up
## light and fog, then starts either the player or the fps benchmark
## (run with `-- --bench`, optionally `--no-occ` to switch occlusion culling off).

const CITY_SCENE := "res://scenes/city.scn"

var city: Node3D


func _ready() -> void:
	_setup_input()
	var t0 := Time.get_ticks_usec()
	var source := "baked"
	if ResourceLoader.exists(CITY_SCENE):
		city = (load(CITY_SCENE) as PackedScene).instantiate()
	else:
		source = "generated"
		city = preload("res://scripts/city_gen.gd").new().build()
	add_child(city)
	var city_ms := (Time.get_ticks_usec() - t0) / 1000.0
	get_tree().set_meta("city_ms", city_ms)
	get_tree().set_meta("city_source", source)
	print("City %s in %.0f ms, %d buildings" % [source, city_ms, city.get_meta("buildings", 0)])
	_environment()
	var args := OS.get_cmdline_user_args()
	if "--no-occ" in args:
		get_viewport().use_occlusion_culling = false
	if "--bench" in args:
		add_child(preload("res://scripts/bench.gd").new())
	else:
		var player := preload("res://scripts/player.gd").new()
		player.position = Vector3(-120.0, 0.5, 0.0)
		player.yaw = -PI / 2.0
		add_child(player)
		var hud := preload("res://scripts/hud.gd").new()
		hud.player = player
		add_child(hud)


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.42, 0.44, 0.47)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.57, 0.6)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.42, 0.44, 0.47)
	env.fog_density = 0.008
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	sun.light_energy = 0.55
	sun.light_color = Color(0.85, 0.88, 0.95)
	add_child(sun)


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
	if not InputMap.has_action("aim"):
		InputMap.add_action("aim")
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("aim", m)
