extends MultiMeshInstance3D
## Grass round your feet: patches of real-looking grass blades (a picture made in
## Blender, tools/blender/plants.py grass) on every 2 m of open grassland within RANGE
## metres of you. Where the ground is grassland comes from the world map picture
## (export_out/map.png, 1.7 m a pixel): roads, yards, houses, water and fields stay
## bare. Patches shrink into the ground towards the edge of the range, so none pops in.
## No shadows, a few thousand triangles: cheap enough for the laptop. --nograss: off.

const OFF := Vector3(2063.0, 0.0, -1163.0)
const CELL := 2.0
var RANGE := 24.0
const WT = preload("res://scripts/world_tiles.gd")

var breeze: ShaderMaterial
var weather: Node
var wind_strength := -1.0
var player: Node3D
var map: Image
var ppm := 0.6
var x0 := -4900.0
var z1 := 2560.0
var last := Vector3(1e9, 0, 0)


func setup(p: Node3D) -> void:
	player = p
	weather = get_tree().get_first_node_in_group("clock")
	RANGE = [15.0,24.0,30.0][int(get_tree().root.get_meta("graphics",1))]
	var d := WT.DIR
	if not FileAccess.file_exists(d + "map.json") or not FileAccess.file_exists(d + "map.png"):
		push_warning("grass: no map.png, no grass")
		return
	var j = JSON.parse_string(FileAccess.get_file_as_string(d + "map.json"))
	ppm = float(j.ppm)
	x0 = float(j.bounds.x0)
	z1 = float(j.bounds.z1)
	map = Image.load_from_file(d + "map.png")
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _patch()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if "--grasstest" in OS.get_cmdline_user_args():
		get_tree().create_timer(30.0).timeout.connect(_test)


## Open grassland on the map: green, not grey (road, yard, roof), blue (water) or
## brown (fields, sand).
func _grassy(x: float, z: float) -> bool:
	var px := int((x - x0) * ppm)
	var py := int((z1 - z) * ppm)
	if px < 1 or py < 1 or px >= map.get_width() - 1 or py >= map.get_height() - 1:
		return false
	for o in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var c := map.get_pixel(px + o.x, py + o.y)
		if not (c.g >= c.r + 0.025 and c.g >= c.b + 0.008 and c.r < 0.24):
			return false
	return true


## One patch, 2 m square: a dozen upright cards cut from the grass strip picture,
## turned every way, both faces lit like the ground (normals up), darker at the foot.
func _patch() -> ArrayMesh:
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/nature/grass_strip.png"))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in range(48):   # small clumps, every way: a carpet, not rows
		var c := Vector3(rng.randf_range(-1.2, 1.2), 0.0, rng.randf_range(-1.2, 1.2))
		var ang := rng.randf() * TAU
		var w := rng.randf_range(0.22, 0.42)
		var h := rng.randf_range(0.25, 0.45)
		var u0 := rng.randf_range(0.02, 0.98 - w / 1.6)
		var u1 := u0 + w / 1.6
		var a := Vector3(cos(ang), 0, sin(ang)) * w * 0.5
		var lean := Vector3(rng.randf_range(-0.08, 0.08), 0, rng.randf_range(-0.08, 0.08))
		var q := [c - a, c + a, c + a + Vector3(0, h, 0) + lean, c - a + Vector3(0, h, 0) + lean]
		var uv := [Vector2(u0, 1), Vector2(u1, 1), Vector2(u1, 0), Vector2(u0, 0)]
		var shade := [0.35, 0.35, 1.0, 1.0]
		for side in range(2):
			var order := [0, 1, 2, 0, 2, 3] if side == 0 else [0, 2, 1, 0, 3, 2]
			for k in order:
				st.set_normal((Vector3.UP * 2.0 + Vector3(-a.z, 0, a.x).normalized() * (1.0 if side == 0 else -1.0)).normalized())
				st.set_color(Color(shade[k], shade[k], shade[k]))
				st.set_uv(uv[k])
				st.add_vertex(q[k])
	breeze = ShaderMaterial.new()
	breeze.shader = preload("res://shaders/grass_wind.gdshader")
	breeze.set_shader_parameter("strip",tex)
	st.set_material(breeze)
	return st.commit()


func _process(_dt: float) -> void:
	if map == null or player == null:
		return
	if weather and breeze:
		var strength := 0.36 if weather.wx().has("wind") else 0.09
		if wind_strength != strength:
			wind_strength = strength
			breeze.set_shader_parameter("strength",strength)
	var g: Vector3 = player.global_position
	if g.distance_to(last) < 2.5:
		return
	last = g
	var o := g - OFF  # old-map coordinates
	var list: Array = []
	var n := int(ceil(RANGE / CELL))
	var ci := floori(o.x / CELL)
	var cj := floori(o.z / CELL)
	for i in range(ci - n, ci + n + 1):
		for j in range(cj - n, cj + n + 1):
			var cx := (i + 0.5) * CELL
			var cz := (j + 0.5) * CELL
			var d := Vector2(cx - o.x, cz - o.z).length()
			if d > RANGE or not _grassy(cx, cz):
				continue
			var hs := absi(i * 73856093 ^ j * 19349663)
			var k := clampf((RANGE - d) / 6.0, 0.0, 1.0)   # shrinks into the ground at the edge
			if k <= 0.02:
				continue
			list.append([Vector3(cx, 0.0, cz) + OFF + Vector3(float(hs % 7) * 0.1 - 0.3, -0.03, float(hs % 5) * 0.1 - 0.2), float(hs % 628) / 100.0, k, hs])
	multimesh.instance_count = list.size()
	for idx in range(list.size()):
		var e: Array = list[idx]
		var s: float = 0.85 + float(int(e[3]) % 30) / 100.0
		var b := Basis(Vector3.UP, e[1]).scaled(Vector3(s, s * float(e[2]), s))
		multimesh.set_instance_transform(idx, Transform3D(b, e[0]))
		var tint := 0.85 + float(int(e[3]) % 17) / 100.0
		multimesh.set_instance_color(idx, Color(tint, tint, tint * 0.95))


func _test() -> void:
	print("GRASS patches round you: ", multimesh.instance_count)
	get_tree().quit()
