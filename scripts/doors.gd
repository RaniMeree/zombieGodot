extends Node3D
## Street-level doors (the browser game's doors.js and main.js). They swing open and
## shut (E) and block everyone when shut. Zombies can't open doors: a closed door
## keeps them out.
## Houses are sealed as in the browser game (the same houses every time): 12 in 100
## stand with the front door open, 8 in 100 are locked (force the lock with a crowbar,
## 4 s and loud, or kick it in, 10 s and very loud; from inside you just turn the
## latch), the other 80 are nailed shut for good with a spray-painted mark.
## A broken or boarded door takes more boards (B, a hammer, a plank and nails, three
## at most); E pries one off. Changed doors are saved with the survivor.
## The doors come from export_out/doors/*.json (export.js: markDoors, saveDoors).

const WT = preload("res://scripts/world_tiles.gd")
const NAV = preload("res://scripts/nav.gd")
const H := 2.15
const T := 0.06
const MAX_BOARDS := 3
const SHOW := 60.0
const GRID := 4.0
const MARKS := ["EMPTY", "NOTHING HERE", "DEAD INSIDE", "LOOTED", "KEEP OUT"]
const MARK_COL := ["#d8302a", "#f0efe8", "#d8302a", "#e8d040", "#f0efe8"]

var player
var world
var list: Array = []  # door dictionaries
var by_id := {}
var grid := {}  # Vector2i -> [door]
var changed := {}  # id -> true: saved
var act := {}  # a timed action: {t, text, at, done}
var plank_mat: StandardMaterial3D
var t_show := 0.0
var houses: Array = []  # every house record from the export (label, x0, z0, w, d, doors, edge): quest.gd finds the story's buildings here
var quest = null  # quest.gd: story locks on some buildings' doors


func setup(p) -> void:
	player = p
	world = get_tree().get_first_node_in_group("world")
	if world == null:
		world = get_parent().get_node_or_null("World")
	plank_mat = StandardMaterial3D.new()
	plank_mat.albedo_color = Color("#8a6a48")
	var dir := WT.DIR + "doors/"
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".json"):
				continue
			var d = JSON.parse_string(FileAccess.get_file_as_string(dir + f))
			if not d is Dictionary:
				continue
			for r in d.get("doors", []):
				if by_id.has(r.id) or WT.in_city(float(r.x), float(r.z), 2.0):
					continue
				var g := WT.to_godot(float(r.x), float(r.z))
				var dr := {"id": str(r.id), "pos": Vector3(g.x, float(r.y) - 0.04, g.z), "yaw": float(r.yaw) - (float(r.oa) if bool(r.open) else 0.0), "w": float(r.w), "oa": float(r.oa),
					"open": bool(r.open), "broken": bool(r.broken), "boards": [], "sealed": false, "nailed": false, "mark": -1, "out": 1.0,
					"mat": str(r.mat), "hp": 25.0, "angle": 0.0, "node": null, "house": null}
				for i in range(int(r.boards)):
					dr.boards.append(12.0)
				dr.angle = dr.oa if dr.open else 0.0
				by_id[dr.id] = dr
				list.append(dr)
			houses.append_array(d.get("houses", []))
	for dr in list:
		var a := _a(dr)
		var b := _b(dr)
		for c in _cells(a, b):
			if not grid.has(c):
				grid[c] = []
			grid[c].append(dr)
	_seal(houses)
	NAV.doors = self
	print("Doors: ", list.size(), " street doors, ", houses.size(), " houses")
	if "--doors" in OS.get_cmdline_user_args():
		get_tree().create_timer(6.0).timeout.connect(_test)


func _dir(dr: Dictionary) -> Vector3:  # along the door, hinge to free edge
	return Vector3(cos(dr.yaw), 0.0, -sin(dr.yaw))


func _a(dr: Dictionary) -> Vector3:
	return dr.pos


func _b(dr: Dictionary) -> Vector3:
	return dr.pos + _dir(dr) * float(dr.w)


func _cells(a: Vector3, b: Vector3) -> Array:
	var out: Array = []
	for i in range(floori(minf(a.x, b.x) / GRID), floori(maxf(a.x, b.x) / GRID) + 1):
		for j in range(floori(minf(a.z, b.z) / GRID), floori(maxf(a.z, b.z) / GRID) + 1):
			out.append(Vector2i(i, j))
	return out


