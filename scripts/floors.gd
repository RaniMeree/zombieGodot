extends Node3D
## The browser game's upper floors (floors.js), from export_out/floors.json:
## every building with stairs, its stair spots and the paths you climb, and the
## rooms of each upper floor (f_<building>_<floor> squares). A child of World,
## so positions are old-world metres.
## - E at a stair spot takes the stairs (you walk them): up from the street,
##   down upstairs, Shift+E up. A lift: E up a floor, Shift+E down.
## - Near a building its floors are solid (a slab at each floor's height).
## - Upstairs you see that floor's rooms; the other floors stay hidden.

const WT = preload("res://scripts/world_tiles.gd")
const NEAR := 70.0
const FAR := 90.0

var world  # world_tiles.gd
var player
var list: Array = []      # buildings (floors.json records) with "c": Vector2 centre
var near := {}            # id -> {"body": StaticBody3D, "floors": {k: Node3D}}
var shown: Node3D = null
var t := 0.0
var test := "--stairs" in OS.get_cmdline_user_args()


func _ready() -> void:
	var path := WT.DIR + "floors.json"
	if not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Array:
		return
	for r in data:
		if not r is Dictionary or (r.spots as Array).is_empty():
			continue
		var c := Vector2(float(r.spots[0][1]), float(r.spots[0][2]))
		if r.rect != null:
			c = Vector2(float(r.rect[0]) + float(r.rect[2]) * 0.5, float(r.rect[1]) + float(r.rect[3]) * 0.5)
		r["c"] = c
		var lvs: Array = []
		for k in r.levels:
			lvs.append(int(k))
		r["levels"] = lvs
		list.append(r)
	print("Buildings with stairs: ", list.size())
	_fire_doors()
	_stadium_walkway()
	if "--standtest" in OS.get_cmdline_user_args():
		get_tree().create_timer(25.0).timeout.connect(_stand_test)
	if test:
		get_tree().create_timer(12.0).timeout.connect(_test)


## Where you are, in old-world metres (y: height over the old ground).
func _here() -> Vector3:
	return world.to_local(player.global_position)


static func level_of(y: float) -> int:
	if y < 1.6:
		return 0
	return maxi(1, roundi((y - 3.05) / 3.0) + 1)


func _inside(r: Dictionary, p: Vector3) -> bool:
	if r.rect != null:
		var q: Array = r.rect
		return p.x > float(q[0]) - 0.3 and p.x < float(q[0]) + float(q[2]) + 0.3 and p.z > float(q[1]) - 0.3 and p.z < float(q[1]) + float(q[3]) + 0.3
	for s in r.spots:
		if int(s[0]) > 0 and Vector2(p.x - float(s[1]), p.z - float(s[2])).length() < 6.0:
			return true
	return false


func _process(dt: float) -> void:
	if list.is_empty() or player == null:
		return
	var p := _here()
	t -= dt
	if t <= 0.0:
		t = 0.5
		_near(Vector2(p.x, p.z))
	# Upstairs: show the floor you are on.
	var want: Node3D = null
	var lv := level_of(p.y)
	if lv > 0:
		for id in near:
			var r: Dictionary = near[id].rec
			if _inside(r, p) and int(lv) in r.levels:
				want = _floor(id, lv)
				break
	if want != shown:
		if shown and is_instance_valid(shown):
			shown.visible = false
		shown = want
		if shown:
			shown.visible = true


## The buildings near you get their floors; far ones let go.
func _near(at: Vector2) -> void:
	for r in list:
		var d: float = (r.c as Vector2).distance_to(at)
		if d < NEAR and not near.has(r.id):
			near[r.id] = {"rec": r, "body": _slabs(r), "floors": {}}
		elif d > FAR and near.has(r.id):
			var n: Dictionary = near[r.id]
			n.body.queue_free()
			for k in n.floors:
				if n.floors[k]:
					n.floors[k].queue_free()
			near.erase(r.id)
			shown = null if shown and not is_instance_valid(shown) else shown


