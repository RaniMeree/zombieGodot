extends Node3D
## Chapter 1, "The Broadcast" (the browser game's story.js and sites.js): the places
## outside the City and the story's special scenes.
##  - The army base south of the City (a fenced compound, its gate padlocked until you
##    have Col. Reed's key, the base office and the armoury, both walk-in).
##  - The helipad north of the City: three wrecked helicopters and the blue one,
##    G-HELI, that could fly again with a fuse, the ignition key, a charged battery and
##    the flight manual.
##  - The rockslide on the City end of the Farm Village bridge (dynamite and a lighter
##    clear it) and Farm Village's tripped substation (fenced yard, transformers, the
##    control hut with the switch panel).
##  - The scenes: the radio broadcast, the substation's switch panel, the battery
##    charger (hold the garage for two minutes while it charges), the rockslide, the
##    cockpit (install the battery, start the engine, hold the pad for a minute) and the
##    flight out, which ends in the crash: you come to in Hometown's stadium (chapter 2).
## The rockslide, the substation and the gates only count while you play the chapter.

const WT = preload("res://scripts/world_tiles.gd")
const BROADCAST := "...krrsh... This is an emergency broadcast... Evacuation helicopters are waiting at the City helipad. All survivors, make your way there. ...This message will repeat...\n\nThe City has fallen. The helipad is by the north army camp. Army engineers at the south road base hold the dynamite for the west road.\n\nThe army has sealed the roads east and north. The bridges are down."
const PART_NAMES := {"c1_fuse": "fuse", "c1_ignkey": "ignition key", "battery": "charged battery", "c1_manual": "flight manual"}
const ROCK := Vector2(-2555.5, 1217.5)  # the bridge end the rocks block (story.js west)
const PAD := Vector2(-2172.0, 1562.0)
const WAKE := Vector2(100.0, -80.0)  # Hometown's stadium

var player
var quest
var spots := {}  # pickup id -> Godot position (y: the top of what it sits on)
var gates := []  # {lock, body, look}
var rocks: Node3D
var subst: Node3D
var def := {}  # a defence: {t, pos, r, label, done, spawn, show}
var flight := {}  # the flight out: {t}
var mats := {}

var ui: CanvasLayer
var panel: PanelContainer
var panel_box: VBoxContainer
var black: ColorRect
var line: Label
var gear_state := {}


func setup(p, q) -> void:
	player = p
	quest = q
	for k in ["concrete", "fence", "metal", "army", "olive", "burnt", "blue", "white", "rock", "wood", "green", "glass", "yellow"]:
		mats[k] = StandardMaterial3D.new()
	mats.concrete.albedo_color = Color(0.5, 0.5, 0.48)
	mats.fence.albedo_color = Color(0.55, 0.57, 0.58, 0.22)
	mats.fence.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mats.fence.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats.metal.albedo_color = Color(0.45, 0.47, 0.49)
	mats.metal.metallic = 0.5
	mats.army.albedo_color = Color(0.36, 0.38, 0.3)
	mats.olive.albedo_color = Color(0.3, 0.33, 0.2)
	mats.burnt.albedo_color = Color(0.08, 0.075, 0.07)
	mats.blue.albedo_color = Color(0.12, 0.3, 0.62)
	mats.white.albedo_color = Color(0.85, 0.85, 0.82)
	mats.rock.albedo_color = Color(0.42, 0.39, 0.35)
	mats.wood.albedo_color = Color(0.4, 0.3, 0.2)
	mats.green.albedo_color = Color(0.25, 0.33, 0.27)
	mats.glass.albedo_color = Color(0.2, 0.25, 0.3, 0.6)
	mats.glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mats.yellow.albedo_color = Color(0.85, 0.7, 0.1)
	_base()
	_helipad()
	_rockslide()
	_substation()
	_ui()
	if "--story" in OS.get_cmdline_user_args():
		get_tree().create_timer(8.0).timeout.connect(_test)


func in_chapter() -> bool:
	return quest.ch == 1


func _g(x: float, z: float, y := 0.0) -> Vector3:
	var v := WT.to_godot(x, z)
	v.y = y
	return v


func _say(t: String) -> void:
	player.weapons._say(t)


# ---------- building blocks ----------

