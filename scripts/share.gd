extends Node
## One shared world online (share.js): four times a second what changed near you
## (35 m) goes to the server, and what the others changed is put into your world.
## Doors (open, broken, boards, locks), windows (glass, boards), what is left in
## the places people searched, piles on the ground, felled trees, and cars: whoever
## drives one sends where it is ten times a second and the others see it glide there.
##
## Keys start with "g" (gd:<door>, gw:<window>, gc:<place>, gp:<pile>, gv:<car>,
## gT:<tree>) so they never mix with the browser game's objects on a shared server:
## the two games keep their state in different shapes.

const NEAR := 35.0
const EVERY := 0.25

var net
var player
var known := {}  # key -> JSON of the state last sent or received
var t := 0.0
var tc := 0.0
var pile_n := 0
var live_piles := {}
var pending := {}  # key -> pile spot seen near you last time


func setup(n, p) -> void:
	net = n
	player = p
	net.event.connect(_on_event)


func _sys(g: String) -> Node:
	return get_tree().get_first_node_in_group(g)


func _on_event(m: Dictionary) -> void:
	match str(m.get("t", "")):
		"hi":
			known.clear()
			var objs = m.get("objs", {})
			if objs is Dictionary:
				pending = objs  # put in once the world round you is built
		"w":
			apply(str(m.k), m.get("v"))


func _send(k: String, v) -> void:
	var s := JSON.stringify(v)
	if known.get(k, "") == s:
		return
	known[k] = s
	net.send({"t": "w", "k": k, "v": v})


static func _near(a: Vector3, b: Vector3) -> bool:
	return absf(a.x - b.x) < NEAR and absf(a.z - b.z) < NEAR


# ---------- keys ----------

static func place_key(s: Dictionary) -> String:
	return "gc%d,%d,%d" % [roundi(s.pos.x * 10.0), roundi(s.pos.z * 10.0), roundi(s.pos.y)]


# ---------- what goes out ----------

func _process(dt: float) -> void:
	if net == null or not net.online() or player == null:
		return
	if not pending.is_empty() and _sys("doors") and _sys("loot") and _sys("trees"):
		var objs := pending
		pending = {}
		for k in objs:
			apply(str(k), objs[k])
	var cr := _sys("cars")
	if cr:  # cars someone else drives: glide to where their game says
		var k := minf(1.0, dt * 10.0)
		for c in cr.list:
			if c.has("tx") and int(c.get("dr", 0)) != 0 and int(c.dr) != net.id:
				c.x = lerpf(float(c.x), float(c.tx), k)
				c.z = lerpf(float(c.z), float(c.tz), k)
				c.rot = lerp_angle(float(c.rot), float(c.trot), k)
				if c.node != null:
					cr._place(c)
	tc -= dt
	if tc <= 0.0 and cr and cr.drive != null:
		tc = 0.1
		var c: Dictionary = cr.drive
		c.dr = net.id
		_send("gv" + str(c.id), _car_state(c))
	t -= dt
	if t > 0.0:
		return
	t = EVERY
	var at: Vector3 = player.global_position
	var dr := _sys("doors")
	if dr:
		var st: Dictionary = dr.save_state()
		for id in st:
			if _near(dr.by_id[id].pos, at):
				var arr: Array = (st[id] as Array).duplicate()
				arr.append(str(net.my_name) if int(arr[6]) == 1 else str(dr.by_id[id].get("owner", "")))
				_send("gd" + str(id), arr)
	var wn := _sys("windows")
	if wn:
		var st: Dictionary = wn.save_state()
		var by := {}
		for w in wn.list:
			if st.has(w.id) and _near(w.pos, at):
				_send("gw" + str(w.id), st[w.id])
	if cr:
		for c in cr.list:
			if c != cr.drive and _near(Vector3(float(c.x), 0, float(c.z)), at) and (c.get("touched", false) or c.box.items != null or c.trunk.items != null):
				if int(c.get("dr", 0)) == 0 or int(c.dr) == net.id:
					c.dr = 0
					_send("gv" + str(c.id), _car_state(c))
	var lt := _sys("loot")
	if lt:
		var seen := {}
		var cand: Array = lt.spots.duplicate()
		var cell := Vector2i(floori(at.x / lt.GCELL), floori(at.z / lt.GCELL))
		for i in range(-5, 6):
			for j in range(-5, 6):
				cand.append_array(lt.grid.get(Vector2i(cell.x + i, cell.y + j), []))
		for s in cand:
			if not _near(s.pos, at) or s.kind == "bed":
				continue
			if s.kind == "pile":
				if not s.has("net"):
					pile_n += 1
					s["net"] = "gp%d_%s%d" % [net.id, String.num_int64(Time.get_ticks_msec(), 36), pile_n]
				seen[s.net] = true
				live_piles[s.net] = s
				_send(s.net, {"x": snappedf(s.pos.x, 0.01), "z": snappedf(s.pos.z, 0.01), "y": snappedf(s.pos.y, 0.01), "n": s.label, "i": s.items})
			elif s.items is Dictionary:
				_send(place_key(s), s.items)
		for k in live_piles.keys():  # piles emptied near you: gone for everyone
			var s: Dictionary = live_piles[k]
			if seen.has(k) or not _near(s.pos, at):
				continue
			live_piles.erase(k)
			known.erase(k)
			net.send({"t": "w", "k": k, "v": null})
	var hm := _sys("homes")
	if hm:  # cleared buildings and homes near you
		for h in hm.list:
			if (h.claimed or h.owner != "") and absf(h.rect.position.x - at.x) < NEAR and absf(h.rect.position.y - at.z) < NEAR:
				_send("gh" + str(h.key), [1 if h.claimed else 0, str(h.owner)])
	var tr := _sys("trees")
	if tr:
		for f in tr.felled:
			var key := "gT%s,%s" % [f[0], f[1]]
			if not known.has(key):
				_send(key, 1)


