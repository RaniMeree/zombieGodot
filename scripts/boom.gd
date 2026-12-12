extends Node3D
const FX := preload("res://scripts/fx.gd")
## Explosives (the browser game's boom.js): thrown molotovs (fire on the ground),
## pipe bombs (a blast), dynamite (a 2.5 s fuse, the biggest blast you can throw),
## hand grenades (land, roll, go off) and timer bombs (beep, pull the horde in,
## then blow). Very loud: every blast calls the dead from 90 m. Blasts tear the
## close ones apart and knock the rest down, hurt you and animals, splinter boards,
## blow doors in, shatter windows and dent cars. Zombies walking through flames
## catch fire, burn for about 6 s and can light up others they bump into.
## Hold one (Q or the backpack) and click: it lands where you aim, 14 m at most.

const WT = preload("res://scripts/world_tiles.gd")
const R_BLAST := 5.0
const R_FIRE := 2.3
const FIRE_TIME := 8.0
const TIMER := 8.0
const MAX_THROW := 14.0
const KINDS := ["molotov", "pipebomb", "dynamite", "grenade", "timerbomb"]
const NAMES := {"molotov": "Molotov", "pipebomb": "Pipe bomb", "dynamite": "Dynamite", "grenade": "Hand grenade", "timerbomb": "Timer bomb"}
const LIGHT := {"molotov": true, "pipebomb": true, "dynamite": true}

var player
var live: Array = []  # things flying, fuses, fires, timers, flashes, smoke
var burning: Array = []  # zombies on fire
var ring: MeshInstance3D
var mats := {}


func setup(p) -> void:
	player = p
	for k in ["flame", "flame2", "smoke", "scorch", "ball", "ring"]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mats[k] = m
	mats.flame.albedo_color = Color(1.0, 0.48, 0.1, 0.85)
	mats.flame2.albedo_color = Color(1.0, 0.76, 0.23, 0.85)
	mats.smoke.albedo_color = Color(0.23, 0.22, 0.21, 0.55)
	mats.smoke.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mats.scorch.albedo_color = Color(0.08, 0.07, 0.05, 0.7)
	mats.ball.albedo_color = Color(1.0, 0.7, 0.28, 1.0)
	mats.ring.albedo_color = Color(1.0, 0.83, 0.42, 0.8)
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.45
	tm.outer_radius = 0.6
	tm.rings = 28
	tm.ring_segments = 4
	ring.mesh = tm
	ring.scale = Vector3(1, 0.05, 1)
	ring.material_override = mats.ring
	ring.visible = false
	add_child(ring)
	if "--boom" in OS.get_cmdline_user_args():
		get_tree().create_timer(5.0).timeout.connect(_test)
	if "--fxshot" in OS.get_cmdline_user_args():
		get_tree().create_timer(7.0).timeout.connect(_fx_shot)
	if "--tanks" in OS.get_cmdline_user_args():
		get_tree().create_timer(9.0).timeout.connect(_test_tanks)


static func is_throw(id: String) -> bool:
	return id in KINDS


# ---------- what it looks like ----------