func _box(parent: Node3D, at: Vector3, size: Vector3, m: Material, collide := true, yaw := 0.0, tilt := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	mi.rotation = Vector3(tilt.x, yaw, tilt.z)
	parent.add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		mi.add_child(sb)
	return mi


func _cyl(parent: Node3D, at: Vector3, r: float, h: float, m: Material, collide := true) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	mi.mesh = cm
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = r
		sh.height = h
		cs.shape = sh
		sb.add_child(cs)
		mi.add_child(sb)


func _label(parent: Node3D, text: String, at: Vector3, yaw: float, size := 90) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.005
	l.position = at
	l.rotation.y = yaw
	l.modulate = Color(0.92, 0.9, 0.82)
	parent.add_child(l)


## A chain-link fence along a line (old coordinates), posts every 3 m, with gaps.
func _fence(parent: Node3D, a: Vector2, b: Vector2, gaps: Array = [], h := 2.4) -> void:
	var L := a.distance_to(b)
	var dir := (b - a) / L
	var cuts: Array = [[0.0, L]]
	for gp in gaps:
		var nc: Array = []
		for c in cuts:
			if gp[1] <= c[0] or gp[0] >= c[1]:
				nc.append(c)
			else:
				if gp[0] > c[0]:
					nc.append([c[0], gp[0]])
				if gp[1] < c[1]:
					nc.append([gp[1], c[1]])
		cuts = nc
	for c in cuts:
		var m: Vector2 = a + dir * ((float(c[0]) + float(c[1])) / 2.0)
		var len: float = c[1] - c[0]
		var yaw := -atan2(dir.y, dir.x)
		var at := _g(m.x, m.y, h / 2.0)
		_box(parent, at, Vector3(len, h, 0.04), mats.fence, true, yaw)
		var s: float = c[0]
		while s <= c[1] + 0.01:
			var pp: Vector2 = a + dir * s
			_box(parent, _g(pp.x, pp.y, h / 2.0 + 0.05), Vector3(0.07, h + 0.1, 0.07), mats.metal, false)
			s += 3.0


## A small walk-in building (old x0, z0, w, d), its door on the max-z side at `door` along x.
func _hut(parent: Node3D, x0: float, z0: float, w: float, d: float, door: float, wall: Material, sign_text: String) -> void:
	var h := 3.0
	var t := 0.2
	var c := _g(x0 + w / 2.0, z0 + d / 2.0)
	# Godot z = old z - 1163, so old max-z is Godot max-z (the door side)
	_box(parent, Vector3(c.x, h / 2.0, c.z - d / 2.0 + t / 2.0), Vector3(w, h, t), wall)
	_box(parent, Vector3(c.x - w / 2.0 + t / 2.0, h / 2.0, c.z), Vector3(t, h, d), wall)
	_box(parent, Vector3(c.x + w / 2.0 - t / 2.0, h / 2.0, c.z), Vector3(t, h, d), wall)
	var left := door - 0.6
	var right := w - door - 0.6
	_box(parent, Vector3(c.x - w / 2.0 + left / 2.0, h / 2.0, c.z + d / 2.0 - t / 2.0), Vector3(left, h, t), wall)
	_box(parent, Vector3(c.x + w / 2.0 - right / 2.0, h / 2.0, c.z + d / 2.0 - t / 2.0), Vector3(right, h, t), wall)
	_box(parent, Vector3(c.x - w / 2.0 + door, 2.6, c.z + d / 2.0 - t / 2.0), Vector3(1.2, 0.8, t), wall)
	_box(parent, Vector3(c.x, h + 0.1, c.z), Vector3(w + 0.3, 0.2, d + 0.3), mats.concrete)
	_box(parent, Vector3(c.x, 0.03, c.z), Vector3(w - 0.4, 0.06, d - 0.4), mats.concrete, false)
	var lt := OmniLight3D.new()
	lt.light_color = Color(0.9, 0.95, 1.0)
	lt.light_energy = 0.6
	lt.omni_range = maxf(w, d)
	lt.position = Vector3(c.x, h - 0.3, c.z)
	parent.add_child(lt)
	if sign_text != "":
		_label(parent, sign_text, Vector3(c.x - w / 2.0 + door, 3.4, c.z + d / 2.0 + 0.05), 0.0, 80)


func _desk_at(parent: Node3D, at: Vector3, col: Material) -> float:
	_box(parent, at + Vector3(0, 0.38, 0), Vector3(1.6, 0.76, 0.8), col)
	return 0.78


# ---------- the places ----------

func _base() -> void:
	var n := Node3D.new()
	n.name = "ArmyBase"
	add_child(n)
	# the compound (sites.js base), the gate on its north side
	var x0 := -1967.0
	var z0 := 745.0
	var x1 := -1911.0
	var z1 := 789.0
	_box(n, _g((x0 + x1) / 2.0, (z0 + z1) / 2.0, 0.02), Vector3(x1 - x0, 0.04, z1 - z0), mats.concrete, false)
	_fence(n, Vector2(x0, z0), Vector2(x1, z0))
	_fence(n, Vector2(x0, z0), Vector2(x0, z1))
	_fence(n, Vector2(x1, z0), Vector2(x1, z1))
	_fence(n, Vector2(x0, z1), Vector2(x1, z1), [[22.0, 28.0]])
	var gate := _box(n, _g(-1942.0, 789.0, 1.2), Vector3(6.0, 2.4, 0.1), mats.army)
	_box(gate, Vector3(0, 0.1, 0.08), Vector3(0.25, 0.3, 0.12), mats.metal, false)  # the padlock
	gates.append({"lock": "c1_base", "node": gate})
	_label(n, "ARMY BASE - NO ENTRY", _g(-1942.0, 789.6, 2.9), 0.0, 110)
	# the base office (Col. Reed's desk note, the road-clearance dynamite) and the armoury
	_hut(n, -1960.0, 770.0, 12.0, 8.0, 3.0, mats.army, "BASE OFFICE")
	var oc := _g(-1954.0, 774.0)
	_desk_at(n, oc + Vector3(-2.0, 0, -1.5), mats.wood)
	_box(n, oc + Vector3(-2.0, 1.0, -1.8), Vector3(0.5, 0.36, 0.06), mats.burnt, false)  # the colonel's screen
	spots["c1_office"] = oc + Vector3(-2.0, 0.78, -1.4)
	_box(n, oc + Vector3(3.0, 0.3, -2.0), Vector3(1.0, 0.6, 0.6), mats.olive)  # the crate
	spots["c1_dynamite"] = oc + Vector3(3.0, 0.6, -2.0)
	_hut(n, -1925.0, 770.0, 10.0, 8.0, 3.0, mats.army, "ARMOURY")
	var ac := _g(-1920.0, 774.0)
	_box(n, ac + Vector3(2.0, 1.0, -3.4), Vector3(2.4, 2.0, 0.6), mats.green)  # the locker
	spots["c1_armoury"] = ac + Vector3(2.0, 1.0, -2.9)
	for k in range(3):
		_box(n, ac + Vector3(-3.0 + k * 1.1, 0.25, -3.2), Vector3(0.9, 0.5, 0.5), mats.olive)
	spots["c1_gate_base"] = _g(-1942.0, 790.9, 0.9)
	# sandbags and a watch post by the gate
	for k in range(6):
		_box(n, _g(-1948.0 - k * 0.8, 790.2, 0.25), Vector3(0.75, 0.5, 0.45), mats.army)


func _heli(parent: Node3D, at: Vector3, kind: String) -> void:
	var g := Node3D.new()
	g.position = at
	parent.add_child(g)
	var m: Material = mats.blue if kind == "ok" else mats.burnt if kind == "burnt" else mats.white
	match kind:
		"crashed":
			g.rotation = Vector3(0, 0.6, 1.35)  # on its side
			g.position.y += 0.9
		"smashed":
			g.rotation = Vector3(0.12, -0.3, 0.08)
	_box(g, Vector3(0, 1.2, 0), Vector3(2.0, 1.8, 3.6), m)
	_box(g, Vector3(0, 1.4, -2.0), Vector3(1.6, 1.3, 0.6), mats.glass, false)
	_box(g, Vector3(0, 1.5, 3.8), Vector3(0.35, 0.4, 4.4), m, false)  # the tail boom
	if kind != "burnt":
		_box(g, Vector3(0, 2.1, 5.9), Vector3(0.1, 1.2, 0.6), m, false)
	for s in [-0.8, 0.8]:
		_box(g, Vector3(s, 0.15, 0), Vector3(0.1, 0.1, 3.4), mats.metal, false)  # the skids
	if kind == "ok" or kind == "burnt":
		_box(g, Vector3(0, 2.25, 0), Vector3(0.25, 0.3, 0.25), mats.metal, false)
		for k in range(2):
			_box(g, Vector3(0, 2.42, 0), Vector3(9.0, 0.06, 0.3), mats.burnt if kind == "burnt" else mats.metal, false, k * PI / 2.0 + 0.4)
	if kind == "ok":
		g.name = "padHeli"
		_label(g, "G-HELI", Vector3(1.02, 1.3, 0.5), PI / 2.0, 70)


func _helipad() -> void:
	var n := Node3D.new()
	n.name = "Helipad"
	add_child(n)
	var c := _g(PAD.x, PAD.y)
	_box(n, c + Vector3(0, 0.03, 0), Vector3(66.0, 0.06, 26.0), mats.concrete, false)
	for x in [-2196.0, -2180.0, -2164.0, -2148.0]:
		var hc := _g(x, PAD.y)
		_cyl(n, hc + Vector3(0, 0.065, 0), 5.5, 0.01, mats.yellow, false)
		_cyl(n, hc + Vector3(0, 0.07, 0), 5.2, 0.01, mats.concrete, false)
		_box(n, hc + Vector3(0, 0.075, 0), Vector3(0.6, 0.01, 4.0), mats.yellow, false)
	_heli(n, _g(-2196.0, PAD.y), "burnt")
	_heli(n, _g(-2180.0, PAD.y), "crashed")
	_heli(n, _g(-2164.0, PAD.y), "smashed")
	_heli(n, _g(-2148.0, PAD.y), "ok")
	spots["c1_heli"] = _g(-2148.0, PAD.y, 1.0)
	# the pilots' table with the logbook
	var tc := _g(-2170.0, 1549.0)
	_box(n, tc + Vector3(0, 0.38, 0), Vector3(1.4, 0.76, 0.8), mats.wood)
	spots["c1_log"] = tc + Vector3(0, 0.78, 0)
	_label(n, "HELIPAD - CITY TOURS", _g(PAD.x, PAD.y - 13.5, 1.6), PI, 120)
	_fence(n, Vector2(PAD.x - 34.0, PAD.y + 14.0), Vector2(PAD.x + 34.0, PAD.y + 14.0), [[30.0, 38.0]])


func _rockslide() -> void:
	rocks = Node3D.new()
	rocks.name = "Rockslide"
	add_child(rocks)
	var c := _g(ROCK.x, ROCK.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = 26
	for k in range(26):
		var s := rng.randf_range(1.2, 3.4)
		_box(rocks, c + Vector3(rng.randf_range(-14.0, 14.0), s * 0.4, rng.randf_range(-9.0, 9.0)), Vector3(s, s * 0.8, s * 0.9), mats.rock, false, rng.randf() * TAU, Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3)))
	var wall := _box(rocks, c + Vector3(0, 2.0, 0), Vector3(32.0, 4.0, 22.0), mats.rock, true)
	wall.visible = false
	gates.append({"lock": "c1_rock", "node": rocks, "body": wall})
	spots["c1_rock"] = _g(-2535.5, ROCK.y, 0.9)


