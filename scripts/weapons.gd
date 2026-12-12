extends Node3D
## The survivor's weapons, with the browser game's numbers (loot.js, player.js
## FISTS). Q (or the mouse wheel) switches; click swings or shoots; hold the
## right mouse to aim; R reloads. Melee hits anything in group "hittable" in a
## ~70 degree arc in front (zombies.js hit); guns cast a ray from the camera's
## aim with the weapon's spread, and every shot leaves a noise for the zombies.

const DATA := {
	"fists":   {"name": "Fists", "melee": {"dmg": 0.4, "reach": 1.25, "time": 0.42, "crit": 0.03}},
	"bat":     {"name": "Baseball bat", "kg": 1.0, "melee": {"dmg": 1.0, "reach": 1.9, "time": 0.6, "crit": 0.17, "uses": 150}},
	"knife":   {"name": "Kitchen knife", "kg": 0.2, "melee": {"dmg": 1.0, "reach": 1.5, "time": 0.35, "crit": 0.22, "uses": 200}},
	"crowbar": {"name": "Crowbar", "kg": 1.5, "melee": {"dmg": 1.0, "reach": 1.9, "time": 0.55, "crit": 0.25, "uses": 400}},
	"axe":     {"name": "Fire axe", "kg": 2.0, "melee": {"dmg": 2.0, "reach": 2.0, "time": 0.8, "crit": 0.32, "uses": 250}},
	"esaw":    {"name": "Electric saw", "kg": 3.2, "melee": {"dmg": 3.0, "reach": 1.8, "time": 0.42, "crit": 0.45, "uses": 120, "charged": true}},
	"rpg":     {"name": "Rocket launcher", "kg": 6.5, "gun": {"ammo": "rocket", "dmg": 0.0, "range": 45.0, "time": 0.6, "spread": 0.0, "pellets": 1, "noise": 90.0, "mag": 1, "reload": 3.0, "rocket": true, "kick": 0.06}},
	"pistol":  {"name": "Pistol", "kg": 0.9, "gun": {"ammo": "ammo9", "dmg": 2.0, "range": 18.0, "time": 0.15, "spread": 0.022, "pellets": 1, "noise": 40.0, "mag": 15, "reload": 2.0, "kick": 0.018}},
	"shotgun": {"name": "Shotgun", "kg": 3.2, "gun": {"ammo": "shells", "dmg": 1.0, "range": 10.0, "time": 0.9, "spread": 0.2, "pellets": 7, "noise": 55.0, "mag": 6, "reload": 0.5, "shell": true, "kick": 0.05}},
	"devrpg":  {"name": "Special developer rocket launcher", "kg": 6.5, "gun": {"ammo": "rocket", "dmg": 0.0, "range": 45.0, "time": 0.15, "spread": 0.04, "pellets": 1, "noise": 90.0, "mag": 1, "reload": 0.1, "rocket": true, "auto": true, "infinite": true, "kick": 0.03}},
	"sniper50": {"name": ".50 cal sniper rifle", "kg": 6.0, "gun": {"ammo": "ammo50", "dmg": 250.0, "range": 160.0, "time": 1.3, "spread": 0.0015, "pellets": 1, "noise": 120.0, "mag": 5, "reload": 3.5, "big": true, "infinite": true, "scope": true, "kick": 0.07}},
	"rifle":   {"name": "Army rifle", "kg": 3.5, "gun": {"ammo": "ammo556", "dmg": 3.0, "range": 26.0, "time": 0.11, "spread": 0.012, "pellets": 1, "noise": 60.0, "mag": 30, "reload": 2.5, "auto": true, "kick": 0.011}},
}
const WM := preload("res://scripts/weapon_models.gd")
const BOOM := preload("res://scripts/boom.gd")
const AMMO_NAMES := {"ammo9": "9mm", "shells": "shells", "ammo556": "5.56", "rocket": "rockets", "ammo50": ".50"}
# How a weapon sits in the right hand (hand bone space; found by looking at it).
# Hand bone axes: y from the wrist to the knuckles, x across the palm.
# (the club leans down and forward from the fist, not straight out like a spear)
const MELEE_GRIP := Basis(Vector3(0, 0, 1), Vector3(0.75, 0.66, 0), Vector3(-0.66, 0.75, 0))
const LONG_GUNS := ["shotgun", "rifle", "sniper50", "rpg", "devrpg"]
const MELEE_AT := Vector3(0.0, 0.0, 0.08)
const GUN_GRIP := Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1))
const GUN_AT := Vector3(0.0, -0.02, -0.06)

