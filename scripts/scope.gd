extends Control
## The sniper scope's view: black all round a round lens, a thin crosshair with
## mil dots, thicker posts from the edges, and a faint red dot in the middle.
## Shown by hud.gd while aiming a scoped gun (the camera has zoomed in by then).


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var s := size
	var c := s / 2.0
	var r := minf(s.x, s.y) * 0.46
	var black := Color(0, 0, 0, 1)
	# everything outside the lens: a ring of thick arcs out to the corners
	var far := s.length()
	var w := (far - r) * 1.05
	draw_arc(c, r + w / 2.0, 0.0, TAU, 96, black, w, false)
	draw_arc(c, r, 0.0, TAU, 128, Color(0, 0, 0, 0.85), 6.0, true)
	draw_arc(c, r - 10.0, 0.0, TAU, 128, Color(0, 0, 0, 0.25), 18.0, true)
	var line := Color(0, 0, 0, 0.95)
	# thin crosshair
	draw_line(c - Vector2(r, 0), c + Vector2(r, 0), line, 1.5, true)
	draw_line(c - Vector2(0, r), c + Vector2(0, r), line, 1.5, true)
	# thick posts from the edges, stopping short of the middle
	var gap := r * 0.35
	draw_line(c - Vector2(r, 0), c - Vector2(gap, 0), line, 6.0)
	draw_line(c + Vector2(gap, 0), c + Vector2(r, 0), line, 6.0)
	draw_line(c + Vector2(0, gap), c + Vector2(0, r), line, 6.0)
	# mil dots
	var step := gap / 5.0
	for i in range(1, 5):
		for sgn in [-1.0, 1.0]:
			draw_circle(c + Vector2(step * i * sgn, 0), 2.2, line)
			draw_circle(c + Vector2(0, step * i * sgn), 2.2, line)
	# holdover ticks below the centre
	for i in range(1, 4):
		var y := c.y + step * i * 1.5
		draw_line(Vector2(c.x - 6.0 - i * 2.0, y), Vector2(c.x + 6.0 + i * 2.0, y), line, 1.2)
	draw_circle(c, 2.0, Color(0.9, 0.1, 0.05, 0.9))
	# a little blue lens tint at the rim
	draw_arc(c, r - 2.0, 0.0, TAU, 128, Color(0.3, 0.45, 0.6, 0.18), 3.0, true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()