static func _m(c: Color, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


static func _cyl(g: Node3D, r: float, h: float, c: Color, y: float, x := 0.0, z := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 10
	mi.mesh = cm
	mi.material_override = _m(c)
	mi.position = Vector3(x, y, z)
	g.add_child(mi)
	return mi


## The thing in your hand and in the air (boom.js throwMesh).
static func throw_mesh(id: String) -> Node3D:
	var g := Node3D.new()
	g.name = id
	match id:
		"molotov":
			_cyl(g, 0.043, 0.2, Color("#3f6a3a"), 0.1)
			_cyl(g, 0.017, 0.08, Color("#3f6a3a"), 0.24)
			_cyl(g, 0.02, 0.08, Color("#d8cfb8"), 0.31)  # the rag
		"pipebomb":
			_cyl(g, 0.035, 0.22, Color("#6a6e72"), 0.1)
			_cyl(g, 0.045, 0.03, Color("#4a4e52"), 0.22)
			_cyl(g, 0.045, 0.03, Color("#4a4e52"), -0.0)
			_cyl(g, 0.004, 0.08, Color("#e8dcb0"), 0.27)
		"dynamite":
			for p in [Vector2(-0.03, 0), Vector2(0.03, 0), Vector2(0, 0.045)]:
				_cyl(g, 0.028, 0.24, Color("#b3261e"), 0.12, p.x, p.y)
			_cyl(g, 0.062, 0.03, Color("#2a2a2a"), 0.12)
			_cyl(g, 0.004, 0.09, Color("#e8dcb0"), 0.28)
		"grenade":
			var s := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.05
			sm.height = 0.125
			s.mesh = sm
			s.material_override = _m(Color("#4a5a32"))
			s.position.y = 0.06
			g.add_child(s)
			_cyl(g, 0.02, 0.035, Color("#7a7a70"), 0.135)
		_:
			_cyl(g, 0.035, 0.22, Color("#6a6e72"), 0.1)
			var b := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.1, 0.08, 0.04)
			b.mesh = bm
			b.material_override = _m(Color("#b83a2a"))
			b.position.y = 0.12
			g.add_child(b)
	return g


func _say(t: String) -> void:
	player.weapons._say(t)


func _noise(at: Vector3, r: float) -> void:
	var bd := get_tree().get_first_node_in_group("birds")
	if bd:
		bd.noise(at, r)
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm:
		zm.alert(at, r)


# ---------- making (the backpack: Make) ----------

const AMMO_IDS := ["ammo9", "shells", "ammo556"]

## A molotov (bottle, rag, fuel can), a pipe bomb (a pipe and 6 rounds of any ammo,
## emptied for the powder), a timer bomb (an alarm clock and a pipe bomb), or a fur
## coat (3 hides and a sewing kit).
func make(id: String) -> void:
	var inv = player.inv
	var out: String = str(preload("res://scripts/items.gd").item(id).get("make", ""))
	var need: Array = []
	match out:
		"molotov":
			for k in ["rag", "fuel"]:
				if inv.count(k) <= 0:
					need.append(k)
		"pipebomb":
			var ammo := 0
			for k in AMMO_IDS:
				ammo += inv.count(k)
			if ammo < 6:
				need.append("6 rounds of any ammo (you have %d)" % ammo)
		"timerbomb":
			if inv.count("pipebomb") <= 0:
				need.append("pipe bomb")
		"furcoat":
			if inv.count("hide") < 3:
				need.append("3 animal hides (you have %d)" % inv.count("hide"))
			if inv.count("sewing") <= 0:
				need.append("sewing kit")
		_:
			return
	if not need.is_empty():
		_say("To make a %s you need: %s" % [out, ", ".join(need)])
		return
	match out:
		"molotov":
			inv.remove(id, 1)
			inv.remove("rag", 1)
			inv.remove("fuel", 1)
		"pipebomb":
			inv.remove(id, 1)
			var n := 6
			for k in AMMO_IDS:
				var take: int = mini(n, inv.count(k))
				if take > 0:
					inv.remove(k, take)
					n -= take
		"timerbomb":
			inv.remove(id, 1)
			inv.remove("pipebomb", 1)
		"furcoat":
			inv.remove("hide", 3)
			inv.remove("sewing", 1)
	inv.give(out)
	_say(("%s ready. Q to hold it, click to throw. Very loud: they all come" % NAMES[out]) if NAMES.has(out) else "Fur coat ready: the warmest thing you can wear")


# ---------- throwing ----------

## Where the throw would land: where you aim on the ground, 14 m at most.
func target() -> Vector3:
	var cam: Camera3D = player.cam
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 60.0, 1)
	q.exclude = [player.get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	var at: Vector3 = r.position if not r.is_empty() else from + dir * 30.0
	if r.is_empty() and dir.y < -0.01:  # the ground plane
		at = from + dir * ((player.global_position.y - from.y) / dir.y)
	var p: Vector3 = player.global_position
	var d := Vector2(at.x - p.x, at.z - p.z)
	if d.length() > MAX_THROW:
		d = d.normalized() * MAX_THROW
	return Vector3(p.x + d.x, p.y, p.z + d.y)


func show_ring(holding: bool) -> void:
	ring.visible = holding and player.alive and player.in_car == null
	if ring.visible:
		ring.global_position = target() + Vector3(0, 0.05, 0)


## Click with a throwable in hand. Returns false (and says why) when it can't go.
func throw_it(id: String) -> bool:
	if not player.alive or player.in_car != null or player.inv.count(id) <= 0:
		return false
	if LIGHT.has(id) and player.inv.count("lighter") <= 0:
		_say("You need a lighter to light it")
		return false
	var t := target()
	player.inv.remove(id, 1)
	if LIGHT.has(id):
		_snd("fuse")
	if player.body and player.body.has_method("play_once"):
		player.body.play_once("Swing", 0.6)
	# it leaves the hand at the top of the swing, not before the arm moves
	get_tree().create_timer(0.28).timeout.connect(func():
		if not is_instance_valid(player):
			return
		var mesh := throw_mesh(id)
		add_child(mesh)
		var from: Vector3 = player.body.hand.global_position if player.body and player.body.hand else player.global_position + Vector3(0, 1.6, 0)
		mesh.global_position = from
		var d := Vector2(t.x - from.x, t.z - from.z).length()
		live.append({"kind": "fly", "id": id, "mesh": mesh, "from": from, "to": t, "t": 0.0, "dur": 0.35 + d * 0.045, "h": 1.2 + d * 0.15})
		_snd("whoosh", from, 0.6))
	_noise(player.global_position, 6.0)
	return true


# ---------- rockets (the rocket launcher) ----------

func launch_rocket(from: Vector3, dir: Vector3, rng: float) -> void:
	var g := Node3D.new()
	add_child(g)
	g.global_position = from
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.045
	cm.bottom_radius = 0.045
	cm.height = 0.5
	body.mesh = cm
	body.material_override = _m(Color("#4a5a32"))
	body.rotation.x = PI / 2.0
	g.add_child(body)
	var fl := _flame(g, 0.25, 0.4)
	fl.rotation.x = -PI / 2.0
	fl.position.z = 0.4
	g.look_at(from + dir, Vector3.UP)
	live.append({"kind": "rocket", "mesh": g, "dir": dir.normalized(), "go": 0.0, "range": rng, "t": 0.0, "puff": 0.0})


func _rocket(o: Dictionary, dt: float) -> void:
	var step: float = 38.0 * dt
	var from: Vector3 = o.mesh.global_position
	var to: Vector3 = from + o.dir * step
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 4)
	q.exclude = [player.get_rid()]
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	o.go += step
	var hit: bool = not r.is_empty() or o.go > o.range or to.y < player.global_position.y - 2.0
	if not r.is_empty():
		to = r.position
	o.mesh.global_position = to
	o.puff -= dt
	if o.puff <= 0.0:
		o.puff = 0.05
		_smoke(to - o.dir * 0.5, 0.0)
	if hit:
		live.erase(o)
		o.mesh.queue_free()
		var wns := get_tree().get_first_node_in_group("windows")
		if wns:
			wns.blast(to, 1.5)
		blast(Vector3(to.x, player.global_position.y if absf(to.y - player.global_position.y) < 3.0 else to.y, to.z), 1.4)