func _substation() -> void:
	subst = Node3D.new()
	subst.name = "Substation"
	add_child(subst)
	var sx := -3638.0
	var sz := 1530.0
	_box(subst, _g(sx, sz, 0.02), Vector3(16.0, 0.04, 10.0), mats.concrete, false)
	_fence(subst, Vector2(sx - 8.0, sz - 5.0), Vector2(sx + 8.0, sz - 5.0))
	_fence(subst, Vector2(sx - 8.0, sz - 5.0), Vector2(sx - 8.0, sz + 5.0))
	_fence(subst, Vector2(sx + 8.0, sz - 5.0), Vector2(sx + 8.0, sz + 5.0))
	_fence(subst, Vector2(sx - 8.0, sz + 5.0), Vector2(sx + 8.0, sz + 5.0), [[9.5, 15.5]])
	for dx in [-5.0, -1.5]:  # two transformers
		_box(subst, _g(sx + dx, sz - 1.5, 1.1), Vector3(2.4, 2.2, 1.8), mats.green)
		for k in range(3):
			_cyl(subst, _g(sx + dx - 0.7 + k * 0.7, sz - 1.5, 2.6), 0.08, 0.8, mats.white, false)
	# the control hut, open at the front (HUT: SUB + (5, 3.5))
	var hc := _g(sx + 5.0, sz + 3.5)
	_box(subst, hc + Vector3(0, 1.3, -1.6), Vector3(5.0, 2.6, 0.15), mats.concrete)
	_box(subst, hc + Vector3(-2.5, 1.3, 0), Vector3(0.15, 2.6, 3.2), mats.concrete)
	_box(subst, hc + Vector3(2.5, 1.3, 0), Vector3(0.15, 2.6, 3.2), mats.concrete)
	_box(subst, hc + Vector3(0, 2.65, 0), Vector3(5.3, 0.15, 3.5), mats.metal, false)
	_box(subst, _g(-3633.0, 1535.05 - 0.4, 1.0), Vector3(1.8, 2.0, 0.4), mats.metal)  # the switch panel
	spots["c1_feeders"] = _g(-3633.0, 1535.05, 1.0)
	_box(subst, _g(-3635.0, 1533.9, 0.38), Vector3(1.2, 0.76, 0.6), mats.wood)
	spots["c1_sub_book"] = _g(-3635.0, 1533.9, 0.78)
	_box(subst, _g(-3630.9, 1534.8 - 0.3, 1.4), Vector3(0.8, 0.6, 0.04), mats.wood, false)
	spots["c1_sub_log"] = _g(-3630.9, 1534.8, 1.2)
	_label(subst, "DANGER OF DEATH - 11 kV", _g(sx, sz + 5.1, 1.8), 0.0, 70)


