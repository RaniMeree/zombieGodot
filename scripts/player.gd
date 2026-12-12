extends CharacterBody3D
## The survivor, over-the-shoulder (Resident Evil style), with the browser
## game's body, clips and movement numbers (player.js): walk 4.5 m/s, sprint 7
## while you have breath (winded under 3 until back over 25), sneak 1.7 (hold
## Alt, crouched, quiet), speed builds up and dies away over a fraction of a
## second, Space jumps. Right mouse aims (the camera closes in over the right
## shoulder); click swings or shoots; Q or the wheel switches weapon; R reloads.

const SENS := 0.0025
const WALK := 4.5
const SPRINT := 7.0
const SNEAK := 1.7
const AIM_WALK := 2.2

var yaw := 0.0
var pitch := -0.12
var aiming := false
var force_aim := false  # test hook (pose_test.gd)
var sneaking := false
var settle := 0.3  # seconds to ignore mouse motion after capture (the warp jumps)

var hp := 100.0
var stamina := 100.0
var winded := false
var alive := true
var grabbed := false  # held by one of the dead (zombies.gd): no walking until you tear free
var hurt_t := 0.0

var torch: SpotLight3D
var model: Node3D
var body  # character.gd
var weapons  # weapons.gd
var inv = preload("res://scripts/inventory.gd").new()  # the backpack
var food := 100.0   # filled by eating; stage 7 makes them run down
var water := 100.0
var surv = preload("res://scripts/survival.gd").new()  # food, water, rest, cold, infection (stage 7)
var moving_now := false
var bot := "--bot" in OS.get_cmdline_user_args()
var sprinting_now := false
var cam_yaw: Node3D
var cam_pitch: Node3D
var arm: SpringArm3D
var cam: Camera3D
var hvel := Vector3.ZERO


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.3
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.78
	cs.shape = cap
	cs.position.y = 0.89
	add_child(cs)

	model = Node3D.new()
	add_child(model)
	body = preload("res://scripts/character.gd").new()
	model.add_child(body)

	cam_yaw = Node3D.new()
	add_child(cam_yaw)
	cam_pitch = Node3D.new()
	cam_pitch.position.y = 1.6
	cam_yaw.add_child(cam_pitch)
	arm = SpringArm3D.new()
	arm.spring_length = 2.6
	arm.collision_mask = 1
	arm.margin = 0.15
	var sph := SphereShape3D.new()
	sph.radius = 0.2
	arm.shape = sph
	arm.position.x = 0.5
	arm.add_excluded_object(get_rid())
	cam_pitch.add_child(arm)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.far = 500.0
	arm.add_child(cam)
	cam.current = true
	# Flashlight held at the chest, pointing where you look; F toggles it.
	torch = make_torch()
	torch.position = Vector3(0.25, -0.2, -0.35)
	cam_pitch.add_child(torch)
	model.rotation.y = yaw

	weapons = preload("res://scripts/weapons.gd").new()
	weapons.player = self
	add_child(weapons)
	add_child(surv)
	# Your own clothes (a T-shirt, trousers and sneakers: a little warmth).
	inv.worn = {"top": "top_8", "bottom": "bottom_0", "shoes": "shoes_2"}
	# A new survivor (player.js respawn): the old backpack, a map and a baseball bat in hand.
	inv.give("map")
	weapons.give("bat")
	weapons.hold("bat")
	if "--testkit" in OS.get_cmdline_user_args():
		# The browser game's TEST ARMS, for trying things out: every weapon and some rounds.
		inv.bag = "armybag"
		for w in ["knife", "crowbar", "axe", "pistol", "shotgun", "rifle"]:
			weapons.give(w, true)
		inv.give("ammo9", 45)
		inv.give("shells", 18)
		inv.give("ammo556", 60)
	if not "--shot" in OS.get_cmdline_user_args():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _window_open() -> bool:
	var bp := get_tree().get_first_node_in_group("backpack")
	return bp != null and bp.visible


static func make_torch() -> SpotLight3D:
	var s := SpotLight3D.new()
	s.light_color = Color(1.0, 0.95, 0.85)
	s.light_energy = 5.0
	s.spot_range = 30.0
	s.spot_angle = 24.0
	s.spot_angle_attenuation = 1.4
	s.spot_attenuation = 1.1
	s.shadow_enabled = true
	s.shadow_bias = 0.05
	return s


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("flashlight"):
		torch.visible = not torch.visible
	if not alive:
		if e is InputEventKey and e.pressed and e.keycode == KEY_ENTER:
			get_tree().reload_current_scene()
		return
	if grabbed and not e.is_echo():
		for a in ["move_forward", "move_back", "move_left", "move_right"]:
			if e.is_action_pressed(a):
				var zm := get_tree().get_first_node_in_group("zombies")
				if zm:
					zm.struggle(1)
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if e.is_action_pressed("switch_weapon"):
		weapons.switch(1)
	elif e.is_action_pressed("reload"):
		weapons.reload()
	elif captured and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
		weapons.switch(-1)
	elif captured and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		weapons.switch(1)
	if e is InputEventMouseMotion and captured and settle <= 0.0:
		yaw -= e.relative.x * SENS
		pitch = clampf(pitch - e.relative.y * SENS, -1.2, 0.9)
	elif e.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif e is InputEventMouseButton and e.pressed and not captured and not _window_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		settle = 0.2


