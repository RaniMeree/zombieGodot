extends Control
## The aim mark in the middle of the screen: a thin ring with a dot (the browser
## game's round one), darker rim so it reads on snow and on night. It opens up
## while you run and just after a shot.

var spread := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER)
	size = Vector2(48, 48)
	position -= size * 0.5


func kick(k: float) -> void:
	spread = minf(1.0, spread + k)


func _process(dt: float) -> void:
	spread = move_toward(spread, 0.0, dt * 2.5)
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := 8.0 + 7.0 * spread
	draw_arc(c, r, 0.0, TAU, 48, Color(0, 0, 0, 0.45), 3.2, true)
	draw_arc(c, r, 0.0, TAU, 48, Color(1, 1, 1, 0.85), 1.4, true)
	draw_circle(c, 2.4, Color(0, 0, 0, 0.45))
	draw_circle(c, 1.5, Color(1, 1, 1, 0.95))