# ---------- every frame ----------

func _process(dt: float) -> void:
	if player == null:
		return
	for gt in gates:
		var shut: bool = in_chapter() and not quest.is_open_id(gt.lock)
		if gt.lock == "c1_rock":
			gt.node.visible = shut
			(gt.body.get_child(0).get_child(0) as CollisionShape3D).disabled = not shut
		else:
			gt.node.visible = shut
			(gt.node.get_child(0).get_child(0) as CollisionShape3D).disabled = not shut
	subst.visible = in_chapter()
	if not def.is_empty():
		_defend(dt)
	if not flight.is_empty():
		_fly(dt)
	if intro_t >= 0.0:
		_intro_tick(dt)


func _defend(dt: float) -> void:
	if not player.alive:
		def = {}
		return
	var d: float = Vector2(player.global_position.x - def.pos.x, player.global_position.z - def.pos.z).length()
	if d < def.r:
		def.t -= dt
	def.spawn -= dt
	var zm := get_tree().get_first_node_in_group("zombies")
	if def.spawn <= 0.0 and zm:
		def.spawn = 9.0
		zm.spawn(3, def.pos.x, def.pos.z, 22.0, Rect2(def.pos.x - 55.0, def.pos.z - 55.0, 110.0, 110.0))
		zm.alert(def.pos, 90.0)
	def.show -= dt
	if def.show <= 0.0:
		def.show = 0.5
		var s := maxi(0, ceili(def.t))
		_say("%s: %d:%02d. Hold on!" % [def.label, s / 60, s % 60] if d < def.r else "%s: paused. Get back!" % def.label)
	if def.t <= 0.0:
		var f: Callable = def.done
		def = {}
		f.call()