# ---------- what happens where it lands ----------

func _snd(name: String, at := Vector3.INF, vol := 1.0) -> void:
	var s := get_tree().get_first_node_in_group("sound")
	if s:
		s.play(name, at, vol)


func blast(at: Vector3, power := 1.0) -> void:
	_snd("boom", at, 2.5 * power)
	_tank_chain(at, 3.0 * power)
	var r := R_BLAST * power
	# A fireball, a flash, a black mark on the ground and smoke rising for a while.
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radial_segments = 14
	sm.rings = 8
	ball.mesh = sm
	var bm: StandardMaterial3D = mats.ball.duplicate()
	ball.material_override = bm
	add_child(ball)
	ball.global_position = at + Vector3(0, 0.8, 0)
	ball.visible = false  # the particles below are the fireball now (fx.gd); this only times the flash
	FX.explosion(self, at, r)
	var light := OmniLight3D.new()
	light.light_color = Color("#ffb347")
	light.omni_range = 30.0
	light.light_energy = 12.0
	add_child(light)
	light.global_position = at + Vector3(0, 2, 0)
	live.append({"kind": "ball", "mesh": ball, "light": light, "t": 0.0, "r": r})
	var mark := FX.scorch(self, at, r, get_world_3d().direct_space_state)  # none from a burst in the air
	if mark:
		live.append({"kind": "mark", "mesh": mark, "t": 0.0})
	var you: Vector3 = player.global_position
	_noise(at, 90.0)
	# Zombies: close ones are torn apart, further ones knocked down hard.
	var zm := get_tree().get_first_node_in_group("zombies")
	var kills := 0
	if zm:
		for z in zm.list.duplicate():
			if not z.alive or z.lv != 0:
				continue
			var dv := Vector2(z.position.x - at.x, z.position.z - at.z)
			var d := dv.length()
			if d > r:
				continue
			var dmg := 99.0 if d < r * 0.55 else 1.0 + 3.0 * (1.0 - d / r)
			zm.wound(z, dmg, dv.normalized() if d > 0.01 else Vector2(1, 0), 12.0, "")
			if not z.alive:
				kills += 1
	if kills > 0:
		player.skills.gain("strength", kills)
	var an := get_tree().get_first_node_in_group("animals")
	if an:
		an.blast(at, r)
	# You: right on top of it kills.
	if player.alive and player.in_car == null:
		var d := Vector2(you.x - at.x, you.z - at.z).length()
		if d < r and absf(you.y - at.y) < 3.0:
			player.lose(110.0 if d < r * 0.35 else 15.0 + 70.0 * (1.0 - d / r))
	for g in ["doors", "windows", "build"]:
		var n := get_tree().get_first_node_in_group(g)
		if n:
			n.blast(at, r)
	var cr := get_tree().get_first_node_in_group("cars")
	if cr and cr.world:
		for c in cr.list:
			var cp: Vector3 = cr.world.to_global(Vector3(float(c.x), 0, float(c.z)))
			var d := Vector2(cp.x - at.x, cp.z - at.z).length()
			if d < r + 1.5:
				c.hp = maxf(0.0, float(c.hp) - 40.0 * (1.0 - d / (r + 1.5)))