## The floors you stand on: one slab a floor over the building (towers and the
## like, with no walls of their own here: a slab round each spot up there).
func _slabs(r: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	var tops := {}
	for s in r.spots:
		if int(s[0]) > 0:
			tops[int(s[0])] = true
	for k in r.levels:
		tops[int(k)] = true
	for k in tops:
		var y := WT.floor_y(k)
		if r.rect != null:
			var q: Array = r.rect
			_box(body, Vector3(float(q[0]) + float(q[2]) * 0.5, y - 0.15, float(q[1]) + float(q[3]) * 0.5), Vector3(float(q[2]), 0.3, float(q[3])))
		else:
			for s in r.spots:
				if int(s[0]) == k:
					_box(body, Vector3(float(s[1]), y - 0.15, float(s[2])), Vector3(4.0, 0.3, 4.0))
	add_child(body)
	return body


func _box(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = at
	body.add_child(cs)


func _floor(id: String, k: int) -> Node3D:
	var n: Dictionary = near[id]
	if not n.floors.has(k):
		var root: Node3D = world._load("f_%s_%d" % [id, k])
		if root:
			root.visible = false
			add_child(root)
		n.floors[k] = root
		_dead_upstairs(n.rec, k)
	return n.floors[k]


## The dead up there (floors.js: hospital 5, police 4, hotels, gyms and
## restaurants 3, the rest 2, and maybe one more), the first time you come up.
func _dead_upstairs(r: Dictionary, k: int) -> void:
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm == null or r.rect == null or k > int(r.reach):
		return
	var q: Array = r.rect
	var a: Vector3 = world.to_global(Vector3(float(q[0]), 0.0, float(q[1])))
	var area := Rect2(a.x, a.z, float(q[2]), float(q[3]))
	var name := str(r.label).to_lower()
	var n := 2
	for key in {"hospital": 5, "police": 4, "hotel": 3, "gym": 3, "restaurant": 3}:
		if name.contains(key):
			n = {"hospital": 5, "police": 4, "hotel": 3, "gym": 3, "restaurant": 3}[key]
	zm.spawn_floor("%s_%d" % [r.id, k], k, area, world.to_global(Vector3(0, WT.floor_y(k), 0)).y, n + randi() % 2)


## The stair spot you stand at (on your floor, within 1.2 m), as [building, spot].
func spot_here() -> Array:
	if list.is_empty() or player == null or not player.alive or not player.climb_path.is_empty():
		return []
	var p := _here()
	var lv := level_of(p.y)
	var best: Array = []
	var bd := 1.2
	for id in near:
		var r: Dictionary = near[id].rec
		for s in r.spots:
			if int(s[0]) != lv:
				continue
			var d := Vector2(p.x - float(s[1]), p.z - float(s[2])).length()
			if d < bd:
				bd = d
				best = [r, s]
	return best


func hint() -> String:
	var h := spot_here()
	if h.is_empty():
		return ""
	var r: Dictionary = h[0]
	var lv := int(h[1][0])
	if int(h[1][3]) == 1:
		return "E   Lift (pick a floor)"
	if lv == 0:
		return "E   Up the stairs" + ("" if r.label == "" else "  (" + r.label + ")")
	return "E   Down" + ("   Shift+E   Up" if lv < int(r.reach) and int(r.hop) == 0 else "")


func _input(e: InputEvent) -> void:
	if not e.is_action_pressed("interact") or e.is_echo():
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var h := spot_here()
	if h.is_empty():
		return
	get_viewport().set_input_as_handled()
	if int(h[1][3]) == 1:
		_lift_menu(h[0], h[1])
		return
	use(h[0], h[1], Input.is_key_pressed(KEY_SHIFT))


func _say(text: String) -> void:
	if player.weapons:
		player.weapons._say(text)


func _spot(r: Dictionary, lv: int, lift: bool) -> Array:
	for s in r.spots:
		if int(s[0]) == lv and (int(s[3]) == 1) == lift:
			return s
	return []


## Outside stairs (a fire escape) reach each upper floor at a landing against the
## side wall, and the way in from the landing went straight through the bricks: you
## stepped off the landing and were in the corridor. Every such crossing gets a real
## fire door: a steel door in a frame on the outside of the wall with a push bar and
## a lit EXIT sign over it, and the same door on the inside. Taking the stairs you
## hear it open and bang shut behind you.
var door_at: Array = []  # [old-world point, building id]: the fire doors (for the sound)


func _fire_doors() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.17, 0.26, 0.2)
	steel.roughness = 0.55
	steel.metallic = 0.5
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color(0.22, 0.22, 0.23)
	frame.roughness = 0.6
	frame.metallic = 0.6
	var bar := StandardMaterial3D.new()
	bar.albedo_color = Color(0.7, 0.7, 0.68)
	bar.metallic = 0.9
	bar.roughness = 0.3
	var sign := StandardMaterial3D.new()
	sign.albedo_color = Color(0.1, 0.55, 0.3)
	sign.emission_enabled = true
	sign.emission = Color(0.15, 0.9, 0.45)
	sign.emission_energy_multiplier = 1.4
	var holder := Node3D.new()
	holder.name = "FireDoors"
	add_child(holder)
	for r in list:
		if r.rect == null:
			continue
		var q: Array = r.rect
		var x0 := float(q[0])
		for key in (r.paths as Dictionary):
			var pts: Array = r.paths[key]
			for i in range(pts.size() - 1):
				var a: Array = pts[i]
				var b: Array = pts[i + 1]
				var y := float(a[1])
				if y < 1.5 or absf(float(b[1]) - y) > 0.01:
					continue
				var dx := float(b[0]) - float(a[0])
				var dz := float(b[2]) - float(a[2])
				if absf(dx) < 1.2 or absf(dz) > 0.3:
					continue  # not a walk in through the side wall
				if minf(float(a[0]), float(b[0])) > x0 - 0.2 or maxf(float(a[0]), float(b[0])) < x0 + 0.2:
					continue  # does not cross the wall
				var z := (float(a[2]) + float(b[2])) * 0.5
				var dup := false
				for e in door_at:
					if (e[0] as Vector3).distance_to(Vector3(x0, y, z)) < 0.5:
						dup = true
				if dup:
					continue
				door_at.append([Vector3(x0, y, z), r.id])
				for side in [-1.0, 1.0]:  # outside face, inside face
					var g := Node3D.new()
					holder.add_child(g)
					g.position = Vector3(x0 + (-0.025 if side < 0.0 else 0.225), y, z)
					g.rotation.y = -PI / 2.0 if side < 0.0 else PI / 2.0
					_door_box(g, Vector3(1.04, 0.07, 0.06), Vector3(0, 2.12, 0), frame)
					_door_box(g, Vector3(0.07, 2.15, 0.06), Vector3(-0.485, 1.075, 0), frame)
					_door_box(g, Vector3(0.07, 2.15, 0.06), Vector3(0.485, 1.075, 0), frame)
					_door_box(g, Vector3(0.9, 2.05, 0.045), Vector3(0, 1.04, 0.012), steel)
					_door_box(g, Vector3(0.7, 0.05, 0.05), Vector3(0, 1.0, 0.06), bar)
					_door_box(g, Vector3(0.04, 0.06, 0.04), Vector3(-0.33, 1.0, 0.045), bar)
					_door_box(g, Vector3(0.04, 0.06, 0.04), Vector3(0.33, 1.0, 0.045), bar)
					_door_box(g, Vector3(0.36, 0.14, 0.05), Vector3(0, 2.3, 0.02), sign)
	print("Fire doors: ", door_at.size())


func _door_box(g: Node3D, size: Vector3, at: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	g.add_child(mi)


## Take the stairs (main.js useStairs).
func use(r: Dictionary, s: Array, up: bool, pick := -1) -> void:
	var lv := int(s[0])
	var lift := int(s[3]) == 1
	if lv == 0 and bool(r.sealed) and not _inside(r, _here()):
		_say("The stair door is locked. Get in through the front")
		return
	if lift:
		up = not up  # E up, Shift+E down
	elif lv == 0:
		up = true
	var to := (0 if lv > 0 else int(r.hop)) if int(r.hop) > 0 else (lv + 1 if up else lv - 1)
	if pick >= 0:
		to = pick
	if to < 0:
		return
	if to > lv and to > int(r.reach):
		_say(("The stairs up are barricaded. No way through" if bool(r.blocked) else "The stairs up have collapsed. No way higher") if int(r.reach) < int(r.floors) - 1 else "This is the top floor")
		return
	var d := _spot(r, to, lift)
	if d.is_empty():
		_say("No way %s from here" % ("up" if to > lv else "down"))
		return
	var dest: Vector3 = world.to_global(Vector3(float(d[1]), WT.floor_y(to) + 0.05, float(d[2])))
	var chasers := _chasers(lv)
	var arrive := func() -> void:
		player.global_position = dest
		player.velocity = Vector3.ZERO
		_follow(chasers, r, to, dest)
		_say(str(r.hint) if to > 0 and str(r.hint) != "" else ("%s, floor %d.  E at the stairs: down%s" % [r.label if r.label != "" else "Building", to, ", Shift+E: up" if to < int(r.reach) and int(r.hop) == 0 else ""] if to > 0 else "Back on the street"))
	var lo := mini(lv, to)
	var hi := maxi(lv, to)
	var pts: Array = (r.paths as Dictionary).get("%d>%d" % [lo, hi], [])
	if lift or pts.is_empty():
		arrive.call()
		return
	var path := PackedVector3Array()
	for q in pts:
		path.append(world.to_global(Vector3(float(q[0]), float(q[1]) + 0.05, float(q[2]))))
	if to < lv:
		path.reverse()
	for e in door_at:  # through a fire door: it opens, and bangs shut after you
		if e[1] == r.id and (absf((e[0] as Vector3).y - WT.floor_y(lv)) < 0.3 or absf((e[0] as Vector3).y - WT.floor_y(to)) < 0.3):
			var sn := get_tree().get_first_node_in_group("sound")
			if sn:
				var wp: Vector3 = world.to_global(e[0] as Vector3) + Vector3(0, 1.2, 0)
				sn.play("door_open", wp, 1.0)
				get_tree().create_timer(1.2).timeout.connect(func(): sn.play("door_close", wp, 1.0))
	player.climb(path, float(r.climb) * absf(to - lv) if int(r.hop) == 0 else float(r.climb), arrive)


## Test hook (--stairs): up the nearest building's stairs, then report where you are.
func _test() -> void:
	var p := _here()
	var best: Dictionary = {}
	var bd := INF
	for r in list:
		if int(r.reach) < 1 or (r.levels as Array).is_empty():
			continue
		var d: float = (r.c as Vector2).distance_to(Vector2(p.x, p.z))
		if d < bd:
			bd = d
			best = r
	if best.is_empty():
		print("STAIRS none")
		return
	var s := _spot(best, 0, false)
	player.global_position = world.to_global(Vector3(float(s[1]), 0.1, float(s[2])))
	_near(Vector2(float(s[1]), float(s[2])))
	print("STAIRS building ", best.id, " ", best.label, " reach ", best.reach, " levels ", best.levels, " at ", bd, " m")
	use(best, s, true)
	await get_tree().create_timer(float(best.climb) + 1.5).timeout
	var q := _here()
	await get_tree().create_timer(1.0).timeout
	var ss := get_world_3d().direct_space_state
	var open_a := 0
	var open_d := 0.0
	for a in range(8):
		var dir := Vector3(sin(a * PI / 4.0), 0.0, cos(a * PI / 4.0))
		var from: Vector3 = player.global_position + Vector3(0, 1.2, 0)
		var hit := ss.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 15.0, 1))
		var dd: float = from.distance_to(hit.position) if hit else 15.0
		if dd > open_d:
			open_d = dd
			open_a = a
	player.yaw = atan2(-sin(open_a * PI / 4.0), -cos(open_a * PI / 4.0))  # look down the open way
	await get_tree().create_timer(1.0).timeout
	print("STAIRS cam ", world.to_local(player.cam.global_position), " arm ", player.arm.get_hit_length())
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm:
		var up := 0
		for z in zm.list:
			if z.lv > 0 and z.alive:
				up += 1
		print("STAIRS dead upstairs ", up, " you on floor ", zm.player_level())
	print("STAIRS now at ", q, " level ", level_of(q.y), " on floor ", player.is_on_floor(), " shown ", shown != null)


