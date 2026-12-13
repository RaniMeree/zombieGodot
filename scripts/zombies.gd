extends Node3D
const WT = preload("res://scripts/world_tiles.gd")
## The dead of the City: the browser game's zombie brain (zombies.js), ported.
##
## - Slow ones wander, fall in with others close by (packs), and the whole lot
##   drifts one way every few minutes, so streets you cleared fill up again.
## - Hearing: 11 m by day, 16 m at night, less than half that while you sneak,
##   measured along walkable paths (a wall between you blocks it). A shot is heard
##   40-60 m away and pulls every one in earshot to where it came from.
## - Sight: 20 m by day, 7 m at night (24 m with your light on), in a 120 degree
##   cone, not through walls; checked a few times a second.
## - Memory: it goes to where it last saw or heard you and searches there.
## - At night they chase at 3 m/s (1.4 by day). Fresh ones (turned in the last
##   days) are faster, hear better and bite harder; by day they sleep indoors.
## - They need a moment to lunge once they reach you; a bite may become a grab:
##   you can't walk until you tap the move keys enough (a blow on it counts 4).
## - A gun: a head shot kills, a leg shot puts it down crawling, and a body shot
##   never kills with the first bullet. A killing blow that is not to the head
##   leaves 3 in 10 crawling. Crawlers drag themselves after you and bite ankles.
## - One in four screams when it first spots you from a way off.
## - Bodies in the streets draw the dead to eat (stageFeeds).

const Z := preload("res://scripts/zombie.gd")
const IT := preload("res://scripts/items.gd")
const KINDS := ["zombiegirl", "copzombie", "warzombie", "yaku"]
const WALKER_TYPE := {"copzombie": "police", "warzombie": "soldier", "zombiegirl": "civilian", "yaku": "civilian"}
const TYPES := {
	"police": {"model": "copzombie", "label": "police officer"},
	"soldier": {"model": "warzombie", "label": "soldier"},
	"nurse": {"model": "zombiegirl", "tint": Color(0.66, 0.88, 0.8, 0.6), "label": "nurse"},
	"firefighter": {"model": "yaku", "tint": Color(0.91, 0.69, 0.13, 0.6), "label": "firefighter"},
	"civilian": {"label": "dead one"},
}
const CRAWL_CHANCE := 0.3
const FRESH_DAYS := 3.0
const WAKE := 70.0   # further than this they don't think
const SHOW := 48.0   # closer than this they have a body
const DROP := 90.0   # further than this the body is let go
const COUNT := 300   # walkers in the City
const FRESH_OUT := 8 # fresh ones out in the streets at night

var player
var nav  # nav.gd
var night := true
var list: Array = []
var bodies: Array = []  # [x, z, eaters, tried_ms, node]
var drift := 0.0
var drift_t := 0.0
var stage_t := 2.0
var nav_t := 0.0
var noise_seen := -100.0
var step_seen := 0
var next_id := 1
var held = null  # the grab: {"z", "got", "need", "bite_t", "fresh", "bites", "down", "hit"}
var made_this_frame := 0
var cold_mul := 1.0
var city_node: Node
var world_node: Node   # world_tiles.gd (the browser game's world round the City), or null
var win_c := Vector2.INF
var win_t := 0.0
var win_tiles := -1
var spots: Array = []  # [Rect2 (Godot x, z), how many to keep, style or null]
var spot_t := 3.0
const WIN_HALF := 200.0  # the walk grid covers 400 x 400 m round you
const SPOT_NEAR := 600.0
const GONE := 450.0      # walkers further than this are let go (the spots fill up again)
const MAX := 700
const CITY_RECT := Rect2(-146.0, -116.0, 292.0, 232.0)


func setup(city: Node, p) -> void:
	if "--covertest" in OS.get_cmdline_user_args():
		get_tree().create_timer(25.0).timeout.connect(_cover_test)
	player = p
	step_seen = player.step_serial
	city_node = city
	world_node = get_parent().get_node_or_null("World")
	nav = preload("res://scripts/nav.gd").new()
	var px: float = player.global_position.x
	var pz: float = player.global_position.z
	_window(px, pz)
	_load_spots()
	_bodies(px, pz)
	_load_world_bodies()
	spawn(COUNT, px, pz, 12.0, CITY_RECT)
	if night:
		for i in range(FRESH_OUT):
			var s := _free_spot(px, pz, 22.0, 52.0)
			if s != Vector2.INF:
				spawn_fresh(s.x, s.y, _pick_type(), randf() * 1.5)
	else:
		# By day the fresh ones sleep inside: the police station is packed, homes have one now and then.
		var rects: Array = city.get_meta("interior_rects", [])
		var biggest := 0.0
		for r in rects:
			biggest = maxf(biggest, (r as Rect2).get_area())
		for r: Rect2 in rects:
			var k := "police" if r.get_area() >= biggest else "flat"
			var n := (5 + randi() % 4) if k == "police" else (1 if randf() < 0.5 else 0)
			for i in range(n):
				var s := Vector2(randf_range(r.position.x + 1.0, r.end.x - 1.0), randf_range(r.position.y + 1.0, r.end.y - 1.0))
				if nav.blocked(s.x, s.y):
					continue
				var z = spawn_fresh(s.x, s.y, "police" if k == "police" and randf() < 0.65 else _pick_type(), randf() * 1.5)
				z.home = r
				z.sleep = true
	print("Zombies: %d" % list.size())


## Free to stand on: open in the walk grid, or out past it (it is checked
## when the grid comes round).
func _open(x: float, z: float) -> bool:
	return not nav.blocked(x, z) if nav.inside(x, z) else true


## Its floor's walk grid.
func _nv(z):
	return z.nv if z.nv != null else nav


## Which floor you are on (0 the street).
func player_level() -> int:
	var y: float = player.global_position.y + 0.04
	return 0 if y < 1.6 else maxi(1, roundi((y - 3.05) / 3.0) + 1)


## The dead on an upper floor (floors.js b.upSpawns), put there the first time
## you come up: `area` the building in Godot x, z; `y` the floor's height.
var floor_navs := {}


## A building someone cleared (homes.gd): the dead don't settle in it.
func _cleared(x: float, z: float) -> bool:
	var hm := get_tree().get_first_node_in_group("homes")
	return hm != null and hm.is_cleared(Vector3(x, 0.0, z))


func spawn_floor(key: String, k: int, area: Rect2, y: float, n: int) -> void:
	if floor_navs.has(key) or world_node == null:
		return
	if _cleared(area.get_center().x, area.get_center().y):
		n = 0
	var fnav = preload("res://scripts/nav.gd").new()
	fnav.y_base = y
	fnav.build_window([world_node], area.get_center(), maxf(area.size.x, area.size.y) * 0.5 + 3.0)
	floor_navs[key] = fnav
	if n <= 0:
		return
	var keep = nav
	nav = fnav
	var made: Array = spawn(n, player.global_position.x, player.global_position.z, 6.0, area.grow(-0.6))  # not on top of you at the stair door
	nav = keep
	for z in made:
		z.position.y = y
		z.lv = k
		z.nv = fnav
		z.home = area
	print("Upstairs: %d of the dead on floor %d (%s)" % [made.size(), k, key])


