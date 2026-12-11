extends OmniLight3D
## A failing ceiling light: mostly on, now and then it stutters or drops out.
## Its fitting (a child mesh) goes dark with it.

@export var energy := 1.0
@export var fail := 0.2  # 0 = steady, higher = drops out more often
var _t := 0.0


func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	if visible and fail > 0.0 and randf() < fail:
		visible = false
		_t = randf_range(0.04, 0.3) if randf() < 0.8 else randf_range(0.6, 2.0)
	else:
		visible = true
		light_energy = energy * randf_range(0.8, 1.0)
		_t = randf_range(0.05, 0.25) if randf() < fail else randf_range(0.8, 3.0)
