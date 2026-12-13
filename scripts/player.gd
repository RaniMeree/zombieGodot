extends CharacterBody3D
## The survivor, over-the-shoulder (Resident Evil style), with the browser
## game's body, clips and movement numbers (player.js): walk 4.5 m/s, sprint 7
## while you have breath (winded under 3 until back over 25), sneak 1.7 (hold
## Alt, crouched, quiet), speed builds up and dies away over a fraction of a
## second, Space jumps. Right mouse aims (the camera closes in over the right
## shoulder); click swings or shoots; Q or the wheel switches weapon; R reloads.

const LK := preload("res://scripts/look.gd")
const SENS := 0.0025
const WALK := 4.5
const SPRINT := 7.0
const SNEAK := 1.7
const AIM_WALK := 2.2

var yaw := 0.0
var pitch := -0.12
var aiming := false
## How far the view tilts: down to look at your feet, up only a little (the camera
## behind you must not sink under you or into the ground).
const PITCH_DOWN := -1.15
const PITCH_UP := 0.45
var force_aim := false  # test hook (pose_test.gd)
var sneaking := false
var fall_top := -INF  # highest point of the current fall
var step_t := 0.5  # fraction of a stride remaining until contact
var step_serial := 0
var step_radius_mul := 1.0
var running_gait := false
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
var skills = preload("res://scripts/skills.gd").new()  # skills.gd
var surv = preload("res://scripts/survival.gd").new()  # food, water, rest, cold, infection (stage 7)
var moving_now := false
var bot := "--bot" in OS.get_cmdline_user_args()
var look := {}        # your survivor's look (look.gd); empty: plain Remy (tests)
var shield_t := 0.0   # just got up again: nothing bites for 5 s
var death_t := 0.0
var last_dress: Array = []
var sprinting_now := false
var cam_yaw: Node3D
var cam_pitch: Node3D
var arm: SpringArm3D
var cam: Camera3D
var hvel := Vector3.ZERO
var in_car = null  # the car you drive (cars.gd state), or null
var climb_path := PackedVector3Array()  # taking the stairs (floors.gd): walked point to point, no physics
var climb_t := 0.0
var climb_dur := 2.6
var climb_done := Callable()
var flights: Array = []
var safe_at := Vector3.INF  # the last spot you stood clear of every wall (unstick)
var stuck_t := 0.0
var safe_t := 0.0  # the sloped runs of the stairs being climbed: [low, dir, len, n, rise]


func _ready() -> void:
	add_to_group("player")
	inv.skills = skills
	skills.say = _skill_say
	collision_layer = 2
	collision_mask = 1 | 8  # 8: the lakes and rivers (water.gd)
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
	if not look.is_empty():
		body.model_path = LK.model_path(look)
		body.height = LK.body_of(look).h
		body.hip_ref = 209.15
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
	cam.far = [105.0, 175.0, 500.0][int(get_tree().root.get_meta("graphics", 1))]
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
	# Your own clothes (a T-shirt, trousers and sneakers in your look's colours: a little warmth).
	var lk: Dictionary = LK.DEFAULT if look.is_empty() else look
	inv.worn = {"top": "top_%d" % int(lk.top), "bottom": "bottom_%d" % int(lk.bottom), "shoes": "shoes_%d" % int(lk.shoes)}
	if not look.is_empty():
		LK.apply(body, look)
		inv.changed.connect(_dress)
	# A new survivor (player.js respawn): the old backpack and a baseball bat in hand
	# (new_survivor adds the background's things and the map; a save replaces it all).
	inv.give("map")
	weapons.give("bat")
	weapons.hold("bat")
	if "--testkit" in OS.get_cmdline_user_args():
		# The browser game's TEST ARMS, for trying things out: every weapon and some rounds.
		inv.bag = "armybag"
		for w in ["knife", "crowbar", "axe", "pistol", "shotgun", "rifle", "sniper50"]:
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
		if e is InputEventKey and e.pressed and e.keycode == KEY_ENTER and death_t > 3.5:
			revive()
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
		pitch = clampf(pitch - e.relative.y * SENS, PITCH_DOWN, PITCH_UP)
	elif e.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif e is InputEventMouseButton and e.pressed and not captured and not _window_open():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		settle = 0.2