## The walk grid round (px, pz), from the City and the old world's squares.
func _window(px: float, pz: float) -> void:
	var t0 := Time.get_ticks_msec()
	win_c = Vector2(px, pz)
	var roots: Array = [city_node]
	if world_node:
		roots.append(world_node)
		win_tiles = world_node.loaded.size()
	nav.build_window(roots, win_c, WIN_HALF)
	nav_t = 0.0
	print("Walk grid %dx%d round (%d, %d) in %d ms" % [nav.nx, nav.nz, px, pz, Time.get_ticks_msec() - t0])


## The browser game's spots where the dead wander (stream.js OUT_SPOTS: towns,
## country roads, farmsteads, places; Hometown and its crowds), each kept topped
## up to its own number while you are within 600 m of it. The City keeps 300.
func _load_spots() -> void:
	spots = [[CITY_RECT, COUNT, null]]
	if world_node == null or not FileAccess.file_exists("res://export_out/zspots.json"):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://export_out/zspots.json"))
	if not d is Dictionary:
		return
	var WT = world_node.get_script()
	for sp in d.spots:
		var a: Vector3 = WT.to_godot(float(sp[0]), float(sp[1]))
		var b: Vector3 = WT.to_godot(float(sp[2]), float(sp[3]))
		var r := Rect2(a.x, a.z, b.x - a.x, b.z - a.z)
		if r.intersects(CITY_RECT.grow(40.0)):
			continue  # the old City: the Godot City has its own
		spots.append([r, int(sp[4]), sp[5]])


func _fill_spots(px: float, pz: float) -> void:
	var cap := mini(MAX, list.size() + 200)
	var me := Vector2(px, pz)
	for sp in spots:
		var r: Rect2 = sp[0]
		var c := r.get_center()
		if absf(c.x - px) > SPOT_NEAR or absf(c.y - pz) > SPOT_NEAR:
			continue
		var have := 0
		for z in list:
			if z.alive and r.has_point(Vector2(z.position.x, z.position.z)):
				have += 1
		var n: int = sp[1]
		if have < n and list.size() < cap:
			spawn(mini(mini(n - have, 150), cap - list.size()), px, pz, 30.0, r, sp[2])
	# Walkers far behind you are let go.
	for i in range(list.size() - 1, -1, -1):
		var z = list[i]
		if z.alive and not z.chasing and (held == null or held.z != z) and me.distance_to(Vector2(z.position.x, z.position.z)) > GONE:
			z.drop_body()
			list.remove_at(i)
			z.queue_free()


## You got up again where you fell: the dead right there are gone.
func clear_near(at: Vector3, r: float) -> void:
	if held != null:
		_free("revive")
	for i in range(list.size() - 1, -1, -1):
		var z = list[i]
		if z.position.distance_to(at) < r:
			z.drop_body()
			list.remove_at(i)
			z.queue_free()


## Their growls (main.js zombieVoice): within 30 m, each its own pitch; the fresh and
## the busy (chasing, attacking) more often. Muffled on another floor.
func _voice(z, dt: float, d: float) -> void:
	if d > 30.0:
		return
	if z.get_meta("voice_t", -1.0) < 0.0:
		z.set_meta("voice_t", 1.0 + randf() * 8.0)
		z.set_meta("pitch", randf_range(0.85, 1.25) if z.fresh else randf_range(0.7, 1.12))
	var t: float = z.get_meta("voice_t") - dt
	if t > 0.0:
		z.set_meta("voice_t", t)
		return
	var busy: bool = z.chasing or z.attacking
	t = (randf_range(1.0, 3.0) if busy else randf_range(3.0, 8.0)) if z.fresh else (randf_range(2.5, 6.5) if busy else randf_range(7.0, 19.0))
	var sn := get_tree().get_first_node_in_group("sound")
	if sn and not sn.growl(z, z.fresh, z.get_meta("pitch"), z.lv != player_level()):
		t = 0.4 + randf()
	z.set_meta("voice_t", t)


## Sunset: the sleepers pour out into the streets and fresh ones come out
## round you (more as the days go by).
func on_nightfall(day_no: int) -> void:
	night = true
	var sn := get_tree().get_first_node_in_group("sound")
	if sn:  # a far-off scream: the fresh ones waking
		sn.play("scream", INF, 0.5)
	var week := (day_no - 1) / 7
	var n := mini(14 + 4 * week, 6 + 2 * day_no + 3 * week)
	var pp: Vector3 = player.global_position
	for z in list:
		z.hiding = false
		z.roused = false
		if z.sleep:
			z.sleep = false
			z.home = Rect2()
	var made := 0
	for k in range(n * 4):
		if made >= n:
			break
		var s := _free_spot(pp.x, pp.z, 22.0, 52.0)
		if s != Vector2.INF:
			spawn_fresh(s.x, s.y, _pick_type(), randf() * 1.5)
			made += 1


## Sunrise: the fresh ones go back indoors (they leave once out of sight).
func on_daybreak() -> void:
	night = false
	for z in list:
		if z.alive and z.fresh and not z.sleep:
			z.hiding = true
			z.roused = false


func _pick_type() -> String:
	var r := randf()
	return "soldier" if r < 0.04 else "police" if r < 0.22 else "nurse" if r < 0.34 else "firefighter" if r < 0.42 else "civilian"


func _height(model: String) -> float:
	return randf_range(1.56, 1.74) if model == "zombiegirl" else randf_range(1.66, 1.92)


func _free_spot(px: float, pz: float, dmin: float, dmax: float) -> Vector2:
	for k in range(40):
		var a := randf() * TAU
		var d := randf_range(dmin, dmax)
		var x := px + sin(a) * d
		var z := pz + cos(a) * d
		if not nav.blocked(x, z):
			return Vector2(x, z)
	return Vector2.INF


func _add(z) -> void:
	z.mgr = self
	z.id = next_id
	next_id += 1
	z.rot = randf() * TAU
	z.wander_dir = randf() * TAU
	z.wander_t = randf() * 3.0
	add_child(z)
	z.rotation.y = z.rot
	list.append(z)