func _smoke(at: Vector3, delay: float) -> void:
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(_smoke.bind(at, 0.0))
		return
	var s := FX.smoke_column(0.8)
	s.one_shot = true
	s.amount = 3
	s.explosiveness = 0.6
	add_child(s)
	s.global_position = at
	s.emitting = true
	get_tree().create_timer(s.lifetime + 0.5).timeout.connect(s.queue_free)


func _flame(parent: Node3D, w: float, h: float) -> Node3D:
	var f := FX.flame(w, h)  # licking particle flames (fx.gd), not cones
	parent.add_child(f)
	f.emitting = true
	return f


func fire_at(at: Vector3) -> void:
	var g := Node3D.new()
	add_child(g)
	g.global_position = at
	var flames: Array = []
	for i in range(9):
		var a := randf() * TAU
		var rr := randf() * R_FIRE * 0.8
		var f := _flame(g, 0.8 + randf() * 0.4, 1.1 + randf() * 0.6)
		f.position = Vector3(cos(a) * rr, 0.45, sin(a) * rr)
		flames.append(f)
	var light := OmniLight3D.new()
	light.light_color = Color("#ff8a2a")
	light.omni_range = 14.0
	light.light_energy = 4.0
	g.add_child(light)
	light.position.y = 1.2
	var col := FX.smoke_column(1.2)
	g.add_child(col)
	col.position.y = 1.5
	col.emitting = true
	_noise(at, 25.0)
	live.append({"kind": "fire", "g": g, "flames": flames, "light": light, "at": at, "t": 0.0, "tick": 0.0})


func ignite(z) -> void:
	if not z.alive:
		return
	if z.get_meta("burn", 0.0) > 0.0:
		z.set_meta("burn", 6.0)
		return
	var g := Node3D.new()
	z.add_child(g)
	for i in range(5):
		var f := _flame(g, 0.5, 0.75)
		f.position = Vector3(randf_range(-0.15, 0.15), 0.4 + i * 0.3, randf_range(-0.15, 0.15))
	z.set_meta("burn", 6.0)
	z.set_meta("burn_tick", 0.0)
	z.set_meta("burn_fx", g)
	burning.append(z)