func _car_state(c: Dictionary) -> Dictionary:
	return {"x": snappedf(float(c.x), 0.01), "z": snappedf(float(c.z), 0.01), "r": snappedf(float(c.rot), 0.001), "sp": snappedf(float(c.speed), 0.1),
		"f": snappedf(float(c.fuel), 0.01), "hp": roundi(float(c.hp)), "fl": int(c.flat), "bt": int(c.dead), "en": int(c.eng), "dr": int(c.get("dr", 0)),
		"i": c.box.items, "t": c.trunk.items}


# ---------- what comes in ----------

func apply(k: String, v) -> void:
	if k.length() < 3 or k[0] != "g":
		return  # the browser game's objects: not ours
	var kind := k[1]
	var id := k.substr(2)
	match kind:
		"d":
			var dr := _sys("doors")
			if dr and v is Array and dr.by_id.has(id):
				var arr: Array = (v as Array).duplicate()
				var owner: String = str(arr[7]) if arr.size() > 7 else ""
				if owner != str(net.my_name) and arr.size() > 6:
					arr[6] = 0  # someone else's lock: not yours
				dr.load_state({id: arr})
				var d: Dictionary = dr.by_id[id]
				d.owner = "" if owner == str(net.my_name) else owner
				if d.node != null:
					d.node.queue_free()
					d.node = null
					dr._build(d)
		"w":
			var wn := _sys("windows")
			if wn and v is Array:
				wn.load_state({id: v})
				for w in wn.list:
					if w.id == id and w.node != null:
						wn._rebuild(w)
		"v":
			var cr := _sys("cars")
			if cr == null or not v is Dictionary:
				return
			for c in cr.list:
				if str(c.id) != id:
					continue
				if c == cr.drive:  # the car you drive: your game is the truth
					return
				c.fuel = float(v.f)
				c.hp = float(v.hp)
				c.flat = int(v.fl)
				c.dead = int(v.bt)
				c.eng = int(v.en)
				c.box.items = _ints(v.get("i"))
				c.trunk.items = _ints(v.get("t"))
				c.touched = true
				c.dr = int(v.get("dr", 0))
				if c.dr != 0 and c.dr != net.id:
					c.tx = float(v.x)
					c.tz = float(v.z)
					c.trot = float(v.r)
				else:
					c.x = float(v.x)
					c.z = float(v.z)
					c.rot = float(v.r)
					c.speed = 0.0
					if c.node != null:
						cr._place(c)
		"c":
			var lt := _sys("loot")
			if lt == null or not v is Dictionary:
				return
			var p := id.split(",")
			if p.size() < 3:
				return
			var at := Vector3(float(p[0]) / 10.0, float(p[2]), float(p[1]) / 10.0)
			for s in lt.spots + lt.grid.get(Vector2i(floori(at.x / lt.GCELL), floori(at.z / lt.GCELL)), []):
				if s.kind != "pile" and place_key(s) == k:
					s.items = _ints(v)
					break
		"p":
			var lt := _sys("loot")
			if lt == null:
				return
			var mine = null
			for s in lt.spots:
				if s.get("net", "") == k:
					mine = s
			if v == null or not v is Dictionary or (v.i as Dictionary).is_empty():
				if mine != null:
					mine.items.clear()
					lt._draw_pile(mine)
				live_piles.erase(k)
			else:
				if mine == null:
					mine = lt.add_pile(Vector3(float(v.x), float(v.get("y", 0.0)), float(v.z)), str(v.n), _ints(v.i))
					mine["net"] = k
				else:
					mine.items = _ints(v.i)
					lt._draw_pile(mine)
				live_piles[k] = mine
		"h":
			var hm := _sys("homes")
			if hm and v is Array and hm.by_key.has(id):
				var h: Dictionary = hm.by_key[id]
				if int(v[0]) == 1:
					h.claimed = true
				if h.owner != hm.me:
					h.owner = str(v[1])
		"T":
			var tr := _sys("trees")
			var xz := id.split(",")
			if tr and xz.size() == 2:
				var f := [float(xz[0]), float(xz[1])]
				for g in tr.felled:
					if is_equal_approx(float(g[0]), f[0]) and is_equal_approx(float(g[1]), f[1]):
						return
				tr.felled.append(f)
				for h in tr._holders():
					tr._fold(h, Vector2(f[0], f[1]), 1.0)
				tr._scan()
	if v != null:
		known[k] = JSON.stringify(v)