## Walkers anywhere in the City, not within `min_dist` of (px, pz).
func spawn(n: int, px: float, pz: float, min_dist: float, area := Rect2(), style = null) -> Array:
	var made: Array = []
	if area.size == Vector2.ZERO:
		area = Rect2(nav.x0, nav.z0, nav.nx * nav.CELL, nav.nz * nav.CELL)
	for k in range(n):
		var x := 0.0
		var zz := 0.0
		var ok := false
		for t in range(60):
			x = randf_range(area.position.x, area.end.x)
			zz = randf_range(area.position.y, area.end.y)
			if _open(x, zz) and Vector2(x - px, zz - pz).length() >= min_dist and not _cleared(x, zz):
				ok = true
				break
		if not ok:
			continue
		var z = Z.new()
		z.model = KINDS[randi() % KINDS.size()]
		if style is Dictionary and str(style.get("type", "")) == "soldier" and randf() < float(style.get("share", 1.0)):
			z.model = "warzombie"
		z.type = WALKER_TYPE[z.model]
		z.h = _height(z.model)
		z.hp = 3.0 if randf() < 0.3 else 2.0
		z.speed_mul = randf_range(0.8, 1.25)
		z.loot = IT.zombie_loot(z.type, false)  # old ones: most of what they carried is gone
		z.position = Vector3(x, 0, zz)
		_add(z)
		made.append(z)
	return made


## One fresh one: turned in the last few days, still fast. The type decides the uniform.
func spawn_fresh(x: float, zz: float, type: String, age: float):
	var t: Dictionary = TYPES[type]
	var z = Z.new()
	z.model = t.get("model", "zombiegirl" if randf() < 0.5 else "yaku")
	z.tint = t.get("tint", Color(1, 1, 1, 0))
	z.type = type
	z.h = _height(z.model)
	z.hp = 3.0
	z.speed_mul = randf_range(0.95, 1.05)
	z.fresh = true
	z.age = age
	z.loot = IT.zombie_loot(type, true)
	z.position = Vector3(x, 0, zz)
	_add(z)
	return z


# ---------- bodies in the street ----------

## A dozen of the dead lie where they fell, out in the open: the others come to eat.
func _bodies(px: float, pz: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.02, 0.02)
	mat.roughness = 0.3
	for i in range(14):
		var s := Vector2.INF
		for k in range(40):
			var x := randf_range(nav.x0 + 10, nav.x0 + nav.nx * nav.CELL - 10)
			var z := randf_range(nav.z0 + 10, nav.z0 + nav.nz * nav.CELL - 10)
			if not nav.blocked(x, z) and not nav.blocked(x + 1.0, z) and not nav.blocked(x - 1.0, z) and not nav.blocked(x, z + 1.0) and not nav.blocked(x, z - 1.0) and Vector2(x - px, z - pz).length() > 15.0:
				s = Vector2(x, z)
				break
		if s == Vector2.INF:
			continue
		var n := Node3D.new()
		n.position = Vector3(s.x, 0, s.y)
		n.rotation.y = randf() * TAU
		add_child(n)
		var pool := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(1.8, 1.4)
		pool.mesh = pm
		pool.material_override = mat
		pool.position = Vector3(0, 0.02, 0.3)
		n.add_child(pool)
		bodies.append([s.x, s.y, 0, -1e9, n, null])


# ---------- the dead lying all over the map (export_out/bodies.json) ----------
# In homes, shops and on the streets of every town, as in the browser game (corpses.js);
# the City has its own (above). Kept in a 100 m grid; the ones within 150 m join
# `bodies` (shown, and the dead come to eat them), far ones leave it again.

const WGRID := 100.0
var wgrid := {}  # Vector2i -> [[x, z, rot, eaten, y]]
var wnear := {}  # Vector2i -> the body arrays added from that cell
var t_wb := 0.0


func _load_world_bodies() -> void:
	var path: String = WT.DIR + "bodies.json"
	if not FileAccess.file_exists(path):
		return
	var arr = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not arr is Array:
		return
	for r in arr:
		var x := float(r[0])
		var z := float(r[1])
		if absf(x + 2063.0) < 420.0 and absf(z - 1163.0) < 420.0:
			continue  # the old City: the new one has its own
		var g := WT.to_godot(x, z)
		var k := Vector2i(floori(g.x / WGRID), floori(g.z / WGRID))
		if not wgrid.has(k):
			wgrid[k] = []
		wgrid[k].append([g.x, g.z, float(r[2]), int(r[3]), float(r[4]) - 0.04])


func _world_bodies(dt: float, px: float, pz: float) -> void:
	t_wb -= dt
	if t_wb > 0.0:
		return
	t_wb = 2.0
	if wgrid.is_empty() and wnear.is_empty():
		return
	var c := Vector2i(floori(px / WGRID), floori(pz / WGRID))
	for k in wnear.keys():
		if absi(k.x - c.x) > 2 or absi(k.y - c.y) > 2:
			var busy := false
			for b in wnear[k]:
				if b[2] > 0:
					busy = true
			if busy:
				continue
			for b in wnear[k]:
				if b[5] != null:
					b[5].queue_free()
				b[4].queue_free()
				bodies.erase(b)
			wnear.erase(k)
	for i in range(-1, 2):
		for j in range(-1, 2):
			var k := Vector2i(c.x + i, c.y + j)
			if wnear.has(k) or not wgrid.has(k):
				continue
			wnear[k] = []
			for r in wgrid[k]:
				var n := Node3D.new()
				n.position = Vector3(r[0], r[4], r[1])
				n.rotation.y = r[2]
				add_child(n)
				var b := [r[0], r[1], 0, -1e9 if r[4] < 0.5 else 1e18, n, null, r[3] == 1]  # upstairs: nobody comes to eat
				bodies.append(b)
				wnear[k].append(b)


func _body_shown(b: Array, px: float, pz: float) -> void:
	var near := absf(b[0] - px) < SHOW and absf(b[1] - pz) < SHOW
	if near and b[5] == null and made_this_frame < 2:
		made_this_frame += 1
		var c = preload("res://scripts/character.gd").new()
		c.model_path = "res://assets/zombies/%s.glb" % ("yaku" if randf() < 0.5 else "zombiegirl")
		c.clip_dir = "res://assets/zombies/"
		c.clips = Z.CLIPS
		c.loops = Z.LOOPS
		c.ref_clip = "anim_idle"
		c.height = 1.75
		c.with_hand = false
		c.tint = Color(0.48, 0.12, 0.1, 0.6) if b.size() > 6 and b[6] else Color(0.55, 0.5, 0.5, 0.35)  # half eaten: raw red
		b[4].add_child(c)
		var a: Animation = c.anim.get_animation("Death")
		c.once = "Death"
		c.anim.play("Death")
		c.anim.seek(a.length, true)
		c.anim.pause()
		b[5] = c
	elif not near and b[5] != null and (absf(b[0] - px) > DROP or absf(b[1] - pz) > DROP):
		b[5].queue_free()
		b[5] = null


func send_to(z, b: Array) -> void:
	b[2] += 1
	var a := randf() * TAU
	z.feed = [b[0] + sin(a) * 0.75, b[1] + cos(a) * 0.75, b]
	z.feed_t = 0.0