func defend(sec: float, at: Vector3, label: String, done: Callable) -> void:
	def = {"t": sec, "pos": at, "r": 35.0, "label": label, "done": done, "spawn": 0.0, "show": 0.0}
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm:
		zm.alert(at, 140.0)


# ---------- the scenes ----------

func special(fn: String, p: Dictionary, done: Callable) -> void:
	match fn:
		"radio":
			_card("Emergency broadcast", BROADCAST, [["Leave radio", func():
				_close()
				if not quest.have.has(p.id):
					done.call()]])
		"feeders":
			_feeders(done)
		"charger":
			if player.inv.count("fuel") <= 0:
				_say("The charger runs off a generator, and it's dry. Find a can of fuel")
				return
			player.inv.remove("fuel", 1)
			_say("You fill the generator. It coughs, then roars. Every zombie in the village heard that")
			defend(120.0, player.global_position, "Charging the battery", func():
				quest.have["battery"] = true
				player.inv.give("helibat")
				_say("The charger reads FULL. The G-HELI battery is charged and ready to be installed (in your backpack)")
				done.call())
		"rock":
			if not quest.have.has("c1_lighter") and player.inv.count("lighter") <= 0:
				_say("The dynamite is packed, but you have nothing to light the fuse. Find a lighter")
				return
			quest._start("Packing the dynamite into the rocks", 3.0, func():
				_say("You light the fuse. RUN!")
				get_tree().create_timer(5.0).timeout.connect(func():
					var bm := get_tree().get_first_node_in_group("boom")
					var c := _g(ROCK.x, ROCK.y, 0.0)
					if bm:
						bm.blast(c, 2.2)
						get_tree().create_timer(0.22).timeout.connect(func(): bm.blast(c + Vector3(3, 0, -2), 1.6))
						get_tree().create_timer(0.45).timeout.connect(func(): bm.blast(c + Vector3(-3, 0, 2), 1.6))
					quest.open["c1_rock"] = true
					_say("The road west is open. Farm Village is out that way")
					done.call()))
		"heli":
			cockpit(p, done, "")
		"levers":
			_say("The winding house's levers: the colliery gate is gone, nothing to start here")
		_:
			_say("Nothing happens")


func _missing() -> Array:
	var out: Array = []
	for id in PART_NAMES:
		if id == "battery":
			if not quest.have.has("inst_battery") and player.inv.count("helibat") <= 0:
				out.append(PART_NAMES[id])
		elif not quest.have.has(id):
			out.append(PART_NAMES[id])
	return out


