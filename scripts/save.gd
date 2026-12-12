extends Node
## Your survivor, kept on this computer (the browser game's save.js keeps it
## with your account; the Godot game only writes locally until it joins the
## real server): the backpack, what you wear and hold, the weapons' wear and
## rounds, health and needs, the infection, where you are and the time of day.
## Saved every 30 seconds and when you close the game.

const EVERY := 30.0

var player
var clock
var file := "user://survivor.json"
var t := EVERY


var cloud = null       # cloud.gd: the copy kept with your account
var push_t := 120.0
var last := {}


## Keep the survivor with your account too (signed in, not a test run).
func go_online(account: String) -> void:
	if account == "":
		return
	var cl := preload("res://scripts/cloud.gd").new()
	add_child(cl)
	if await cl.auth(account):
		cloud = cl
		get_tree().set_auto_accept_quit(false)  # the last save goes up before the window closes
	else:
		cl.queue_free()


func setup(p, c, account: String) -> void:
	player = p
	clock = c
	if account != "":
		file = "user://survivor_%s.json" % account.substr(0, 8)


func exists() -> bool:
	return FileAccess.file_exists(file)


var loaded_data := {}  # what was read (the farm takes its plots from it)


func load_into() -> bool:
	if not exists():
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not d is Dictionary:
		return false
	loaded_data = d
	var inv = player.inv
	inv.items.clear()
	for id in d.get("items", {}):
		inv.items[id] = int(d.items[id])
	inv.bag = str(d.get("bag", "oldbag"))
	inv.worn = d.get("worn", {})
	var w = player.weapons
	w.wear = {}
	for id in d.get("wear", {}):
		w.wear[id] = int(d.wear[id])
	w.loaded = {}
	for id in d.get("loaded", {}):
		w.loaded[id] = int(d.loaded[id])
	var s = player.surv
	player.hp = float(d.get("hp", 100))
	player.food = float(d.get("food", 100))
	player.water = float(d.get("water", 100))
	s.energy = float(d.get("energy", 100))
	s.temp = float(d.get("temp", 37))
	s.bleed = float(d.get("bleed", 0))
	s.wounds = d.get("wounds", {}) if d.get("wounds", {}) is Dictionary else {}
	s.limp_t = float(d.get("limp", 0))
	s.wet = float(d.get("wet", 0))
	if d.has("clock"):
		clock.t = float(d.clock)
	var inf: Dictionary = d.get("infection", {})
	if not inf.is_empty():
		s.infection = {"at": clock.t - float(inf.ago), "extra": int(inf.extra)}
	if d.has("pos"):
		player.position = Vector3(d.pos[0], d.pos[1] + 0.3, d.pos[2])
		player.yaw = float(d.get("yaw", player.yaw))
	if d.has("skills"):
		player.skills.load_state(d.skills)
	inv.changed.emit()
	w.hold(str(d.get("hold", "fists")) if player.inv.count(str(d.get("hold", ""))) > 0 else "fists")
	return true


func write() -> void:
	if player == null or not player.alive or not player.is_inside_tree():
		return
	var s = player.surv
	var p: Vector3 = player.global_position
	var d := {
		"at": Time.get_unix_time_from_system(),
		"v": 1, "items": player.inv.items, "bag": player.inv.bag, "worn": player.inv.worn,
		"hold": player.weapons.current, "wear": player.weapons.wear, "loaded": player.weapons.loaded,
		"hp": player.hp, "food": player.food, "water": player.water, "energy": s.energy, "temp": s.temp, "bleed": s.bleed, "wounds": s.wounds, "limp": s.limp_t, "wet": s.wet,
		"clock": clock.t, "pos": [p.x, p.y, p.z], "yaw": player.yaw,
		"infection": {} if s.infection.is_empty() else {"ago": clock.t - float(s.infection.at), "extra": s.infection.extra},
	}
	var fm := get_tree().get_first_node_in_group("farm")
	if fm:
		d["plots"] = fm.save_state()
	d["skills"] = player.skills.save_state()
	var drs := get_tree().get_first_node_in_group("doors")
	if drs:
		d["doors"] = drs.save_state()
	var qus := get_tree().get_first_node_in_group("quest")
	if qus:
		d["quest"] = qus.save_state()
	var bom := get_tree().get_first_node_in_group("boom")
	if bom and not bom.tanks_gone.is_empty():
		d["tanks"] = bom.tanks_gone.keys()
	var crn := get_tree().get_first_node_in_group("cars")
	if crn:
		d["cars"] = crn.save_state()
	var hmn := get_tree().get_first_node_in_group("homes")
	if hmn:
		d["homes"] = hmn.save_state()
	var mpn := get_tree().get_first_node_in_group("map")
	if mpn:
		d.merge(mpn.save_state(), true)
	var trs := get_tree().get_first_node_in_group("trees")
	if trs:
		d["felled"] = trs.save_state()
	var bus := get_tree().get_first_node_in_group("build")
	if bus:
		d["built"] = bus.save_state()
	var grs := get_tree().get_first_node_in_group("gear")
	if grs:
		d["gens"] = grs.save_state()
	var pks := get_tree().get_first_node_in_group("picks")
	if pks:
		d["picks"] = pks.save_state()
	var wns := get_tree().get_first_node_in_group("windows")
	if wns:
		d["windows"] = wns.save_state()
	var wa := get_tree().get_first_node_in_group("water")
	if wa:
		d["traps"] = wa.save_state()
	var an := get_tree().get_first_node_in_group("animals")
	if an:
		d["animals"] = an.save_state()
	var f := FileAccess.open(file + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(d))
	f.close()
	last = d
	DirAccess.rename_absolute(ProjectSettings.globalize_path(file + ".tmp"), ProjectSettings.globalize_path(file))


func _process(dt: float) -> void:
	t -= dt
	if t <= 0.0:
		t = EVERY
		write()
	if cloud != null:
		push_t -= dt
		if push_t <= 0.0 and not last.is_empty():
			push_t = 120.0
			cloud.push(JSON.parse_string(JSON.stringify(last)))


var closing := false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		write()
		if cloud != null and not closing and not last.is_empty():
			closing = true
			var tm := get_tree().create_timer(8.0)  # no more than 8 seconds, then close anyway
			tm.timeout.connect(func(): get_tree().quit())
			await cloud.push(JSON.parse_string(JSON.stringify(last)))
			get_tree().quit()
	elif what == NOTIFICATION_PREDELETE:
		write()