func leave_body(z) -> void:
	if not z.feed.is_empty():
		z.feed[2][2] = maxi(0, z.feed[2][2] - 1)
	z.feed = []
	z.eating = false


func _find_body(z) -> void:
	var best = null
	var bd := 14.0
	for b in bodies:
		var d := Vector2(b[0] - z.position.x, b[1] - z.position.z).length()
		if d < bd and b[2] < 3 and b[3] < 1e17:
			bd = d
			best = b
	if best != null:
		send_to(z, best)


## Every 4 s: while fewer than 3 bodies near you (70 m) are being eaten, a body
## 15-60 m away gets 1-3 of the dead on it: idle ones within 35 m walk over, or,
## with none about, they are already there (when it is 25 m+ away).
func _stage_feeds(px: float, pz: float) -> void:
	var scenes := 0
	var cand: Array = []
	var now := Time.get_ticks_msec()
	for b in bodies:
		var d := Vector2(b[0] - px, b[1] - pz).length()
		if d > 70.0:
			continue
		if b[2] > 0:
			scenes += 1
		elif d > 15.0 and d < 60.0 and now - b[3] > 120000:
			cand.append([d, b])
	cand.sort_custom(func(p, q): return p[0] < q[0])
	for c in cand:
		if scenes >= 3:
			break
		var b: Array = c[1]
		b[3] = now
		var want := 1 + int(randf() * 2.4)
		var got := 0
		for z in list:
			if got >= want:
				break
			if not z.alive or z.chasing or not z.feed.is_empty() or z.crawler or z.sleep:
				continue
			if Vector2(z.position.x - b[0], z.position.z - b[1]).length() > 35.0:
				continue
			send_to(z, b)
			got += 1
		if got == 0 and c[0] > 25.0:
			for z in spawn(want, px, pz, 20.0, Rect2(b[0] - 2.5, b[1] - 2.5, 5.0, 5.0)):
				send_to(z, b)
				z.position = Vector3(z.feed[0], 0, z.feed[1])
				z.eating = true
				got += 1
		if got > 0:
			scenes += 1


# ---------- hits ----------

## Take `dmg` off one and knock it back along n. `part` is where a bullet hit
## ("head", "body", "leg"); "" for a blow.
func wound(z, dmg: float, n: Vector2, push: float, part: String) -> void:
	if part == "head":
		dmg = 99.0  # a bullet in the head: dead at once
		blood(z.position + Vector3(0, z.h * 0.92, 0), Vector3(n.x, 0.3, n.y), 2.0)
		_splat(z.position + Vector3(n.x, 0, n.y) * 1.2, 0.9)
	elif part == "arm":
		dmg *= 0.6  # it spins round with the blow and takes a while to come on again
		z.rot += z.arm_side * 1.3
		push *= 0.6
	elif part == "body":
		push *= 1.6  # knocked back a step
	var raw := dmg
	# A bullet anywhere else never kills with the first shot, however big the gun.
	if part != "" and part != "head" and not z.shot and dmg >= z.hp:
		dmg = maxf(0.0, z.hp - 1.0)
	if part != "":
		z.shot = true
	z.hp -= dmg
	z.kx = n.x * push
	z.kz = n.y * push
	z.attack_t = maxf(z.attack_t, 0.6)
	if z.sleep:
		wake(z)
	if part == "leg" and not z.crawler:
		_to_crawler(z)  # a shot in a leg puts it down, crawling
		return
	if z.hp <= 0.0 and not z.crawler and raw < 50.0 and randf() < CRAWL_CHANCE:
		_to_crawler(z)  # not a head hit: the legs are gone, it keeps coming on its arms
		return
	if z.hp <= 0.0:
		leave_body(z)
		z.alive = false
		z.dead_t = 0.0
		z.remove_from_group("hittable")
		z.hitbox.collision_layer = 0
		if held != null and held.z == z:
			_free("gone")
		if not z.loot.is_empty():
			var lt := get_tree().get_first_node_in_group("loot")
			if lt:
				var items := {}
				for id in z.loot:
					items[id] = items.get(id, 0) + IT.pack_size(id)
				lt.add_pile(z.position, "Dead " + IT.zombie_label(z.type), items)
			z.loot = []
		if z.body != null:
			if z.crawler:
				z.body.anim.pause()  # lies still where it crawled
			else:
				z.rot = atan2(-n.x, -n.y)
				z.body.once = ""
				z.body.play_once("Death")
		return
	z.hit_t = 1.3 if part == "arm" else (1.0 if part == "body" else 0.9)  # staggered: no biting, no moving
	_splat(z.position + Vector3(n.x, 0, n.y) * 0.6, 0.5)
	if z.body != null and not z.crawler:
		z.body.once = ""
		z.body.play_once("Hit")


func _to_crawler(z) -> void:
	leave_body(z)
	z.crawler = true
	z.hp = 1.0
	z.fresh = false
	z.sleep = false
	z.roused = false
	z.hit_t = 0.8
	z.attack_t = 1.2
	z.kx *= 0.4
	z.kz *= 0.4
	z.set_crawler_box()
	if z.body != null:
		z.body.once = ""
		z.body.play("Crawl", 0.3)


func wake(z) -> void:
	for o in list:
		if o.sleep and o.alive and o.home == z.home and o.position.distance_to(z.position) < 14.0:
			o.sleep = false
			o.roused = true
			o.lost_t = 0.0
	z.sleep = false
	z.roused = true
	z.lost_t = 0.0


## A loud noise: everything awake within `radius` walks over to look.
func alert(at: Vector3, radius: float) -> void:
	for z in list:
		if z.alive and Vector2(z.position.x - at.x, z.position.z - at.z).length() < radius:
			z.alert_t = 10.0
			z.last_at = Vector2.INF
			z.noise_at = Vector2(at.x + randf_range(-1.5, 1.5), at.z + randf_range(-1.5, 1.5))
			z.noise_t = 25.0


var _blood_mat: StandardMaterial3D

## A dark pool on the ground under a hit (the browser game's blood stains): the oldest
## of 80 goes when a new one is made.
var splats: Array = []
var _splat_mat: StandardMaterial3D


func _splat(at: Vector3, size: float) -> void:
	if _splat_mat == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in range(64):
			for x in range(64):
				var d := Vector2(x - 31.5, y - 31.5)
				var r := d.length() / 31.0 * (1.0 + 0.25 * sin(atan2(d.y, d.x) * 5.0) * 0.6)
				var a := clampf((1.0 - r) * 3.0, 0.0, 1.0) * 0.9
				img.set_pixel(x, y, Color(0.22, 0.0, 0.0, a))
		_splat_mat = StandardMaterial3D.new()
		_splat_mat.albedo_texture = ImageTexture.create_from_image(img)
		_splat_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_splat_mat.roughness = 0.25
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 1.5, 0), at - Vector3(0, 3, 0), 1)
	var r: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return
	var m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size) * randf_range(0.8, 1.3)
	m.mesh = pm
	m.material_override = _splat_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	m.global_position = r.position + Vector3(0, 0.015 + splats.size() * 0.00005, 0)
	m.rotation.y = randf() * TAU
	splats.append(m)
	if splats.size() > 80:
		splats.pop_front().queue_free()


