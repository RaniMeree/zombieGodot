extends SceneTree
## Builds the City once and saves it as scenes/city.scn, so the game loads a
## finished scene instead of generating it on every start.
## Run: engine\Godot_v4.7.1-stable_win64_console.exe --headless --path . --script res://tools/bake_city.gd


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var gen: GDScript = load("res://scripts/city_gen.gd")
	if gen == null or not gen.can_instantiate():
		print("city_gen.gd failed to load")
		quit(1)
		return
	var city: Node3D = gen.new().build()
	_own(city, city)
	var ps := PackedScene.new()
	var err := ps.pack(city)
	if err == OK:
		err = ResourceSaver.save(ps, "res://scenes/city.scn")
	print("Baked city: %d buildings, %d alleys (%d dead ends) in %d ms, result %s" % [
		city.get_meta("buildings"), city.get_meta("alleys").size(), city.get_meta("dead_ends").size(),
		Time.get_ticks_msec() - t0, error_string(err)])
	city.free()
	quit(0 if err == OK else 1)


func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		c.owner = owner_node
		_own(c, owner_node)