func _burn(dt: float) -> void:
	var zm := get_tree().get_first_node_in_group("zombies")
	for z in burning.duplicate():
		var left: float = z.get_meta("burn") - dt
		z.set_meta("burn", left)
		var fx: Node3D = z.get_meta("burn_fx")
		if is_instance_valid(fx):
			fx.scale = Vector3(1, 0.35 if (z.crawler or not z.alive) else 1.0, 1)
		var tick: float = z.get_meta("burn_tick") - dt
		if z.alive and tick <= 0.0 and zm:
			tick = 0.5
			zm.wound(z, 0.3, Vector2.ZERO, 0.0, "")
			for o in zm.list:
				if o != z and o.alive and o.get_meta("burn", 0.0) <= 0.0 and o.position.distance_to(z.position) < 0.8 and randf() < 0.3:
					ignite(o)
			if not z.alive:
				left = minf(left, 2.5)
				z.set_meta("burn", left)
		z.set_meta("burn_tick", tick)
		if left <= 0.0 or not is_instance_valid(z) or not z.is_inside_tree():
			if is_instance_valid(fx):
				fx.queue_free()
			if is_instance_valid(z):
				z.set_meta("burn", 0.0)
			burning.erase(z)


func _process(dt: float) -> void:
	if player == null:
		return
	show_ring(BOOM_HELD())
	_burn(dt)
	_tanks_tick(dt)
	for o in live.duplicate():
		o.t += dt
		match o.kind:
			"fly":
				var k := minf(1.0, o.t / o.dur)
				var p: Vector3 = (o.from as Vector3).lerp(o.to, k)
				p.y = lerpf(o.from.y, o.to.y + 0.05, k) + sin(k * PI) * o.h
				o.mesh.global_position = p
				o.mesh.rotation.x += dt * 9.0
				if k >= 1.0:
					live.erase(o)
					match o.id:
						"dynamite":
							_land(o, "dyn")
						"grenade":
							_land(o, "nade")
						"molotov":
							o.mesh.queue_free()
							fire_at(o.to)
						"pipebomb":
							o.mesh.queue_free()
							blast(o.to)
						_:
							_land(o, "timer")
			"rocket":
				_rocket(o, dt)
			"dyn":
				if o.t > 2.5:
					live.erase(o)
					o.mesh.queue_free()
					blast(o.to, 1.6)
			"nade":
				if o.t < 0.4:
					var step: Vector3 = (o.to - o.from) * Vector3(1, 0, 1) * ((0.4 - o.t) * 3.0 * dt * 0.08)
					o.mesh.global_position += step
					o.mesh.rotation.y += dt * 8.0
				if o.t > 1.4:
					live.erase(o)
					var at: Vector3 = o.mesh.global_position
					o.mesh.queue_free()
					blast(at, 1.05)
			"timer":
				o.beep -= dt
				if o.beep <= 0.0:
					o.beep = maxf(0.2, 1.0 - o.t / TIMER)
					_noise(o.to, 45.0)
					_snd("beep", o.mesh.global_position, 1.5)
				if o.t > TIMER:
					live.erase(o)
					o.mesh.queue_free()
					blast(o.to, 1.15)
			"ball":
				var k: float = o.t / 0.6
				o.mesh.scale = Vector3.ONE * (0.5 + o.r * 0.55 * minf(1.0, k * 2.0))
				(o.mesh.material_override as StandardMaterial3D).albedo_color.a = maxf(0.0, 1.0 - k)
				o.light.light_energy = maxf(0.0, 12.0 * (1.0 - k * 1.6))
				if k >= 1.0:
					live.erase(o)
					o.mesh.queue_free()
					o.light.queue_free()
			"smoke":
				if o.t < 0.0:
					continue
				o.mesh.visible = true
				o.mesh.position.y += o.vy * dt
				o.mesh.scale *= 1.0 + dt * 0.35
				(o.mesh.material_override as StandardMaterial3D).albedo_color.a = maxf(0.0, 0.55 * (1.0 - o.t / 4.0))
				if o.t > 4.0:
					live.erase(o)
					o.mesh.queue_free()
			"mark":
				if o.t > 90.0:
					live.erase(o)
					o.mesh.queue_free()
			"fire":
				if randf() < dt * 2.5:
					_smoke(o.at + Vector3(randf_range(-1, 1), 1.0, randf_range(-1, 1)), 0.0)
				o.light.light_energy = 3.0 + randf() * 2.0
				for f in o.flames:
					f.scale.y = 0.8 + randf() * 0.4
				o.tick -= dt
				if o.tick <= 0.0:
					o.tick = 0.25
					var zm := get_tree().get_first_node_in_group("zombies")
					if zm:
						for z in zm.list:
							if z.alive and Vector2(z.position.x - o.at.x, z.position.z - o.at.z).length() < R_FIRE:
								ignite(z)
								zm.wound(z, 0.35, Vector2.ZERO, 0.0, "")
					var you: Vector3 = player.global_position
					if player.alive and player.in_car == null and Vector2(you.x - o.at.x, you.z - o.at.z).length() < R_FIRE and absf(you.y - o.at.y) < 2.0:
						player.lose(3.0)
				if o.t > FIRE_TIME - 1.0:
					for f in o.flames:
						f.scale *= maxf(0.05, FIRE_TIME - o.t)
				if o.t > FIRE_TIME:
					live.erase(o)
					o.g.queue_free()