## What you wear shows: a worn top, trousers, shoes or hat changes your look's colours.
func _dress() -> void:
	var l := look.duplicate()
	for slot in inv.worn:
		var w: Dictionary = preload("res://scripts/items.gd").item(inv.worn[slot]).get("wear", {})
		if w.has("color") and slot in ["top", "bottom", "shoes"]:
			l[slot] = int(w.color)
		if slot == "hat":
			l.hat = int(w.get("hat", 0))
			l.hatc = int(w.get("color", 0))
	if not inv.worn.has("hat"):
		l.hat = 0
	var k := LK.code(l)
	if k != last_dress:
		last_dress = k
		LK.apply(body, l)
		var net := get_tree().get_first_node_in_group("net")
		if net:
			net.look = k


func _skill_say(t: String) -> void:
	if weapons:
		weapons._say(t)


## A new survivor: the background's things (look.js applyPersona) and a map.
func new_survivor(persona: String) -> void:
	var p: Dictionary = LK.PERSONAS.get(persona, LK.PERSONAS.survivor)
	if p.has("skill") and skills.level(p.skill) < 1:
		skills.lv[p.skill] = 1
	for it in p.items:
		inv.give(it[0], it[1])
	if inv.count("map") <= 0:
		inv.give("map")


## Back on your feet where you fell, everything still with you (the browser
## game, 3 Dec: "everyone respawns where he died, everything saved"); the dead
## right there are gone and nothing bites you for 5 seconds.
func revive() -> void:
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm:
		zm.clear_near(global_position, 18.0)
	hp = 100.0
	food = maxf(food, 50.0)
	water = maxf(water, 50.0)
	stamina = 100.0
	surv.energy = maxf(surv.energy, 50.0)
	surv.temp = 37.0
	surv.wet = 0.0
	surv.infection = {}
	surv.froze = false
	surv.turned = false
	winded = false
	grabbed = false
	alive = true
	shield_t = 5.0
	body.once = ""
	body.play("Idle")


## Turn the body to where the camera looks at once (a swing or a shot goes there).
func face_aim() -> void:
	model.rotation.y = yaw


func facing_dir() -> Vector3:
	return Basis(Vector3.UP, model.rotation.y) * Vector3.FORWARD


## Recoil: the view climbs a little with each shot.
## Cover: crouched (Alt) against something solid at least waist high (a car, a wall,
## a counter, a crate stack) you are behind cover: the dead cannot see you over it and
## a shot at you meets it first. Aim (right mouse) and you rise over it to shoot (a
## gun), exposed until you let go and drop back down.
var in_cover := false
var cover_t := 0.0


func peeking() -> bool:
	return sneaking and aiming


## Where the dead (and shooters) see you from: your head, or only the top of your back
## when you are down behind cover.
func seen_height() -> float:
	return 0.85 if sneaking and not peeking() else 1.45


func _cover_scan(dt: float) -> void:
	cover_t -= dt
	if cover_t > 0.0:
		return
	cover_t = 0.2
	in_cover = false
	if not sneaking or not alive:
		return
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 0.75, 0)
	for i in range(8):
		var d := Vector3(sin(i * PI / 4.0), 0, cos(i * PI / 4.0))
		var q := PhysicsRayQueryParameters3D.create(from, from + d * 1.0, 1)
		q.exclude = [get_rid()]
		if not space.intersect_ray(q).is_empty():
			in_cover = true
			return


func kick(k: float) -> void:
	kick_dir(k, randf_range(-k, k) * 0.6)


## Recoil as shooters feel it: part of the climb stays (you pull the aim back down
## yourself), and a sharper punch of the view that springs back by itself.
var punch := Vector2.ZERO  # x: up, y: sideways (radians), springs back
var shake := 0.0           # a heavy gun's jolt through the whole view
var unscope_t := 0.0       # > 0: the eye is off the scope (working the bolt)


func kick_dir(up: float, side: float) -> void:
	pitch = clampf(pitch + up * 0.55, PITCH_DOWN, PITCH_UP)
	yaw += side
	punch += Vector2(up * 1.3, side * 0.6)


## A heavy gun's recoil shoves you back a little.
func shove(v: Vector3, jolt: float) -> void:
	hvel += v
	velocity += v
	shake = maxf(shake, jolt)


