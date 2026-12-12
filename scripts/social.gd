extends CanvasLayer
## Talking and dealing with other survivors, as in the browser game (talk.js,
## trade.js and main.js playerMenu / onEvent):
## - Enter: type a line. Tab while typing switches whisper (5 m, silent), talk
##   (40 m) and shout (150 m: the dead come running). Everyone near enough
##   reads it in the log, and it floats over your head for them.
## - E next to another survivor: a menu. Trade; Team up (or, once a team, Give
##   an item); Treat wounds with a bandage or first aid kit.
## - Y answers the last invite (team or trade) within 20 seconds.
## - Teammates can't hurt each other and see each other's name in green.
## - Trading: both put things on a table, both accept; any change un-accepts
##   both; walk more than 5 m apart and it is off. What you put on the table
##   leaves your backpack at once and comes back if the trade fails.

const IT := preload("res://scripts/items.gd")
const CHAT := {"w": ["whisper", 5.0, Color(0.72, 0.78, 1.0)], "t": ["talk", 40.0, Color(0.95, 0.91, 0.78)], "s": ["shout", 150.0, Color(1.0, 0.69, 0.54)]}

var player
var net
var log_box: VBoxContainer
var lines: Array = []   # [Label, time left]
var input: LineEdit
var mode_l: Label
var mode := "t"
var typing := false
var menu: PanelContainer
var menu_for := 0
var knocked := {}        # the last knock at your door {k, from, n, at}
var knock_t := 0
var invite := {}        # the last team or trade invite {t, from, n, at}
var tr := {}            # the trade: {with, n, mine, them, me_ok, them_ok, v}
var trade_box: PanelContainer
var trade_cols: Array = []
var trade_note: Label
var give_mode := 0      # giving to this teammate: the next pick from the list
var heal_t := 0.0
var heal_for := 0


func _ready() -> void:
	layer = 4
	log_box = VBoxContainer.new()
	log_box.position = Vector2(20, 300)
	log_box.custom_minimum_size = Vector2(620, 0)
	log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(log_box)
	var row := HBoxContainer.new()
	row.name = "ChatRow"
	add_child(row)
	mode_l = Label.new()
	mode_l.add_theme_font_size_override("font_size", 18)
	row.add_child(mode_l)
	input = LineEdit.new()
	input.max_length = 160
	input.custom_minimum_size = Vector2(520, 0)
	input.placeholder_text = "Say something...   (Tab: whisper / talk / shout, Esc: cancel)"
	input.text_submitted.connect(_submit)
	input.gui_input.connect(_input_keys)
	row.add_child(input)
	row.visible = false
	_set_mode("t")
	net.event.connect(_on_event)


func _row() -> Control:
	return get_node("ChatRow")


func _set_mode(m: String) -> void:
	mode = m
	mode_l.text = (CHAT[m][0] as String).capitalize() + "  "
	mode_l.add_theme_color_override("font_color", CHAT[m][2])


func flash(t: String) -> void:
	player.weapons._say(t)


func line(t: String, c := Color(0.9, 0.9, 0.85)) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size.x = 620
	log_box.add_child(l)
	lines.append([l, 14.0])
	while lines.size() > 8:
		lines.pop_front()[0].queue_free()


# ---------- typing ----------