func blood(at: Vector3, dir: Vector3, big := 1.0) -> void:
	if _blood_mat == null:
		_blood_mat = StandardMaterial3D.new()
		_blood_mat.albedo_color = Color(0.35, 0.0, 0.0)
		_blood_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = int(30 * big)
	p.lifetime = 0.7
	p.explosiveness = 1.0
	p.direction = dir
	p.spread = 40.0 + 15.0 * big
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.5 * big
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.05
	p.scale_amount_max = 0.12 * big
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 4
	m.rings = 2
	m.material = _blood_mat
	p.mesh = m
	add_child(p)
	p.global_position = at
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)


# ---------- the grab ----------

## A standing one that lands a blow may get hold of you. Held, you can't walk;
## it bites every 1.3 s. Every new push on a move key counts 1, a blow on it 4;
## enough and you tear free. After 3 bites it pulls you down and others join.
func _grab(z) -> void:
	held = {"z": z, "got": 0, "need": 14 if z.fresh else 10, "bite_t": 1.0, "fresh": z.fresh, "bites": 0, "down": false, "hit": false, "eaters": [z]}
	player.grabbed = true
	z.grabbing = true


func struggle(n: int) -> void:
	if held != null:
		held.got += n


func _free(_how: String) -> void:
	for e in held.eaters:
		e.grabbing = false
		e.eating = false
	held = null
	player.grabbed = false


func _hold_tick(dt: float) -> void:
	if held == null:
		return
	var z = held.z
	if not z.alive or not player.alive:
		_free("gone")
		return
	if z.hit_t > 0.0:
		if not held.hit:
			held.hit = true
			held.got += 4  # a blow on it loosens the grip
	else:
		held.hit = false
	var pp: Vector3 = player.global_position
	var d := Vector2(z.position.x - pp.x, z.position.z - pp.z)
	var dl := maxf(d.length(), 0.001)
	d /= dl
	if held.got >= held.need:
		for e in held.eaters:
			e.kx = d.x * 4.5
			e.kz = d.y * 4.5
			e.hit_t = 1.0
			e.attack_t = 1.5
			e.no_grab = Time.get_ticks_msec() + 6000
		_free("broke")
		return
	if not held.down:
		var gp := Vector3(pp.x + d.x * 0.7, z.position.y, pp.z + d.y * 0.7)
		if not _nv(z).blocked(gp.x, gp.z):  # never pulled into a wall
			z.position = gp
		z.kx = 0.0
		z.kz = 0.0
		z.rot = atan2(-d.x, -d.y)
		z.speed = 0.0
		z.attacking = false
		z.attack_t = maxf(z.attack_t, 0.5)
		held.bite_t -= dt
		if held.bite_t <= 0.0:
			held.bite_t = 1.3
			player.take_damage(9.0 if held.fresh else 6.0)
			held.bites += 1
			if held.bites >= 3:
				held.down = true  # pulled to the ground: harder to get out of
				held.need = held.got + (18 if held.fresh else 14)
				z.grabbing = false
				z.eating = true
		return
	# Down: they kneel round you and bite in turn.
	for e in held.eaters:
		if not e.alive:
			continue
		e.speed = 0.0
		e.eating = true
		e.chasing = false
		e.kx = 0.0
		e.kz = 0.0
		e.rot = atan2(pp.x - e.position.x, pp.z - e.position.z)
		e.feed_t -= dt
		if e.feed_t <= 0.0:
			e.feed_t = randf_range(1.2, 1.6)
			player.take_damage(7.0 if held.fresh else 5.0)


# ---------- the brain ----------

var off := false  # turned off for everyone from the admin page


func set_off(on: bool) -> void:
	off = on
	for z in list:
		z.visible = not on
		z.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