var player  # player.gd
var wear := {}                         # id -> uses left (melee)
var loaded := {}                       # id -> rounds in the gun
var current := "fists"
var sawing := false   # the electric saw's motor is running (the button held)
var saw_auto := false # felling a tree with the saw (trees.gd): it runs without the button
var chain_phase := 0.0
var cool := 0.0                        # time until the next swing or shot
var reload_t := 0.0                    # > 0 while reloading
var swing_hit_t := -1.0                # when the swing lands
var noise_pos := Vector3.ZERO          # the last loud thing you did, for the zombies (stage 5)
var noise_r := 0.0
var noise_t := -100.0
var held: Node3D                       # the weapon model in your hand
var flash: OmniLight3D
var flash_t := 0.0
var tracers: Array = []                # [MeshInstance3D, time left]
var msg := ""                          # a short line for the HUD (weapon broke, no ammo)
var msg_t := 0.0


func _ready() -> void:
	if "--recoiltest" in OS.get_cmdline_user_args():
		get_tree().create_timer(25.0).timeout.connect(_recoil_test)
	if "--holes" in OS.get_cmdline_user_args():
		get_tree().create_timer(9.0).timeout.connect(_test_holes)
	flash = OmniLight3D.new()
	flash.light_color = Color(1.0, 0.75, 0.4)
	flash.light_energy = 3.0
	flash.omni_range = 7.0
	flash.visible = false
	add_child(flash)


## The weapons you carry, in Q order: your fists, then those in the backpack.
func owned() -> Array:
	var o: Array = ["fists"]
	for id in player.inv.items:
		if DATA.has(id) or BOOM.is_throw(id):
			o.append(id)
	return o


## The electric saw (backpack: Charge): each pack of AA batteries puts back 40%.
func charge(id: String) -> void:
	if not DATA.has(id) or not DATA[id].has("melee"):
		return
	var full: int = DATA[id].melee.uses
	_fresh(id)
	if wear.get(id, full) >= full:
		_say("The %s is fully charged" % DATA[id].name.to_lower())
		return
	if player.inv.count("battery") <= 0:
		_say("To charge it you need AA batteries")
		return
	player.inv.remove("battery", 1)
	wear[id] = mini(full, wear.get(id, 0) + roundi(full * 0.4))
	_say("%s charged to %d%%" % [DATA[id].name, roundi(100.0 * wear[id] / full)])


func ammo(id: String) -> int:
	return player.inv.count(id)


## Into the backpack (a found gun is empty; `full` loads it).
func give(id: String, full := false) -> void:
	if not DATA.has(id):
		return
	player.inv.give(id)
	_fresh(id)
	if full and DATA[id].has("gun"):
		loaded[id] = DATA[id].gun.mag


func _fresh(id: String) -> void:
	if not DATA.has(id):
		return
	var d: Dictionary = DATA[id]
	if d.has("melee") and d.melee.has("uses") and not wear.has(id):
		wear[id] = d.melee.uses
	if d.has("gun") and not loaded.has(id):
		loaded[id] = 0


## Take this one in hand (the backpack: Hold).
func hold(id: String) -> void:
	if id != "fists" and player.inv.count(id) <= 0:
		return
	if id != "fists":
		_fresh(id)
	reload_t = 0.0
	current = id
	cool = 0.35
	_hold_model()


func info() -> Dictionary:
	return DATA.get(current, {"name": BOOM.NAMES.get(current, current)})


func is_gun() -> bool:
	return DATA.has(current) and DATA[current].has("gun")


## Q / mouse wheel: the next (or previous) weapon you carry.
func switch(step := 1) -> void:
	var o := owned()
	if reload_t > 0.0 or o.size() < 2:
		return
	var i := (o.find(current) + step + o.size()) % o.size()
	current = o[i]
	if current != "fists":
		_fresh(current)
	cool = 0.35
	_hold_model()