func _input_keys(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed:
		if e.keycode == KEY_TAB:
			_set_mode({"w": "t", "t": "s", "s": "w"}[mode])
			input.accept_event()
		elif e.keycode == KEY_ESCAPE:
			_close_typing()
			input.accept_event()


func _open_typing() -> void:
	typing = true
	_row().visible = true
	_row().position = Vector2(20, get_viewport().get_visible_rect().size.y - 170)
	input.text = ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	input.grab_focus()


func _close_typing() -> void:
	typing = false
	_row().visible = false
	input.release_focus()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	player.settle = 0.2


func _submit(text: String) -> void:
	text = text.strip_edges()
	_close_typing()
	if text == "":
		return
	line("You (%s): %s" % [CHAT[mode][0], text], CHAT[mode][2])
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm:
		if mode == "s":
			zm.alert(player.global_position, 30.0)
		elif mode == "t":
			zm.alert(player.global_position, 4.0)
	if net.online():
		net.send({"t": "chat", "m": mode, "x": text})
	else:
		line("(offline: nobody else can hear you)", Color(0.6, 0.6, 0.6))


# ---------- what the others do ----------

func _on_event(m: Dictionary) -> void:
	_on_event2(m)
	if player.bot:
		# Test hook (--bot): say yes to everything, offer some rounds, accept what is offered.
		match str(m.t):
			"team", "trade":
				_answer()
			"topen":
				_trade_put("ammo9")
			"tstate":
				if not tr.is_empty() and not tr.them.is_empty() and not tr.me_ok:
					net.send({"t": "tok", "v": tr.v})


func _on_event2(m: Dictionary) -> void:
	var p: Vector3 = player.global_position
	match str(m.t):
		"chat":
			var c: Array = CHAT.get(str(m.m), [])
			var d := Vector2(float(m.px) - p.x, float(m.pz) - p.z).length()
			if c.is_empty() or d > c[1]:
				return  # too far to hear
			line("%s (%s, %d m): %s" % [m.n, c[0], roundi(d), m.x], c[2])
			net.say(int(m.from), str(m.x))
		"shout":
			line("%s shouts: %s!" % [m.n, str(m.s).to_upper()], CHAT.s[2])
		"knock":
			knocked = {"k": str(m.k), "from": int(m.from), "n": str(m.n), "at": Time.get_ticks_msec()}
			_thud()
			flash("%s is knocking at your door. Y  let them in" % m.n)
		"knockans":
			flash(("%s opened the door" if m.get("ok", false) else "%s won't open") % m.n)
		"noanswer":
			flash("Nobody answers")
		"team":
			invite = {"t": "team", "from": int(m.from), "n": str(m.n), "at": Time.get_ticks_msec()}
			flash("%s wants to team up. Y  accept" % m.n)
		"teamans":
			if m.get("ok", false):
				flash("%s teamed up with you" % m.n)
			else:
				flash("%s said no" % m.n)
		"gift":
			var id := str(m.id)
			if IT.has(id):
				if player.inv.fits(id):
					player.inv.give(id)
					flash("%s gave you %s" % [m.n, IT.item_name(id)])
				else:
					_ground(id, 1)
					flash("%s gave you %s (backpack full: it's on the ground)" % [m.n, IT.item_name(id)])
		"healed":
			if player.alive:
				player.hp = minf(100.0, player.hp + float(m.hp))
				flash("%s treated your wounds (+%d health)" % [m.n, int(m.hp)])
		"hurt":
			_hurt(m)
		"trade":
			invite = {"t": "trade", "from": int(m.from), "n": str(m.n), "at": Time.get_ticks_msec()}
			flash("%s wants to trade. Y  accept" % m.n)
		"topen":
			_trade_open(m)
		"tstate":
			if not tr.is_empty():
				tr.them = m.get("them", {})
				tr.me_ok = bool(m.get("meOk", false))
				tr.them_ok = bool(m.get("themOk", false))
				tr.v = int(m.get("v", 0))
				_trade_draw()
		"tclose":
			var who: String = str(m.get("n", tr.get("n", "They")))
			_trade_close({"no": "%s doesn't want to trade" % who, "busy": "%s is busy trading" % who, "far": "Trade cancelled: too far apart",
				"left": "Trade cancelled: they left", "cancel": "%s cancelled the trade" % who}.get(str(m.get("why", "")), "Trade cancelled"))
		"tdone":
			_trade_done(m)


## Hit by another player (pvp): their blow, a shot, or a shot in the head.
func _hurt(m: Dictionary) -> void:
	if not player.alive:
		return
	var part: String = str(m.get("part", ""))
	if part == "head":
		player.lose(999.0)
	else:
		player.lose(float(m.dmg) * (1.0 - player.inv.armor()))
		if part in ["torso", "arm", "leg"] and player.alive:
			player.surv.wound(part)
	net.hit_count += 1
	player.hurt_t = 0.4
	if not player.alive:
		flash("%s killed you%s" % [m.n, " (headshot)" if part == "head" else ""])
	else:
		flash("%s hit you!" % m.n)


func _ground(id: String, n: int) -> void:
	var lt := get_tree().get_first_node_in_group("loot")
	if lt:
		lt.add_pile(player.global_position + player.facing_dir() * 0.6, "Dropped", {id: n})


# ---------- keys ----------

func _unhandled_input(e: InputEvent) -> void:
	if typing:
		return
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	var k: int = e.physical_keycode
	if k == KEY_ENTER or k == KEY_KP_ENTER:
		if player.alive and not tr.is_empty():
			return
		if player.alive:
			_open_typing()
			get_viewport().set_input_as_handled()
	elif k == KEY_Y:
		_answer()
		get_viewport().set_input_as_handled()
	elif k == KEY_ESCAPE and (menu != null or not tr.is_empty()):
		_close_menu()
		if not tr.is_empty():
			_trade_cancel()
		get_viewport().set_input_as_handled()
	elif e.is_action("interact") and player.alive and menu == null and tr.is_empty() and net.online():
		var oid: int = net.nearest(player.global_position, 2.5)
		if oid != 0:
			_open_menu(oid)
			get_viewport().set_input_as_handled()


func _thud() -> void:
	var snd := get_tree().get_first_node_in_group("sound")
	if snd:
		snd.play("thud", INF, 0.8)


## E on someone else's locked door: knock (online only).
func knock(d: Dictionary) -> void:
	if not net.online():
		flash("Locked. Someone else has the key")
		return
	if Time.get_ticks_msec() - knock_t < 2000:
		return
	knock_t = Time.get_ticks_msec()
	_thud()
	net.send({"t": "knock", "ow": str(d.owner), "k": str(d.id)})
	flash("You knock on the door...")


func _let_in() -> void:
	var k := knocked
	knocked = {}
	var dr := get_tree().get_first_node_in_group("doors")
	if dr == null or not dr.by_id.has(k.k):
		return
	var d: Dictionary = dr.by_id[k.k]
	if d.pos.distance_to(player.global_position) > 30.0:
		flash("Too far from that door to open it")
		return
	if not d.boards.is_empty():
		flash("Pull the boards off that door first (E)")
		return
	if not d.open:
		dr.toggle(d)
	net.send({"t": "knockans", "to": k.from, "ok": 1})
	flash("You let %s in. Close the door behind them (E)" % k.n)


func _answer() -> void:
	var kn: bool = not knocked.is_empty() and Time.get_ticks_msec() - int(knocked.at) < 20000
	if kn and (invite.is_empty() or int(knocked.at) > int(invite.at)):
		_let_in()
		return
	if invite.is_empty() or Time.get_ticks_msec() - invite.at > 20000:
		return
	var inv := invite
	invite = {}
	if inv.t == "trade":
		net.send({"t": "tradeans", "to": inv.from, "ok": 1})
	else:
		net.send({"t": "teamans", "to": inv.from, "ok": 1})
		net.set_mate(inv.from, true)
		flash("You and %s are a team" % inv.n)


## The other survivor nearest you (for the E prompt), or 0.
func near_id() -> int:
	if not net.online() or not player.alive:
		return 0
	return net.nearest(player.global_position, 2.5)


# ---------- the menu on another player ----------

func _open_menu(oid: int) -> void:
	_close_menu()
	var o: Dictionary = net.others[oid]
	menu_for = oid
	menu = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.1, 0.07, 0.94)
	sb.set_border_width_all(1)
	sb.border_color = Color(0.35, 0.42, 0.28)
	sb.set_content_margin_all(12)
	sb.set_corner_radius_all(6)
	menu.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	menu.add_child(v)
	var mate: bool = net.mates.has(oid)
	var title := Label.new()
	title.text = "%s%s" % [o.n, "  ·  health %d%%" % int(o.h) if mate else ""]
	title.add_theme_font_size_override("font_size", 18)
	v.add_child(title)
	_mbutton(v, "Trade", func(): net.send({"t": "trade", "to": oid}); flash("You ask %s to trade..." % o.n))
	if mate:
		_mbutton(v, "Give an item", func(): _give_list(oid))
	else:
		_mbutton(v, "Team up", func(): net.send({"t": "team", "to": oid}); flash("You ask %s to team up..." % o.n))
	if player.inv.count("medkit") > 0 or player.inv.count("bandage") > 0:
		_mbutton(v, "Treat wounds", func(): _heal(oid))
	_mbutton(v, "Close (Esc)", func(): pass)
	add_child(menu)
	menu.position = get_viewport().get_visible_rect().size / 2.0 + Vector2(60, -80)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _mbutton(v: VBoxContainer, t: String, f: Callable) -> void:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): _close_menu(); f.call())
	v.add_child(b)