## The dead chasing you close behind (8 m, your floor) come up or down the stairs after you.
func _chasers(lv: int) -> Array:
	var out := []
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm == null:
		return out
	var p: Vector3 = player.global_position
	for z in zm.list:
		if z.alive and z.chasing and int(z.lv) == lv and z.position.distance_to(p) < 8.0:
			out.append(z)
	return out


func _follow(chasers: Array, r: Dictionary, to: int, dest: Vector3) -> void:
	if chasers.is_empty():
		return
	var zm := get_tree().get_first_node_in_group("zombies")
	var nv = null
	var home := Rect2()
	if to > 0 and r.rect != null:
		var q: Array = r.rect
		var a: Vector3 = world.to_global(Vector3(float(q[0]), 0.0, float(q[1])))
		home = Rect2(a.x, a.z, float(q[2]), float(q[3]))
		var key := "%s_%d" % [r.id, to]
		if not zm.floor_navs.has(key):
			zm.spawn_floor(key, to, home, dest.y - 0.05, 0)
		nv = zm.floor_navs.get(key)
	var i := 0
	for z in chasers:
		i += 1
		get_tree().create_timer(2.0 + i * 1.2 + randf()).timeout.connect(func():
			if not is_instance_valid(z) or not z.alive:
				return
			z.position = dest + Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.4, 0.4))
			z.lv = to
			z.nv = nv
			z.home = home
			z.chasing = true)


