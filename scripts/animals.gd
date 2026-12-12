extends Node3D
## Animals (the browser game's animals.js). Wild rabbits and deer roam the grass
## and run from you: hunt them for meat and hide. Wolves live in the woods between
## the towns and hunt you (bolder at night): run in, leap and bite, fall back,
## circle. Hens and cows stand by the barns: carry a hen in your bag (E), lead a cow
## on a rope (E). Kept animals that are fed and watered give an egg or milk each game
## day, two of a kind together sometimes have young; unfed ones die. The dead go for
## animals when no person is near, and a clucking hen or a mooing cow carries further.
## Kept animals are saved with the survivor.
## Where they live comes from export_out/life.json (run_life.mjs): the barns, and a
## 20 m grid of the land (w wolf woods, s settled, o open land, h home town).

const WT = preload("res://scripts/world_tiles.gd")
const I = preload("res://scripts/items.gd")

# hp is in zombie-hit units (a pistol shot does 2, a bat swing 1).
const KINDS := {
	"rabbit": {"name": "Rabbit", "hp": 1.0, "r": 0.2, "wild": true, "scare": 8.0, "run": 6.2, "walk": 0.7, "meat": 1, "hide": 1},
	"deer": {"name": "Deer", "hp": 3.0, "r": 0.4, "wild": true, "scare": 15.0, "run": 7.5, "walk": 0.9, "meat": 4, "hide": 1},
	"wolf": {"name": "Wolf", "hp": 4.0, "r": 0.35, "wild": true, "hunter": true, "scare": 0.0, "run": 7.2, "walk": 1.1, "meat": 2, "hide": 1},
	"hen": {"name": "Hen", "hp": 1.0, "r": 0.2, "run": 1.5, "walk": 0.5, "meat": 1, "hide": 0, "good": "egg", "breed": 0.3},
	"cow": {"name": "Cow", "hp": 5.0, "r": 0.5, "run": 1.3, "walk": 0.5, "meat": 6, "hide": 1, "good": "milk", "breed": 0.15},
}
const FEED := {"hen": ["seed_potato", "seed_carrot", "seed_tomato", "bread", "carrot", "tomato", "potato", "apple"], "cow": ["carrot", "potato", "apple", "tomato", "bread"]}
const DRINK := ["water", "lakewater"]
const BLADES := ["knife", "axe", "machete", "cleaver", "hatchet"]
const WILD_NEAR := {"rabbit": 5, "deer": 2, "wolf": 0}
const WILD_OUT := {"rabbit": 6, "deer": 4, "wolf": 2}
const PEN_MAX := 8
# h: height in metres; walk/run: the speed (m/s) at which the clip looks right.
const MODELS := {
	"rabbit": {"file": "rabbit", "h": 0.3, "run": 3.5},
	"deer": {"file": "elk", "h": 1.75, "walk": 1.4, "run": 6.5},
	"hen": {"file": "hen", "h": 0.42, "walk": 0.45, "run": 1.4},
	"cow": {"file": "cow", "h": 1.45},
	"chick": {"file": "chick", "h": 0.16},
	"wolf": {"file": "wolf", "h": 0.82, "walk": 1.3, "run": 7.5},
}
const SHOW := 75.0


## One animal: the node the weapons find (group "hittable").
class Beast extends Node3D:
	var mgr
	var a: Dictionary

	func melee_hit(dmg: float, crit: float, _sneak: bool, dir: Vector3) -> void:
		mgr.hurt(a, 99.0 if randf() < crit else dmg, global_position - dir)

	func shot_hit(dmg: float, _at: Vector3, dir: Vector3) -> void:
		mgr.hurt(a, dmg, global_position - dir * 5.0)


var player
var clock
var list: Array = []
var barns: Array = []  # [Rect2 in Godot x, z, stocked]
var grid := {}
var scenes := {}
var fit := {}  # model key: [scale, offset]
var spawn_t := 1.0
var tick_t := 3.0
var next_id := 1
var tag := "me"  # the browser game's player tag: kept animals are "mine"


