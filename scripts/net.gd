extends Node
## Online: the browser game's net.js, speaking the same messages to the same
## relay (mp.mjs). Each player sends where they are ten times a second; the
## relay passes it on. Others are drawn 120 ms in the past, exactly between the
## two updates either side of that moment, so they never slide.
##
## The server: the real one (Render), or --server=ws://host:port/mp; --local is the
## local test relay (ws://127.0.0.1:8095/mp, which `node server/server.mjs` starts).
## Test runs (--skipmenu) use the local relay unless --server is given. --offline:
## no network at all. When the server is not there the game simply plays
## offline and tries again every 4 seconds.
##
## Facing: the browser game's f is Three.js rotation.y with the body facing +z;
## here the body faces -z, so f = our model angle + PI.

const SEND_EVERY := 0.1
const WM := preload("res://scripts/weapon_models.gd")
const GUN_GRIP := Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1))
const MELEE_GRIP := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))
const MELEE_AT := Vector3(0, 0, 0.08)

signal event(m: Dictionary)   # chat, shout, team, gift, trade, hurt, healed ...

const REAL := "wss://zombie-ugo0.onrender.com/mp"
const LOCAL := "ws://127.0.0.1:8095/mp"
var url := REAL
var ws: WebSocketPeer
var state := -1                # last WebSocketPeer state
var retry := 0.0
var id := 0
var start = null               # when day 1 began, by the server's watch (ms)
var offset := 0.0              # server ms - our ms
var player
var my_name := "Survivor"
var look: Array = []           # [skin, hair, top, bottom, shoes, hat, hatc, body]
var send_t := 0.0
var hit_count := 0
var others := {}               # id -> Dictionary
var mates := {}                # id -> true: teamed up
var off := false
var bot_t := 3.0


func _ready() -> void:
	add_to_group("net")
	var ua := OS.get_cmdline_user_args()
	if "--local" in ua or "--skipmenu" in ua:
		url = LOCAL
	for a in ua:
		if a.begins_with("--server="):
			url = a.substr(9)
		if a.begins_with("--name="):
			my_name = a.substr(7)
	off = "--offline" in OS.get_cmdline_user_args()
	if not off:
		_connect()


func online() -> bool:
	return ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN and start != null


func count() -> int:
	return others.size()


## Seconds since the shared world began (-1 when not connected).
func elapsed() -> float:
	if start == null:
		return -1.0
	return (Time.get_unix_time_from_system() * 1000.0 + offset - float(start)) / 1000.0


func _connect() -> void:
	ws = WebSocketPeer.new()
	ws.inbound_buffer_size = 4 * 1024 * 1024  # the whole shared world comes on joining
	ws.outbound_buffer_size = 256 * 1024
	if ws.connect_to_url(url) != OK:
		ws = null
		retry = 4.0


func send(m: Dictionary) -> void:
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(m))


func _process(dt: float) -> void:
	if off:
		return
	if ws == null:
		retry -= dt
		if retry <= 0.0:
			_connect()
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		while ws.get_available_packet_count() > 0:
			var txt := ws.get_packet().get_string_from_utf8()
			var m = JSON.parse_string(txt)
			if m is Dictionary:
				_on_message(m)
		_send_state(dt)
		if player != null and player.bot:
			bot_t -= dt
			if bot_t <= 0.0:
				bot_t = 5.0
				send({"t": "chat", "m": "t", "x": "I am the test bot, walking in circles"})
	elif st == WebSocketPeer.STATE_CLOSED:
		if state == WebSocketPeer.STATE_OPEN:
			print("NET disconnected")
		for k in others.keys():
			_drop(k)
		mates.clear()
		start = null
		ws = null
		retry = 4.0
	state = st
	_draw(dt)


func _on_message(m: Dictionary) -> void:
	var t: String = m.get("t", "")
	match t:
		"hi":
			id = int(m.id)
			offset = float(m.now) - Time.get_unix_time_from_system() * 1000.0
			start = m.start
			print("NET joined as %d (%s)" % [id, url])
			event.emit(m)  # the shared world (share.gd) comes with it
		"w", "ann", "adm", "zoff", "bossoff", "cfg":
			event.emit(m)
		"clock":
			start = m.start
		"s":
			_on_state(m)
		"bye":
			_drop(int(m.id))
		"knock", "knockans", "noanswer", "hurt", "shout", "team", "teamans", "gift", "chat", "healed", "trade", "topen", "tstate", "tclose", "tdone":
			if t == "teamans" and m.get("ok", false):
				set_mate(int(m.from), true)
			event.emit(m)


# ---------- you ----------