# ---------- the lift: pick a floor ----------

var menu: CanvasLayer = null


func _lift_menu(r: Dictionary, s: Array) -> void:
	if menu != null:
		_close_menu()
		return
	menu = CanvasLayer.new()
	menu.layer = 20
	add_child(menu)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-110, -160)
	menu.add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	var title := Label.new()
	title.text = "Lift%s" % ("" if str(r.label) == "" else " - " + str(r.label))
	v.add_child(title)
	var here := int(s[0])
	for k in range(int(r.reach), -1, -1):
		var b := Button.new()
		b.text = ("Ground floor" if k == 0 else "Floor %d" % k) + ("   (you are here)" if k == here else "")
		b.disabled = k == here
		b.pressed.connect(func():
			_close_menu()
			use(r, s, k > here, k))
		v.add_child(b)
	var c := Button.new()
	c.text = "Close (Esc)"
	c.pressed.connect(_close_menu)
	v.add_child(c)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close_menu() -> void:
	if menu:
		menu.queue_free()
		menu = null
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_key_input(e: InputEvent) -> void:
	if menu != null and e is InputEventKey and e.pressed and (e as InputEventKey).keycode == KEY_ESCAPE:
		_close_menu()
		get_viewport().set_input_as_handled()
	elif menu != null and spot_here().is_empty():
		_close_menu()