## Seal the houses (main.js sealHouses): the same ones every time, by where they stand.
func _seal(houses: Array) -> void:
	var story := {}  # the story's buildings are never sealed (main.js storyHouses)
	var qj = JSON.parse_string(FileAccess.get_file_as_string("res://assets/quest.json")) if FileAccess.file_exists("res://assets/quest.json") else null
	if qj is Dictionary:
		for l in qj.locks:
			if l.has("house"):
				story[str(l.house[0])] = true
		for p in qj.picks:
			if p.has("in"):
				story[str(p["in"][0])] = true
	var seen := {}
	for h in houses:
		var key := "%d_%d" % [roundi(float(h.x0)), roundi(float(h.z0))]
		if seen.has(key):
			continue
		seen[key] = true
		if story.has(str(h.get("label", ""))) or str(h.get("label", "")) == "TEST ARMS":
			continue  # the story's buildings and the weapon test room stay open
		var outs: Array = []
		for id in h.edge:
			if by_id.has(id):
				outs.append(by_id[id])
		if outs.is_empty():
			continue
		var u := fmod(absf(sin(roundf(float(h.x0)) * 12.9898 + roundf(float(h.z0)) * 78.233) * 43758.5453), 1.0)
		var g := WT.to_godot(float(h.x0), float(h.z0))
		var rect := Rect2(g.x, g.z, float(h.w), float(h.d))
		if u < 0.12:
			for d in outs:
				if not d.broken and d.boards.is_empty():
					d.open = true
					d.angle = d.oa
			continue
		var shut := u >= 0.2
		var first := true
		for d in outs:
			d.house = rect
			d.open = false
			d.angle = 0.0
			# which way is out: the side of the wall away from the house's middle
			var n := Vector3(-_dir(d).z, 0.0, _dir(d).x)
			var mid := (_a(d) + _b(d)) / 2.0
			d.out = 1.0 if n.dot(mid - Vector3(rect.get_center().x, 0.0, rect.get_center().y)) > 0.0 else -1.0
			if shut:
				d.nailed = true
				for k in range(3):
					d.boards.append(60.0)
				if first:
					d.mark = int(u * 1000.0) % MARKS.size()
			else:
				d.sealed = true
			first = false


# ---------- state ----------

func shut(d: Dictionary) -> bool:
	return not d.boards.is_empty() or (not d.open and not d.broken)


## A shut street door between here and there blocks zombies (nav.gd blocked).
func shut_at(x: float, z: float, y: float) -> bool:
	if y > 1.0:
		return false
	var c := Vector2i(floori(x / GRID), floori(z / GRID))
	if not grid.has(c):
		return false
	var p := Vector3(x, 0.0, z)
	for d in grid[c]:
		if shut(d) and _seg_d(p, d) < 0.35:
			return true
	return false


func _seg_d(p: Vector3, d: Dictionary) -> float:
	var a: Vector3 = _a(d)
	var ab: Vector3 = _b(d) - a
	ab.y = 0.0
	var t := clampf((p - a).dot(ab) / maxf(0.0001, ab.length_squared()), 0.0, 1.0)
	var q := a + ab * t
	return Vector2(p.x - q.x, p.z - q.z).length()


func nearest(maxd := 1.6):
	var at: Vector3 = player.global_position
	if at.y > 1.5:
		return null
	var best = null
	var bd := maxd
	var c := Vector2i(floori(at.x / GRID), floori(at.z / GRID))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for d in grid.get(c + Vector2i(i, j), []):
				var dd := _seg_d(Vector3(at.x, 0, at.z), d)
				if dd < bd:
					bd = dd
					best = d
	return best


func _inside(d: Dictionary) -> bool:
	return d.house != null and (d.house as Rect2).has_point(Vector2(player.global_position.x, player.global_position.z))


# ---------- looks ----------