func _process(dt: float) -> void:
	if player == null or off:
		return
	made_this_frame = 0
	dt = minf(dt, 0.1)
	var pp: Vector3 = player.global_position
	var px := pp.x
	var pz := pp.z
	win_t -= dt
	if win_t <= 0.0:
		win_t = 3.0
		var moved := Vector2(px, pz).distance_to(win_c) > 60.0
		if moved or (world_node and world_node.loaded.size() != win_tiles):
			_window(px, pz)
	spot_t -= dt
	if spot_t <= 0.0:
		spot_t = randf_range(12.0, 24.0)
		_fill_spots(px, pz)
	nav_t -= dt
	if nav_t <= 0.0:
		nav.update(px, pz)
		for fk in floor_navs:  # the floor you are on, upstairs
			var fn = floor_navs[fk]
			if absf(fn.y_base - pp.y) < 1.0 and fn.win.has_point(Vector2(px, pz)):
				fn.update(px, pz)
		nav_t = 0.2
	var w = player.weapons
	if w != null and w.noise_t > noise_seen:
		noise_seen = w.noise_t
		alert(w.noise_pos, w.noise_r)
	_hold_tick(dt)
	drift_t -= dt
	if drift_t <= 0.0:
		drift_t = randf_range(240.0, 480.0)
		drift = randf() * TAU
	stage_t -= dt
	if stage_t <= 0.0:
		stage_t = 4.0
		_stage_feeds(px, pz)
	_world_bodies(dt, px, pz)
	for b in bodies:
		_body_shown(b, px, pz)

	var base_range := 16.0 if night else 11.0
	var sense := base_range * (0.45 if player.sneaking else 1.0)  # crawler proximity
	# Consume the step once for the whole group. Silence never refreshes walker memory.
	var network := get_tree().get_first_node_in_group("net")
	var connected: bool = network != null and network.online()
	var step_range := sense if connected else 0.0
	if not connected and player.step_serial != step_seen:
		step_seen = player.step_serial
		step_range = base_range * player.step_radius_mul
		if player.surv.clock != null and player.surv.clock.kind == "storm" and not player.surv.under_roof:
			step_range *= 0.75
	var chase := 3.0 if night else 1.4
	var target: bool = player.alive
	var lit: bool = player.torch.visible
	var now := Time.get_ticks_msec()

	var plv := player_level()
	for z in list:
		var dxp: float = z.position.x - px
		var dzp: float = z.position.z - pz
		var tgt: bool = target and z.lv == plv  # on another floor it can't get at you
		z.far = absf(dxp) > WAKE or absf(dzp) > WAKE
		var shown := absf(dxp) < SHOW and absf(dzp) < SHOW
		if shown and z.body == null and made_this_frame < 2:
			made_this_frame += 1
			z.make_body()
		elif not shown and z.body != null and (absf(dxp) > DROP or absf(dzp) > DROP):
			z.drop_body()
		z.shown = shown
		if z.body != null:
			if z.body.visible != shown:
				z.body.visible = shown
			# Retained bodies are hidden for up to 42 metres before release.
			# Finish one-shot clips even offscreen to preserve their callbacks.
			var animate_now: bool = shown or not z.body.once.is_empty()
			if z.body.anim.active != animate_now:
				z.body.anim.active = animate_now
			if z.alive and shown:
				_voice(z, dt, Vector2(dxp, dzp).length())
		if not z.alive:
			z.dead_t += dt
			continue
		if z.fresh:
			z.age += dt / 1200.0  # a day is 20 minutes of play
			if z.age >= FRESH_DAYS:
				z.fresh = false
				z.sleep = false
		if z.sleep:
			if z.far:
				continue
			var d := Vector2(dxp, dzp).length()
			var same: bool = tgt and z.home.has_point(Vector2(px, pz))
			if tgt and (d < 2.2 or (same and d < (4.0 if player.sneaking else 9.0) and randf() < dt * (0.4 if player.sneaking else 1.2) and _sees(z, d)) or z.alert_t > 0.0 or z.hit_t > 0.0):
				wake(z)
			else:
				z.speed = 0.0
				z.chasing = false
				z.attacking = false
				z.animate(dt)
				continue
		if z.scream_t > 0.0:
			z.scream_t -= dt
		if z.far:
			continue
		if z.climb != null:  # over the sill of a smashed window
			z.climb.t += dt
			var ck: float = minf(1.0, z.climb.t / 0.9)
			z.position = (z.climb.from as Vector3).lerp(z.climb.to, ck) + Vector3(0, sin(ck * PI) * 0.5, 0)
			if ck >= 1.0:
				z.position = z.climb.to
				z.climb = null
			z.animate(dt)
			continue
		if z.crawler:
			_crawl(z, dt, px, pz, sense, tgt)
			continue
		if held != null and held.down and z in held.eaters:
			z.animate(dt)
			continue
		if held != null and held.z == z:
			z.animate(dt)
			continue
		var mx := 0.0
		var mz := 0.0
		var speed := 0.0
		z.chasing = false
		z.attacking = false
		z.hit_t = maxf(0.0, z.hit_t - dt)
		# Woken by day, fresh ones are just as bad until they lose you and go back to sleep.
		if z.roused and not night:
			z.lost_t = 0.0 if (z.mem_t > 0.0 or z.hit_t > 0.0 or z.seen) else z.lost_t + dt
			if z.lost_t > 12.0:
				z.roused = false
				if z.home.has_point(Vector2(z.position.x, z.position.z)):
					z.sleep = true
		var f: float = maxf(0.0, 1.0 - z.age / FRESH_DAYS) if z.fresh and (night or z.roused) else 0.0
		var zs: float = step_range * (1.0 + 0.6 * f) * (0.5 if z.eating else 1.0)
		if tgt:
			var rng := Vector2(dxp, dzp).length()
			var pd: float = _nv(z).path_dist(z.position.x, z.position.z) if rng < zs else -1.0
			z.alert_t = maxf(0.0, z.alert_t - dt)
			z.mem_t = maxf(0.0, z.mem_t - dt)
			# A loud noise right where you are tells every one in earshot where you are, walls or not.
			var loud: bool = z.alert_t > 8.5 and z.noise_at != Vector2.INF and z.noise_at.distance_to(Vector2(px, pz)) < 4.0
			var heard: bool = loud or (pd >= 0.0 and rng < zs and pd < zs * 1.5)
			z.los_t -= dt
			# Keep close pursuit and lunge timing continuous only while sight is clear.
			var check: bool = z.los_t <= 0.0 or (not connected and rng < 1.5 and z.seen and z.mem_t > 0.0)
			if check:
				z.los_t = randf_range(0.25, 0.4)
				z.seen = _sees(z, rng, lit)
			var contact: bool = heard or (check and z.seen) or z.hit_t > 0.0
			if contact:
				z.mem_t = 6.0 if z.fresh else 4.0
				z.last_at = Vector2(px, pz)
				z.search_t = 14.0
				z.noise_at = Vector2.INF
			var mem := Vector2.INF
			if z.mem_t > 0.0 and z.last_at != Vector2.INF:
				mem = z.last_at
			elif z.alert_t > 0.0:
				mem = z.noise_at
			if contact or (mem != Vector2.INF and mem.distance_to(Vector2(z.position.x, z.position.z)) > 1.2):
				var tg := Vector2(px, pz) if contact else mem
				var dv := tg - Vector2(z.position.x, z.position.z)
				var d := maxf(dv.length(), 0.001)
				# One in four screams when it first spots you from a way off (once in 30 s at most).
				var new_chase: bool = now - z.chase_at >= 3000
				z.chase_at = now
				if new_chase and contact and d > 6.0 and z.scream_cd < now and randf() < 0.25:
					z.scream_t = 2.3
					z.scream_cd = now + 30000
				z.chasing = true
				if not z.feed.is_empty():
					leave_body(z)  # looks up from its meal: you are fresher
				var dirv := dv / d
				if contact and d >= 1.3:
					var nd: Vector2 = _nv(z).dir(z.position.x, z.position.z)
					if nd != Vector2.ZERO:
						dirv = nd
				mx = dirv.x
				mz = dirv.y
				speed = 0.0 if (d < 0.8 or z.scream_t > 0.0) else ((3.0 if f > 0.0 else chase) + 3.2 * f) * z.speed_mul * cold_mul
				# A wall you built in the way: they tear at it until it falls (the fast ones won't bother).
				var bld := get_tree().get_first_node_in_group("build") if z.lv == 0 else null
				var bw = bld.between(z.position, tg) if bld and not bld.pieces.is_empty() else null
				if bw != null:
					if not z.fresh:
						bld.damage(bw, dt)
					mx = bw.x - z.position.x
					mz = bw.z - z.position.z
					var bl := maxf(0.001, Vector2(mx, mz).length())
					mx /= bl
					mz /= bl
					z.attacking = true
					z.speed = 0.0
					z.rot = atan2(mx, mz)
					z.animate(dt)
					continue
				if z.fresh and z.lv == 0:
					var drs := get_tree().get_first_node_in_group("doors")
					if drs:
						drs.zombie_open(z.position, tg)
				# A window between it and you: claw off the boards, smash the glass, then climb through.
				var wins := get_tree().get_first_node_in_group("windows") if z.lv == 0 else null
				var wn = wins.between(z.position, tg) if wins else null
				if wn != null and not wn.nailed:
					if wins.is_open(wn):
						var to: Vector3 = wins.climb_to(wn, z.position)
						to.y = z.position.y
						z.climb = {"t": 0.0, "from": z.position, "to": to}
						z.rot = atan2(to.x - z.position.x, to.z - z.position.z)
						z.animate(dt)
						continue
					if not z.fresh or wn.boards.is_empty():
						wins.damage(wn, dt * (2.0 if z.fresh else 1.0))  # they smash glass, but boards hold the fast ones
					mx = wn.pos.x - z.position.x
					mz = wn.pos.z - z.position.z
					var wl := maxf(0.001, Vector2(mx, mz).length())
					mx /= wl
					mz /= wl
					speed = 0.0
					z.attacking = true
					z.speed = 0.0
					z.rot = atan2(mx, mz)
					z.animate(dt)
					continue
				# They need a moment to lunge once they reach you, so you can hit first.
				if d < 1.0 and not z.close:
					z.attack_t = maxf(z.attack_t, 0.7)
				if held != null and held.down and contact and d < 1.6 and held.eaters.size() < 3 and not z in held.eaters:
					held.eaters.append(z)  # you are down: it joins in
					z.eating = true
					z.feed_t = 0.6
					continue
				z.close = d < 1.0
				z.attacking = z.close and contact
				z.attack_t -= dt
				if contact and d < 0.85 and z.attack_t <= 0.0 and z.hit_t <= 0.0 and not _wall_between(z, pp):
					z.attack_t = 0.8 if f > 0.0 else 1.1
					player.take_damage(14.0 if f > 0.0 else 10.0)
					if held == null and player.alive and player.in_car == null and z.no_grab < now and randf() < (0.4 if f > 0.0 else 0.25):
						_grab(z)
		if not z.chasing and (z.last_at != Vector2.INF or z.noise_at != Vector2.INF):
			# Lost you: goes to where it last saw or heard you, then shuffles round there looking.
			var p: Vector2 = z.last_at if z.last_at != Vector2.INF else z.noise_at
			var dv := p - Vector2(z.position.x, z.position.z)
			var d := maxf(dv.length(), 0.001)
			if z.last_at != Vector2.INF:
				z.search_t -= dt
			else:
				z.noise_t -= dt
			if d > 1.2:
				mx = dv.x / d
				mz = dv.y / d
				speed = (chase * 0.8 if z.last_at != Vector2.INF else 1.1 + 1.5 * f) * z.speed_mul * cold_mul
			else:
				z.wander_t -= dt
				if z.wander_t <= 0.0:
					z.wander_dir = randf() * TAU
					z.wander_t = randf_range(1.0, 3.0)
					z.idle = randf() < 0.15
				mx = sin(z.wander_dir)
				mz = cos(z.wander_dir)
				speed = 0.0 if z.idle else 0.7 * z.speed_mul * cold_mul
				if z.last_at == Vector2.INF:
					z.noise_t = minf(z.noise_t, 8.0)  # nothing there: a short look round
			if z.last_at != Vector2.INF and z.search_t <= 0.0:
				z.last_at = Vector2.INF
			if z.noise_at != Vector2.INF and z.noise_t <= 0.0:
				z.noise_at = Vector2.INF
		elif not z.chasing and _prey(z, dt) != null:
			# No person near: it goes for an animal and bites at it.
			var pr: Dictionary = z.prey
			var dv := Vector2(pr.x - z.position.x, pr.z - z.position.z)
			var d := maxf(dv.length(), 0.001)
			mx = dv.x / d
			mz = dv.y / d
			speed = 0.0 if d < 0.8 else (1.1 + 1.5 * f) * z.speed_mul * cold_mul
			z.attacking = d < 1.0
			z.attack_t -= dt
			if d < 0.95 and z.attack_t <= 0.0:
				z.attack_t = 1.1
				get_tree().get_first_node_in_group("animals").bitten(pr)
		elif not z.chasing and not z.feed.is_empty():
			# Going to a body, or eating it: bent over it, tearing at it.
			var dv := Vector2(z.feed[0] - z.position.x, z.feed[1] - z.position.z)
			var d := maxf(dv.length(), 0.001)
			z.eating = d < 1.0
			mx = dv.x / d
			mz = dv.y / d
			z.feed_t += dt
			if not z.eating:
				speed = 0.7 * z.speed_mul * cold_mul
				if z.feed_t > 40.0:
					leave_body(z)  # cannot get to it: gives up
			else:
				z.rot = atan2(z.feed[2][0] - z.position.x, z.feed[2][1] - z.position.z)
				if z.feed_t > 280.0:
					leave_body(z)  # full, for now
		elif not z.chasing:
			z.wander_t -= dt
			if z.wander_t <= 0.0 and not z.fresh and randf() < 0.6:
				_find_body(z)
			if z.wander_t <= 0.0:
				z.wander_dir = randf() * TAU
				z.wander_t = randf_range(2.0, 6.0)
				z.idle = randf() < 0.12
				if z.idle:
					z.wander_t = randf_range(1.0, 2.5)
				# Packs: most of the time it falls in with a wanderer close by.
				if randf() < 0.65:
					for o in list:
						if o == z or not o.alive or o.chasing or o.far or o.idle:
							continue
						if absf(o.position.x - z.position.x) < 9.0 and absf(o.position.z - z.position.z) < 9.0:
							z.wander_dir = o.wander_dir + randf_range(-0.25, 0.25)
							z.idle = false
							z.wander_t = maxf(o.wander_t, 1.5)
							break
				if randf() < 0.25:
					z.wander_dir = drift + randf_range(-0.4, 0.4)  # and the slow drift of them all
			mx = sin(z.wander_dir)
			mz = cos(z.wander_dir)
			speed = 0.0 if z.idle else (0.6 + 1.2 * f) * z.speed_mul * cold_mul
			if z.idle:
				z.rot += sin(now / 700.0 + int(z.position.x)) * dt * 0.8  # standing: it sways round, looking
		if z.hit_t > 0.0:
			speed = 0.0
		z.speed = speed
		_move(z, (mx * speed + z.kx) * dt, (mz * speed + z.kz) * dt)
		if not z.chasing and speed > 0.0 and z.feed.is_empty() and _hit_wall_ahead(z, mx, mz):
			z.wander_dir = randf() * TAU  # walked into a wall: turn away
		var decay := maxf(0.0, 1.0 - dt * 8.0)
		z.kx *= decay
		z.kz *= decay
		if speed > 0.0 or z.attacking:
			var diff := wrapf(atan2(mx, mz) - z.rot, -PI, PI)
			z.rot += diff * minf(1.0, dt * 5.0)
		z.animate(dt)

	_separate(px, pz, plv)
	# Bodies stay on the ground for a while, then are cleared.
	for i in range(list.size() - 1, -1, -1):
		var z = list[i]
		if not z.alive:
			z.rotation.y = z.rot
			if z.dead_t > 10.0:
				list.remove_at(i)
				z.queue_free()
		elif z.hiding and not z.chasing and z.position.distance_to(pp) > 40.0:
			if held != null and held.z == z:
				continue
			z.drop_body()
			list.remove_at(i)
			z.queue_free()  # gone indoors for the day


