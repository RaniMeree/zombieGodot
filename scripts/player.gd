extends CharacterBody3D
## Survivor with an over-the-shoulder camera (Resident Evil style).
## WASD move (relative to the camera), Shift run, right mouse aim (camera
## closes in over the right shoulder, survivor faces where you look).
## Esc frees the mouse, a click takes it back. Stage 1: a capsule stand-in.

const WALK := 3.2
const RUN := 6.0
const AIM_WALK := 1.8
const SENS := 0.0025

var yaw := 0.0
var pitch := -0.12
var aiming := false
var settle := 0.3  # seconds to ignore mouse motion after capture (the warp jumps)

var torch: SpotLight3D
var model: Node3D
var cam_yaw: Node3D
var cam_pitch: Node3D
var arm: SpringArm3D
var cam: Camera3D


func _ready() -> void:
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
	var body := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.3
	cm.height = 1.75
	body.mesh = cm
	body.position.y = 0.875
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.38, 0.3)
	body.material_override = mat
	model.add_child(body)
	var nose := MeshInstance3D.new()  # shows which way the survivor faces
	var bm := BoxMesh.new()
	bm.size = Vector3(0.18, 0.12, 0.25)
	nose.mesh = bm
	nose.position = Vector3(0, 1.55, -0.3)
	nose.material_override = mat
	model.add_child(nose)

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
	if not "--shot" in OS.get_cmdline_user_args():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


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
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and settle <= 0.0:
		yaw -= e.relative.x * SENS
		pitch = clampf(pitch - e.relative.y * SENS, -1.2, 0.9)
	elif e.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif e is InputEventMouseButton and e.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		settle = 0.2


func _physics_process(dt: float) -> void:
	aiming = Input.is_action_pressed("aim")
	var inp := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := Basis(Vector3.UP, yaw) * Vector3(inp.x, 0.0, inp.y)
	var speed := AIM_WALK if aiming else (RUN if Input.is_action_pressed("sprint") else WALK)
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= 9.8 * dt
	move_and_slide()

	var want := model.rotation.y
	if aiming:
		want = yaw
	elif dir.length() > 0.1:
		want = atan2(-dir.x, -dir.z)
	model.rotation.y = lerp_angle(model.rotation.y, want, minf(1.0, dt * (14.0 if aiming else 9.0)))


func _process(dt: float) -> void:
	settle -= dt
	cam_yaw.rotation.y = yaw
	cam_pitch.rotation.x = pitch
	var k := minf(1.0, dt * 10.0)
	arm.spring_length = lerpf(arm.spring_length, 1.3 if aiming else 2.6, k)
	arm.position.x = lerpf(arm.position.x, 0.65 if aiming else 0.5, k)
	cam.fov = lerpf(cam.fov, 50.0 if aiming else 70.0, k)