func cockpit(p: Dictionary, done: Callable, note: String) -> void:
	var h := func(id): return quest.have.has(id)
	var bat_in: bool = quest.have.has("inst_battery")
	var bat_pack: bool = quest.have.has("battery") and player.inv.count("helibat") > 0 and not bat_in
	var rows := [
		["BATTERY", ["INSTALLED  24.6 V", "ok"] if bat_in else (["CHARGED, NOT FITTED", "warn"] if bat_pack else (["AT VILLAGE GARAGE (LOGBOOK)", "bad"] if h.call("c1_log") else ["NO BATTERY, SEE LOGBOOK", "bad"]))],
		["MAIN BUS FUSE F3", ["OK", "ok"] if h.call("c1_fuse") else ["OPEN / MISSING", "bad"]],
		["IGNITION", ["KEY IN", "ok"] if h.call("c1_ignkey") else ["NO KEY", "bad"]],
		["START CHECKLIST", ["FLIGHT MANUAL OPEN", "ok"] if h.call("c1_manual") else ["NO MANUAL ON BOARD", "warn"]],
		["FUEL", ["64 %", "ok"]],
		["ROTOR / AIRFRAME", ["NO FAULT", "ok"]],
	]
	var ready := true
	var t := ""
	for r in rows:
		t += "%-20s %s\n" % [r[0], r[1][0]]
		if r[1][1] != "ok":
			ready = false
	var title := "SYSTEM STATUS: " + ("READY TO START" if ready else "NO START")
	if note != "":
		t = note + "\n\n" + t
	var buttons: Array = []
	if bat_pack:
		buttons.append(["E  Install the battery", func():
			_close()
			quest._start("Installing the battery: into the bay, clamps down, leads on", 4.0, func():
				quest.have["inst_battery"] = true
				player.inv.remove("helibat", 99)
				cockpit(p, done, "BATTERY INSTALLED  BUS 24.6 V  CHARGE OK"))])
	elif ready:
		buttons.append(["E  Start the engine", func():
			_close()
			quest._start("Fitting the fuse and the key, going through the checklist", 6.0, func():
				_say("The engine whines up. It needs a minute to warm. Hold the pad!")
				defend(60.0, spots.c1_heli, "Engine warming", func():
					done.call()
					take_off()))])
	buttons.append(["Esc  Climb out", func(): _close()])
	_card(title, t, buttons, true)


## The opening of chapter 1 (intro.js): the owner's recordings (assets/intro) with
## their words as subtitles, each line on its cue; a missing recording runs on its own
## timing. Black at first, then your hotel room through the dark. Esc, Space or Enter skips.
const SHOTS := [
	{"file": "n_a", "seg": [0.0, 7.3], "cues": [0.1, 3.46], "black": true, "lines": ["Thirty-one days since it started.", "I've been hiding in this hotel. Surviving."]},
	{"file": "n_a", "seg": [7.3, 18.52], "cues": [8.1, 10.82, 16.64], "black": true, "lines": ["By day they wander the streets.", "At night, a new kind comes. Faster. Hungrier.", "Every night there are more of them."]},
	{"file": "narr_3", "lines": ["The radio still plays the same message."]},
	{"file": "radio", "cues": [0.1, 2.6, 6.2, 8.9], "lines": ["...krrsh... This is an emergency broadcast...", "Evacuation helicopters are waiting at the City helipad.", "All survivors, make your way there.", "...This message will repeat..."]},
	{"file": "n_b", "cues": [0.06, 2.78, 5.82, 7.92], "lines": ["It's been repeating for a month.", "Nobody has come.", "The food is gone.", "I have to get out."]},
]
var intro_t := -1.0
var shot := -1
var shot_len := 0.0
var shot_start := 0.0
var voice: AudioStreamPlayer


func intro() -> void:
	intro_t = 0.0
	shot = -1
	black.visible = true
	black.color = Color(0, 0, 0, 1)
	line.visible = true
	line.text = ""
	player.set_physics_process(false)
	if voice == null:
		voice = AudioStreamPlayer.new()
		add_child(voice)
	_next_shot()


func _next_shot() -> void:
	shot += 1
	intro_t = 0.0
	voice.stop()
	if shot >= SHOTS.size():
		_intro_end()
		return
	var sh: Dictionary = SHOTS[shot]
	var path := ProjectSettings.globalize_path("res://assets/intro/%s.mp3" % sh.file)
	var seg: Array = sh.get("seg", [])
	var start: float = float(seg[0]) if not seg.is_empty() else 0.0
	if FileAccess.file_exists("res://assets/intro/%s.mp3" % sh.file):
		voice.stream = AudioStreamMP3.load_from_file(path)
		voice.play(start)
		var end: float = float(seg[1]) if not seg.is_empty() else voice.stream.get_length()
		shot_len = end - start + 0.8
	else:
		shot_len = 3.2 * sh.lines.size() + 0.6
	shot_start = start


func _intro_tick(dt: float) -> void:
	intro_t += dt
	var sh: Dictionary = SHOTS[shot]
	var cues: Array = sh.get("cues", [])
	var k := 0
	for i in range(sh.lines.size()):
		var at: float = (float(cues[i]) - shot_start) if i < cues.size() else i * 3.2
		if intro_t >= at:
			k = i
	line.text = sh.lines[k]
	black.color.a = 1.0 if sh.get("black", false) else move_toward(black.color.a, 0.55, dt * 0.5)
	if intro_t >= shot_len:
		_next_shot()


