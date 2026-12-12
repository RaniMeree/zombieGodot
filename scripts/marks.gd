extends MultiMeshInstance3D
## Bullet holes where a shot stops (marks.js): walls, doors, furniture, fences, the
## ground. One MultiMesh for all of them (one draw call); the oldest goes when the
## 201st is made. The look: a dark hole with a ring of chipped plaster and a few
## short cracks, drawn once into a small texture.

const MAX := 200
var next := 0


func _ready() -> void:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 64
	for y in range(64):
		for x in range(64):
			var d := Vector2(x - 31.5, y - 31.5).length() / 30.0
			var c := Color(0, 0, 0, 0)
			if d < 0.22:
				c = Color(0.04, 0.03, 0.025, 1.0)
			elif d < 0.3:
				c = Color(0.27, 0.24, 0.2, 0.9)
			elif d < 0.75:
				c = Color(0.78, 0.74, 0.66, 0.55 * (1.0 - (d - 0.3) / 0.45) + 0.1)
			elif d < 1.0:
				c = Color(0.47, 0.43, 0.37, 0.25 * (1.0 - (d - 0.75) / 0.25))
			img.set_pixel(x, y, c)
	for i in range(6):  # the cracks
		var a := i / 6.0 * TAU + rng.randf() * 0.6
		var l := 12.0 + rng.randf() * 14.0
		for s in range(int(l)):
			var r := 7.0 + s
			var px := int(31.5 + cos(a + 0.1 * sin(s * 0.7)) * r)
			var py := int(31.5 + sin(a + 0.1 * sin(s * 0.7)) * r)
			if px >= 0 and px < 64 and py >= 0 and py < 64:
				img.set_pixel(px, py, Color(0.1, 0.08, 0.06, 0.8))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.roughness = 1.0
	var q := QuadMesh.new()
	q.size = Vector2(0.11, 0.11)
	q.material = m
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = q
	multimesh.instance_count = MAX
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	global_transform = Transform3D.IDENTITY


## A hole at `at` on a surface facing `normal` (the quad faces +z, so +z goes to the normal).
func add(at: Vector3, normal: Vector3) -> void:
	var n := normal.normalized()
	var up := Vector3.UP if absf(n.y) < 0.95 else Vector3.FORWARD
	var x := up.cross(n).normalized()
	var y := n.cross(x)
	var b := Basis(x, y, n).rotated(n, randf() * TAU).scaled(Vector3.ONE * randf_range(0.8, 1.25))
	multimesh.set_instance_transform(next, Transform3D(b, at + n * 0.006))
	next = (next + 1) % MAX
	multimesh.visible_instance_count = mini(MAX, maxi(multimesh.visible_instance_count, next if next > 0 else MAX))