func hud_line() -> String:
	if BOOM.is_throw(current):
		return "%s x%d   click to throw%s" % [BOOM.NAMES[current], player.inv.count(current), ("\n" + msg) if msg_t > 0.0 else ""]
	var d: Dictionary = DATA[current]
	var s: String = d.name
	if d.has("gun"):
		s += "   %d / %d %s" % [loaded.get(current, 0), ammo(d.gun.ammo), AMMO_NAMES[d.gun.ammo]]
		if reload_t > 0.0:
			s += "   reloading"
	elif wear.has(current):
		s += "   %d%%" % roundi(100.0 * wear[current] / d.melee.uses)
	if msg_t > 0.0:
		s += "\n" + msg
	return s


func _say(t: String) -> void:
	msg = t
	msg_t = 2.5


# ---------- each frame ----------

func _snd(name: String, at := Vector3.INF, vol := 1.0) -> void:
	var s := get_tree().get_first_node_in_group("sound")
	if s:
		s.play(name, at, vol)


## Are you under a roof? (the shot rings in a room instead of echoing down the street)
func _inside() -> bool:
	var a: Vector3 = player.global_position + Vector3(0, 1.8, 0)
	var q := PhysicsRayQueryParameters3D.create(a, a + Vector3(0, 8, 0), 1)
	q.exclude = [player.get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func tick(dt: float, trigger: bool, trigger_pressed: bool, aiming: bool) -> void:
	cool -= dt
	heat = maxf(0.0, heat - dt * (3.5 if not trigger else 1.2))
	if not trigger and cool < -0.15:
		in_row = 0
	gun_kick = maxf(0.0, gun_kick - dt * 7.0)
	bolt_t -= dt
	var sn := get_tree().get_first_node_in_group("sound")
	if sn:  # the electric saw's motor runs while you hold the button
		sn.saw_run(sawing, sawing and ready_t > 0.45)
	var bld := get_tree().get_first_node_in_group("build")
	if bld and bld.on:  # the click builds instead
		trigger = false
		trigger_pressed = false
	sawing = current == "esaw" and (trigger or saw_auto) and wear.get(current, 1) > 0 and player.alive and reload_t <= 0.0
	msg_t -= dt
	if current != "fists" and player.inv.count(current) <= 0:
		current = "fists"  # dropped or put away
		reload_t = 0.0
		_hold_model()
	if flash_t > 0.0:
		flash_t -= dt
		flash.visible = flash_t > 0.0
	for tr in tracers.duplicate():
		tr[1] -= dt
		if tr[1] <= 0.0:
			(tr[0] as Node).queue_free()
			tracers.erase(tr)
	if reload_t > 0.0:
		reload_t -= dt
		if reload_t <= 0.0:
			_finish_reload()
		return
	if swing_hit_t >= 0.0:
		swing_hit_t -= dt
		if swing_hit_t < 0.0:
			_melee_land()
	if BOOM.is_throw(current):
		if trigger_pressed and cool <= 0.0:
			var bm := get_tree().get_first_node_in_group("boom")
			if bm and bm.throw_it(current):
				cool = 0.8
		return
	var d: Dictionary = DATA[current]
	if d.has("gun"):
		var g: Dictionary = d.gun
		var want := trigger if g.get("auto", false) else trigger_pressed
		if want and cool <= 0.0:
			_fire(g, aiming)
	elif current == "esaw":
		# The saw is not swung like a bat: hold the button, the motor runs and the chain
		# goes round, and you push it forward into whatever is in front, biting again
		# and again while you hold it there.
		if trigger_pressed and wear.get(current, 1) <= 0:
			_swing(d.melee)  # says the battery is flat
		elif sawing and cool <= 0.0:
			cool = 0.28
			ready_t = 0.6
			player.face_aim()
			player.stamina = maxf(0.0, player.stamina - 0.6)
			_melee_land()
		elif sawing:
			ready_t = maxf(ready_t, 0.3)
	elif trigger_pressed and cool <= 0.0:
		_swing(d.melee)


func reload() -> void:
	if not is_gun() or reload_t > 0.0:
		return
	var g: Dictionary = DATA[current].gun
	if loaded.get(current, 0) >= g.mag:
		return
	if ammo(g.ammo) <= 0:
		_say("No %s left" % AMMO_NAMES[g.ammo])
		return
	reload_t = g.reload
	player.body.play_once("Reload", g.reload)
	_snd("reload")


func _finish_reload() -> void:
	_snd("click")
	var g: Dictionary = DATA[current].gun
	var need: int = g.mag - loaded.get(current, 0)
	var take: int = 1 if g.get("shell", false) else mini(need, ammo(g.ammo))
	take = mini(take, ammo(g.ammo))
	loaded[current] = loaded.get(current, 0) + take
	player.inv.remove(g.ammo, take)
	# A shotgun loads one shell at a time: keep going until full or out.
	if g.get("shell", false) and loaded[current] < g.mag and ammo(g.ammo) > 0:
		reload_t = g.reload
		player.body.play_once("Reload", g.reload)


# ---------- melee ----------

func _swing(m: Dictionary) -> void:
	if m.get("charged", false) and wear.get(current, 1) <= 0:
		cool = 0.4
		_say("The %s's battery is flat. Charge it with AA batteries (backpack)" % DATA[current].name.to_lower())
		return
	cool = m.time
	swing_hit_t = m.time * 0.45
	if current != "esaw":
		_snd("whoosh")
	player.face_aim()
	player.body.play_once("Swing", m.time)
	player.stamina = maxf(0.0, player.stamina - 2.0)


func _melee_land() -> void:
	var m: Dictionary = DATA[current].melee
	var from: Vector3 = player.global_position
	var fwd: Vector3 = player.facing_dir()
	var hits := 0
	for t in get_tree().get_nodes_in_group("hittable"):
		var n := t as Node3D
		if n == null or not n.is_inside_tree():
			continue
		var dv := n.global_position - from
		dv.y = 0.0
		var dist := dv.length()
		var reach: float = m.reach + (0.5 if n.get("crawler") else 0.0)
		if dist > reach or dist < 0.001 or dv.normalized().dot(fwd) < 0.35:
			continue
		if _wall_between(from + Vector3(0, 1.2, 0), n.global_position + Vector3(0, 1.2, 0), n):
			continue
		hits += 1
		if n.has_method("melee_hit"):
			n.melee_hit(m.dmg, m.crit, player.sneaking, dv.normalized())
		if hits == 1:
			_snd("sawbite" if current == "esaw" else "flesh" if n.get("alive") != null else "thud")
	# Other survivors in the arc (not teammates): the relay passes the blow on.
	var net := get_tree().get_first_node_in_group("net")
	if net and net.online():
		for oid in net.others:
			var o: Dictionary = net.others[oid]
			if o.a == "Death" or o.c or net.mates.has(oid):
				continue
			var dv := Vector3(o.x - from.x, 0.0, o.z - from.z)
			var d := dv.length()
			if d < m.reach + 0.2 and d > 0.001 and dv.normalized().dot(fwd) > 0.35:
				net.send({"t": "pvp", "to": oid, "dmg": roundi(15.0 * m.dmg), "w": "melee"})
				o.hit_t = 0.45
				hits += 1
	if hits == 0:  # a swing that meets no one breaks the window or smashes the bottles in front of you
		var wn := get_tree().get_first_node_in_group("windows")
		if wn and wn.in_swing(from, fwd, m.reach + 0.2):
			_make_noise(from, 14.0)
		var bt := get_tree().get_first_node_in_group("bottles")
		if bt:
			var ks: Array = bt.in_swing(from, fwd, m.reach + 0.2)
			for k in ks:
				bt.smash(k, fwd * 0.6, 1.0)
	if hits > 0:
		player.skills.gain("strength", hits)
		_make_noise(from, 8.0)
		if wear.has(current):
			wear[current] -= 1
			if wear[current] <= 0 and DATA[current].melee.get("charged", false):
				wear[current] = 0
				_say("The %s's battery is flat" % DATA[current].name.to_lower())
			elif wear[current] <= 0:
				_say("Your %s broke" % DATA[current].name.to_lower())
				player.inv.remove(current)
				wear.erase(current)
				if player.inv.count(current) > 0:
					_fresh(current)  # the next one of the same
				else:
					current = "fists"
					_hold_model()
			elif wear[current] == int(DATA[current].melee.uses * 0.15):
				_say("Your %s is wearing out" % DATA[current].name.to_lower())


func _wall_between(a: Vector3, b: Vector3, target: Node) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	q.exclude = [player.get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	return not r.is_empty() and r.collider != target


# ---------- guns ----------

var ready_t := 0.0  # > 0: the gun stays up in your hands after a shot from the hip
var heat := 0.0     # how hot the spray is: each shot adds, it cools in a moment (spread, sway)
var in_row := 0     # shots in this burst (the recoil pattern)
var gun_kick := 0.0 # the gun jumping back in the hands, springs back
var bolt_t := 0.0   # working the bolt: no shot until it is home
# How much each shot heats the aim: [heat added, how far a burst climbs and wanders]
const HEAT := {"pistol": 0.45, "rifle": 0.22, "shotgun": 0.9, "sniper50": 1.6, "rpg": 0.8, "devrpg": 0.3}


## The spread a shot would have now (radians): the gun's own, from the hip wider,
## moving or in the air much wider, crouched tighter, a hot spray wider. A sniper
## without the scope is a guess.
func spread_now(g: Dictionary, aiming: bool) -> float:
	var s: float = g.spread * (1.0 if aiming else 2.5)
	var mv: float = player.hvel.length()
	var move_k := 1.0 + clampf(mv / 1.6, 0.0, 3.5)
	if not player.is_on_floor():
		move_k *= 3.0
	if player.sneaking:
		move_k *= 0.7
	s *= move_k * (1.0 + heat * 1.4)
	if g.get("scope", false) and (not aiming or player.unscope_t > 0.0):
		s = maxf(s, 0.09)
	return s


func _fire(g: Dictionary, aiming: bool) -> void:
	ready_t = 2.5
	if g.get("infinite", false):  # TEST ARMS: never runs out
		loaded[current] = maxi(int(loaded.get(current, 0)), 2)
	if loaded.get(current, 0) <= 0:
		cool = 0.3
		if ammo(g.ammo) > 0:
			reload()
		else:
			_say("Click. No %s" % AMMO_NAMES[g.ammo])
		_snd("click")
		return
	loaded[current] -= 1
	cool = g.time
	player.face_aim()
	var cam: Camera3D = player.cam
	var origin := cam.global_position
	var aim_dir := -cam.global_basis.z
	var muzzle := _muzzle()
	var spread: float = spread_now(g, aiming)
	var kind := "rocket" if g.get("rocket", false) else "shotgun" if g.get("shell", false) else "big" if g.get("big", false) else "rifle" if g.get("auto", false) else "pistol"
	_snd("gun_" + kind + ("_in" if _inside() else ""))
	if g.get("rocket", false):  # straight and fast, it blows up on the first thing it meets (boom.gd)
		_snd("whoosh")
		var bm := get_tree().get_first_node_in_group("boom")
		if bm:
			bm.launch_rocket(muzzle, aim_dir, g.range)
		flash.global_position = muzzle
		flash.visible = true
		flash_t = 0.08
		player.kick(g.get("kick", 0.02))
		_make_noise(player.global_position, g.noise)
		return
	for p in range(g.pellets):
		var dir := (aim_dir + cam.global_basis.x * randfn(0.0, spread) + cam.global_basis.y * randfn(0.0, spread)).normalized()
		# Start the ray at the survivor (not behind, at the camera), so nothing between camera and survivor is hit.
		var start := origin + aim_dir * origin.distance_to(muzzle)
		var end: Vector3 = start + dir * g.range
		var q := PhysicsRayQueryParameters3D.create(start, end, 1 | 4)
		q.exclude = [player.get_rid()]
		var r := get_world_3d().direct_space_state.intersect_ray(q)
		var hit_at := end
		var wall_d: float = g.range if r.is_empty() else start.distance_to(r.position)
		var bt := get_tree().get_first_node_in_group("bottles")
		if bt:  # bottles in the bullet's way burst (it goes on through: up to 2)
			for bh in bt.on_ray(start, dir, wall_d):
				bt.smash(bh[1], dir, 1.0 / (1.0 + pow(bh[0] / 10.0, 2.0)))
		var wns := get_tree().get_first_node_in_group("windows")
		if wns:  # panes in the bullet's way shatter
			wns.on_ray(start, dir, wall_d)
		if _shoot_players(start, dir, wall_d, g):
			r = {}
			hit_at = start + dir * wall_d
		elif not r.is_empty():
			hit_at = r.position
			var c: Object = r.collider
			var tgt: Node = c as Node
			while tgt != null and not tgt.is_in_group("hittable"):
				tgt = tgt.get_parent()
			if tgt != null and tgt.has_method("shot_hit"):
				tgt.shot_hit(g.dmg, r.position, dir)
			else:
				_impact(r.position, r.normal)
				var hv := 1.0 / (1.0 + pow(start.distance_to(r.position) / 9.0, 2.0))
				if c is StaticBody3D:  # not on cars: they drive away
					_hole(r.position, r.normal)
					_snd("hit_wall", r.position, hv * 2.0)
				else:
					_snd("hit_metal", r.position, hv * 2.0)
		_tracer(muzzle, hit_at)
	flash.global_position = muzzle
	flash.visible = true
	flash_t = 0.05
	_recoil(g)
	_make_noise(player.global_position, g.noise)


## Recoil: a burst climbs and, held long enough, wanders side to side in a pattern you
## learn to pull against; the first shot after a pause is clean. A .50 slams into the
## shoulder: it shoves you back, jolts the view, takes the eye off the scope, and the
## bolt has to be worked before the next shot.
func _recoil(g: Dictionary) -> void:
	var k: float = g.get("kick", 0.02)
	in_row += 1
	heat = minf(heat + float(HEAT.get(current, 0.4)), 4.0)
	var up := k * (1.0 + minf(in_row, 8) * 0.05) * (0.4 if in_row > 9 else 1.0)  # climbs, then levels off
	var side := randf_range(-k, k) * 0.25
	if g.get("auto", false) and in_row > 4:
		side += (1.0 if (in_row / 5) % 2 == 0 else -1.0) * k * 0.7  # the spray swings one way, then the other
	player.kick_dir(up, side)
	gun_kick = 1.0
	if g.get("big", false):
		var back: Vector3 = -player.facing_dir()
		player.shove(back * (2.0 if player.sneaking else 4.0), 1.0)
		gun_kick = 1.8
		bolt_t = float(g.time)
		player.unscope_t = float(g.time) * 0.85
		get_tree().create_timer(0.35).timeout.connect(func(): _snd("reload"))  # the bolt up, back...
		get_tree().create_timer(0.75).timeout.connect(func(): _snd("click"))   # ...forward and down
		_say("Working the bolt")
	elif g.get("shell", false):
		player.shove(-player.facing_dir() * 0.8, 0.35)
		get_tree().create_timer(0.35).timeout.connect(func(): _snd("reload"))  # pump


## A bullet meeting another survivor before the wall: where on them it hit
## (the browser game: over 1.5 m the head if within 0.17 m of their middle,
## under 0.92 m a leg, off to the side an arm, else the body). True if it hit.
func _shoot_players(start: Vector3, dir: Vector3, max_d: float, g: Dictionary) -> bool:
	var net := get_tree().get_first_node_in_group("net")
	if net == null or not net.online():
		return false
	var best := 0
	var bt := max_d
	var part := ""
	for oid in net.others:
		var o: Dictionary = net.others[oid]
		if o.a == "Death" or o.c or net.mates.has(oid):
			continue
		var c := Vector3(o.x, o.y, o.z)
		var flat := Vector2(dir.x, dir.z)
		if flat.length() < 0.01:
			continue
		var t := Vector2(c.x - start.x, c.z - start.z).dot(flat.normalized()) / flat.length()
		if t < 0.4 or t > bt:
			continue
		var at := start + dir * t
		var off := Vector2(at.x - c.x, at.z - c.z).length()
		var ph := at.y - c.y
		if off > 0.4 or ph < 0.0 or ph > 1.92:
			continue
		var p := ("head" if off < 0.17 else "") if ph > 1.5 else ("leg" if ph < 0.92 else ("arm" if off > 0.2 else "torso"))
		if p == "":
			continue
		best = oid
		bt = t
		part = p
	if best == 0:
		return false
	var o: Dictionary = net.others[best]
	net.send({"t": "pvp", "to": best, "dmg": roundi(20.0 * g.dmg * {"head": 50.0, "torso": 1.0, "arm": 0.6, "leg": 0.7}[part]), "w": "gun", "part": part})
	o.hit_t = 0.45
	if part == "head":
		_say("Headshot")
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm:
		zm.blood(Vector3(o.x, o.y + 1.3, o.z), dir)
	return true


func _make_noise(at: Vector3, r: float) -> void:
	noise_pos = at
	noise_r = r
	noise_t = Time.get_ticks_msec() / 1000.0
	var bd := get_tree().get_first_node_in_group("birds")
	if bd:
		bd.noise(at, r)


func _muzzle() -> Vector3:
	if held:
		var mz := held.find_child("Muzzle", true, false) as Node3D
		if mz:
			return mz.global_position
	return player.global_position + Vector3(0, 1.4, 0) + player.facing_dir() * 0.6


func _tracer(a: Vector3, b: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.85, 0.5)
	im.surface_begin(Mesh.PRIMITIVE_LINES, m)
	im.surface_add_vertex(a)
	im.surface_add_vertex(a.lerp(b, 0.6))
	im.surface_end()
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(mi)
	tracers.append([mi, 0.04])


## A puff of dust and a mark where a bullet hits a wall or the ground.
var marks: Node


func _hole(at: Vector3, normal: Vector3) -> void:
	if marks == null:
		marks = preload("res://scripts/marks.gd").new()
		get_tree().current_scene.add_child(marks)
	marks.add(at, normal)


func _impact(at: Vector3, normal: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = 10
	p.lifetime = 0.5
	p.explosiveness = 1.0
	p.direction = normal
	p.spread = 35.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, -6, 0)
	var q := BoxMesh.new()
	q.size = Vector3(0.03, 0.03, 0.03)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.52, 0.48)
	q.material = m
	p.mesh = q
	get_tree().current_scene.add_child(p)
	p.global_position = at + normal * 0.02
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)


