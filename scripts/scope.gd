extends Control
## The sniper scope's view: black outside the round lens, a heavy outer ring and a
## thin inner one, four posts crossing the rings at north, east, south and west,
## short ticks half way in and a small ring in the middle with its own four ticks
## (the classic tactical reticle). A dark vignette round the rim, a faint blue
## tint in the glass, a range finder reading the distance to what is in the middle,
## and the whole picture drifts a little with your breathing.
## Shown by hud.gd while aiming a scoped gun (the camera has zoomed in by then).

var range_m := -1.0
var _t := 0.0
var _ray_t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	_ray_t -= dt
	if _ray_t <= 0.0:
		_ray_t = 0.15
		range_m = _range()
	queue_redraw()


## How far away the thing in the middle is (-1: nothing within 600 m).
func _range() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return -1.0
	var from := cam.global_position
	var to := from - cam.global_basis.z * 600.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4)
	var pl := get_tree().get_first_node_in_group("player")
	if pl is CollisionObject3D:
		q.exclude = [(pl as CollisionObject3D).get_rid()]
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(q)
	return -1.0 if hit.is_empty() else from.distance_to(hit.position)


func _draw() -> void:
	var s := size
	var sway := Vector2(sin(_t * 0.9) * 3.0, sin(_t * 1.7) * 2.0)  # breathing
	var c := s / 2.0 + sway
	var r := minf(s.x, s.y) * 0.46
	var black := Color(0, 0, 0, 1)
	var ink := Color(0.02, 0.02, 0.02, 0.95)
	# black outside the lens, out to the corners
	var far := s.length()
	var w := (far - r) * 1.05
	draw_arc(c, r + w / 2.0, 0.0, TAU, 96, black, w, false)
	# the glass: a faint blue tint, a dark vignette round the rim
	draw_circle(c, r, Color(0.35, 0.5, 0.65, 0.05))
	for i in range(6):
		draw_arc(c, r - 4.0 - i * 7.0, 0.0, TAU, 128, Color(0, 0, 0, 0.32 - i * 0.05), 8.0, true)
	# the rings: heavy outside, thin inside
	var r_in := r * 0.78
	draw_arc(c, r * 0.86, 0.0, TAU, 160, ink, maxf(6.0, r * 0.035), true)
	draw_arc(c, r_in, 0.0, TAU, 160, ink, maxf(2.0, r * 0.012), true)
	var post := maxf(3.0, r * 0.018)
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		# a post crossing both rings, from the rim of the glass in
		draw_line(c + d * r, c + d * (r_in - r * 0.1), ink, post, true)
		# a short tick half way in
		draw_line(c + d * r * 0.5, c + d * r * 0.36, ink, maxf(2.0, post * 0.6), true)
		# the middle ring's own ticks
		draw_line(c + d * r * 0.07, c + d * r * 0.16, ink, maxf(2.0, post * 0.6), true)
	# the middle ring
	draw_arc(c, r * 0.07, 0.0, TAU, 48, ink, maxf(2.0, post * 0.6), true)
	# fine hairlines between, for lining up a far head
	var hair := Color(0, 0, 0, 0.55)
	draw_line(c - Vector2(r * 0.36, 0), c - Vector2(r * 0.16, 0), hair, 1.0, true)
	draw_line(c + Vector2(r * 0.16, 0), c + Vector2(r * 0.36, 0), hair, 1.0, true)
	draw_line(c - Vector2(0, r * 0.36), c - Vector2(0, r * 0.16), hair, 1.0, true)
	draw_line(c + Vector2(0, r * 0.16), c + Vector2(0, r * 0.36), hair, 1.0, true)
	# holdover dots below the middle (the drop far off)
	for i in range(1, 4):
		draw_circle(c + Vector2(0, r * 0.07 + i * r * 0.03), 1.6, hair)
	# the range finder, low right in the glass, lit amber
	var f := get_theme_default_font()
	var txt := "RANGE  ---" if range_m < 0.0 else "RANGE  %d m" % roundi(range_m)
	var pos := c + Vector2(r * 0.42, r * 0.55)
	draw_string(f, pos + Vector2(1, 1), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0, 0, 0, 0.8))
	draw_string(f, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.72, 0.25, 0.95))


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