## JSON brings counts back as floats: make them whole again (null stays null: never searched).
static func _ints(d):
	if not d is Dictionary:
		return null
	var out := {}
	for k in d:
		out[str(k)] = int(d[k])
	return out


# ---------- test (--sharetest=1 then --sharetest=2, the local relay running) ----------

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sharetest="):
			get_tree().create_timer(14.0).timeout.connect(_test.bind(int(a.substr(12))))


func _test(step: int) -> void:
	var dr := _sys("doors")
	var lt := _sys("loot")
	print("SHARE online ", net.online(), " id ", net.id)
	var d = dr.nearest(40.0)
	if d == null:
		var bd := 1e9
		for q in dr.list:
			var dd: float = q.pos.distance_to(player.global_position)
			if dd < bd and not q.sealed:
				bd = dd
				d = q
	if step == 1:
		d.open = not d.open
		d.angle = d.oa if d.open else 0.0
		dr.changed[d.id] = true
		player.inv.give("canned", 2)
		lt.drop("canned", 2)
		await get_tree().create_timer(1.5).timeout
		var f := FileAccess.open("user://sharetest.json", FileAccess.WRITE)
		f.store_string(JSON.stringify({"door": d.id, "open": d.open}))
		f.close()
		print("SHARE sent door ", d.id, " open ", d.open, "  piles known ", live_piles.size())
	else:
		var want = JSON.parse_string(FileAccess.get_file_as_string("user://sharetest.json"))
		var d2: Dictionary = dr.by_id[want.door]
		var piles := 0
		for s in lt.spots:
			if s.kind == "pile" and s.has("net"):
				piles += 1
		print("SHARE door ", want.door, " open here ", d2.open, " (sent ", want.open, ")  shared piles here ", piles)