## The animal a zombie is after, looked for every second or so (animals.gd prey).
func _prey(z, dt: float):
	z.prey_t -= dt
	if z.prey != null and (not z.prey.alive or z.prey.node == null):
		z.prey = null
	if z.prey_t <= 0.0:
		z.prey_t = randf_range(0.8, 1.4)
		var an := get_tree().get_first_node_in_group("animals")
		z.prey = an.prey(z.position.x, z.position.z) if an and z.lv == 0 else null
	return z.prey


func _crawl(z, dt: float, px: float, pz: float, sense: float, target: bool) -> void:
	# On the ground: drags itself after you, grabs your feet and gnaws at your ankles.
	z.hit_t = maxf(0.0, z.hit_t - dt)
	z.chasing = false
	z.attacking = false
	var sp := 0.0
	var dv := Vector2(px - z.position.x, pz - z.position.z)
	var d := maxf(dv.length(), 0.001)
	if target and d < sense * 0.8:
		z.chasing = true
		var dirv := dv / d
		if d >= 1.3:
			var nd: Vector2 = _nv(z).dir(z.position.x, z.position.z)
			if nd != Vector2.ZERO:
				dirv = nd
		var diff := wrapf(atan2(dirv.x, dirv.y) - z.rot, -PI, PI)
		z.rot += diff * minf(1.0, dt * 2.5)
		if d > 0.95:
			sp = 0.45 * cold_mul
		elif z.hit_t <= 0.0:
			z.attacking = true
			z.attack_t -= dt
			if z.attack_t <= 0.0 and not _wall_between(z, player.global_position, true):
				z.attack_t = 1.8
				player.take_damage(6.0)
	if z.hit_t > 0.0:
		sp = 0.0
	z.speed = sp
	_move(z, (sin(z.rot) * sp + z.kx) * dt, (cos(z.rot) * sp + z.kz) * dt)
	var dc := maxf(0.0, 1.0 - dt * 8.0)
	z.kx *= dc
	z.kz *= dc
	z.animate(dt)