func _land(o: Dictionary, kind: String) -> void:
	o.kind = kind
	o.t = 0.0
	o.beep = 0.0
	o.mesh.global_position = o.to + Vector3(0, 0.04, 0)
	o.mesh.rotation = Vector3(0, randf() * TAU, PI / 2.0)
	live.append(o)
	_noise(o.to, 20.0)


func BOOM_HELD() -> bool:
	return player.weapons != null and is_throw(player.weapons.current)


func _test() -> void:
	var p: Vector3 = player.global_position
	var zm := get_tree().get_first_node_in_group("zombies")
	var at := p + Vector3(0, 0, -8)
	var bd := 1e9
	if zm:
		for z in zm.list:
			if z.alive and z.lv == 0 and z.position.distance_to(p) < bd:
				bd = z.position.distance_to(p)
				at = Vector3(z.position.x, p.y, z.position.z)
	var near := 0
	if zm:
		for z in zm.list:
			if z.alive and Vector2(z.position.x - at.x, z.position.z - at.z).length() < R_BLAST:
				near += 1
	player.inv.give("pipebomb", 2)
	player.inv.give("lighter", 1)
	var hp0: float = player.hp
	blast(at)
	var left := 0
	if zm:
		for z in zm.list:
			if z.alive and Vector2(z.position.x - at.x, z.position.z - at.z).length() < R_BLAST:
				left += 1
	print("BOOM blast %.0f m away: zombies in reach %d, left standing %d, your hp %.0f -> %.0f" % [bd, near, left, hp0, player.hp])
	var z2 = null
	if zm:
		for z in zm.list:
			if z.alive and z.lv == 0 and z.position.distance_to(at) > R_BLAST:
				z2 = z
				break
	if z2 != null:
		fire_at(Vector3(z2.position.x, p.y, z2.position.z))
	player.weapons.hold("pipebomb")
	var ok := throw_it("pipebomb")
	print("BOOM threw a pipe bomb: ", ok, "  left ", player.inv.count("pipebomb"), "  hud: ", player.weapons.hud_line().split("\n")[0])
	await get_tree().create_timer(2.0).timeout
	print("BOOM after 2 s: burning ", burning.size(), "  your hp ", player.hp)
	player.inv.give("rpg")
	player.inv.give("rocket", 2)
	player.weapons.hold("rpg")
	player.weapons.loaded["rpg"] = 1
	var n0 := live.size()
	player.weapons._fire(player.weapons.DATA.rpg.gun, true)
	print("BOOM rocket away: ", live.size() > n0, "  loaded ", player.weapons.loaded["rpg"], "  hud ", player.weapons.hud_line().split("\n")[0])
	await get_tree().create_timer(2.0).timeout
	var rk := 0
	for o in live:
		if o.kind == "rocket":
			rk += 1
	print("BOOM rockets still flying after 2 s: ", rk)


