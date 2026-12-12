extends CanvasLayer
## Locked places and the things that open them (the browser game's quest.js and its
## main.js side: questAttach, takePick, tryLock, keypad, pcLogin, the found card and
## the journal). The data is assets/quest.json, made from quest.js.
##  - A lock sits on every door of one building (found by its sign and corner). It
##    opens with a key you found, a code on a keypad, a tool (the crowbar), or once
##    you have found other things first (`needs`).
##  - Pickups glint gold: E shows what it is (E take it, Esc leave it). Notes go in
##    the journal (J), keys and parts are kept by the story, `give` puts real things
##    in the backpack. A pickup can be locked too (a safe with a code, a strongbox to
##    pry, a computer with a password).
##  - `ch` rows only count while you play that story chapter (quest.ch); the rest
##    (Hometown's garage -> police -> arms store) are always on.
## Still to come with the City's story buildings (Stage 12b): the special scenes
## (`fn`: the radio, the rockslide, the charger, the substation, the helicopter).

const WT = preload("res://scripts/world_tiles.gd")

var player
var doors
var locks: Array = []
var picks: Array = []
var parts := {}
var have := {}  # what you carry (keys, notes, parts) by id
var open := {}  # locks you opened, by id
var ch := 0  # your story chapter (0: free play)
var placed: Array = []  # pickups in the world: {p, pos (Godot), lv, node}
var act := {}
var unlocked := {}  # pickups pried or opened, then left where they were
var story = null  # story.gd: the chapter's places and scenes
var city_story := {}  # pickup id -> Godot position (top of its desk) in the City's story buildings (interiors.gd)

var card: PanelContainer
var card_title: Label
var card_text: Label
var card_on = null
var pad: PanelContainer
var pad_title: Label
var pad_edit: LineEdit
var pad_msg: Label
var pad_ok: Callable
var pad_code := ""
var journal: PanelContainer
var journal_text: RichTextLabel
var glint_tex: Texture2D


func setup(p, dr) -> void:
	player = p
	doors = dr
	layer = 6
	var j = JSON.parse_string(FileAccess.get_file_as_string("res://assets/quest.json"))
	locks = j.locks
	picks = j.picks
	parts = j.parts
	if doors:
		doors.quest = self
	if "--chapter=1" in OS.get_cmdline_user_args():  # a test switch until the chapter's start screen is ported
		ch = 1
	_ui()
	glint_tex = _glint_tex()
	if "--quest" in OS.get_cmdline_user_args():
		get_tree().create_timer(7.0).timeout.connect(_test)


func live(r: Dictionary) -> bool:
	return not r.has("ch") or int(r.ch) == ch


func lock_by_id(id: String):
	for l in locks:
		if l.id == id:
			return l
	return null


func pick_by_id(id: String):
	for p in picks:
		if p.id == id:
			return p
	return null


func is_open_id(id: String) -> bool:
	var l = lock_by_id(id)
	return l == null or open.has(id) or not live(l)


func _has_all(ids) -> bool:
	for id in ids:
		if not have.has(id):
			return false
	return true


func _say(t: String) -> void:
	player.weapons._say(t)


# ---------- where things are ----------

## The house with this sign nearest to that corner (main.js qHouse). 150 m, not the
## browser game's 80: Hometown's GARAGE moved to x 191 since quest.js was written (69),
## so there the garage lock and the police key were never placed and the police
## station could not be opened.
func _house(key: Array):
	if doors == null:
		return null
	var best = null
	var bd := 150.0
	for h in doors.houses:
		if str(h.get("label", "")) != str(key[0]):
			continue
		var d := absf(roundf(float(h.x0)) - float(key[1]))
		if d < bd:
			bd = d
			best = h
	return best