func _intro_end() -> void:
	intro_t = -1.0
	if voice:
		voice.stop()
	black.visible = false
	line.visible = false
	player.set_physics_process(true)
	_say("Chapter 1: The Broadcast. The radio on the table: E. J opens your journal")


## The flight out and the crash: black bars and words, then you come to in Hometown.
func take_off() -> void:
	flight = {"t": 0.0, "said": 0}
	black.visible = true
	black.color = Color(0, 0, 0, 0)
	line.visible = true
	player.set_physics_process(false)


func _fly(dt: float) -> void:
	flight.t += dt
	var t: float = flight.t
	var lines := [[0.0, "The rotor beats faster. The pad drops away beneath you."], [4.0, "The City turns below: fires, the dead in the streets, the river."], [9.0, "A warning horn. The engine coughs. Smoke in the cabin."], [13.0, "The ground spins up to meet you."]]
	for l in lines:
		if t >= l[0]:
			line.text = l[1]
	var heli := find_child("padHeli", true, false) as Node3D
	if heli and t < 12.0:
		heli.position.y += dt * 4.0
		heli.rotation.y += dt * 0.15
	black.color.a = clampf((t - 11.0) / 2.0, 0.0, 1.0)
	if t > 15.0 and flight.said == 0:
		flight.said = 1
		_wake()
	if t > 19.0:
		black.color.a = clampf(1.0 - (t - 19.0) / 2.0, 0.0, 1.0)
	if t > 21.5:
		flight = {}
		black.visible = false
		line.visible = false


func _wake() -> void:
	player.global_position = WT.to_godot(WAKE.x, WAKE.y) + Vector3(0, 0.6, 0)
	player.hp = minf(player.hp, 45.0)
	player.set_physics_process(true)
	quest.ch = 2
	quest.attach()
	line.text = "Voices. Hands pulling you out of the wreck. A stadium. Hometown."
	var heli := find_child("padHeli", true, false) as Node3D
	if heli:  # the wreck in the stadium, on its side
		heli.get_parent().remove_child(heli)
		add_child(heli)
		heli.global_position = WT.to_godot(WAKE.x + 6.0, WAKE.y + 4.0)
		heli.rotation = Vector3(0.2, 1.1, 1.3)


## The substation's switch panel (story.js feeders): it starts as it tripped, MAIN off
## and all four feeders still on. Closing MAIN with a feeder on, or F3 (the faulty
## cable) with MAIN on: BANG, MAIN trips, the dead come. Done: MAIN, F1, F2, F4 on.
func _feeders(done: Callable) -> void:
	gear_state = {"MAIN": false, "F1": true, "F2": true, "F3": true, "F4": true}
	_draw_feeders(done, "")


func _draw_feeders(done: Callable, msg: String) -> void:
	var names := {"MAIN": "INCOMER", "F1": "CHURCH ST", "F2": "HIGH ST", "F3": "MILL LANE  (FAULT: DO NOT CLOSE)", "F4": "FARM RD"}
	var buttons: Array = []
	for k in ["MAIN", "F1", "F2", "F3", "F4"]:
		buttons.append(["%s  %s   [%s]" % [k, names[k], "ON" if gear_state[k] else "off"], func(): _flip(k, done)])
	buttons.append(["Close the door", func(): _close()])
	var load := 0
	if gear_state.MAIN:
		for k in ["F1", "F2", "F3", "F4"]:
			if gear_state[k]:
				load += 1
	_card("VILLAGE SUBSTATION FV-2   11 kV / 400 V", ("" if msg == "" else msg + "\n\n") + "VOLTS %s     AMPS %d" % ["11 kV" if gear_state.MAIN else "0", load * 40], buttons, true)


func _flip(k: String, done: Callable) -> void:
	if gear_state[k]:
		gear_state[k] = false
		_draw_feeders(done, "")
		return
	if k == "MAIN":
		for f in ["F1", "F2", "F3", "F4"]:
			if gear_state[f]:
				_bang("Too much load at once.", done)
				return
		gear_state.MAIN = true
		_draw_feeders(done, "")
		return
	gear_state[k] = true
	if not gear_state.MAIN:
		_draw_feeders(done, "")
		return
	if k == "F3":
		_bang("Sparks pour out of the Mill Lane cable.", done)
		return
	if gear_state.F1 and gear_state.F2 and gear_state.F4 and not gear_state.F3:
		_close()
		_say("The transformers hum. Street lights flicker on across Farm Village. The garage shutter has power")
		done.call()
		return
	_draw_feeders(done, "")


