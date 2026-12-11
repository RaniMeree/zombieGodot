extends Node3D
## Fixed fps benchmark: a camera drives the same route through the streets at
## shoulder height, vsync off, full screen. Writes a report to bench/results.txt
## and screenshots to shots/, then quits.

const SPEED := 9.0
const HEIGHT := 2.1
const ROUTE := [
	Vector2(-125, 0), Vector2(-46, 0), Vector2(-46, -108), Vector2(46, -108),
	Vector2(46, 108), Vector2(-46, 108), Vector2(-46, 0), Vector2(125, 0),
]

var cam: Camera3D
var seg := 0
var along := 0.0
var look := Vector3.FORWARD
var warm := 0.0
var frames := PackedFloat32Array()
var draws := 0.0
var objs := 0.0
var first_frame_ms := 0
var skip := false


var views: Array = []  # [name, position, target] for --views mode
var view_i := 0
var view_wait := 0
var half_shot := false


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.far = 500.0
	add_child(cam)
	cam.current = true
	_place(0.0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	if "--views" in OS.get_cmdline_user_args():
		_make_views()


## Fixed screenshot views: overview, avenue, police plaza, alleys, dead end.
func _make_views() -> void:
	views = [
		["overview", Vector3(-190, 140, 170), Vector3(0, 0, 0)],
		["avenue", Vector3(-110, 2.1, 1.5), Vector3(0, 6, 0)],
		["police_plaza", Vector3(10, 2.1, 6), Vector3(-14, 6, 35)],
	]
	var city := get_parent().city as Node3D
	var n := 0
	var picks: Array = city.get_meta("dead_ends").slice(0, 2)
	for r in city.get_meta("alleys"):
		if not city.get_meta("dead_ends").has(r) and picks.size() < 4:
			picks.append(r)
	for r in picks:
		var rect: Rect2 = r
		var c := rect.get_center()
		var long_x := rect.size.x > rect.size.y
		var dir := Vector3(1, 0, 0) if long_x else Vector3(0, 0, 1)
		var half := (rect.size.x if long_x else rect.size.y) / 2.0
		# Stand in the street just outside the alley mouth and look in.
		var outside := Vector3(c.x, 2.1, c.y) - dir * (half + 4.0)
		var dead: bool = city.get_meta("dead_ends").has(r)
		views.append(["alley_%d%s" % [n, "_dead" if dead else ""], outside, Vector3(c.x, 2.5, c.y) + dir * half])
		n += 1
		if n >= 4:
			break


func _pos(s: int, a: float) -> Vector3:
	var p: Vector2 = ROUTE[s]
	var q: Vector2 = ROUTE[s + 1]
	var v := p.lerp(q, clampf(a / p.distance_to(q), 0.0, 1.0))
	return Vector3(v.x, HEIGHT, v.y)


func _place(dt: float) -> void:
	var p: Vector2 = ROUTE[seg]
	var q: Vector2 = ROUTE[seg + 1]
	var d := (q - p).normalized()
	look = look.lerp(Vector3(d.x, -0.05, d.y), minf(1.0, dt * 3.0)).normalized() if dt > 0.0 else Vector3(d.x, -0.05, d.y)
	var pos := _pos(seg, along)
	cam.look_at_from_position(pos, pos + look, Vector3.UP)


func _process(dt: float) -> void:
	if first_frame_ms == 0:
		first_frame_ms = Time.get_ticks_msec()
	if not views.is_empty():
		if view_i >= views.size():
			get_tree().quit()
			return
		var v: Array = views[view_i]
		cam.look_at_from_position(v[1], v[2], Vector3.UP)
		view_wait += 1
		if view_wait > 5:
			_shot("view_%s.png" % v[0])
			view_i += 1
			view_wait = 0
		return
	if warm < 2.0:
		warm += dt
		return
	if skip:
		skip = false
	else:
		frames.append(dt * 1000.0)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	along += SPEED * dt
	var p: Vector2 = ROUTE[seg]
	var q: Vector2 = ROUTE[seg + 1]
	if not half_shot and along >= p.distance_to(q) / 2.0:
		half_shot = true
		_shot("bench_%d.png" % seg)
	if along >= p.distance_to(q):
		along = 0.0
		seg += 1
		half_shot = false
		if seg >= ROUTE.size() - 1:
			_report()
			get_tree().quit()
			return
	_place(dt)


func _shot(file: String) -> void:
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://shots/" + file))
	skip = true


func _report() -> void:
	var n := frames.size()
	var total := 0.0
	for f in frames:
		total += f
	var sorted := frames.duplicate()
	sorted.sort()
	var p99: float = sorted[int(n * 0.99)]
	var p50: float = sorted[int(n * 0.5)]
	var over := 0
	for f in frames:
		if f > 16.7:
			over += 1
	var size := get_viewport().get_visible_rect().size
	var lines := [
		"=== %s ===" % Time.get_datetime_string_from_system(),
		"GPU: %s (%s)" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version()],
		"Resolution: %dx%d, vsync off, occlusion culling %s" % [size.x, size.y, "ON" if get_viewport().use_occlusion_culling else "OFF"],
		"City %s in %.0f ms; first frame %d ms after engine start" % [get_tree().get_meta("city_source"), get_tree().get_meta("city_ms"), first_frame_ms],
		"Frames %d over %.1f s" % [n, total / 1000.0],
		"Average fps %.1f; median frame %.2f ms; 1%% worst frames %.2f ms (%.0f fps); slowest %.1f ms" % [n / (total / 1000.0), p50, p99, 1000.0 / p99, sorted[n - 1]],
		"Frames slower than 60 fps: %d (%.1f%%)" % [over, 100.0 * over / n],
		"Average draw calls %.0f, objects drawn %.0f" % [draws / n, objs / n],
		"Video memory %.0f MB, static memory %.0f MB" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0],
		"",
	]
	var text := "\n".join(lines)
	print(text)
	var path := ProjectSettings.globalize_path("res://bench/results.txt")
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	f.seek_end()
	f.store_string(text + "\n")
	f.close()