## Put the locks on their buildings' doors and the pickups in place (once, at the start
## and when the chapter changes).
func attach() -> void:
	for n in placed:
		if n.node != null:
			n.node.queue_free()
	placed.clear()
	if doors == null:
		return
	for d in doors.list:
		d.erase("quest")
	for l in locks:
		if not l.has("house") or not live(l):
			continue
		var h = _house(l.house)
		if h == null:
			continue
		for id in h.doors:
			if doors.by_id.has(id):
				var d: Dictionary = doors.by_id[id]
				d.quest = l.id
				if not is_open_id(l.id) and d.open and not d.broken:
					d.open = false
					d.angle = 0.0
					if d.node != null:
						doors._pose(d)
	for p in picks:
		if p.get("deco", false) or not live(p):
			continue
		var x := 0.0
		var z := 0.0
		if city_story.has(p.id):  # in the City's own story buildings: the spot itself (all on the ground floor)
			var cs: Vector3 = city_story[p.id]
			placed.append({"p": p, "pos": Vector3(cs.x, 0.0, cs.z), "lv": 0, "node": null, "top": cs.y})
			continue
		if p.has("in"):
			var h = _house(p["in"])
			if h == null:
				continue
			x = float(h.x0) + float(h.w) / 2.0 + float(p.get("dx", 0.0))
			z = float(h.z0) + float(h.d) / 2.0 + float(p.get("dz", 0.0))
		elif p.has("x"):
			x = float(p.x)
			z = float(p.z)
		else:
			continue  # the story's own spots (gates, the rockslide, the helipad): Stage 12b
		var q := {"p": p, "pos": WT.to_godot(x, z), "lv": int(p.get("lv", 0)), "node": null, "top": -1.0}
		# never two pickups on one spot: step aside until 0.9 m clear
		for i in range(6):
			var clash := false
			for o in placed:
				if o.lv == q.lv and Vector2(o.pos.x - q.pos.x, o.pos.z - q.pos.z).length() < 0.9:
					clash = true
			if not clash:
				break
			q.pos += Vector3(0.9 * cos(i * 2.1), 0, 0.9 * sin(i * 2.1))
		q.pos.y = WT.floor_y(q.lv)
		placed.append(q)


func gone(p: Dictionary) -> bool:
	if not live(p) or p.get("deco", false):
		return true
	if p.get("fn", "") != "radio" and have.has(p.id):
		return true
	return p.has("opens") and is_open_id(str(p.opens))


func _glint_tex() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var dx := (x - 31.5) / 31.5
			var dy := (y - 31.5) / 31.5
			var r := sqrt(dx * dx + dy * dy)
			var star := maxf(0.0, 1.0 - absf(dx) * 9.0) * maxf(0.0, 1.0 - absf(dy)) + maxf(0.0, 1.0 - absf(dy) * 9.0) * maxf(0.0, 1.0 - absf(dx))
			var a := clampf(maxf(0.0, 1.0 - r * 2.2) + star * 0.8, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.86, 0.45, a))
	return ImageTexture.create_from_image(img)


func _make(q: Dictionary) -> void:
	var sp := Sprite3D.new()
	sp.texture = glint_tex
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.pixel_size = 0.3 / 64.0
	sp.shaded = false
	sp.no_depth_test = false
	sp.transparent = true
	sp.position = q.pos + Vector3(0, q.top + 0.18 if q.top >= 0.0 else 0.95, 0)
	get_tree().current_scene.add_child(sp)
	q.node = sp


func nearest(r := 1.4):
	var g: Vector3 = player.global_position
	var best = null
	var bd := r
	for q in placed:
		if gone(q.p) or absf(g.y - q.pos.y) > 1.6:
			continue
		var d := Vector2(q.pos.x - g.x, q.pos.z - g.z).length() - (float(q.p.reach) - r if q.p.has("reach") else 0.0)
		if d < bd:
			bd = d
			best = q
	return best


# ---------- taking things ----------

func take(q: Dictionary, ok := false, sure := false) -> void:
	var p: Dictionary = q.p
	if unlocked.has(p.id):
		ok = true
	if not ok:
		if p.has("needs") and not _has_all(p.needs):
			_say(str(p.get("lockText", "Not yet")))
			return
		if p.has("key") and not have.has(str(p.key)):
			_say(str(p.lockText))
			return
		if p.has("tool"):
			if player.inv.count(str(p.tool)) <= 0:
				_say(str(p.lockText))
				return
			_alert(25.0)
			_start("Prying it open (loud)", float(p.get("time", 3)), func(): take(q, true))
			return
		if p.has("code"):
			keypad(str(p.name), str(p.get("lockText", "")), str(p.code), func(): take(q, true), p.has("pc"))
			return
		if p.has("fn"):
			if story:
				story.special(str(p.fn), p, func(): take(q, true))
			return
	if not sure and not p.has("fn") and not p.has("opens"):
		unlocked[p.id] = true
		show_card(p)
		return
	if p.has("opens"):
		open[str(p.opens)] = true
		have[p.id] = true
		_say("%s: unlocked" % p.name)
		return
	have[p.id] = true
	for g in p.get("gives", []):
		have[str(g)] = true
	for g in p.get("give", []):
		player.inv.give(str(g[0]), int(g[1]))
	if p.id == "c1_map1" or p.id == "c1_vmap":
		if player.inv.count("map") <= 0:
			player.inv.give("map")
		var mp := get_tree().get_first_node_in_group("map")
		if mp:  # the torn City half shows the City, the post office's map shows Farm Village
			mp.learn("B" if p.id == "c1_map1" else "A")
	_say("%s: taken%s" % [p.name, " (in your journal, J)" if p.kind == "note" else ""])