func _bang(why: String, done: Callable) -> void:
	gear_state.MAIN = false
	_say("BANG! " + why + " The MAIN breaker trips")
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm:
		zm.alert(player.global_position, 40.0)
	_draw_feeders(done, "BANG! " + why + " The MAIN breaker trips")


# ---------- the panel ----------

func _ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 7
	add_child(ui)
	black = ColorRect.new()
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.color = Color(0, 0, 0, 0)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black.visible = false
	ui.add_child(black)
	line = Label.new()
	line.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	line.position.y = -120
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_font_size_override("font_size", 22)
	line.add_theme_color_override("font_color", Color(0.93, 0.89, 0.8))
	line.add_theme_color_override("font_outline_color", Color.BLACK)
	line.add_theme_constant_override("outline_size", 6)
	line.visible = false
	ui.add_child(line)
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.08, 0.08, 0.95)
	sb.border_color = Color(0.53, 0.53, 0.46)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(560, 200)
	panel.visible = false
	ui.add_child(panel)
	panel_box = VBoxContainer.new()
	panel.add_child(panel_box)


var card_keys := {}


func _card(title: String, text: String, buttons: Array, mono := false) -> void:
	for c in panel_box.get_children():
		c.queue_free()
	card_keys.clear()
	var tl := Label.new()
	tl.text = title
	tl.add_theme_font_size_override("font_size", 21)
	panel_box.add_child(tl)
	var bl := Label.new()
	bl.text = text
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD
	bl.custom_minimum_size = Vector2(520, 0)
	if mono:
		var f := SystemFont.new()
		f.font_names = ["Consolas", "Courier New", "monospace"]
		bl.add_theme_font_override("font", f)
		bl.add_theme_color_override("font_color", Color(0.55, 1.0, 0.7))
	panel_box.add_child(bl)
	for b in buttons:
		var btn := Button.new()
		btn.text = b[0]
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(b[1])
		panel_box.add_child(btn)
		if str(b[0]).begins_with("E "):
			card_keys[KEY_E] = b[1]
		if str(b[0]).begins_with("Esc") or b[0] == "Leave radio" or b[0] == "Close the door":
			card_keys[KEY_ESCAPE] = b[1]
	panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().process_frame
	var vp := get_viewport().get_visible_rect().size
	panel.position = (vp - panel.size) / 2.0


func _close() -> void:
	panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(e: InputEvent) -> void:
	if intro_t >= 0.0 and e is InputEventKey and e.pressed and (e as InputEventKey).keycode in [KEY_ESCAPE, KEY_SPACE, KEY_ENTER]:
		_intro_end()
		get_viewport().set_input_as_handled()
		return
	if panel.visible and e is InputEventKey and e.pressed and not e.echo:
		var k := (e as InputEventKey).keycode
		if card_keys.has(k):
			(card_keys[k] as Callable).call()
		get_viewport().set_input_as_handled()


func _q(id: String):
	for q in quest.placed:
		if q.p.id == id:
			return q
	return null


func _test() -> void:
	print("STORY chapter ", quest.ch, "  spots ", spots.size(), "  gate shut: ", not (gates[0].node.get_child(0).get_child(0) as CollisionShape3D).disabled)
	quest.have["key_base"] = true
	quest.take(_q("c1_gate_base"))
	await get_tree().physics_frame
	await get_tree().process_frame
	print("STORY gate open: ", quest.is_open_id("c1_base"), "  collision off: ", (gates[0].node.get_child(0).get_child(0) as CollisionShape3D).disabled)
	# the armoury locker: code 5826
	var n0: int = player.inv.count("rpg")
	quest.take(_q("c1_armoury"))
	quest._pad_enter("5826")
	quest.close_card(true)
	print("STORY armoury: rocket launcher +", player.inv.count("rpg") - n0, "  rockets ", player.inv.count("rocket"))
	# the substation: wrong order bangs, the right one gives power
	var powered := [false]
	_feeders(func(): powered[0] = true)
	_flip("MAIN", func(): powered[0] = true)
	print("STORY MAIN with feeders on trips: ", not gear_state.MAIN)
	for k in ["F1", "F2", "F3", "F4"]:
		_flip(k, func(): powered[0] = true)
	_flip("MAIN", func(): powered[0] = true)
	for k in ["F1", "F2", "F4"]:
		_flip(k, func(): powered[0] = true)
	print("STORY substation powered: ", powered[0])
	# the cockpit: everything found, the battery charged
	for id in ["c1_fuse", "c1_ignkey", "c1_manual", "battery"]:
		quest.have[id] = true
	player.inv.give("helibat")
	print("STORY missing before the battery goes in: ", _missing())
	cockpit(_q("c1_heli").p, func(): pass, "")
	print("STORY cockpit buttons: ", card_keys.keys())
	_close()