# ---------- the weapon in your hand ----------

## A gun points where you aim (down at the ground when you are not), from the
## right hand; clubs and blades follow the hand bone through the swings.
func _process(dt: float) -> void:
	ready_t = maxf(0.0, ready_t - dt)
	if held != null and is_instance_valid(player):
		held.visible = player.alive  # dead: the weapon is not hovering over the body
	if held != null and current == "esaw" and is_instance_valid(player):
		_hold_saw(dt)
		return
	if held == null or not WM.is_gun(current) or not is_instance_valid(player):
		return
	var b := Basis(Vector3.UP, player.model.rotation.y)
	var long: bool = current in LONG_GUNS
	var up: bool = player.aiming or ready_t > 0.0  # aimed, or just fired from the hip
	if player.body.grip:
		player.body.grip.on = up or not long
	if not up and long and reload_t <= 0.0:
		# not aiming: a long gun hangs on its sling across the back, muzzle up over the left shoulder
		var sb := b * Basis(Vector3.FORWARD, -0.85) * Basis(Vector3.RIGHT, PI / 2.0)
		var back: Vector3 = player.model.global_position + b * Vector3(0.0, 1.05, 0.13)
		held.global_transform = Transform3D(sb, back)
		return
	if up:
		b = b * Basis(Vector3.RIGHT, player.pitch + 0.05)
	else:
		b = b * Basis(Vector3.RIGHT, -0.75)
	var hand_pos: Vector3 = player.body.hand.global_position
	# the gun jumps back and up in the hands with each shot and settles again
	var kb := b * Basis(Vector3.RIGHT, gun_kick * 0.12)
	held.global_transform = Transform3D(kb, hand_pos + b * Vector3(0.0, -0.06 + gun_kick * 0.01, -0.04 + gun_kick * 0.045))  # the grip in the fist, not above it