func _build(d: Dictionary) -> void:
	var root := Node3D.new()
	root.position = d.pos
	root.rotation.y = d.yaw
	add_child(root)
	d.node = root
	var piv := Node3D.new()
	root.add_child(piv)
	d.piv = piv
	var panel := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(float(d.w) - 0.04, H, T)
	panel.mesh = bm
	panel.position = Vector3(float(d.w) / 2.0, H / 2.0, 0.0)
	var m: Material = world.material(d.mat, false) if world and world.has_method("material") else null
	panel.material_override = m if m else plank_mat
	piv.add_child(panel)
	d.panel = panel
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(float(d.w), H, 0.2)
	cs.shape = bs
	cs.position = Vector3(float(d.w) / 2.0, H / 2.0, 0.0)
	body.add_child(cs)
	root.add_child(body)
	d.cs = cs
	d.bnodes = []
	for i in range(d.boards.size()):
		_board_mesh(d, i)
	if false and d.mark >= 0:  # the owner asked for no spray-painted words on the doors
		var l := Label3D.new()
		l.text = "X\n" + MARKS[d.mark]
		l.modulate = Color(MARK_COL[d.mark])
		l.font_size = 64
		l.pixel_size = 0.006
		l.outline_size = 0
		l.position = Vector3(float(d.w) / 2.0, 1.35, d.out * 0.2)
		l.rotation.y = 0.0 if d.out > 0.0 else PI
		l.rotation.z = (float(d.mark) - 2.0) * 0.08
		root.add_child(l)
	_pose(d)


func _board_mesh(d: Dictionary, i: int) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(float(d.w) + 0.35, 0.2, 0.05)
	mi.mesh = bm
	mi.material_override = plank_mat
	mi.position = Vector3(float(d.w) / 2.0, 0.55 + i * 0.6, d.out * 0.14)
	mi.rotation.z = sin(i * 2.7 + float(d.w)) * 0.17
	d.node.add_child(mi)
	d.bnodes.append(mi)


func _pose(d: Dictionary) -> void:
	if d.node == null:
		return
	var piv: Node3D = d.piv
	var panel: MeshInstance3D = d.panel
	if d.broken:  # smashed in: flat on the floor inside
		piv.rotation.y = 0.0
		panel.rotation = Vector3(PI / 2.0, 0.0, 0.0)
		panel.position = Vector3(float(d.w) / 2.0, 0.04, -d.out * H / 2.0)
	else:
		piv.rotation.y = d.angle
	(d.cs as CollisionShape3D).disabled = not shut(d)


func _process(dt: float) -> void:
	if player == null:
		return
	var at: Vector3 = player.global_position
	t_show -= dt
	if t_show <= 0.0:
		t_show = 0.5
		for d in list:
			var near: bool = absf(d.pos.x - at.x) < SHOW and absf(d.pos.z - at.z) < SHOW
			if near and d.node == null:
				_build(d)
			elif not near and d.node != null and (absf(d.pos.x - at.x) > SHOW + 15.0 or absf(d.pos.z - at.z) > SHOW + 15.0):
				d.node.queue_free()
				d.node = null
	for d in list:
		if d.node == null or d.broken:
			continue
		var target: float = d.oa if d.open else 0.0
		if absf(d.angle - target) > 0.001:
			d.angle += (target - d.angle) * minf(1.0, dt * 10.0)
			_pose(d)
	if not act.is_empty():
		if player.global_position.distance_to(act.at) > 0.6 or not player.alive:
			_say("Stopped")
			act = {}
		else:
			act.t -= dt
			if act.has("door"):  # kicking or levering at it: you can see and hear each blow
				act.blow -= dt
				if act.blow <= 0.0:
					act.blow = 0.75
					player.body.play_once("Swing", 1.2)
					_snd("door_bang", act.door.pos, 0.7)
			if act.t <= 0.0:
				var f: Callable = act.done
				act = {}
				f.call()


# ---------- what you can do ----------

func _say(t: String) -> void:
	player.weapons._say(t)


func _start(text: String, sec: float, done: Callable) -> void:
	act = {"t": sec, "text": text, "at": player.global_position, "done": done}
	_say(text)


func _noise(r: float) -> void:
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm:
		zm.alert(player.global_position, r)


func hint() -> String:
	if not act.is_empty():
		return "%s... %d s" % [act.text, ceili(act.t)]
	if player.in_car != null or not player.alive:
		return ""
	var d = nearest()
	if d == null:
		return ""
	if quest != null and d.has("quest") and not quest.is_open_id(d.quest):
		return quest.lock_hint(d.quest)
	var pct := ""
	if d.nailed and not d.boards.is_empty():
		return "Nailed shut. Someone marked it: nothing left in there"
	if not d.boards.is_empty():
		return "Boarded up %d/%d   E   pry off   B   add board" % [d.boards.size(), MAX_BOARDS]
	if d.broken:
		return "Broken door   B   board it up   X   hang a new door"
	if d.sealed and not d.open:
		return "E   Unlock from inside" if _inside(d) else ("Locked   E   " + ("force it with the crowbar (2 s, loud)" if player.inv.count("crowbar") > 0 else "kick it in (3 s, very loud)"))
	if d.get("mine", false):
		pct = "   (your lock: L take it off)"
	elif not d.open and player.inv.count("lock") > 0:
		pct = "   L   fit your lock"
	return "E   %s door%s" % ["Close" if d.open else "Open", pct]