func setup(p) -> void:
	player = p
	clock = p.surv.clock
	var path := WT.DIR + "life.json"
	if FileAccess.file_exists(path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			for b in d.get("barns", []):
				var o := WT.to_godot(float(b[0]), float(b[1]))
				barns.append([Rect2(o.x, o.z, float(b[2]), float(b[3])), false])
			grid = d.get("grid", {})
	for k in MODELS:
		var f := "res://assets/animals/animal_%s.glb" % MODELS[k].file
		if ResourceLoader.exists(f):
			scenes[k] = load(f)
	print("Animals: ", barns.size(), " barns, land grid ", grid.get("nx", 0), "x", grid.get("nz", 0))
	if "--animals" in OS.get_cmdline_user_args():
		get_tree().create_timer(6.0).timeout.connect(_test)


# ---------- the land ----------

func land(x: float, z: float) -> String:
	if grid.is_empty():
		return "."
	var ox := x + WT.CITY_AT.x
	var oz := z + WT.CITY_AT.y
	var i := floori((ox - float(grid.x0)) / float(grid.cell))
	var j := floori((oz - float(grid.z0)) / float(grid.cell))
	if i < 0 or j < 0 or i >= int(grid.nx) or j >= int(grid.nz):
		return "."
	return str(grid.rows[j])[i]


func _home_d(x: float, z: float) -> float:  # how far from the middle of the home town (old 0, 0)
	return maxf(absf(x + WT.CITY_AT.x), absf(z + WT.CITY_AT.y))


func _free(x: float, z: float, r: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	q.shape = s
	q.collision_mask = 1
	q.transform = Transform3D(Basis.IDENTITY, Vector3(x, r + 0.25, z))
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _ok_spot(x: float, z: float, r: float) -> bool:
	return land(x, z) != "." and _free(x, z, r)


# ---------- making them ----------

func _model_key(kind: String, young: bool) -> String:
	return "chick" if kind == "hen" and young else kind


func _grown(a: Dictionary) -> bool:
	return clock.t - a.born > 2.0 * clock.CYCLE


func _size(a: Dictionary) -> float:
	return minf(1.0, 0.45 + 0.55 * (clock.t - a.born) / (2.0 * clock.CYCLE)) if a.born > -1e8 else 1.0


func add(kind: String, x: float, z: float, o := {}) -> Dictionary:
	var k: Dictionary = KINDS[kind]
	var a := {"id": next_id, "kind": kind, "x": x, "z": z, "rot": randf() * TAU, "hp": k.hp, "alive": true, "wild": k.has("wild"),
		"owner": "", "home": null, "pen": "", "fed": 0.0, "wet": 0.0, "goods": 0, "born": -1e9, "day": int(clock.t / clock.CYCLE),
		"t": randf() * 3.0, "dir": randf() * TAU, "idle": false, "flee_t": 0.0, "loud_t": 0.0, "sound_t": 5.0 + randf() * 20.0,
		"speed": 0.0, "vel": 0.0, "dead_t": 0.0, "lead": false, "hop": 0.0, "atk": "chase", "atk_t": 0.0, "bit": false,
		"lunge": 0.0, "side": 1.0, "commit_t": 0.0, "cdir": 0.0, "node": null, "mkey": "", "cur": ""}
	next_id += 1
	a.merge(o, true)
	list.append(a)
	return a


func _build(a: Dictionary) -> void:
	var key := _model_key(a.kind, a.born > -1e8 and not _grown(a))
	var b := Beast.new()
	b.mgr = self
	b.a = a
	b.add_to_group("hittable")
	add_child(b)
	a.node = b
	a.mkey = key
	a.cur = ""
	var body := Node3D.new()
	b.add_child(body)
	a.body = body
	if scenes.has(key):
		var m: Node3D = scenes[key].instantiate()
		body.add_child(m)
		if not fit.has(key):
			var bb := _skinned_aabb(m)
			var s: float = MODELS[key].h / maxf(0.01, bb.size.y)
			fit[key] = [s, Vector3(-(bb.position.x + bb.size.x / 2.0) * s, -bb.position.y * s, -(bb.position.z + bb.size.z / 2.0) * s)]
		m.scale = Vector3.ONE * fit[key][0]
		m.position = fit[key][1]
		var aps := m.find_children("*", "AnimationPlayer", true, false)
		a.ap = aps[0] if aps.size() > 0 else null
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(KINDS[a.kind].r * 1.4, MODELS[key].h * 0.6, KINDS[a.kind].r * 2.2)
		mi.mesh = bm
		mi.position.y = MODELS[key].h * 0.4
		body.add_child(mi)
		a.ap = null
	var hb := AnimatableBody3D.new()
	hb.sync_to_physics = false
	hb.collision_layer = 4
	hb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	var h: float = MODELS[key].h
	bs.size = Vector3(KINDS[a.kind].r * 2.0, h, maxf(KINDS[a.kind].r * 2.0, h * 0.9 if a.kind in ["deer", "cow", "wolf"] else 0.0))
	cs.shape = bs
	cs.position.y = h / 2.0
	hb.add_child(cs)
	b.add_child(hb)
	_place(a)


## The model's real size as posed (a skinned mesh's own box is in its bind space,
## and for some models it is far off): every 7th vertex put through its bones.
func _skinned_aabb(m: Node3D) -> AABB:
	var pts := PackedVector3Array()
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		var sk: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D
		var skin: Skin = mi.skin
		for si in range(mi.mesh.get_surface_count()):
			var arr := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones = arr[Mesh.ARRAY_BONES]
			var wts = arr[Mesh.ARRAY_WEIGHTS]
			var skinned: bool = sk != null and skin != null and bones != null and wts != null and bones.size() > 0
			var per: int = bones.size() / vs.size() if skinned else 0
			for vi in range(0, vs.size(), 7):
				if not skinned:
					pts.append(mi.global_transform * vs[vi])
					continue
				var p := Vector3.ZERO
				for j in range(per):
					var w: float = wts[vi * per + j]
					if w <= 0.0:
						continue
					var bi: int = bones[vi * per + j]
					var bone := skin.get_bind_bone(bi)
					if bone < 0:
						bone = sk.find_bone(skin.get_bind_name(bi))
					if bone < 0:
						continue
					p += (sk.global_transform * sk.get_bone_global_pose(bone) * skin.get_bind_pose(bi) * vs[vi]) * w
				pts.append(p)
	if pts.is_empty():
		return AABB(Vector3.ZERO, Vector3.ONE)
	var bb := AABB(pts[0], Vector3.ZERO)
	for p in pts:
		bb = bb.expand(p)
	return bb


func _unbuild(a: Dictionary) -> void:
	if a.node != null:
		a.node.queue_free()
		a.node = null


func remove(a: Dictionary) -> void:
	_unbuild(a)
	list.erase(a)


func _place(a: Dictionary) -> void:
	var b: Node3D = a.node
	b.position = Vector3(a.x, _ground(a), a.z)
	b.rotation.y = a.rot
	b.scale = Vector3.ONE * _size(a)
	var body: Node3D = a.body
	if not a.alive:
		if a.ap == null or not a.ap.has_animation("death"):
			body.rotation.z = PI / 2.0
			body.position.y = KINDS[a.kind].r * 0.3
		return
	body.rotation.z = 0.0
	body.position.y = a.hop
	body.rotation.x = -a.hop * 0.5 if a.hop else 0.0
	if a.kind == "cow" and a.speed > 0.0:  # the cow model has no walk clip: a slow sway
		body.rotation.z = sin(a.get("gait", 0.0) * 2.2) * 0.04


func _ground(_a: Dictionary) -> float:
	return 0.0


func _animate(a: Dictionary) -> void:
	var ap: AnimationPlayer = a.ap
	if ap == null:
		return
	var M: Dictionary = MODELS[a.mkey]
	var k: Dictionary = KINDS[a.kind]
	var want := ""
	var ts := 1.0
	if not a.alive:
		want = "death" if ap.has_animation("death") else ""
	elif a.speed > 0.0 and (ap.has_animation("walk") or ap.has_animation("run")):
		var fast: bool = a.speed > k.walk * 1.6 or not ap.has_animation("walk")
		want = "run" if fast and ap.has_animation("run") else "walk"
		ts = clampf(a.speed / float(M.get(want, a.speed)), 0.3, 2.2)
	elif ap.has_animation("idle"):
		if a.cur in ["", "walk", "run"]:
			a.idle_kind = "eat" if ap.has_animation("eat") and randf() < 0.5 else ("idle2" if ap.has_animation("idle2") and randf() < 0.4 else "idle")
		want = a.get("idle_kind", "idle")
	elif ap.has_animation("run"):
		want = "run"  # the rabbit: one hop clip, held still when it stops
		ts = 0.0
	if want != a.cur:
		a.cur = want
		if want != "":
			var an := ap.get_animation(want)
			an.loop_mode = Animation.LOOP_NONE if want == "death" else Animation.LOOP_LINEAR
			ap.play(want, 0.1 if want == "death" else 0.25)
	ap.speed_scale = ts


# ---------- hurting them ----------

func hurt(a: Dictionary, dmg: float, by = null) -> bool:
	if not a.alive:
		return false
	a.hp -= dmg
	if a.kind != "cow" or a.wild:
		a.flee_t = 3.0
		if by != null:
			a.dir = atan2(a.x - by.x, a.z - by.z)
	if a.hp > 0.0:
		return false
	a.alive = false
	a.lead = false
	a.dead_t = 0.0
	a.speed = 0.0
	if a.ap != null and not a.ap.has_animation("death"):
		a.ap.stop()  # no death clip (the rabbit): its legs stop, it falls on its side
	if a.get("node") != null:
		_place(a)
	_animate(a)
	if a.owner == tag:
		_say("Your %s is dead" % KINDS[a.kind].name.to_lower())
	return true


func bitten(a: Dictionary) -> void:
	hurt(a, 1.0)


## A zombie that isn't after a person: the nearest live animal, 6 m (15 m while it makes noise).
func prey(zx: float, zz: float):
	var best = null
	var bd := 1e9
	for a in list:
		if not a.alive:
			continue
		var r := 15.0 if a.loud_t > 0.0 else 6.0
		var dx: float = a.x - zx
		var dz: float = a.z - zz
		if absf(dx) > r or absf(dz) > r:
			continue
		var d := Vector2(dx, dz).length()
		if d < r and d < bd:
			bd = d
			best = a
	return best


## A car going through them: dead above ~11 km/h, pushed aside below.
func run_over(at: Vector3, fwd: Vector3, L: float, W: float, speed: float) -> int:
	var n := 0
	var right := Vector3(fwd.z, 0.0, -fwd.x)
	for a in list:
		if not a.alive:
			continue
		var d := Vector3(a.x - at.x, 0.0, a.z - at.z)
		var r: float = KINDS[a.kind].r
		var al := d.dot(fwd)
		var s := d.dot(right)
		if absf(al) > L / 2.0 + r or absf(s) > W / 2.0 + r:
			continue
		var out := (W / 2.0 + r - absf(s)) * (1.0 if s >= 0.0 else -1.0)
		a.x += right.x * out
		a.z += right.z * out
		if absf(speed) >= 1.0 and hurt(a, 99.0 if absf(speed) > 3.0 else 1.0, at):
			n += 1
	return n


func blast(at: Vector3, r: float) -> void:
	for a in list:
		if not a.alive:
			continue
		var d := Vector2(a.x - at.x, a.z - at.z).length()
		if d < r:
			hurt(a, 99.0 if d < r * 0.6 else 2.0, at)
		elif d < r * 4.0:
			a.flee_t = 4.0
			a.dir = atan2(a.x - at.x, a.z - at.z)


# ---------- E: what you can do with the animal next to you ----------

func nearest(r := 1.5):
	var at: Vector3 = player.global_position
	var best = null
	var bd := r
	for a in list:
		var d := Vector2(a.x - at.x, a.z - at.z).length() - float(KINDS[a.kind].r)
		if d < bd:
			bd = d
			best = a
	return best


func _has(id: String) -> bool:
	return player.inv.count(id) > 0


func _first(ids: Array) -> String:
	for id in ids:
		if _has(id):
			return id
	return ""


func _hungry(a: Dictionary) -> bool:
	return clock.t - a.fed > 0.5 * clock.CYCLE


func _thirsty(a: Dictionary) -> bool:
	return clock.t - a.wet > 0.5 * clock.CYCLE


func _ago(t0: float) -> String:
	var d: float = (clock.t - t0) / clock.CYCLE
	return "never" if d > 50.0 else ("just now" if d < 0.1 else "%.1f days ago" % d)


func _name(id: String) -> String:
	return str(I.item(id).get("name", id))


func _say(t: String) -> void:
	player.weapons._say(t)


func hint() -> String:
	if not butch.is_empty():
		return "Butchering the %s... %d s" % [KINDS[butch.a.kind].name.to_lower(), ceili(butch.t)]
	if player.in_car != null or player.global_position.y > 1.5:
		return ""
	var a = nearest()
	if a == null:
		return ""
	var nm: String = KINDS[a.kind].name
	if not a.alive:
		return "E   Butcher the %s%s" % [nm.to_lower(), "" if _first(BLADES) != "" else "  (needs a knife or an axe)"]
	if a.wild:
		return "%s: it will run. A gun or a quiet approach" % nm
	if a.lead:
		return "E   Let the %s go" % nm.to_lower()
	var s: String = nm + (" (young)" if a.born > -1e8 and not _grown(a) else "")
	if a.owner == tag:
		s += "   fed %s, water %s" % [_ago(a.fed), _ago(a.wet)]
		if a.goods > 0:
			return "E   Take %d %s   (%s)" % [a.goods, _name(KINDS[a.kind].good).to_lower(), s]
		if _hungry(a) and _first(FEED[a.kind]) != "":
			return "E   Feed %s   (%s)" % [_name(_first(FEED[a.kind])).to_lower(), s]
		if _thirsty(a) and _first(DRINK) != "":
			return "E   Give water   (%s)" % s
	if a.kind == "hen":
		return "E   Pick up the hen (2 kg)   " + s
	return ("E   Lead it on the rope   " if _has("rope") else "A rope would lead it   ") + s


func use(a: Dictionary) -> void:
	var k: Dictionary = KINDS[a.kind]
	var inv = player.inv
	if not a.alive:
		if _first(BLADES) == "":
			_say("You need a knife or an axe to butcher it")
			return
		if butch.is_empty():  # it takes a while: a rabbit 6 s, a deer or a cow much longer
			var secs: float = {"rabbit": 6.0, "hen": 5.0, "deer": 20.0, "cow": 30.0, "wolf": 15.0}.get(a.kind, 12.0)
			if _first(BLADES) == "knife":
				secs *= 0.8
			butch = {"a": a, "t": secs, "at": player.global_position, "cut": 0.0}
			_say("Butchering the %s. Stand still" % KINDS[a.kind].name.to_lower())
			return
		if butch.t > 0.0:
			return
		butch = {}
		var lt := get_tree().get_first_node_in_group("loot")
		for i in range(k.meat):
			if inv.fits("rawmeat"):
				inv.give("rawmeat")
			elif lt:
				inv.give("rawmeat")
				lt.drop("rawmeat", 1)
		for i in range(k.hide):
			if inv.fits("hide"):
				inv.give("hide")
			elif lt:
				inv.give("hide")
				lt.drop("hide", 1)
		remove(a)
		_say("+%d Raw meat%s. Cook the meat on a fire" % [k.meat, ", 1 Hide" if k.hide else ""])
		return
	if a.wild:
		return
	if a.lead:
		_let_go(a)
		return
	if a.owner == tag:
		if a.goods > 0:
			var id: String = k.good
			var n := 0
			while a.goods > 0 and inv.fits(id):
				inv.give(id)
				a.goods -= 1
				n += 1
			_say(("+%d %s" % [n, _name(id)]) if n else "Your bag is full")
			return
		var f := _first(FEED[a.kind]) if _hungry(a) else ""
		if f != "":
			inv.remove(f, 1)
			a.fed = clock.t
			_say("Fed %s to the %s" % [_name(f).to_lower(), k.name.to_lower()])
			return
		var w := _first(DRINK) if _thirsty(a) else ""
		if w != "":
			inv.remove(w, 1)
			a.wet = clock.t
			_say("The %s drinks" % k.name.to_lower())
			return
	if a.kind == "hen":
		if not inv.fits("hen"):
			_say("Your bag is too full for a hen")
			return
		inv.give("hen")
		remove(a)
		_say("Hen in the bag. Let her out in a fenced pen: backpack, Release")
		return
	if not _has("rope"):
		_say("You need a rope to lead a cow (hardware stores, sheds)")
		return
	for o in list:
		if o.lead:
			_let_go(o)
	if a.owner != tag:
		a.owner = tag
		a.fed = clock.t - 0.6 * clock.CYCLE
		a.wet = a.fed
		a.day = int(clock.t / clock.CYCLE)
	a.lead = true
	_say("On the rope. It follows you slowly. E next to it to let go (inside your pen)")


## A pen: a closed ring of walls or fences round the spot (a flood fill on a 0.5 m grid).
func pen_at(x: float, z: float) -> String:
	var S := 0.5
	var si := roundi(x / S)
	var sj := roundi(z / S)
	var seen := {Vector2i(si, sj): true}
	var q: Array = [Vector2i(si, sj)]
	var key := Vector2i(si, sj)
	var space := get_world_3d().direct_space_state
	var pq := PhysicsPointQueryParameters3D.new()
	pq.collision_mask = 1
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		if absi(c.x - si) * S > 14.0 or absi(c.y - sj) * S > 14.0 or seen.size() > 3000:
			return ""
		for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dd
			if seen.has(n):
				continue
			pq.position = Vector3(n.x * S, 0.6, n.y * S)
			if not space.intersect_point(pq, 1).is_empty():
				continue
			seen[n] = true
			q.append(n)
			if n.x < key.x or (n.x == key.x and n.y < key.y):
				key = n
	return "%d,%d" % [key.x, key.y]


func _let_go(a: Dictionary) -> void:
	a.lead = false
	a.home = Vector2(a.x, a.z)
	a.pen = pen_at(a.x, a.z)
	_say(("Let go inside a pen: safe from wandering zombies") if a.pen != "" else "Let go out in the open. Zombies will find it")


## The hen item's Release: she comes out at your feet.
func release_hen() -> void:
	if not _has("hen"):
		return
	if player.global_position.y > 1.5:
		_say("Let her out on the ground floor")
		return
	player.inv.remove("hen", 1)
	var f: Vector3 = player.facing_dir()
	var at: Vector3 = player.global_position + f * 0.6
	var t: float = clock.t - 0.6 * clock.CYCLE
	var a := add("hen", at.x, at.z, {"owner": tag, "fed": t, "wet": t})
	a.home = Vector2(a.x, a.z)
	a.pen = pen_at(a.x, a.z)
	_say("Out in the pen. Feed her (seeds, bread, veg) and water her daily for eggs" if a.pen != "" else "Out in the open. Zombies will find her: fence a pen")


func _input(e: InputEvent) -> void:
	if not e.is_action_pressed("interact") or e.is_echo() or not player.alive or player.in_car != null:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var bp := get_tree().get_first_node_in_group("backpack")
	if bp and bp.visible:
		return
	if player.global_position.y > 1.5:
		return
	var a = nearest()
	if a == null:
		return
	get_viewport().set_input_as_handled()
	use(a)


# ---------- every frame ----------

var butch := {}  # the carcass you're cutting up: {a, t, at, cut}


func _butch_tick(dt: float) -> void:
	if butch.is_empty():
		return
	if not player.alive or player.global_position.distance_to(butch.at) > 0.6 or not list.has(butch.a):
		butch = {}
		_say("Stopped butchering")
		return
	butch.t -= dt
	butch.cut -= dt
	if butch.cut <= 0.0:
		butch.cut = 0.9
		player.body.play_once("Swing", 1.0)
		var zm := get_tree().get_first_node_in_group("zombies")
		if zm:
			zm.blood(Vector3(butch.a.x, 0.25, butch.a.z), Vector3(randf_range(-0.5, 0.5), 1.0, randf_range(-0.5, 0.5)), 0.5)
	if butch.t <= 0.0:
		use(butch.a)


func _process(dt: float) -> void:
	_butch_tick(dt)
	if player == null:
		return
	dt = minf(dt, 0.1)
	var pp: Vector3 = player.global_position
	var px := pp.x
	var pz := pp.z
	var night: bool = clock.night
	spawn_t -= dt
	if spawn_t <= 0.0:
		spawn_t = 2.0
		_stock_barns(px, pz)
		var here := land(px, pz)
		var out := here != "h"
		if here != "." and pp.y < 1.5:
			for kind in ["rabbit", "deer", "wolf"]:
				var n := 0
				for a in list:
					if a.kind == kind and a.alive and absf(a.x - px) < 70.0 and absf(a.z - pz) < 70.0:
						n += 1
				var want: int = (WILD_OUT[kind] + (1 if kind == "wolf" and night else 0)) if out else WILD_NEAR[kind]
				if n >= want:
					continue
				for t in range(6):
					var ang := randf() * TAU
					var d := 34.0 + randf() * 18.0
					var x := px + sin(ang) * d
					var z := pz + cos(ang) * d
					var c := land(x, z)
					if kind == "deer" and c == "h" and _home_d(x, z) < 95.0:
						continue
					if kind == "wolf" and c != "w":
						continue
					if _ok_spot(x, z, KINDS[kind].r + 0.3):
						add(kind, x, z)
						break
		for i in range(list.size() - 1, -1, -1):
			var a: Dictionary = list[i]
			if a.wild and (absf(a.x - px) > 90.0 or absf(a.z - pz) > 90.0):
				remove(a)
			elif not a.alive and a.dead_t > 1.5 * clock.CYCLE:
				remove(a)
	tick_t -= dt
	if tick_t <= 0.0:
		tick_t = 3.0
		_daily(clock.t)
	var zm := get_tree().get_first_node_in_group("zombies")
	var noise: float = 1.6 if Input.is_action_pressed("sprint") else 1.0
	if player.weapons and Time.get_ticks_msec() / 1000.0 - float(player.weapons.noise_t) < 1.0:
		noise = 3.0  # a shot: everything runs
	for a in list.duplicate():
		var k: Dictionary = KINDS[a.kind]
		var far: bool = absf(a.x - px) > SHOW or absf(a.z - pz) > SHOW
		if far:
			if a.node != null:
				_unbuild(a)
			continue
		if a.node == null:
			_build(a)
		if a.alive and not a.wild and (a.kind == "hen" or a.kind == "cow"):  # clucks and moos: you hear them, and so do the dead
			a["sound_t"] = float(a.get("sound_t", randf_range(5.0, 25.0))) - dt
			if a.sound_t <= 0.0:
				a.sound_t = randf_range(8.0, 22.0) if a.kind == "hen" else randf_range(20.0, 45.0)
				var sn := get_tree().get_first_node_in_group("sound")
				if sn and a.node != null:
					sn.play("cluck" if a.kind == "hen" else "moo", a.node.global_position + Vector3(0, 0.5, 0), 1.2)
		if not a.alive:
			a.dead_t += dt
			_place(a)
			_animate(a)
			continue
		a.loud_t = maxf(0.0, a.loud_t - dt)
		if not a.wild:
			a.sound_t -= dt
			if a.sound_t <= 0.0:
				a.sound_t = 8.0 + randf() * 14.0 if a.kind == "hen" else 20.0 + randf() * 25.0
				a.loud_t = 3.0
		var speed := 0.0
		var dir: float = a.dir
		var dp := Vector2(px - a.x, pz - a.z).length()
		if a.lead:
			if dp > 10.0 or player.in_car != null or not player.alive or pp.y > 1.5:
				_let_go(a)
				_say("The rope slipped")
			elif dp > 1.8:
				dir = atan2(px - a.x, pz - a.z)
				speed = minf(2.4, 0.8 + (dp - 1.8) * 1.2)
		else:
			var settled: bool = k.has("hunter") and (land(px, pz) in ["s", "h"] or land(a.x, a.z) in ["s", "h"])
			var hunting: bool = k.has("hunter") and not settled and player.alive and player.in_car == null and pp.y < 1.5 and a.hp > 1.5 and dp < (32.0 if night else 22.0)
			a.hop = 0.0
			if hunting:
				a.flee_t = 0.0
				a.atk_t -= dt
				var to_p := atan2(px - a.x, pz - a.z)
				if a.atk == "chase":
					dir = to_p
					speed = k.run
					if dp < 3.4:
						a.atk = "lunge"
						a.atk_t = 0.5
						a.bit = false
						a.lunge = to_p
						a.vel = maxf(a.vel, k.run * 0.8)
				elif a.atk == "lunge":
					dir = a.lunge
					speed = k.run * 1.35
					var t := 1.0 - maxf(0.0, a.atk_t) / 0.5
					a.hop = sin(t * PI) * 0.45
					if not a.bit and dp < 1.5:
						a.bit = true
						if player.shield_t <= 0.0:
							player.hurt_t = 0.4
							player.lose(7.0 * (1.0 - player.inv.armor()))  # a wolf bite hurts but doesn't infect
						_say("A wolf bites you")
					if a.atk_t <= 0.0 or (a.bit and dp > 1.6):
						a.atk = "back"
						a.atk_t = 0.7 + randf() * 0.4
						a.side = 1.0 if randf() < 0.5 else -1.0
				elif a.atk == "back":
					dir = to_p + PI + a.side * 0.6
					speed = k.walk * 3.5
					if a.atk_t <= 0.0:
						a.atk = "circle"
						a.atk_t = 0.8 + randf() * 1.4
				else:
					dir = to_p + a.side * (1.2 if dp > 5.0 else 1.75)
					speed = k.walk * 2.6
					if a.atk_t <= 0.0:
						a.atk = "chase"
			elif k.has("hunter") and a.hp <= 1.5 and dp < 30.0:
				a.flee_t = 2.0
				a.dir = atan2(a.x - px, a.z - pz)
				a.atk = "chase"
			elif settled:
				a.atk = "chase"
				if dp < 40.0:
					a.flee_t = 1.5
					a.dir = atan2(a.x - px, a.z - pz)
			if not hunting:
				var scare: float = float(k.get("scare", 0.0)) * maxf(1.0, noise) * (0.35 if player.sneaking and noise <= 1.01 else 1.0)
				if a.wild and player.alive and player.in_car == null and dp < scare:
					a.flee_t = 2.5
					a.dir = atan2(a.x - px, a.z - pz)
				if zm:
					for z in zm.list:
						if not z.alive or z.far or absf(z.position.x - a.x) > 4.0 or absf(z.position.z - a.z) > 4.0:
							continue
						if Vector2(z.position.x - a.x, z.position.z - a.z).length() < (4.0 if a.wild else 2.5):
							a.flee_t = maxf(a.flee_t, 1.5)
							a.dir = atan2(a.x - z.position.x, a.z - z.position.z)
				if a.flee_t > 0.0:
					a.flee_t -= dt
					speed = k.run
					dir = a.dir
				else:
					a.t -= dt
					if a.t <= 0.0:
						a.t = 2.0 + randf() * 4.0
						a.idle = randf() < 0.5
						a.dir = randf() * TAU
					if a.home != null and Vector2(a.home.x - a.x, a.home.y - a.z).length() > (14.0 if a.pen != "" else 6.0):
						a.dir = atan2(a.home.x - a.x, a.home.y - a.z)
						a.idle = false
					speed = 0.0 if a.idle else k.walk
					dir = a.dir
		# Real bodies: speed builds up and dies down, the head turns at a limited rate.
		a.commit_t = maxf(0.0, a.commit_t - dt)
		if a.commit_t > 0.0:
			dir = a.cdir
			speed = maxf(speed, k.walk)
		var acc := maxf(1.5, k.run * 1.6) * dt
		a.vel += clampf(speed - a.vel, -acc * 1.5, acc)
		var df := wrapf(dir - a.rot, -PI, PI)
		var turn := (4.5 if a.flee_t > 0.0 else 2.5) * dt
		if a.vel > 0.02 or speed:
			a.rot += clampf(df, -turn, turn)
		var sp: float = a.vel * (0.08 if absf(df) > 1.1 else maxf(0.3, cos(df)))
		if sp > 0.02:
			var nx: float = a.x + sin(a.rot) * sp * dt
			var nz: float = a.z + cos(a.rot) * sp * dt
			var r: float = k.r
			var ahead := Vector2(sin(a.rot), cos(a.rot)) * (0.6 if a.kind in ["cow", "deer"] else 0.0)
			if _free(nx + ahead.x, nz + ahead.y, r * 0.8) and land(nx, nz) != ".":
				a.x = nx
				a.z = nz
			else:
				a.dir = a.rot + (1.0 if randf() < 0.5 else -1.0) * (1.5 + randf())
				a.cdir = a.dir
				a.commit_t = 1.6
				a.vel *= 0.5
		a.speed = sp if sp > 0.02 else 0.0
		a.gait = a.get("gait", 0.0) + dt * a.speed * (3.0 if a.kind == "rabbit" else 4.0)
		if a.mkey == "chick" and _grown(a):
			_unbuild(a)
			_build(a)
		_place(a)
		_animate(a)


## A few hens and a cow or two in the yard of every barn, the first time you come near it.
func _stock_barns(px: float, pz: float) -> void:
	for b in barns:
		if b[1]:
			continue
		var r: Rect2 = b[0]
		var c := r.get_center()
		if absf(c.x - px) > 140.0 or absf(c.y - pz) > 140.0:
			continue
		b[1] = true
		for want in [["hen", 3 + randi() % 2], ["cow", 1 + (1 if randf() < 0.5 else 0)]]:
			for i in range(want[1]):
				for t in range(12):
					var ang := randf() * TAU
					var d := maxf(r.size.x, r.size.y) / 2.0 + 2.0 + randf() * 6.0
					var x := c.x + sin(ang) * d
					var z := c.y + cos(ang) * d
					if not _free(x, z, KINDS[want[0]].r + 0.2):
						continue
					add(want[0], x, z, {"home": Vector2(x, z)})
					break


## Once a game day, for the ones you keep: eggs or milk if fed and watered, young
## in a shared pen; three days without food or water kills them.
func _daily(now: float) -> void:
	var C: float = clock.CYCLE
	var day := int(now / C)
	for a in list.duplicate():
		if not a.alive or a.owner != tag or a.lead:
			continue
		if now - a.fed > 3.0 * C or now - a.wet > 3.0 * C:
			a.hp = 0.01
			hurt(a, 1.0)
			continue
		if day <= a.day:
			continue
		a.day = day
		var well: bool = now - a.fed < C and now - a.wet < C
		if not well or not _grown(a):
			continue
		a.goods = mini(3, a.goods + 1)
		a.pen = pen_at(a.x, a.z)
		if a.pen == "":
			continue
		var mates := 0
		var count := 0
		var first := true
		for o in list:
			if not o.alive or o.owner != tag:
				continue
			var near := Vector2(o.x - a.x, o.z - a.z).length() < 28.0
			if near and o.pen == a.pen:
				count += 1
			if o != a and o.kind == a.kind and not o.lead and _grown(o) and near and o.pen == a.pen:
				mates += 1
				if o.id < a.id and o.day == day:
					first = false
		if mates == 0 or not first or count >= PEN_MAX:
			continue
		var m := int(floor(now / C / clock.MONTH_DAYS)) % 12
		if m < 9 and randf() < KINDS[a.kind].breed:  # no young in winter
			add(a.kind, a.x + 0.4, a.z + 0.4, {"owner": tag, "born": now, "fed": now, "wet": now, "home": Vector2(a.x, a.z), "pen": a.pen, "day": day})
			if Vector2(player.global_position.x - a.x, player.global_position.z - a.z).length() < 60.0:
				_say("A chick hatched in your pen" if a.kind == "hen" else "A calf was born in your pen")


# ---------- saving: the ones you keep ----------

func save_state() -> Array:
	var out: Array = []
	for a in list:
		if a.alive and a.owner == tag:
			out.append([a.kind, snappedf(a.x, 0.01), snappedf(a.z, 0.01), a.hp, roundi(a.fed), roundi(a.wet), a.goods, roundi(a.born), a.day])
	return out


func load_state(saved: Array) -> void:
	for v in saved:
		if not KINDS.has(str(v[0])):
			continue
		var a := add(str(v[0]), float(v[1]), float(v[2]), {"owner": tag, "hp": float(v[3]), "fed": float(v[4]), "wet": float(v[5]), "goods": int(v[6]), "born": float(v[7]), "day": int(v[8])})
		a.home = Vector2(a.x, a.z)
	# the pens are found once the walls round them have loaded
	get_tree().create_timer(8.0).timeout.connect(func():
		for a in list:
			if a.owner == tag and a.home != null:
				a.pen = pen_at(a.x, a.z))


## Test hook (--animals): a hen, a cow and a rabbit in front of you; shoot the rabbit, butcher it.
func _test() -> void:
	var at: Vector3 = player.global_position
	var f: Vector3 = player.facing_dir()
	var h := add("hen", at.x + f.x * 1.2, at.z + f.z * 1.2)
	var c := add("cow", at.x + f.x * 4.0 + 1.5, at.z + f.z * 4.0)
	var r := add("rabbit", at.x + f.x * 3.0 - 1.5, at.z + f.z * 3.0)
	r.idle = true
	await get_tree().create_timer(1.0).timeout
	print("ANIMALS made ", list.size(), " hen node ", h.node != null, " model ", h.get("ap") != null, " cow ", c.node != null)
	print("ANIMALS hint: ", hint())
	use(h)
	print("ANIMALS picked up hen: ", player.inv.count("hen"))
	release_hen()
	print("ANIMALS released, kept: ", save_state().size())
	r.node.shot_hit(2.0, r.node.global_position, f)
	print("ANIMALS rabbit dead: ", not r.alive)
	player.inv.give("knife")
	player.global_position = Vector3(r.x, player.global_position.y, r.z) - f * 0.5
	await get_tree().create_timer(0.3).timeout
	var meat: int = player.inv.count("rawmeat")
	use(r)
	print("ANIMALS butchered: +", player.inv.count("rawmeat") - meat, " meat, hide ", player.inv.count("hide"))
	print("ANIMALS fit ", fit)
	print("ANIMALS land here: ", land(at.x, at.z), " prey for a zombie at the cow: ", prey(c.x, c.z) != null)