# ---------- propane tanks (boom.js placeTanks / shotThrough) ----------
# One house in six or so has a gas bottle against its side wall (the same ones every
# time, by a seeded roll down the house list). A shot (or a blast) sets it off: a
# blast and a fire. Gone for good once it went up (saved).

class Tank extends Node3D:
	var mgr
	var t: Dictionary

	func shot_hit(_dmg: float, _at: Vector3, _dir: Vector3) -> void:
		mgr.pop_tank(t)

	func melee_hit(_dmg: float, _crit: float, _sneak: bool, _dir: Vector3) -> void:
		pass


var tanks: Array = []  # {pos, gone, node}
var tanks_gone := {}  # "x_z" -> true
var t_tanks := 0.0


func place_tanks() -> void:
	var dr := get_tree().get_first_node_in_group("doors")
	if dr == null:
		return
	var rs := [7]
	var rnd := func() -> float:
		rs[0] = (int(rs[0]) * 16807) % 2147483647
		return float(rs[0]) / 2147483647.0
	var seen := {}
	for h in dr.houses:
		var key := "%d_%d" % [roundi(float(h.x0)), roundi(float(h.z0))]
		if seen.has(key):
			continue
		seen[key] = true
		if rnd.call() > 0.16:
			continue
		var x: float = float(h.x0) + float(h.w) + 0.7
		var z: float = float(h.z0) + 0.8 + rnd.call() * maxf(0.0, float(h.d) - 1.6)
		var k := "%d_%d" % [roundi(x * 10.0), roundi(z * 10.0)]
		var g := WT.to_godot(x, z)
		tanks.append({"pos": Vector3(g.x, 0.0, g.z), "key": k, "gone": tanks_gone.has(k), "node": null})


func _tank_node(t: Dictionary) -> void:
	var n := Tank.new()
	n.mgr = self
	n.t = t
	n.add_to_group("hittable")
	n.position = t.pos
	# A real propane cylinder (a backyard grill's): a painted steel body with domed
	# ends, a ring foot, a protective collar round the valve with hand holes, the
	# valve and its handwheel, a printed warning band, scuffs and rust.
	var paint: Color = [Color(0.86, 0.85, 0.8), Color(0.62, 0.12, 0.1), Color(0.18, 0.3, 0.52), Color(0.7, 0.68, 0.62)][absi(hash(t.key)) % 4]
	var body_m := StandardMaterial3D.new()
	body_m.albedo_color = paint
	body_m.roughness = 0.45
	body_m.metallic = 0.25
	var steel := _m(Color(0.45, 0.46, 0.47))
	steel.metallic = 0.8
	steel.roughness = 0.4
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.72, 0.56, 0.25)
	brass.metallic = 0.9
	brass.roughness = 0.35
	var band := StandardMaterial3D.new()
	band.albedo_color = Color(0.92, 0.75, 0.15)
	band.roughness = 0.6
	var rust := StandardMaterial3D.new()
	rust.albedo_color = Color(0.36, 0.2, 0.1)
	rust.roughness = 0.95
	var add := func(mesh: Mesh, mat: Material, at: Vector3, rot := Vector3.ZERO) -> void:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = at
		mi.rotation = rot
		n.add_child(mi)
	var cyl := func(r_top: float, r_bot: float, h: float, segs := 28) -> CylinderMesh:
		var c := CylinderMesh.new()
		c.top_radius = r_top
		c.bottom_radius = r_bot
		c.height = h
		c.radial_segments = segs
		c.rings = 1
		return c
	add.call(cyl.call(0.2, 0.2, 0.1), steel, Vector3(0, 0.05, 0))          # the ring foot
	add.call(cyl.call(0.22, 0.22, 0.56), body_m, Vector3(0, 0.42, 0))      # the body
	var dome := SphereMesh.new()
	dome.radius = 0.22
	dome.height = 0.44
	dome.radial_segments = 28
	dome.rings = 10
	add.call(dome, body_m, Vector3(0, 0.7, 0), Vector3.ZERO)                # the top end
	var dome2 := SphereMesh.new()
	dome2.radius = 0.22
	dome2.height = 0.2
	dome2.radial_segments = 28
	dome2.rings = 6
	add.call(dome2, body_m, Vector3(0, 0.14, 0))                           # the bottom end
	add.call(cyl.call(0.223, 0.223, 0.09), band, Vector3(0, 0.55, 0))      # the warning band
	add.call(cyl.call(0.2215, 0.2215, 0.02), rust, Vector3(0, 0.15, 0))    # rust where the foot meets it
	# the collar: a steel ring standing up round the valve, with two hand holes
	for i in range(14):
		var a := TAU * i / 14.0
		if i == 0 or i == 7:
			continue  # the hand holes
		add.call(cyl.call(0.03, 0.03, 0.16, 6), steel, Vector3(cos(a) * 0.12, 0.98, sin(a) * 0.12))
	var rim := TorusMesh.new()
	rim.inner_radius = 0.105
	rim.outer_radius = 0.135
	rim.rings = 24
	rim.ring_segments = 6
	add.call(rim, steel, Vector3(0, 1.06, 0))
	add.call(cyl.call(0.025, 0.03, 0.1, 10), brass, Vector3(0, 0.95, 0))   # the valve
	add.call(cyl.call(0.012, 0.012, 0.08, 8), brass, Vector3(0.05, 0.97, 0), Vector3(0, 0, PI / 2.0))  # the outlet
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.035
	wheel.outer_radius = 0.05
	wheel.rings = 16
	wheel.ring_segments = 6
	add.call(wheel, _m(Color(0.1, 0.1, 0.1)), Vector3(0, 1.01, 0))        # the handwheel
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.24
	sh.height = 1.0
	cs.shape = sh
	cs.position.y = 0.5
	sb.add_child(cs)
	n.add_child(sb)
	add_child(n)
	t.node = n