func use(d: Dictionary) -> void:
	if quest != null and d.has("quest") and not quest.is_open_id(d.quest):
		quest.try_lock(d.quest)
		return
	if d.nailed and not d.boards.is_empty() and not _inside(d):
		_say("Nailed shut with long nails by someone before you: nothing left in there")
		return
	if not d.boards.is_empty():
		_start("Prying off a board", 0.7 if player.inv.count("crowbar") > 0 else 2.0, func():
			_remove_board(d)
			_noise(18.0)
			if player.inv.fits("plank"):
				player.inv.give("plank")
				_say("+1 Wood plank")
			else:
				_say("The plank drops; backpack full"))
		return
	if d.broken:
		_say("This door is broken. B board it up")
		return
	if d.sealed and not d.open:
		_force(d)
		return
	if str(d.get("owner", "")) != "" and not d.open:
		var hm := get_tree().get_first_node_in_group("homes")
		var h = hm.by_door.get(d.id) if hm else null
		if h == null or not (h.rect as Rect2).has_point(Vector2(player.global_position.x, player.global_position.z)):
			var so := get_tree().get_first_node_in_group("social")
			if so:
				so.knock(d)  # someone else's lock: from outside you knock; from inside you just open it
			return
	toggle(d)


func toggle(d: Dictionary) -> bool:
	if d.broken or not d.boards.is_empty():
		return false
	if quest != null and d.has("quest") and not quest.is_open_id(d.quest):
		return false
	if d.open:  # nobody may stand in the doorway
		var people: Array = [player.global_position]
		var zm := get_tree().get_first_node_in_group("zombies")
		if zm:
			for z in zm.list:
				if z.alive and absf(z.position.x - d.pos.x) < 3.0 and absf(z.position.z - d.pos.z) < 3.0:
					people.append(z.position)
		for p in people:
			if _seg_d(p, d) < 0.4:
				_say("Something is in the way")
				return false
	d.open = not d.open
	changed[d.id] = true
	_pose(d)
	_snd("door_open" if d.open else "door_close", d.pos)
	return true


func _snd(n: String, at: Vector3, vol := 1.0) -> void:
	var sn := get_tree().get_first_node_in_group("sound")
	if sn:
		sn.play(n, at + Vector3(0, 1.2, 0), vol)


func _force(d: Dictionary) -> void:
	var done := func():
		var hs: Array = [d]
		if not _inside(d) and d.house != null:
			hs = []
			for o in list:
				if o.house == d.house and o.sealed:
					hs.append(o)
		for o in hs:
			o.sealed = false
			changed[o.id] = true
		if not d.open:
			d.open = true
			_pose(d)
	if _inside(d):
		done.call()
		_say("You turn the latch from inside")
		return
	var kicked := func():  # from outside it gives way: off its hinges (no lock fitted by a survivor: those hold)
		done.call()
		d.broken = true
		d.sealed = false
		changed[d.id] = true
		_snd("door_bang", d.pos, 1.6)
		if d.node != null:
			d.node.queue_free()
			d.node = null
	var bar: bool = player.inv.count("crowbar") > 0
	_noise(30.0 if bar else 45.0)
	_start("Forcing the lock with the crowbar (loud)" if bar else "Kicking the door in (very loud)", 2.0 if bar else 3.0, func():
		_noise(30.0 if bar else 45.0)
		kicked.call()
		_say("The door gives way. B board it up, X hang a new one"))
	act.door = d
	act.blow = 0.0


## A blast close by (boom.gd): boards splinter, the door may come off its hinges.
func blast(at: Vector3, r: float) -> void:
	for d in list:
		if d.broken or Vector2(d.pos.x - at.x, d.pos.z - at.z).length() > r * 0.8:
			continue
		var left: Array = []
		for b in d.boards:
			if b - 30.0 > 0.0:
				left.append(b - 30.0)
		d.boards = left
		if left.is_empty():
			d.nailed = false
		d.hp -= 14.0
		if d.hp <= 0.0:
			d.broken = true
			d.sealed = false
			_snd("door_bang", d.pos, 1.6)
		changed[d.id] = true
		if d.node != null:
			d.node.queue_free()
			d.node = null