func _close_menu() -> void:
	if menu != null:
		menu.queue_free()
		menu = null
		if tr.is_empty():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			player.settle = 0.2


## Pick something from your backpack to hand to a teammate (within 4 m).
func _give_list(oid: int) -> void:
	_close_menu()
	menu = PanelContainer.new()
	var g := GridContainer.new()
	g.columns = 8
	menu.add_child(g)
	for id in player.inv.items:
		var b := Button.new()
		b.icon = IT.icon(id, 48)
		b.tooltip_text = IT.item_name(id)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): _give(oid, id))
		g.add_child(b)
	add_child(menu)
	menu.position = get_viewport().get_visible_rect().size / 2.0 + Vector2(-260, -60)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _give(oid: int, id: String) -> void:
	_close_menu()
	var o: Dictionary = net.others.get(oid, {})
	if o.is_empty() or not net.mates.has(oid) or Vector2(o.x - player.global_position.x, o.z - player.global_position.z).length() > 4.0:
		flash("They are too far away")
		return
	player.inv.remove(id)
	net.send({"t": "give", "to": oid, "id": id})
	flash("You gave %s to %s" % [IT.item_name(id), o.n])


## Treating someone: 3 seconds standing next to them with a bandage or first aid kit.
func _heal(oid: int) -> void:
	heal_for = oid
	heal_t = 3.0
	flash("Treating %s..." % net.others[oid].n)