## Turn the body to where the camera looks at once (a swing or a shot goes there).
func face_aim() -> void:
	model.rotation.y = yaw


func facing_dir() -> Vector3:
	return Basis(Vector3.UP, model.rotation.y) * Vector3.FORWARD


## Recoil: the view climbs a little with each shot.
func kick(k: float) -> void:
	pitch = clampf(pitch + k * 1.6, -1.2, 0.9)
	yaw += randf_range(-k, k) * 0.6


## Zombie bites (stage 5) call this: armour softens it, and it may infect you.
func take_damage(n: float) -> void:
	if not alive:
		return
	hurt_t = 0.4
	surv.bitten()
	lose(n * (0.6 if inv.count("vest") > 0 else 1.0) * (1.0 - inv.armor()))


## Health lost to anything (hunger, cold, the turn).
func lose(n: float) -> void:
	if not alive:
		return
	hp = maxf(0.0, hp - n)
	if hp <= 0.0:
		alive = false
		body.once = ""
		body.play_once("Death")


func _physics_process(dt: float) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	aiming = alive and (Input.is_action_pressed("aim") or force_aim)
	sneaking = alive and Input.is_action_pressed("sneak")
	var inp := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if alive and not grabbed else Vector2.ZERO
	if bot and alive:
		# Test hook (--bot): walk round in a slow circle, for a second game to watch.
		inp = Vector2(0.0, -1.0)
		yaw += dt * 0.45
	var dir := Basis(Vector3.UP, yaw) * Vector3(inp.x, 0.0, inp.y)
	var moving := dir.length() > 0.05
	if stamina < 3.0:
		winded = true
	elif stamina > 25.0:
		winded = false
	var sprint := Input.is_action_pressed("sprint") and moving and not winded and not sneaking and not aiming
	if sprint:
		stamina = maxf(0.0, stamina - dt * 11.0)
	elif weapons.cool <= 0.0:
		var hungry := 0.5 if food < 20.0 or water < 20.0 else 1.0
		stamina = minf(100.0, stamina + dt * (9.0 if moving else 18.0) * hungry * (0.5 + 0.5 * surv.energy / 100.0))
	var top := 0.0
	if moving:
		top = SPRINT if sprint else (SNEAK if sneaking else (AIM_WALK if aiming else WALK * (0.8 if surv.energy < 15.0 else 1.0)))
		top *= surv.cold_mul
	moving_now = moving
	sprinting_now = sprint
	surv.tick(dt, moving, sprint, weapons.cool > 0.0)
	var air := not is_on_floor()
	var k := minf(1.0, dt * (1.2 if air else 14.0))
	if not (air and not moving):
		hvel += (dir.normalized() * top - hvel) * k
	if hvel.length() < 0.05:
		hvel = Vector3.ZERO
	velocity.x = hvel.x
	velocity.z = hvel.z
	if is_on_floor():
		velocity.y = 0.0
		if alive and Input.is_action_just_pressed("jump") and stamina > 5.0:
			velocity.y = 4.6
			stamina = maxf(0.0, stamina - 5.0)
			body.play_once("Jump", 0.9)
	else:
		velocity.y -= 9.8 * dt
	move_and_slide()

	var want := model.rotation.y
	if aiming:
		want = yaw
	elif moving:
		want = atan2(-dir.x, -dir.z)
	model.rotation.y = lerp_angle(model.rotation.y, want, minf(1.0, dt * (14.0 if aiming else 9.0)))

	if alive:
		weapons.tick(dt, captured and Input.is_action_pressed("attack"), captured and Input.is_action_just_pressed("attack"), aiming)
	_animate()


func _animate() -> void:
	if not alive:
		return
	var sp := Vector2(velocity.x, velocity.z).length()
	if sneaking:
		body.play("CrouchWalk" if sp > 0.2 else "CrouchIdle", clampf(sp / 1.3, 0.7, 1.4))
	elif aiming and weapons.is_gun() and sp < 2.6:
		body.play("Aim")
	elif sp > 2.8:
		body.play("Run", clampf(sp / 5.6, 0.8, 1.35))
	elif sp > 0.2:
		body.play("Walk", clampf(sp / 1.5, 0.7, 1.6))
	else:
		body.play("Idle")


func _process(dt: float) -> void:
	settle -= dt
	hurt_t -= dt
	cam_yaw.rotation.y = yaw
	cam_pitch.rotation.x = pitch
	var k := minf(1.0, dt * 10.0)
	arm.spring_length = lerpf(arm.spring_length, 1.3 if aiming else 2.6, k)
	arm.position.x = lerpf(arm.position.x, 0.65 if aiming else 0.5, k)
	cam.fov = lerpf(cam.fov, 50.0 if aiming else 70.0, k)
	cam_pitch.position.y = lerpf(cam_pitch.position.y, 1.15 if sneaking else 1.6, k)
