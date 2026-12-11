extends Node3D
## Rain round the active camera: thin falling streaks in a 36 m box that
## follows the camera, so it costs the same anywhere in the city.

const AREA := 36.0

var drops: CPUParticles3D
var indoor: Array = []  # Rect2 (x, z) of the walk-in interiors: no rain falls there


func _ready() -> void:
	drops = CPUParticles3D.new()
	drops.amount = 2600
	drops.lifetime = 0.9
	drops.preprocess = 1.0
	drops.local_coords = false
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drops.emission_box_extents = Vector3(AREA / 2.0, 0.5, AREA / 2.0)
	drops.direction = Vector3(0.08, -1.0, 0.03)
	drops.spread = 2.0
	drops.gravity = Vector3(0, -6.0, 0)
	drops.initial_velocity_min = 15.0
	drops.initial_velocity_max = 19.0
	var q := QuadMesh.new()
	q.size = Vector2(0.012, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.7, 0.75, 0.85, 0.16)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	q.material = m
	drops.mesh = q
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(drops)
	var city = get_parent().get("city")
	if city:
		indoor = city.get_meta("interior_rects", [])


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		var p := cam.global_position
		drops.global_position = Vector3(p.x, p.y + 9.0, p.z)
		var inside := false
		for r in indoor:
			if (r as Rect2).has_point(Vector2(p.x, p.z)):
				inside = true
		drops.visible = not inside