func show_card(p: Dictionary) -> void:
	card_on = p
	card_title.text = p.name
	card_text.text = str(p.get("text", ""))
	card.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_card(take_it: bool) -> void:
	var p = card_on
	card_on = null
	card.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if take_it and p != null:
		for q in placed:
			if q.p.id == p.id:
				take(q, true, true)
				return


# ---------- locks ----------

func lock_hint(id: String) -> String:
	var l = lock_by_id(id)
	var how := "use the keypad"
	if l.has("needs"):
		how = "try the door"
	elif l.has("key"):
		how = "unlock with the key" if have.has(str(l.key)) else "try the door"
	elif l.has("tool"):
		how = "pry it open with the crowbar" if player.inv.count(str(l.tool)) > 0 else "try the door"
	elif not l.has("code"):
		how = "try the door"
	return "Locked: %s   E   %s" % [l.name, how]


func _unlock(l: Dictionary, how: String) -> void:
	open[l.id] = true
	_say("%s: %s" % [l.name, how])


func try_lock(id: String) -> void:
	var l = lock_by_id(id)
	if l == null:
		return
	if l.has("needs"):
		if _has_all(l.needs):
			_unlock(l, str(l.get("how", "opened")))
		elif l.has("note") and not have.has(str(l.note)):
			_say(str(l.get("needText", "")))
			var np = pick_by_id(str(l.note))
			if np != null:
				show_card(np)
				card_on = null  # read here; the page goes in the journal now
				have[str(l.note)] = true
		else:
			_say(str(l.get("needText", "Not yet")))
		return
	if l.has("key"):
		if have.has(str(l.key)):
			var kp = pick_by_id(str(l.key))
			_unlock(l, "opened with the %s" % (str(kp.name).to_lower() if kp != null else "key"))
		else:
			_say(str(l.get("keyText", "Locked")))
		return
	if l.has("tool"):
		if player.inv.count(str(l.tool)) <= 0:
			_say(str(l.get("toolText", "Locked")))
			return
		_alert(25.0)
		_start("Prying the %s open (loud)" % str(l.name).to_lower(), float(l.get("time", 4)), func(): _unlock(l, "pried open"))
		return
	if l.has("code"):
		keypad(str(l.name), str(l.get("codeText", "")), str(l.code), func(): _unlock(l, "the keypad beeps twice and the lock clicks"))
		return
	_say("%s: there's no way through here yet" % l.name)


func _alert(r: float) -> void:
	var zm := get_tree().get_first_node_in_group("zombies")
	if zm:
		zm.alert(player.global_position, r)


func _start(text: String, sec: float, done: Callable) -> void:
	act = {"t": sec, "text": text, "at": player.global_position, "done": done}
	_say(text)


# ---------- the keypad, the computer and the journal ----------

func keypad(title: String, text: String, code: String, ok: Callable, pc := false) -> void:
	pad_title.text = title
	pad_msg.text = (text + "\n" if text != "" else "") + ("Type the password, Enter. Esc walks away" if pc else "Type the digits, Enter. Esc steps away")
	pad_code = code
	pad_ok = ok
	pad_edit.text = ""
	pad_edit.secret = pc
	pad_edit.max_length = 12 if pc else code.length()
	pad.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pad_edit.grab_focus()


func _pad_enter(t: String) -> void:
	if t.strip_edges() == pad_code:
		pad.visible = false
		pad_edit.release_focus()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		pad_ok.call()
	else:
		pad_edit.text = ""
		pad_msg.text = "ACCESS DENIED. Try again (Esc to step away)"