## The fresh dead still remember door handles (zombies.js): a closed door between
## one and what it chases opens, unless it is locked, nailed or boarded.
func zombie_open(zp: Vector3, target: Vector2) -> void:
	var c := Vector2i(floori(zp.x / GRID), floori(zp.z / GRID))
	for d in grid.get(c, []):
		if d.open or d.broken or d.sealed or d.get("mine", false) or not d.boards.is_empty():
			continue
		if _seg_d(Vector3(zp.x, 0, zp.z), d) > 1.0:
			continue
		var n := Vector3(-_dir(d).z, 0, _dir(d).x)
		var s1: float = (Vector3(zp.x, 0, zp.z) - d.pos).dot(n)
		var s2: float = (Vector3(target.x, 0, target.y) - d.pos).dot(n)
		if s1 * s2 < 0.0:
			d.open = true
			changed[d.id] = true
			_snd("door_open", d.pos, 0.8)
			_pose(d)
		return


## L (main.js lockDoor): fit a padlock you carry on a shut door; only you have the
## key. L again with a screwdriver takes it off and gives it back.
func lock(d: Dictionary) -> void:
	if d.broken:
		_say("This door is broken")
		return
	if d.get("mine", false):
		if player.inv.count("screwdriver") <= 0:
			_say("You need a screwdriver to take the lock off")
			return
		_start("Taking the lock off", 1.5, func():
			d.mine = false
			changed[d.id] = true
			player.inv.give("lock")
			var hm := get_tree().get_first_node_in_group("homes")
			if hm:
				hm.on_unlock(d.id)
			_say("Lock taken off: back in your backpack"))
		return
	if not d.boards.is_empty() or d.sealed:
		_say("Open it up first")
		return
	if player.inv.count("lock") <= 0:
		_say("You need a lock (hardware stores, sheds)")
		return
	if d.open:
		_say("Close the door first")
		return
	_start("Fitting a lock", 2.5, func():
		if player.inv.count("lock") <= 0 or d.open:
			return
		player.inv.remove("lock", 1)
		d.mine = true
		changed[d.id] = true
		player.skills.gain("carpentry", 4)
		_say("Door locked. Only you have the key")
		var hm := get_tree().get_first_node_in_group("homes")
		if hm:
			hm.on_lock(d.id))


## X at a smashed door (main.js fixDoor): hang a new one (a hammer, 2 planks, nails).
func fix(d: Dictionary) -> void:
	var miss: Array = []
	for id in ["hammer", "nails"]:
		if player.inv.count(id) <= 0:
			miss.append(id)
	if player.inv.count("plank") < 2:
		miss.append("2 planks")
	if not miss.is_empty():
		_say("New door: you need " + ", ".join(miss))
		return
	var lv: int = player.skills.level("carpentry")
	_start("Hanging a new door", 6.0 - 0.6 * lv, func():
		if not d.broken or player.inv.count("plank") < 2 or player.inv.count("nails") <= 0:
			return
		player.inv.remove("plank", 2)
		player.inv.remove("nails", 1)
		d.broken = false
		d.open = false
		d.angle = 0.0
		d.hp = 25.0
		changed[d.id] = true
		if d.node != null:
			d.node.queue_free()
			d.node = null
		player.skills.gain("carpentry", 10)
		_say("New door hung. Close it, lock it (L)"))


func _remove_board(d: Dictionary) -> void:
	if d.boards.is_empty():
		return
	d.boards.pop_back()
	if d.node != null and not d.bnodes.is_empty():
		d.bnodes.pop_back().queue_free()
	if d.boards.is_empty():
		d.nailed = false
	changed[d.id] = true
	_pose(d)