## The saw in both hands in front of you: pointing down at your side when the motor
## is off; held out level and pushed forward while it runs, shaking with the motor,
## the chain running round the bar.
func _hold_saw(dt: float) -> void:
	var b := Basis(Vector3.UP, player.model.rotation.y)
	var on := sawing or ready_t > 0.0
	if player.body.grip:
		player.body.grip.on = true
	var hand_pos: Vector3 = player.body.hand.global_position
	if on:
		var tms := Time.get_ticks_msec() / 1000.0
		b = b * Basis(Vector3.RIGHT, clampf(player.pitch, -0.5, 0.3) - 0.12)
		var shake := Vector3(sin(tms * 71.0), sin(tms * 53.0), 0) * 0.004 if sawing else Vector3.ZERO
		var push := 0.06 + 0.03 * sin(tms * 9.0) if sawing else 0.0
		held.global_transform = Transform3D(b, hand_pos + b * (Vector3(-0.06, -0.02, -0.1 - push) + shake))
	else:
		b = b * Basis(Vector3.RIGHT, -1.1)
		held.global_transform = Transform3D(b, hand_pos + b * Vector3(0.0, -0.04, 0.02))
	if sawing:
		chain_phase += dt * 3.5
		var chain := held.find_child("Chain", true, false) as Node3D
		if chain:
			WM.chain_place(chain, chain_phase)