func _pad_close() -> void:
	pad.visible = false
	pad_edit.release_focus()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func toggle_journal() -> void:
	journal.visible = not journal.visible
	if not journal.visible:
		return
	var t := "[b]Journal[/b]   (J to close)\n"
	var keys: Array = []
	var notes: Array = []
	for p in picks:
		if not have.has(p.id) or not live(p):
			continue
		if p.kind == "note":
			notes.append(p)
		elif p.kind == "key" or p.kind == "part":
			keys.append(p)
	t += "\n[b]Keys and parts[/b]\n"
	if keys.is_empty():
		t += "  none yet\n"
	for p in keys:
		t += "  %s%s\n" % [p.name, "   (open it in the journal: it rattles)" if p.has("inner") and not have.has(str(p.inner)) else ""]
	t += "\n[b]Notes[/b]\n"
	if notes.is_empty():
		t += "  none yet\n"
	for p in notes:
		t += "  [b]%s[/b]\n  %s\n\n" % [p.name, p.get("text", "")]
	# the snap tin: open it here and the key inside is yours
	for p in keys:
		if p.has("inner") and not have.has(str(p.inner)):
			have[str(p.inner)] = true
			t += "\nYou prise the %s open: %s\n" % [str(p.name).to_lower(), str(p.get("open", ["", "", "something inside"])[2])]
	journal_text.text = t


func _ui() -> void:
	card = _panel(Vector2(560, 260))
	var v := VBoxContainer.new()
	card.add_child(v)
	card_title = Label.new()
	card_title.add_theme_font_size_override("font_size", 22)
	v.add_child(card_title)
	card_text = Label.new()
	card_text.autowrap_mode = TextServer.AUTOWRAP_WORD
	card_text.custom_minimum_size = Vector2(520, 0)
	v.add_child(card_text)
	var k := Label.new()
	k.text = "E   take it        Esc   leave it"
	k.add_theme_color_override("font_color", Color(0.95, 0.85, 0.5))
	v.add_child(k)
	pad = _panel(Vector2(420, 190))
	var v2 := VBoxContainer.new()
	pad.add_child(v2)
	pad_title = Label.new()
	pad_title.add_theme_font_size_override("font_size", 20)
	v2.add_child(pad_title)
	pad_msg = Label.new()
	pad_msg.autowrap_mode = TextServer.AUTOWRAP_WORD
	pad_msg.custom_minimum_size = Vector2(380, 0)
	v2.add_child(pad_msg)
	pad_edit = LineEdit.new()
	pad_edit.add_theme_font_size_override("font_size", 28)
	pad_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	pad_edit.text_submitted.connect(_pad_enter)
	v2.add_child(pad_edit)
	journal = _panel(Vector2(640, 520))
	journal_text = RichTextLabel.new()
	journal_text.bbcode_enabled = true
	journal_text.custom_minimum_size = Vector2(600, 480)
	journal.add_child(journal_text)


func _panel(size: Vector2) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.09, 0.1, 0.94)
	sb.border_color = Color(0.55, 0.47, 0.3)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(16)
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size = size
	pc.set_anchors_preset(Control.PRESET_CENTER)
	pc.position = -size / 2.0
	pc.visible = false
	add_child(pc)
	return pc


# ---------- every frame ----------

func _process(dt: float) -> void:
	if player == null:
		return
	var g: Vector3 = player.global_position
	for q in placed:
		var near := absf(q.pos.x - g.x) < 60.0 and absf(q.pos.z - g.z) < 60.0 and not gone(q.p)
		if near and q.node == null:
			_make(q)
		elif not near and q.node != null:
			q.node.queue_free()
			q.node = null
		if q.node != null:
			var s := 0.85 + 0.25 * sin(Time.get_ticks_msec() / 260.0 + q.pos.x)
			q.node.pixel_size = 0.3 / 64.0 * s
	for c in [card, pad, journal]:
		var vp := get_viewport().get_visible_rect().size
		c.position = (vp - c.size) / 2.0
	if not act.is_empty():
		if g.distance_to(act.at) > 0.6 or not player.alive:
			act = {}
		else:
			act.t -= dt
			if act.t <= 0.0:
				var f: Callable = act.done
				act = {}
				f.call()


func hint() -> String:
	if not act.is_empty():
		return "%s... %d s" % [act.text, ceili(act.t)]
	var q = nearest()
	if q == null:
		return ""
	var p: Dictionary = q.p
	if p.get("fn", "") == "heli" and story:
		var miss: Array = story._missing()
		return "Helicopter G-HELI   E   get in" + ("" if miss.is_empty() else "   (missing: %s)" % ", ".join(miss))
	if p.has("fn") or p.has("opens"):
		return "%s   E   use" % p.name
	return "Something glints here   E   look"