func board_up() -> void:
	var d = nearest(1.8)
	if d == null or not (d.broken or not d.boards.is_empty() or not d.open):
		return
	if not (d.broken or not d.boards.is_empty()):
		_say("Zombies can't open closed doors. Board up the windows")
		return
	if d.boards.size() >= MAX_BOARDS:
		_say("No room for more boards")
		return
	var miss: Array = []
	for id in ["hammer", "plank", "nails"]:
		if player.inv.count(id) <= 0:
			miss.append(id)
	if not miss.is_empty():
		_say("You need: " + ", ".join(miss))
		return
	var clv: int = player.skills.level("carpentry")
	_start("Nailing a board", 3.0 - 0.35 * clv, func():
		if d.boards.size() >= MAX_BOARDS or player.inv.count("plank") <= 0 or player.inv.count("nails") <= 0:
			return
		player.inv.remove("plank", 1)
		player.inv.remove("nails", 1)
		var n := Vector3(-_dir(d).z, 0.0, _dir(d).x)
		d.out = 1.0 if n.dot(player.global_position - d.pos) > 0.0 else -1.0
		d.boards.append(12.0 + 6.0 * clv)
		player.skills.gain("carpentry", 6)
		if d.node != null:
			_board_mesh(d, d.boards.size() - 1)
		changed[d.id] = true
		_pose(d)
		_say("Board nailed (%d/%d)" % [d.boards.size(), MAX_BOARDS]))


func _input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo) or not player.alive or player.in_car != null:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var bp := get_tree().get_first_node_in_group("backpack")
	if bp and bp.visible:
		return
	if e.is_action_pressed("interact"):
		var fl := get_tree().get_first_node_in_group("floors")
		if fl and not fl.spot_here().is_empty():
			return  # standing at the stairs: E is for the stairs (floors.gd), not the door beside them
		var d = nearest()
		if d != null:
			get_viewport().set_input_as_handled()
			if act.is_empty():
				use(d)
	elif (e as InputEventKey).keycode == KEY_L:
		var d = nearest(1.8)
		if d != null and act.is_empty():
			get_viewport().set_input_as_handled()
			lock(d)
	elif (e as InputEventKey).keycode == KEY_X:
		var d = nearest(1.8)
		if d != null and d.broken and act.is_empty():
			get_viewport().set_input_as_handled()
			fix(d)
	elif (e as InputEventKey).keycode == KEY_B:
		var d = nearest(1.8)
		if d != null and act.is_empty():
			get_viewport().set_input_as_handled()
			board_up()


# ---------- saving: the doors you changed ----------

func save_state() -> Dictionary:
	var out := {}
	for id in changed:
		var d: Dictionary = by_id[id]
		out[id] = [1 if d.open else 0, 1 if d.broken else 0, d.boards.size(), 1 if d.sealed else 0, 1 if d.nailed else 0, d.out, 1 if d.get("mine", false) else 0]
	return out


func load_state(s: Dictionary) -> void:
	for id in s:
		if not by_id.has(id):
			continue
		var d: Dictionary = by_id[id]
		var v: Array = s[id]
		d.open = int(v[0]) == 1
		d.broken = int(v[1]) == 1
		d.boards = []
		for i in range(int(v[2])):
			d.boards.append(12.0)
		d.sealed = int(v[3]) == 1
		d.nailed = int(v[4]) == 1
		d.out = float(v[5])
		d.mine = v.size() > 6 and int(v[6]) == 1
		d.angle = d.oa if d.open else 0.0
		changed[id] = true


## Test hook (--doors): the nearest door, opened and shut; a locked one forced.
func _test() -> void:
	var at: Vector3 = player.global_position
	var best = null
	var bd := 1e9
	var counts := {"open": 0, "locked": 0, "nailed": 0}
	for d in list:
		if d.sealed:
			counts.locked += 1
		elif d.nailed:
			counts.nailed += 1
		elif d.open:
			counts.open += 1
		var dd: float = d.pos.distance_to(at)
		if dd < bd and not d.nailed and not d.sealed and not d.broken:
			bd = dd
			best = d
	print("DOORS states ", counts)
	if best == null:
		return
	var n := Vector3(-_dir(best).z, 0.0, _dir(best).x)
	player.global_position = (_a(best) + _b(best)) / 2.0 + n * 1.0 + Vector3(0, 0.1, 0)
	player.yaw = atan2(n.x, n.z)
	await get_tree().create_timer(1.0).timeout
	print("DOORS nearest ", best.id, " at ", snappedf(bd, 0.1), " m, hint: ", hint())
	var was: bool = best.open
	use(best)
	print("DOORS toggled: ", was, " -> ", best.open, " blocks zombies: ", shut_at((_a(best).x + _b(best).x) / 2.0, (_a(best).z + _b(best).z) / 2.0, 0.0))
	await get_tree().create_timer(1.0).timeout