func _process(dt: float) -> void:
	for l in lines.duplicate():
		l[1] -= dt
		if l[1] <= 0.0:
			l[0].queue_free()
			lines.erase(l)
		elif l[1] < 2.0:
			l[0].modulate.a = l[1] / 2.0
	log_box.position.y = get_viewport().get_visible_rect().size.y - 200.0 - log_box.size.y
	if heal_t > 0.0:
		heal_t -= dt
		var o: Dictionary = net.others.get(heal_for, {})
		var p: Vector3 = player.global_position
		if o.is_empty() or Vector2(o.x - p.x, o.z - p.z).length() > 3.0 or player.moving_now:
			heal_t = 0.0
			flash("Interrupted")
		elif heal_t <= 0.0:
			var item := "medkit" if player.inv.count("medkit") > 0 else "bandage"
			if player.inv.count(item) > 0:
				player.inv.remove(item)
				var hp := int(IT.item(item).use.hp)
				net.send({"t": "heal", "to": heal_for, "hp": hp})
				flash("You treated %s's wounds (+%d health)" % [o.n, hp])
	if not tr.is_empty():
		var o: Dictionary = net.others.get(int(tr.with), {})
		var p: Vector3 = player.global_position
		if not player.alive or not net.online() or o.is_empty() or Vector2(o.x - p.x, o.z - p.z).length() > 5.0:
			_trade_cancel()


# ---------- trading ----------

func _trade_open(m: Dictionary) -> void:
	if not tr.is_empty():
		return
	tr = {"with": int(m.with), "n": str(m.n), "mine": {}, "them": {}, "me_ok": false, "them_ok": false, "v": 0}
	if trade_box == null:
		trade_box = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.08, 0.055, 0.95)
		sb.border_color = Color(0.35, 0.42, 0.28)
		sb.set_border_width_all(1)
		sb.set_content_margin_all(14)
		sb.set_corner_radius_all(10)
		trade_box.add_theme_stylebox_override("panel", sb)
		var v := VBoxContainer.new()
		trade_box.add_child(v)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		v.add_child(h)
		for i in range(3):
			var col := VBoxContainer.new()
			col.custom_minimum_size = Vector2(250, 260)
			var t := Label.new()
			col.add_child(t)
			var g := GridContainer.new()
			g.columns = 4
			col.add_child(g)
			var ok := Label.new()
			col.add_child(ok)
			h.add_child(col)
			trade_cols.append([t, g, ok])
		var row := HBoxContainer.new()
		v.add_child(row)
		var acc := Button.new()
		acc.name = "Accept"
		acc.text = "Accept"
		acc.focus_mode = Control.FOCUS_NONE
		acc.pressed.connect(func(): net.send({"t": "tok", "v": tr.v}))
		row.add_child(acc)
		var cancel := Button.new()
		cancel.text = "Cancel (Esc)"
		cancel.focus_mode = Control.FOCUS_NONE
		cancel.pressed.connect(_trade_cancel)
		row.add_child(cancel)
		trade_note = Label.new()
		row.add_child(trade_note)
		add_child(trade_box)
	trade_box.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_trade_draw()