func _hold_model() -> void:
	if held:
		held.queue_free()
		held = null
	if player.body.grip:
		player.body.grip.on = current != "fists"
	if current == "fists":
		return
	# The hand bone lives in the model's centimetres: undo that scale, then turn
	# the weapon so its grip lies across the palm.
	var holder := Node3D.new()
	holder.name = "Held"
	var s: float = 1.0 / player.body.body.scale.x
	var rot: Basis = GUN_GRIP if WM.is_gun(current) or current == "esaw" else MELEE_GRIP
	holder.transform = Transform3D(rot.scaled(Vector3.ONE * s), Vector3.ZERO)
	var w: Node3D = BOOM.throw_mesh(current) if BOOM.is_throw(current) else WM.make(current)
	w.position = GUN_AT if WM.is_gun(current) else MELEE_AT
	holder.add_child(w)
	player.body.hand.add_child(holder)
	held = holder
	if WM.is_gun(current) or current == "esaw":
		holder.top_level = true  # placed by _process from the hand position, not turned by the hand
		w.position = Vector3.ZERO


func _test_holes() -> void:
	var cam: Camera3D = player.cam
	var n := 0
	for i in range(12):
		var a := cam.global_position
		var d := (-cam.global_basis.z + cam.global_basis.x * randf_range(-0.15, 0.15) + cam.global_basis.y * randf_range(-0.1, 0.1)).normalized()
		var q := PhysicsRayQueryParameters3D.create(a, a + d * 60.0, 1)
		q.exclude = [player.get_rid()]
		var r := get_world_3d().direct_space_state.intersect_ray(q)
		if not r.is_empty() and r.collider is StaticBody3D:
			_hole(r.position, r.normal)
			n += 1
	print("HOLES made ", n)