## How much the aim wanders now (radians): breathing, tired, hurt, right after a shot;
## steadier crouched. None from the hip (the spread covers that).
func sway_amount() -> float:
	if not aiming:
		return 0.0
	var scoped: bool = weapons != null and weapons.DATA.get(weapons.current, {}).get("gun", {}).get("scope", false)
	var a := 0.0035 if scoped else 0.0012
	a *= 1.0 + (1.0 - stamina / 100.0) * 1.5
	a *= 0.5 if sneaking else 1.0
	if weapons != null:
		a *= 1.0 + weapons.heat * 0.6
	return a


## Zombie bites (stage 5) call this: armour softens it, and it may infect you.
func take_damage(n: float) -> void:
	if not alive or shield_t > 0.0:
		return
	if in_car != null:  # they claw at the bodywork instead
		in_car.hp = maxf(0.0, float(in_car.hp) - n * 0.1)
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


## Walk the stairs: along `path` (Godot points) in `dur` seconds, then `done`.
var climb_anim := "Walk"


## `anim`: what the body does on the way ("Walk" on stairs, "CrouchWalk" through a
## window); `stairs`: feet set on each step (not through a window).
func climb(path: PackedVector3Array, dur: float, done: Callable, anim := "Walk", stairs := true) -> void:
	climb_anim = anim
	climb_path = path
	climb_t = 0.0
	climb_dur = maxf(0.3, dur)
	climb_done = done
	hvel = Vector3.ZERO
	velocity = Vector3.ZERO
	flights = _flights(path) if stairs else []
	if body and body.feet and stairs:
		body.feet.tread = _tread


## The path's flights: runs of segments that climb (or drop) in one direction.
## Each step is about 18 cm high and the treads share the flight's length.
func _flights(path: PackedVector3Array) -> Array:
	var out: Array = []
	var i := 0
	while i < path.size() - 1:
		var d := path[i + 1] - path[i]
		if absf(d.y) < 0.05 or Vector2(d.x, d.z).length() < 0.05:
			i += 1
			continue
		var j := i + 1
		var h0 := Vector2(d.x, d.z).normalized()
		while j < path.size() - 1:
			var e := path[j + 1] - path[j]
			if absf(e.y) < 0.05 or signf(e.y) != signf(d.y) or Vector2(e.x, e.z).normalized().dot(h0) < 0.95:
				break
			j += 1
		var lo := path[i] if path[i].y < path[j].y else path[j]
		var hi := path[j] if path[i].y < path[j].y else path[i]
		var flat := Vector3(hi.x - lo.x, 0, hi.z - lo.z)
		var h := hi.y - lo.y
		var n := maxi(1, roundi(h / 0.18))
		out.append([lo, flat.normalized(), flat.length(), n, h / n])
		i = j
	return out


## The top of the step under a point on the stairs (NAN: not over a flight).
func _tread(p: Vector3) -> float:
	for f in flights:
		var lo: Vector3 = f[0]
		var dir: Vector3 = f[1]
		var len: float = f[2]
		var n: int = f[3]
		var rise: float = f[4]
		var q := Vector3(p.x - lo.x, 0, p.z - lo.z)
		var s := q.dot(dir)
		if s < -0.1 or s > len + 0.1 or (q - dir * s).length() > 0.9:
			continue
		if p.y < lo.y - 0.5 or p.y > lo.y + n * rise + 0.6:
			continue
		var k := clampi(floori(s / (len / n)) + 1, 0, n)
		return lo.y + k * rise
	return NAN


func _climb_step(dt: float) -> void:
	climb_t += dt
	var n := climb_path.size()
	var lens := PackedFloat32Array([0.0])
	for i in range(1, n):
		lens.append(lens[i - 1] + climb_path[i].distance_to(climb_path[i - 1]))
	var at := clampf(climb_t / climb_dur, 0.0, 1.0) * lens[n - 1]
	var i := 1
	while i < n - 1 and lens[i] < at:
		i += 1
	var seg := maxf(1e-4, lens[i] - lens[i - 1])
	var p := climb_path[i - 1].lerp(climb_path[i], clampf((at - lens[i - 1]) / seg, 0.0, 1.0))
	var d := climb_path[i] - climb_path[i - 1]
	if Vector2(d.x, d.z).length() > 0.05:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-d.x, -d.z), minf(1.0, dt * 10.0))
	global_position = p
	body.play(climb_anim, 1.0)
	if climb_t >= climb_dur:
		climb_path = PackedVector3Array()
		flights = []
		if body and body.feet:
			body.feet.tread = Callable()
		var cb := climb_done
		climb_done = Callable()
		if cb.is_valid():
			cb.call()


