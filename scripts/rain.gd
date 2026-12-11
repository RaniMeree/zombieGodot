extends Node3D
## Rain or snow round the active camera, in a 36 m box that follows the camera,
## so it costs the same anywhere in the city. The weather (world_clock.gd) says
## which: set_kind("rain" / "storm" / "snow" / "blizzard" / anything else = none).

const AREA := 36.0

var drops: CPUParticles3D
var indoor: Array = []  # Rect2 (x, z) of the walk-in interiors: nothing falls there
var kind := ""
var rain_mesh: QuadMesh
var snow_mesh: QuadMesh


func _ready() -> void:
	drops = CPUParticles3D.new()
	drops.amount = 2600
	drops.lifetime = 0.9
	drops.preprocess = 1.0
	drops.local_coords = false
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drops.emission_box_extents = Vector3(AREA / 2.0, 0.5, AREA / 2.0)
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain_mesh = QuadMesh.new()
	rain_mesh.size = Vector2(0.012, 0.5)
	rain_mesh.material = _mat(Color(0.7, 0.75, 0.85, 0.16), BaseMaterial3D.BILLBOARD_FIXED_Y)
	snow_mesh = QuadMesh.new()
	snow_mesh.size = Vector2(0.035, 0.035)
	snow_mesh.material = _mat(Color(0.95, 0.96, 1.0, 0.85), BaseMaterial3D.BILLBOARD_ENABLED)
	add_child(drops)
	var city = get_parent().get("city")
	if city:
		indoor = city.get_meta("interior_rects", [])
	set_kind("rain")


func _mat(c: Color, bb: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.billboard_mode = bb
	m.billboard_keep_scale = true
	return m


func set_kind(k: String) -> void:
	if k == kind:
		return
	kind = k
	var snow := k == "snow" or k == "blizzard"
	var heavy := k == "storm" or k == "blizzard"
	drops.emitting = k in ["rain", "storm", "snow", "blizzard"]
	visible = drops.emitting
	if not drops.emitting:
		return
	drops.mesh = snow_mesh if snow else rain_mesh
	drops.amount = (2600 if heavy else 1500) if not snow else (2200 if heavy else 1200)
	drops.lifetime = 0.9 if not snow else 5.0
	drops.direction = Vector3(0.25 if heavy else 0.08, -1.0, 0.03)
	drops.spread = 2.0 if not snow else 25.0
	drops.gravity = Vector3(0, -6.0, 0) if not snow else Vector3(0, -0.6, 0)
	drops.initial_velocity_min = 15.0 if not snow else (3.0 if heavy else 1.2)
	drops.initial_velocity_max = 19.0 if not snow else (4.0 if heavy else 1.8)
	drops.restart()


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam and kind != "":
		var p := cam.global_position
		drops.global_position = Vector3(p.x, p.y + (9.0 if drops.mesh == rain_mesh else 6.0), p.z)
		var inside := false
		for r in indoor:
			if (r as Rect2).has_point(Vector2(p.x, p.z)):
				inside = true
		visible = drops.emitting and not inside
