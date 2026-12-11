extends Node
## Test hook (`-- --loottest --at=police --day`): searches every place in the
## City once, prints what kinds there are and what came out, fills the backpack
## from the nearest places, drops a dead police officer's pile, then opens the
## backpack window with that pile and saves shots/loot_window.png.

var t := 0.0
var done := false


func _process(dt: float) -> void:
	t += dt
	if done or t < 3.0:
		return
	done = true
	var lt = get_tree().get_first_node_in_group("loot")
	var bp = get_tree().get_first_node_in_group("backpack")
	var player = get_tree().get_first_node_in_group("player")
	var kinds := {}
	var found := {}
	var empty := 0
	for s in lt.spots.duplicate():
		kinds[s.kind] = kinds.get(s.kind, 0) + 1
	print("LOOT places: ", kinds)
	# The nearest 12 places: take what is there.
	var near: Array = lt.spots.duplicate()
	near.sort_custom(func(a, b): return a.pos.distance_to(player.global_position) < b.pos.distance_to(player.global_position))
	for s in near.slice(0, 12):
		if not lt.open(s):
			print("LOOT locked: ", s.label)
			continue
		if s.items.is_empty():
			empty += 1
		for id in s.items:
			found[id] = found.get(id, 0) + s.items[id]
		lt.take_all(s)
	print("LOOT nearest 12: %d empty, found %s" % [empty, found])
	print("LOOT backpack %s  %.1f / %.0f kg" % [player.inv.items, player.inv.weight(), player.inv.capacity()])
	var pile = lt.add_pile(player.global_position + player.facing_dir() * 1.0, "Dead police officer", {"pistol": 1, "ammo9": 12, "policejkt": 1})
	bp.open(pile, false)
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/loot_window.png"))
	bp.take_all()
	print("LOOT after Take all: %s; weapons %s" % [player.inv.items, player.weapons.owned()])
	bp._use("pistol")
	print("LOOT holding: ", player.weapons.current)
	get_tree().quit()