func _trade_draw() -> void:
	if tr.is_empty():
		return
	var vp := get_viewport().get_visible_rect().size
	trade_box.position = vp / 2.0 - Vector2(400, 180)
	var lists := [player.inv.items, tr.mine, tr.them]
	var titles := ["Your backpack (click to offer)", "You give (click to take back)", "%s gives" % tr.n]
	for i in range(3):
		var c: Array = trade_cols[i]
		c[0].text = titles[i]
		for ch in c[1].get_children():
			ch.queue_free()
		for id in lists[i]:
			if not IT.has(id):
				continue
			var b := Button.new()
			b.icon = IT.icon(id, 40)
			b.text = str(lists[i][id]) if int(lists[i][id]) > 1 else ""
			b.tooltip_text = IT.item_name(id)
			b.focus_mode = Control.FOCUS_NONE
			if i == 0:
				b.pressed.connect(func(): _trade_put(id))
			elif i == 1:
				b.pressed.connect(func(): _trade_back(id))
			else:
				b.disabled = true
			c[1].add_child(b)
	trade_cols[0][2].text = ""
	trade_cols[1][2].text = "You accepted" if tr.me_ok else "Not accepted yet"
	trade_cols[2][2].text = ("%s accepted" % tr.n) if tr.them_ok else "Waiting for %s" % tr.n
	(trade_box.find_child("Accept", true, false) as Button).disabled = tr.me_ok
	trade_note.text = "  Any change and both must accept again. Stay within 5 m."


func _trade_put(id: String) -> void:
	if player.inv.count(id) <= 0:
		return
	player.inv.remove(id)
	tr.mine[id] = tr.mine.get(id, 0) + 1
	_trade_offer()


func _trade_back(id: String) -> void:
	var n: int = tr.mine.get(id, 0)
	if n <= 0:
		return
	if n > 1:
		tr.mine[id] = n - 1
	else:
		tr.mine.erase(id)
	player.inv.give(id)
	_trade_offer()


func _trade_offer() -> void:
	tr.me_ok = false
	tr.them_ok = false
	net.send({"t": "toffer", "items": tr.mine})
	_trade_draw()


func _receive(items: Dictionary) -> int:
	var ground := 0
	for id in items:
		if not IT.has(id):
			continue
		for i in range(mini(99, int(items[id]))):
			if player.inv.fits(id):
				player.inv.give(id)
			else:
				_ground(id, 1)
				ground += 1
	return ground


func _trade_cancel() -> void:
	if tr.is_empty():
		return
	net.send({"t": "tcancel"})
	_trade_close("You cancelled the trade")


func _trade_close(text: String) -> void:
	if not tr.is_empty():
		_receive(tr.mine)
	tr = {}
	if trade_box:
		trade_box.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	player.settle = 0.2
	flash(text)


func _trade_done(m: Dictionary) -> void:
	if tr.is_empty():
		return
	var n: String = tr.n
	tr = {}
	trade_box.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var got: Dictionary = m.get("get", {})
	var ground := _receive(got)
	var names: Array = []
	for id in got:
		if IT.has(id):
			names.append(IT.item_name(id) + (" x%d" % int(got[id]) if int(got[id]) > 1 else ""))
	flash("Trade done with %s%s%s" % [n, (": you got " + ", ".join(names)) if not names.is_empty() else "", " (backpack full: some is on the ground)" if ground > 0 else ""])