func pop_tank(t: Dictionary) -> void:
	if t.gone:
		return
	t.gone = true
	tanks_gone[t.key] = true
	if t.node != null:
		t.node.queue_free()
		t.node = null
	blast(t.pos, 1.1)
	fire_at(t.pos)


## A blast near a tank sets it off too (a chain of them goes up one after another).
func _tank_chain(at: Vector3, r: float) -> void:
	for t in tanks:
		if not t.gone and Vector2(t.pos.x - at.x, t.pos.z - at.z).length() < r:
			get_tree().create_timer(0.25).timeout.connect(pop_tank.bind(t))


func _tanks_tick(dt: float) -> void:
	t_tanks -= dt
	if t_tanks > 0.0:
		return
	t_tanks = 1.0
	if tanks.is_empty():
		place_tanks()
	var g: Vector3 = player.global_position
	for t in tanks:
		var near: bool = not t.gone and absf(t.pos.x - g.x) < 70.0 and absf(t.pos.z - g.z) < 70.0
		if near and t.node == null:
			_tank_node(t)
		elif not near and t.node != null:
			t.node.queue_free()
			t.node = null


func _test_tanks() -> void:
	_tanks_tick(1.0)
	var near: Array = []
	for t in tanks:
		if t.node != null:
			near.append(t)
	print("TANKS ", tanks.size(), " placed, ", near.size(), " near you")
	if near.is_empty():
		return
	var t: Dictionary = near[0]
	player.global_position = t.pos + Vector3(4, 0.5, 0)
	await get_tree().create_timer(1.0).timeout
	t.node.shot_hit(30.0, t.pos, Vector3.LEFT)
	print("TANKS shot: gone ", t.gone, "  saved ", tanks_gone.size())


## Test hook (--fxshot): a blast and a fire in front of you, three pictures as they burn.
func _fx_shot() -> void:
	var f: Vector3 = player.facing_dir()
	var r: Vector3 = f.cross(Vector3.UP)
	var p: Vector3 = player.global_position
	blast(p + f * 12.0)
	fire_at(p + f * 7.0 + r * 3.0)
	for t in [0.15, 0.6, 2.5]:
		await get_tree().create_timer(t if t == 0.15 else (0.45 if t == 0.6 else 1.9)).timeout
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/fx_%d.png" % int(t * 100)))
	get_tree().quit()