func _physics_process(dt: float) -> void:
	if in_car != null:
		return  # cars.gd drives you
	if not climb_path.is_empty():
		_climb_step(dt)
		return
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
		top = SPRINT + 0.35 * skills.level("fitness") if sprint else (SNEAK if sneaking else (AIM_WALK if aiming else WALK * (0.8 if surv.energy < 15.0 else 1.0)))
		top *= surv.cold_mul
		if surv.limp_t > 0.0:
			top *= 0.6  # a shot leg or a hard fall
	moving_now = moving
	sprinting_now = sprint
	if sprint and alive:
		skills.gain("fitness", dt * 0.6)

	var air := not is_on_floor()
	# a fall: past 1.2 m it hurts, and you limp a while (main.js onLand)
	if air:
		fall_top = maxf(fall_top, global_position.y)
	elif fall_top > -INF:
		var h := fall_top - global_position.y
		fall_top = -INF
		if h > 3.0 and alive and climb_path.is_empty():
			var dmg := pow(h - 3.0, 1.6) * 6.0
			if Input.is_action_pressed("sneak"):
				dmg *= 0.75  # rolled
			surv.limp_t = maxf(surv.limp_t, h * 1.5)
			lose(dmg)
			hurt_t = 0.4
			surv.say("You fell %.1f m and landed hard: -%d health" % [h, roundi(dmg)])
	var k := minf(1.0, dt * (1.2 if air else 14.0))
	if not (air and not moving):
		hvel += (dir.normalized() * top - hvel) * k
	if hvel.length() < 0.05:
		hvel = Vector3.ZERO
	velocity.x = hvel.x
	velocity.z = hvel.z
	if is_on_floor():
		velocity.y = 0.0
		if alive and Input.is_action_just_pressed("jump") and stamina > 5.0 and _climb_car():
			pass
		elif alive and Input.is_action_just_pressed("jump") and stamina > 5.0:
			velocity.y = 4.6
			stamina = maxf(0.0, stamina - 5.0)
			body.play_once("Jump", 0.9)
	else:
		velocity.y -= 9.8 * dt
	var before := global_position
	move_and_slide()
	# Measure the slide itself, excluding any later teleport to a safe spot.
	var travel := global_position - before
	var distance := Vector2(travel.x, travel.z).length()
	surv.tick(dt, moving, sprint and distance > 0.16 * dt, weapons.cool > 0.0)
	_unstick(dt)

	var want := model.rotation.y
	if aiming:
		want = yaw
	elif moving:
		want = atan2(-dir.x, -dir.z)
	model.rotation.y = lerp_angle(model.rotation.y, want, minf(1.0, dt * (14.0 if aiming else 9.0)))

	if alive:
		weapons.tick(dt, captured and Input.is_action_pressed("attack"), captured and Input.is_action_just_pressed("attack"), aiming)
	_animate(distance, dt, sprint)


func _animate(distance: float, dt: float, sprint: bool) -> void:
	if not alive or not is_on_floor() or not climb_path.is_empty() or grabbed:
		step_t = 0.5
		running_gait = false
		if alive and grabbed:
			body.play("Idle")
		return
	var sp := distance / dt
	var crouched: bool = sneaking and not (peeking() and weapons.is_gun())
	var raised: bool = (aiming or weapons.ready_t > 0.0) and (weapons.is_gun() or weapons.current == "esaw")
	# Separate thresholds keep small collision corrections from switching gaits.
	running_gait = not crouched and sp > (2.55 if running_gait else 2.85)
	if sp < 0.16:
		body.play("CrouchIdle" if crouched else ("Aim" if raised else "Idle"))
		return
	var clip := "Walk"
	var base_speed := 1.5
	if crouched:
		clip = "CrouchWalk"
		base_speed = 1.3
	elif running_gait:
		clip = "Run"
		base_speed = 5.6
	elif raised:
		clip = "AimWalk"
	var rate := clampf(sp / base_speed, 0.18, 1.9)
	body.play(clip, rate)
	# Two contacts per loop. Keep the fractional remainder between physics ticks.
	var cycle: float = body.anim.get_animation(clip).length
	step_t -= 2.0 * distance / (base_speed * cycle)
	if step_t <= 0.0:
		step_t += 1.0
		step_radius_mul = 0.45 if sneaking else (1.35 if sprint else 1.0)
		step_serial += 1
		var sn := get_tree().get_first_node_in_group("sound")
		if sn:
			sn.play("step", global_position, 0.25 if sneaking else (0.9 if sprint else 0.55), randf_range(0.9, 1.1))