func _input(e: InputEvent) -> void:
	if player == null:
		return
	if pad.visible:
		if e is InputEventKey and e.pressed and (e as InputEventKey).keycode == KEY_ESCAPE:
			_pad_close()
			get_viewport().set_input_as_handled()
		return
	if card.visible:
		if e is InputEventKey and e.pressed and not e.echo:
			var kc := (e as InputEventKey).keycode
			if kc == KEY_E or kc == KEY_ESCAPE:
				close_card(kc == KEY_E)
				get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).keycode == KEY_J:
		if get_viewport().gui_get_focus_owner() is LineEdit:
			return
		toggle_journal()
		get_viewport().set_input_as_handled()
		return
	if not player.alive or not act.is_empty() or player.in_car != null:
		return
	if e.is_action_pressed("interact") and not e.is_echo():
		if get_viewport().gui_get_focus_owner() is LineEdit:
			return
		var bp := get_tree().get_first_node_in_group("backpack")
		if bp and bp.visible:
			return
		var q = nearest()
		if q != null:
			take(q)
			get_viewport().set_input_as_handled()


## A new run of a chapter (quest.js questReset + main.js storyNew): forget what you
## found and opened in it, wake in your hotel room with no map (you find a torn one),
## the opening words.
func start_chapter(c: int) -> void:
	for r in locks + picks:
		if int(r.get("ch", 0)) == c:
			open.erase(r.id)
			have.erase(r.id)
			for g in r.get("gives", []):
				have.erase(str(g))
			if r.has("inner"):
				have.erase(str(r.inner))
	for k in ["battery", "inst_battery", "c1_battery_dead"]:
		have.erase(k)
	unlocked.clear()
	ch = c
	attach()
	if c == 1 and city_story.has("hotelBed"):
		player.global_position = city_story.hotelBed
		player.inv.remove("map", 99)
		player.inv.remove("helibat", 99)
		if story:
			story.intro()


func save_state() -> Dictionary:
	return {"have": have.keys(), "open": open.keys(), "ch": ch}


func load_state(s: Dictionary) -> void:
	have.clear()
	open.clear()
	for k in s.get("have", []):
		have[str(k)] = true
	for k in s.get("open", []):
		open[str(k)] = true
	ch = int(s.get("ch", 0))
	if "--chapter=1" in OS.get_cmdline_user_args():
		ch = 1
	attach()


func _test() -> void:
	print("QUEST placed ", placed.size(), " pickups, chapter ", ch, "  City story spots ", city_story.keys())
	if ch == 1:
		_test_city()
		return
	var n := 0
	for d in doors.list:
		if d.has("quest"):
			n += 1
	print("QUEST doors with a story lock: ", n)
	# Hometown: the garage (crowbar) -> the police key -> the police station -> the note -> the arms store keypad
	var gd = null
	for d in doors.list:
		if d.get("quest", "") == "ht_garage":
			gd = d
	if gd == null:
		return
	print("QUEST garage hint: ", lock_hint("ht_garage"), "  door opens: ", doors.toggle(gd))
	player.inv.give("crowbar")
	try_lock("ht_garage")
	act.done.call()
	act = {}
	print("QUEST garage open: ", is_open_id("ht_garage"))
	var kq = null
	for q in placed:
		if q.p.id == "key_police":
			kq = q
	take(kq)
	print("QUEST card: ", card.visible, " ", card_title.text)
	close_card(true)
	try_lock("ht_police")
	print("QUEST police open: ", is_open_id("ht_police"))
	keypad("x", "", "4719", func(): _unlock(lock_by_id("ht_arms"), "the keypad beeps twice and the lock clicks"))
	_pad_enter("1111")
	print("QUEST wrong code still shut: ", not is_open_id("ht_arms"))
	_pad_enter("4719")
	print("QUEST arms store open: ", is_open_id("ht_arms"), "  save ", save_state())


func _test_city() -> void:
	var ids: Array = []
	for q in placed:
		if q.top >= 0.0:
			ids.append(q.p.id)
	print("QUEST City pickups placed: ", ids)
	# the crowbar in the tyre shop -> Reed's strongbox (pry) -> his desk (the key) -> the base key
	var by := {}
	for q in placed:
		by[q.p.id] = q
	take(by.c1_crowbar)
	close_card(true)
	print("QUEST crowbar in the backpack: ", player.inv.count("crowbar"))
	take(by.c1_toolbox)
	print("QUEST prying: ", act.get("text", ""))
	act.done.call()
	act = {}
	close_card(true)
	take(by.c1_reed)
	close_card(true)
	print("QUEST base key: ", have.has("key_base"))