func _send_state(dt: float) -> void:
	send_t -= dt
	if send_t > 0.0 or player == null:
		return
	send_t = SEND_EVERY
	var p: Vector3 = player.global_position
	var sp := Vector2(player.velocity.x, player.velocity.z).length()
	var a := "Idle"
	if not player.alive:
		a = "Death"
	elif player.body.once == "Swing":
		a = "Swing"
	elif sp > 0.35:
		a = "Run"
	var m := {
		"t": "s", "x": snappedf(p.x, 0.01), "z": snappedf(p.z, 0.01), "f": snappedf(wrapf(player.model.rotation.y + PI, -PI, PI), 0.01),
		"lv": 0, "y": snappedf(maxf(0.0, p.y), 0.01), "cr": 1 if player.sneaking else 0, "g": 1 if player.grabbed else 0,
		"a": a, "ts": 1, "c": false, "hc": hit_count, "n": my_name, "o": my_name, "v": 0, "h": roundi(player.hp),
	}
	if not look.is_empty():
		m["k"] = look
	if player.alive and player.weapons.current != "fists":
		m["wp"] = player.weapons.current
	send(m)


# ---------- the others ----------

func _on_state(m: Dictionary) -> void:
	var oid := int(m.id)
	var o: Dictionary = others.get(oid, {})
	if o.is_empty():
		o = _make(oid, str(m.get("n", "Survivor")))
	if str(m.get("n", "")) != o.n:
		o.n = str(m.n)
		_tag(o)
	if int(m.get("hc", 0)) > int(o.get("hc", m.get("hc", 0))):
		o.hit_t = 0.45  # they were hurt: everyone sees them flinch
	o.hc = int(m.get("hc", 0))
	var now := Time.get_ticks_msec()
	o.buf.append([now, float(m.x), float(m.z), float(m.get("y", 0.0)), float(m.f)])
	while o.buf.size() > 12:
		o.buf.pop_front()
	o.a = str(m.get("a", "Idle"))
	o.h = float(m.get("h", 100))
	o.cr = bool(m.get("cr", false))
	o.c = bool(m.get("c", false))
	if m.get("k") is Array and m.k != o.get("k", []):
		_dress(o, m.k)
	var wp: String = str(m.get("wp", "")) if m.has("wp") else ""
	if wp != o.wp:
		o.wp = wp
		_held(o)


func _make(oid: int, n: String) -> Dictionary:
	var root := Node3D.new()
	root.name = "Other%d" % oid
	get_parent().add_child(root)
	var body = preload("res://scripts/character.gd").new()
	root.add_child(body)
	var tag := Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = false
	tag.font_size = 40
	tag.pixel_size = 0.006
	tag.outline_size = 10
	tag.position.y = 2.25
	root.add_child(tag)
	var bub := Label3D.new()
	bub.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bub.no_depth_test = true
	bub.font_size = 44
	bub.pixel_size = 0.005
	bub.outline_size = 12
	bub.modulate = Color(1.0, 0.98, 0.9)
	bub.width = 700
	bub.autowrap_mode = TextServer.AUTOWRAP_WORD
	bub.position.y = 2.75
	bub.visible = false
	root.add_child(bub)
	var o := {"id": oid, "root": root, "body": body, "tag": tag, "bubble": bub, "bubble_t": 0.0, "n": n, "buf": [],
		"x": 0.0, "z": 0.0, "y": 0.0, "f": 0.0, "sp": 0.0, "a": "Idle", "h": 100.0, "hc": 0, "hit_t": 0.0, "wp": "", "held": null, "cr": false, "c": false, "placed": false}
	others[oid] = o
	_tag(o)
	return o


## Another survivor's look (look.gd): their body, colours and hat.
func _dress(o: Dictionary, k: Array) -> void:
	var L := preload("res://scripts/look.gd")
	o.k = k.duplicate()
	var l := L.from_code(k)
	var mp := L.model_path(l)
	if o.body.model_path != mp:
		var y: float = o.body.rotation.y
		o.body.queue_free()
		var b = preload("res://scripts/character.gd").new()
		b.model_path = mp
		b.height = L.body_of(l).h
		b.hip_ref = 209.15
		o.root.add_child(b)
		b.rotation.y = y
		o.body = b
		o.held = null
		_held(o)
	L.apply(o.body, l)


func _tag(o: Dictionary) -> void:
	var mate := mates.has(o.id)
	o.tag.text = o.n
	o.tag.modulate = Color(0.6, 1.0, 0.55) if mate else Color(0.93, 0.95, 0.88)


func set_mate(oid: int, on: bool) -> void:
	if on:
		mates[oid] = true
	else:
		mates.erase(oid)
	if others.has(oid):
		_tag(others[oid])


func _drop(oid: int) -> void:
	var o: Dictionary = others.get(oid, {})
	if o.is_empty():
		return
	o.root.queue_free()
	others.erase(oid)
	mates.erase(oid)