## Test hook (--recoiltest): a burst from the army rifle (how the aim climbs and
## wanders, how the spread grows), then the .50: the shove back, the eye off the
## scope, no second shot while the bolt is worked.
func _recoil_test() -> void:
	for id in ["rifle", "sniper50", "pistol"]:
		player.inv.give(id)
	player.inv.give("ammo556", 60)
	player.inv.give("ammo50", 10)
	player.inv.give("ammo9", 30)
	hold("rifle")
	loaded["rifle"] = 30
	player.force_aim = true
	await get_tree().create_timer(1.0).timeout
	var p0: float = player.pitch
	var y0: float = player.yaw
	var g: Dictionary = DATA["rifle"].gun
	print("RECOIL rifle first-shot spread %.4f (standing, aimed)" % spread_now(g, true))
	for i in range(14):
		cool = 0.0
		_fire(g, true)
		tick(0.11, true, false, true)
		if i in [0, 3, 7, 13]:
			print("RECOIL rifle shot %d: climb %.3f rad, sideways %.3f rad, heat %.2f, next spread %.4f" % [i + 1, player.pitch - p0, player.yaw - y0, heat, spread_now(g, true)])
	for k in range(20):
		tick(0.05, false, false, true)
	print("RECOIL rifle after 1 s rest: heat %.2f, spread %.4f" % [heat, spread_now(g, true)])
	player.hvel = Vector3(4.5, 0, 0)
	print("RECOIL rifle running: spread %.4f" % spread_now(g, true))
	player.hvel = Vector3.ZERO
	hold("sniper50")
	loaded["sniper50"] = 5
	await get_tree().create_timer(1.0).timeout
	var at: Vector3 = player.global_position
	var g5: Dictionary = DATA["sniper50"].gun
	print("RECOIL sniper scoped spread %.4f, from the hip %.4f" % [spread_now(g5, true), spread_now(g5, false)])
	cool = 0.0
	var l0: int = loaded["sniper50"]
	_fire(g5, true)
	print("RECOIL sniper fired: cool %.2f s, eye off scope %.2f s, shake %.2f" % [cool, player.unscope_t, player.shake])
	await get_tree().create_timer(0.4).timeout
	print("RECOIL sniper pushed back %.2f m" % player.global_position.distance_to(at))
	tick(0.0, false, true, true)
	print("RECOIL sniper second shot during the bolt fired: %s" % (loaded["sniper50"] < l0 - 1))
	await get_tree().create_timer(1.2).timeout
	tick(0.0, false, true, true)
	print("RECOIL sniper shot after the bolt fired: %s" % (loaded["sniper50"] < l0 - 1))
	get_tree().quit()