func _process(dt: float) -> void:
	settle -= dt
	shield_t -= dt
	if not alive:
		death_t += dt
	else:
		death_t = 0.0
	hurt_t -= dt
	cam_yaw.rotation.y = yaw
	cam_pitch.rotation.x = pitch
	# the aim wanders with your breathing (what the shot follows: it leaves from the camera)
	var tt := Time.get_ticks_msec() / 1000.0
	var sw := sway_amount()
	cam_yaw.rotation.y += sin(tt * 0.9) * sw + sin(tt * 2.3) * sw * 0.3 + punch.y
	cam_pitch.rotation.x += sin(tt * 1.7) * sw * 0.7 + punch.x
	if shake > 0.0:
		cam_yaw.rotation.y += randf_range(-1.0, 1.0) * shake * 0.02
		cam_pitch.rotation.x += randf_range(-1.0, 1.0) * shake * 0.02
		shake = maxf(0.0, shake - dt * 2.5)
	punch = punch.lerp(Vector2.ZERO, minf(1.0, dt * 9.0))
	unscope_t -= dt
	if grabbed:  # wrestling with it: the view jerks about
		cam_yaw.rotation.y += sin(Time.get_ticks_msec() / 45.0) * 0.025
		cam_pitch.rotation.x += cos(Time.get_ticks_msec() / 53.0) * 0.02
	var k := minf(1.0, dt * 10.0)
	arm.spring_length = lerpf(arm.spring_length, 6.5 if in_car != null else (1.3 if aiming else 2.6), k)
	arm.position.x = lerpf(arm.position.x, 0.65 if aiming else 0.5, k)
	var scoped: bool = aiming and unscope_t <= 0.0 and weapons != null and weapons.DATA.get(weapons.current, {}).get("gun", {}).get("scope", false)
	cam.fov = lerpf(cam.fov, 12.0 if scoped else (50.0 if aiming else 70.0), k)
	cam_pitch.position.y = lerpf(cam_pitch.position.y, 1.15 if sneaking and not peeking() else 1.6, k)
	_cover_scan(dt)


## Space in front of a car, van or anything with a roof: climb up onto it (the browser
## game lets you stand on cars).
func _climb_car() -> bool:
	var f := facing_dir()
	var from := global_position + Vector3(0, 0.8, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from + f * 1.3, 1)
	q.exclude = [get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty() or not (r.collider as Object).has_meta("roof"):
		return false
	var body := r.collider as Node3D
	var top: float = body.global_position.y + float(body.get_meta("roof"))
	var over: Vector3 = r.position + f * 0.6
	var path := PackedVector3Array([global_position, Vector3(global_position.x, top + 0.3, global_position.z) + f * 0.2, Vector3(over.x, top + 0.05, over.z)])
	stamina = maxf(0.0, stamina - 8.0)
	body_play_jump()
	climb(path, 0.7, func(): velocity = Vector3.ZERO)
	return true


func body_play_jump() -> void:
	if body:
		body.play_once("Jump", 0.9)


## Alt+Tab out of the game: Windows never sends the Alt being let go, so the
## survivor stayed crouched. Leaving the window lets every key go.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		for a in InputMap.get_actions():
			Input.action_release(a)


## Never left inside a wall: falling or slipping into a solid block (a stand's
## wall, a building's mass) puts you back where you last stood clear. Twice a
## second, while standing on something with nothing overlapping, that spot is kept.
func _unstick(dt: float) -> void:
	safe_t -= dt
	if safe_t > 0.0:
		return
	safe_t = 0.25
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.2
	cap.height = 1.3
	q.shape = cap
	q.transform = Transform3D(Basis(), global_position + Vector3(0, 0.95, 0))
	q.collision_mask = 1
	q.exclude = [get_rid()]
	var inside := not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()
	if not inside:
		stuck_t = 0.0
		if is_on_floor():
			safe_at = global_position
		return
	stuck_t += 0.25
	if stuck_t >= 0.5 and safe_at != Vector3.INF:
		global_position = safe_at + Vector3(0, 0.05, 0)
		velocity = Vector3.ZERO
		stuck_t = 0.0