## What they hold, in their right hand.
func _held(o: Dictionary) -> void:
	if o.held != null and is_instance_valid(o.held):
		o.held.queue_free()
	o.held = null
	if o.wp == "" or o.body.hand == null:
		return
	var holder := Node3D.new()
	var s: float = 1.0 / o.body.body.scale.x
	var gun := WM.is_gun(o.wp)
	holder.transform = Transform3D((GUN_GRIP if gun else MELEE_GRIP).scaled(Vector3.ONE * s), Vector3.ZERO)
	var w: Node3D = WM.make(o.wp)
	w.position = Vector3.ZERO if gun else MELEE_AT
	holder.add_child(w)
	o.body.hand.add_child(holder)
	if gun:
		holder.top_level = true
	o.held = holder


## A speech bubble over their head for a few seconds.
func say(oid: int, text: String) -> void:
	var o: Dictionary = others.get(oid, {})
	if o.is_empty():
		return
	o.bubble.text = text
	o.bubble.visible = true
	o.bubble_t = minf(10.0, 3.0 + text.length() / 12.0)


## The other survivor nearest to `at` within r metres: its id, or 0.
func nearest(at: Vector3, r: float) -> int:
	var best := 0
	var bd := r
	for oid in others:
		var o: Dictionary = others[oid]
		if o.a == "Death" or o.c:
			continue
		var d := Vector2(o.x - at.x, o.z - at.z).length()
		if d < bd:
			bd = d
			best = oid
	return best


func _draw(dt: float) -> void:
	var rt := Time.get_ticks_msec() - 120
	var k := minf(1.0, dt * 10.0)
	for oid in others:
		var o: Dictionary = others[oid]
		var B: Array = o.buf
		if B.is_empty() or o.body.anim == null:
			continue
		var ox: float = o.x
		var oz: float = o.z
		var i := B.size() - 1
		while i > 0 and B[i - 1][0] > rt:
			i -= 1
		var p1: Array = B[i]
		var p0: Array = B[i - 1] if i > 0 else []
		if not o.placed:
			o.x = p1[1]; o.z = p1[2]; o.y = p1[3]; o.f = p1[4]
			o.placed = true
		elif not p0.is_empty() and p0[0] <= rt and Vector2(p1[1] - p0[1], p1[2] - p0[2]).length() < 8.0:
			var u := minf(1.0, float(rt - p0[0]) / maxf(1.0, float(p1[0] - p0[0])))
			o.x = lerpf(p0[1], p1[1], u)
			o.z = lerpf(p0[2], p1[2], u)
			o.y = lerpf(p0[3], p1[3], u)
			o.f = p0[4] + wrapf(p1[4] - p0[4], -PI, PI) * u
		else:
			var L: Array = B[B.size() - 1]
			if Vector2(L[1] - o.x, L[2] - o.z).length() < 8.0:
				o.x += (L[1] - o.x) * k
				o.z += (L[2] - o.z) * k
			else:
				o.x = L[1]
				o.z = L[2]
			o.y = L[3]
			o.f = L[4]
		var sp := Vector2(o.x - ox, o.z - oz).length() / maxf(dt, 0.001)
		o.sp += (sp - o.sp) * minf(1.0, dt * 8.0)
		o.root.visible = not o.c
		o.root.position = Vector3(o.x, o.y, o.z)
		o.root.rotation.y = o.f + PI
		if o.held != null and is_instance_valid(o.held) and o.held.top_level:
			var b := Basis(Vector3.UP, o.f + PI) * Basis(Vector3.RIGHT, -0.75)
			o.held.global_transform = Transform3D(b, o.body.hand.global_position + b * Vector3(0.0, 0.02, -0.04))
		if o.bubble.visible:
			o.bubble_t -= dt
			if o.bubble_t <= 0.0:
				o.bubble.visible = false
		o.hit_t -= dt
		var prev: String = o.get("prev_a", "")
		o.prev_a = o.a
		if o.a == "Death":
			if o.body.once != "Death" and o.body.current != "Death":
				o.body.play_once("Death")
		elif o.a == "Swing" and prev != "Swing":
			o.body.play_once("Swing", 0.6)
		elif o.body.once == "":
			if o.cr:
				o.body.play("CrouchWalk" if o.sp > 0.2 else "CrouchIdle", clampf(o.sp / 1.3, 0.7, 1.4))
			elif o.sp > 2.8:
				o.body.play("Run", clampf(o.sp / 5.6, 0.8, 1.35))
			elif o.sp > 0.35:
				o.body.play("Walk", clampf(o.sp / 1.5, 0.7, 1.6))
			else:
				o.body.play("Idle")
