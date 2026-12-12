extends Node
## What the admin page sends to everyone online (main.js net.onAnn / onAdm / onZoff):
## announcements, a gift, a heal, a move to Hometown's stadium, zombies off and on
## for everyone, and being removed from the server.

const WT = preload("res://scripts/world_tiles.gd")
const STADIUM := Vector2(100.0, -80.0)

## The game's admin account (only a hash of its email is kept here).
const ADMIN_SHA := "839542835f5771aba7d2fa6c988c013c01685437e9753be838335414ceb8be29"

var net
var player


static func is_admin(profile: Dictionary) -> bool:
	return str(profile.get("email", "")).strip_edges().to_lower().sha256_text() == ADMIN_SHA


## The admin carries every weapon, rounds and the throwables (topped up each time you play).
static func kit(p) -> void:
	p.inv.bag = "armybag"
	for id in p.weapons.DATA:
		if id != "fists" and p.inv.count(id) <= 0:
			p.weapons.give(id, true)
	for e in [["ammo9", 60], ["shells", 24], ["ammo556", 90], ["ammo50", 20], ["rocket", 8], ["grenade", 4], ["pipebomb", 3], ["molotov", 3], ["dynamite", 3], ["lighter", 1]]:
		if p.inv.count(e[0]) < int(e[1]):
			p.inv.give(e[0], int(e[1]) - p.inv.count(e[0]))


func setup(n, p) -> void:
	net = n
	player = p
	net.event.connect(_on)


func _say(t: String, sec := 5.0) -> void:
	var so := get_tree().get_first_node_in_group("social")
	if so:
		so.flash(t)
	else:
		player.weapons._say(t)


var want_off = null  # waiting for the zombies to be made


func _process(_dt: float) -> void:
	if want_off != null and get_tree().get_first_node_in_group("zombies"):
		var w: bool = want_off
		want_off = null
		_zombies(w)


func _zombies(on_off: bool) -> void:
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm == null:
		want_off = on_off
		return
	if zm.off != on_off:
		zm.set_off(on_off)
		_say("Zombies turned off by an admin" if on_off else "Zombies are back")


func _on(m: Dictionary) -> void:
	match str(m.get("t", "")):
		"hi":
			if m.get("zoff", false):
				_zombies(true)
		"zoff":
			_zombies(bool(m.get("on", false)))
		"ann":
			_say("ANNOUNCEMENT: " + str(m.get("x", "")), 8.0)
		"adm":
			match str(m.get("k", "")):
				"give":
					var id := str(m.get("item", ""))
					var n := int(m.get("n", 1))
					var items = preload("res://scripts/items.gd")
					if items.has(id):
						player.inv.give(id, n)
						_say("An admin gave you %s%s" % [items.item(id).name, " x%d" % n if n > 1 else ""])
				"heal":
					if player.alive:
						player.hp = 100.0
						player.food = 100.0
						player.water = 100.0
						player.surv.energy = 100.0
						player.surv.infection = {}
					_say("An admin healed you")
				"stadium":
					if player.alive and player.in_car == null:
						player.global_position = WT.to_godot(STADIUM.x, STADIUM.y) + Vector3(0, 0.1, 0)
						_say("An admin moved you to the stadium")
				"kick":
					var sv := get_tree().get_first_node_in_group("save")
					if sv:
						sv.write()
					_say("An admin removed you from the server. Restart the game to come back.", 9999.0)
					net.off = true
					if net.ws:
						net.ws.close()