## The walkway round the top of the stadium's stands (stadium.js): 2.15 m wide all the
## way round at 9.05 m, the parapet on the outside, a rail on the inside over the top
## row of seats. The browser game kept you up there by floor level; here it needs a
## floor and walls, or you fell through into the stands.
const STADIUM := Rect2(54.0, -150.0, 98.0, 140.0)
const WALK_W := 2.15
const WALK_Y := 9.05


func _stadium_walkway() -> void:
	var has := false
	for r in list:
		if str(r.label) == "Stand":
			has = true
	if not has:
		return
	var body := StaticBody3D.new()
	body.name = "StadiumWalkway"
	var x0 := STADIUM.position.x
	var z0 := STADIUM.position.y
	var x1 := STADIUM.end.x
	var z1 := STADIUM.end.y
	var W := x1 - x0
	var D := z1 - z0
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	var w := WALK_W
	# the floor
	_box(body, Vector3(cx, WALK_Y - 0.15, z0 + w * 0.5), Vector3(W, 0.3, w))
	_box(body, Vector3(cx, WALK_Y - 0.15, z1 - w * 0.5), Vector3(W, 0.3, w))
	_box(body, Vector3(x0 + w * 0.5, WALK_Y - 0.15, cz), Vector3(w, 0.3, D))
	_box(body, Vector3(x1 - w * 0.5, WALK_Y - 0.15, cz), Vector3(w, 0.3, D))
	# the rail on the inside (you cannot step off into the seats)
	_box(body, Vector3(cx, WALK_Y + 0.6, z0 + w + 0.05), Vector3(W - 2.0 * w, 1.2, 0.1))
	_box(body, Vector3(cx, WALK_Y + 0.6, z1 - w - 0.05), Vector3(W - 2.0 * w, 1.2, 0.1))
	_box(body, Vector3(x0 + w + 0.05, WALK_Y + 0.6, cz), Vector3(0.1, 1.2, D - 2.0 * w))
	_box(body, Vector3(x1 - w - 0.05, WALK_Y + 0.6, cz), Vector3(0.1, 1.2, D - 2.0 * w))
	# the parapet on the outside
	_box(body, Vector3(cx, WALK_Y + 0.55, z0 + 0.3), Vector3(W, 1.1, 0.6))
	_box(body, Vector3(cx, WALK_Y + 0.55, z1 - 0.3), Vector3(W, 1.1, 0.6))
	_box(body, Vector3(x0 + 0.3, WALK_Y + 0.55, cz), Vector3(0.6, 1.1, D))
	_box(body, Vector3(x1 - 0.3, WALK_Y + 0.55, cz), Vector3(0.6, 1.1, D))
	add_child(body)


## Test hook (--standtest): put on the walkway, walk along it, then try to walk off
## inwards over the seats and outwards over the parapet; the feet must stay at 9.05 m.
func _stand_test() -> void:
	var start := Vector3(70.0, WALK_Y + 0.3, -148.9)
	player.global_position = world.to_global(start)
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(1.0).timeout
	print("STAND on the walkway: feet at %.2f m" % _here().y)
	for step in [["along (east)", Vector3(1, 0, 0)], ["inwards over the seats", Vector3(0, 0, 1)], ["outwards over the parapet", Vector3(0, 0, -1)]]:
		var low := 99.0
		var t0 := _here()
		for i in range(60):
			player.hvel = (step[1] as Vector3) * 4.0
			player.velocity = Vector3(player.hvel.x, player.velocity.y, player.hvel.z)
			await get_tree().physics_frame
			low = minf(low, _here().y)
		var t1 := _here()
		print("STAND walking %s: moved %.1f m, lowest feet %.2f m, now at x %.1f z %.1f" % [step[0], Vector2(t1.x - t0.x, t1.z - t0.z).length(), low, t1.x, t1.z])
	get_tree().quit()