## Move, sliding along walls (one axis at a time against the walk grid).
func _move(z, dx: float, dz: float) -> void:
	var x: float = z.position.x
	var zz: float = z.position.z
	var y: float = z.position.y
	var n = _nv(z)
	# the body is not a point: keep its front (face, hands) out of the wall too
	var ml := sqrt(dx * dx + dz * dz)
	var fx := dx / ml * 0.22 if ml > 1e-5 else 0.0
	var fz := dz / ml * 0.22 if ml > 1e-5 else 0.0
	if not n.blocked(x + dx, zz + dz) and not n.blocked(x + dx + fx, zz + dz + fz):
		z.position = Vector3(x + dx, y, zz + dz)
	elif not n.blocked(x + dx, zz) and not n.blocked(x + dx + fx, zz):
		z.position = Vector3(x + dx, y, zz)
	elif not n.blocked(x, zz + dz) and not n.blocked(x, zz + dz + fz):
		z.position = Vector3(x, y, zz + dz)


func _hit_wall_ahead(z, mx: float, mz: float) -> bool:
	return _nv(z).blocked(z.position.x + mx * 0.6, z.position.z + mz * 0.6)


## Can it see you? In range (less in the dark unless your light is on, less when
## you sneak), in front of it (anywhere once it is after you), nothing solid between.
func _sees(z, d: float, lit := false) -> bool:
	var rng := (( 24.0 if lit else 7.0) if night else 20.0) * (0.65 if player.sneaking else 1.0)
	if d > rng:
		return false
	var pp: Vector3 = player.global_position
	if not (z.chasing or z.mem_t > 0.0):
		var diff := wrapf(atan2(pp.x - z.position.x, pp.z - z.position.z) - z.rot, -PI, PI)
		if absf(diff) > 1.05:
			return false
	return not _wall_between(z, pp)


func _wall_between(z, pp: Vector3, ankle := false) -> bool:
	var start_height := 0.25 if ankle else 1.5
	var end_height: float = 0.25 if ankle else player.seen_height()
	var q := PhysicsRayQueryParameters3D.create(z.position + Vector3(0, start_height, 0), pp + Vector3(0, end_height, 0), 1)
	q.hit_from_inside = ankle
	q.exclude = [player.get_rid()]
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Keep them from stacking on each other and on you.
func _separate(px: float, pz: float, plv := 0) -> void:
	var near: Array = []
	for z in list:
		if z.alive and not z.far:
			near.append(z)
	for i in range(near.size()):
		var a = near[i]
		for j in range(i + 1, near.size()):
			var b = near[j]
			if a.lv != b.lv:
				continue
			var dx: float = b.position.x - a.position.x
			var dz: float = b.position.z - a.position.z
			var d2 := dx * dx + dz * dz
			if d2 > 0.49 or d2 < 1e-6:
				continue
			var d := sqrt(d2)
			var push := (0.7 - d) * 0.5
			_move(a, -dx / d * push, -dz / d * push)
			_move(b, dx / d * push, dz / d * push)
		if (held != null and (a == held.z or a in held.eaters)) or a.lv != plv:
			continue
		var ex: float = a.position.x - px
		var ez: float = a.position.z - pz
		var de := sqrt(ex * ex + ez * ez)
		if de < 0.75 and de > 1e-4:  # not inside your body
			_move(a, ex / de * (0.75 - de), ez / de * (0.75 - de))


## Test hook (--covertest): a waist-high crate (1.1 m) between you and a zombie 6 m off.
## Standing it sees you; crouched behind the crate it does not; aiming over it, it does.
func _cover_test() -> void:
	var f: Vector3 = player.facing_dir()
	var p: Vector3 = player.global_position
	var crate := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(2.0, 1.1, 0.6)
	cs.shape = bx
	crate.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bx.size
	mi.mesh = bm
	crate.add_child(mi)
	get_tree().current_scene.add_child(crate)
	crate.global_position = p + f * 0.75 + Vector3(0, 0.55, 0)
	crate.look_at(crate.global_position + f, Vector3.UP)
	var zpos: Vector3 = p + f * 6.0
	var fake := {"position": zpos, "rot": atan2(-f.x, -f.z), "chasing": true, "mem_t": 1.0}
	await get_tree().physics_frame
	await get_tree().physics_frame
	player.force_aim = false
	print("COVER standing: in cover %s, zombie sees you %s" % [player.in_cover, not _wall_between(fake, player.global_position)])
	Input.action_press("sneak")
	await get_tree().create_timer(0.6).timeout
	print("COVER crouched behind the crate: in cover %s, zombie sees you %s" % [player.in_cover, not _wall_between(fake, player.global_position)])
	player.force_aim = true
	await get_tree().create_timer(0.6).timeout
	print("COVER aiming over it: peeking %s, zombie sees you %s" % [player.peeking(), not _wall_between(fake, player.global_position)])
	Input.action_release("sneak")
	get_tree().quit()
