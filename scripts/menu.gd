extends CanvasLayer
## The start screen, as in the browser game (account.js, look.js showCreator):
## sign in with your Dead City account or play offline, then make your
## survivor if you have none yet: a name, a background (persona), one of ten
## bodies, skin, hair, clothes colours and a hat. Your survivor turns in a
## preview in the street behind the menu.
##
## Signing in only READS your account (your name and look): nothing is written
## to it from the Godot game until the map matches the browser game's and it
## joins the real server. The survivor you make here is kept on this computer
## (user://profile.json). The sign-in is remembered (user://session.json).

signal done(profile: Dictionary)

const L := preload("res://scripts/look.gd")
const LIVE := "https://zombie-ugo0.onrender.com"
const PROFILE := "user://profile.json"
const SESSION := "user://session.json"

var sb_url := ""
var sb_key := ""
var user_id := ""
var token := ""
var email := ""
var root: Control
var note: Label
var look := L.DEFAULT.duplicate()
var preview          # character.gd
var preview_model := ""
var cam: Camera3D
var at := Vector3.ZERO
var name_edit: LineEdit
var persona_tip: Label
var rows := {}


var story := false  # "Chapter 1": start the story in the Premier Hotel


func _ready() -> void:
	layer = 20
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var p = get_parent().get("player_start")
	at = p if p is Vector3 else Vector3(-120, 0, 0)
	cam = Camera3D.new()
	get_parent().add_child(cam)
	cam.current = true
	_login_screen()
	_try_session()


func _panel(w: float) -> VBoxContainer:
	for c in root.get_children():
		c.queue_free()
	var pc := PanelContainer.new()
	var sbx := StyleBoxFlat.new()
	sbx.bg_color = Color(0.05, 0.06, 0.05, 0.9)
	sbx.border_color = Color(0.4, 0.38, 0.3)
	sbx.set_border_width_all(1)
	sbx.set_content_margin_all(22)
	sbx.set_corner_radius_all(10)
	pc.add_theme_stylebox_override("panel", sbx)
	pc.position = Vector2(60, 60)
	pc.custom_minimum_size = Vector2(w, 0)
	root.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pc.add_child(v)
	return v


func _label(v: Control, t: String, size := 16) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(l)
	return l


func _button(v: Control, t: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.pressed.connect(f)
	v.add_child(b)
	return b


# ---------- signing in ----------

func _graphics_row(v: Control) -> void:
	var row := HBoxContainer.new()
	v.add_child(row)
	var title := Label.new()
	title.text = "Graphics"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var pick := OptionButton.new()
	for label in ["Performance  ·  60%", "Balanced  ·  75%", "Quality  ·  100%"]:
		pick.add_item(label)
	pick.select(get_parent().graphics)
	pick.item_selected.connect(get_parent().choose_graphics)
	row.add_child(pick)


func _login_screen() -> void:
	var v := _panel(440)
	_graphics_row(v)
	_label(v, "DEAD CITY", 34)
	_label(v, "Sign in with your Dead City account, or play offline.")
	var em := LineEdit.new()
	em.placeholder_text = "Email"
	em.text = email
	v.add_child(em)
	var pw := LineEdit.new()
	pw.placeholder_text = "Password"
	pw.secret = true
	v.add_child(pw)
	var h := HBoxContainer.new()
	v.add_child(h)
	_button(h, "Sign in", func(): _sign_in(em.text.strip_edges(), pw.text))
	_button(h, "Play offline", func(): user_id = ""; _profile_local())
	note = _label(v, "No account yet? Make one in the browser game first; then sign in here.", 13)
	pw.text_submitted.connect(func(_t): _sign_in(em.text.strip_edges(), pw.text))
	_place_cam()


func _say(t: String, bad := false) -> void:
	if note:
		note.text = t
		note.add_theme_color_override("font_color", Color(1, 0.55, 0.45) if bad else Color(0.85, 0.85, 0.8))


func _http(url: String, method: int, headers: PackedStringArray, body := "") -> Array:
	var r := HTTPRequest.new()
	r.timeout = 60.0
	add_child(r)
	var err := r.request(url, headers, method, body)
	if err != OK:
		r.queue_free()
		return [0, ""]
	var res: Array = await r.request_completed
	r.queue_free()
	return [res[1], (res[3] as PackedByteArray).get_string_from_utf8()]


## The game's public Supabase address and key, from the live game (as the browser gets them).
func _env() -> bool:
	if sb_url != "":
		return true
	_say("Reaching the game server (it can take half a minute to wake up)...")
	var r := await _http(LIVE + "/env.js", HTTPClient.METHOD_GET, PackedStringArray())
	if r[0] != 200:
		_say("Couldn't reach the game server. Play offline for now.", true)
		return false
	var u := RegEx.create_from_string("SUPABASE_URL = \"([^\"]*)\"").search(r[1])
	var k := RegEx.create_from_string("SUPABASE_ANON_KEY = \"([^\"]*)\"").search(r[1])
	if u == null or k == null or u.get_string(1) == "":
		_say("Accounts aren't set up on the game server. Play offline.", true)
		return false
	sb_url = u.get_string(1)
	sb_key = k.get_string(1)
	return true


func _sign_in(em: String, pw: String) -> void:
	email = em
	if not RegEx.create_from_string("^\\S+@\\S+\\.\\S+$").search(em):
		_say("Enter a valid email address", true)
		return
	if pw.length() < 8:
		_say("The password needs at least 8 characters", true)
		return
	if not await _env():
		return
	_say("Signing in...")
	var r := await _http(sb_url + "/auth/v1/token?grant_type=password", HTTPClient.METHOD_POST,
		PackedStringArray(["apikey: " + sb_key, "Content-Type: application/json"]), JSON.stringify({"email": em, "password": pw}))
	await _signed(r)


func _signed(r: Array) -> void:
	var d = JSON.parse_string(r[1]) if r[1] != "" else null
	if r[0] != 200 or not d is Dictionary or not d.has("access_token"):
		var why: String = str(d.get("error_description", d.get("msg", ""))) if d is Dictionary else ""
		_say(("Sign-in failed: " + why) if why != "" else "Sign-in failed. Check the email and password.", true)
		_forget()
		return
	token = d.access_token
	user_id = str(d.user.id)
	email = str(d.user.get("email", email))
	var f := FileAccess.open(SESSION, FileAccess.WRITE)
	f.store_string(JSON.stringify({"refresh": d.refresh_token, "url": sb_url, "key": sb_key}))
	await _profile_online()


func _try_session() -> void:
	if not FileAccess.file_exists(SESSION):
		return
	var s = JSON.parse_string(FileAccess.get_file_as_string(SESSION))
	if not s is Dictionary:
		return
	sb_url = s.url
	sb_key = s.key
	_say("Signing you in again...")
	var r := await _http(sb_url + "/auth/v1/token?grant_type=refresh_token", HTTPClient.METHOD_POST,
		PackedStringArray(["apikey: " + sb_key, "Content-Type: application/json"]), JSON.stringify({"refresh_token": s.refresh}))
	if r[0] == 200:
		await _signed(r)
	else:
		_forget()
		_say("Sign in again, or play offline.")


func _forget() -> void:
	if FileAccess.file_exists(SESSION):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SESSION))


## Signed in: your name and look from the account (read only).
func _profile_online() -> void:
	_say("Loading your survivor...")
	var r := await _http(sb_url + "/rest/v1/profiles?user_id=eq." + user_id + "&select=name,look", HTTPClient.METHOD_GET,
		PackedStringArray(["apikey: " + sb_key, "Authorization: Bearer " + token]))
	var rows_ = JSON.parse_string(r[1]) if r[0] == 200 else null
	if rows_ is Array and not rows_.is_empty():
		var row: Dictionary = rows_[0]
		var lk: Dictionary = row.get("look", {}) if row.get("look") is Dictionary else {}
		look = L.DEFAULT.duplicate()
		look.merge(lk, true)
		look.name = str(row.name)
		_ready_screen(true)
	else:
		_profile_local()


func _profile_local() -> void:
	if FileAccess.file_exists(_profile_file()):
		var s = JSON.parse_string(FileAccess.get_file_as_string(_profile_file()))
		if s is Dictionary and s.has("name"):
			look = L.DEFAULT.duplicate()
			look.merge(s, true)
			_ready_screen(false)
			return
	_creator()


func _profile_file() -> String:
	return PROFILE if user_id == "" else "user://profile_%s.json" % user_id.substr(0, 8)


## You have a survivor: carry on, or change the look.
func _ready_screen(from_account: bool) -> void:
	var v := _panel(440)
	_graphics_row(v)
	_label(v, "Welcome back, %s" % look.name, 26)
	_label(v, ("Signed in as %s. Your name and look come from your account." % email) if from_account else "Playing offline: your survivor is kept on this computer.", 14)
	_button(v, "Play", _pick_region)
	_button(v, "Chapter 1: The Broadcast (starts the story anew)", _go_story)
	_button(v, "Change my look", _creator)
	if user_id != "":
		_button(v, "Sign out", func(): _forget(); user_id = ""; token = ""; _login_screen())
	_show_preview()


# ---------- the creator ----------

func _creator() -> void:
	var v := _panel(470)
	_label(v, "Your survivor", 26)
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Name (2 to 20 letters)"
	name_edit.max_length = 16
	name_edit.text = str(look.get("name", ""))
	v.add_child(name_edit)
	var pr := OptionButton.new()
	var keys: Array = L.PERSONAS.keys()
	for k in keys:
		pr.add_item(L.PERSONAS[k].name)
	pr.selected = maxi(0, keys.find(look.get("persona", "survivor")))
	pr.item_selected.connect(func(i): look.persona = keys[i]; persona_tip.text = L.PERSONAS[keys[i]].tip)
	v.add_child(pr)
	persona_tip = _label(v, L.PERSONAS[look.get("persona", "survivor")].tip, 13)
	var names: Array = []
	for b in L.BODIES:
		names.append(b.name)
	_choice(v, "Body", "body", names)
	_choice(v, "Skin", "skin", range(L.SKIN.size()).map(func(i): return "Tone %d" % (i + 1)))
	_choice(v, "Hair", "hair", range(L.HAIR.size()).map(func(i): return "Colour %d" % (i + 1)))
	for part in ["top", "bottom", "shoes"]:
		_choice(v, {"top": "Top", "bottom": "Trousers", "shoes": "Shoes"}[part], part, L.CLOTH_NAMES)
	_choice(v, "Hat", "hat", L.HATS)
	_choice(v, "Hat colour", "hatc", L.CLOTH_NAMES)
	var h := HBoxContainer.new()
	v.add_child(h)
	_button(h, "Random", _random)
	_button(h, "Start", _save_and_go)
	note = _label(v, "Remy's clothes take any colour; the other bodies come dressed (skin and hair change).", 13)
	_show_preview()


func _choice(v: Control, title: String, key: String, opts: Array) -> void:
	var h := HBoxContainer.new()
	v.add_child(h)
	var l := Label.new()
	l.text = title
	l.custom_minimum_size.x = 110
	h.add_child(l)
	var ob := OptionButton.new()
	ob.custom_minimum_size.x = 300
	for o in opts:
		ob.add_item(str(o))
	ob.selected = int(look.get(key, 0))
	ob.item_selected.connect(func(i): look[key] = i; _show_preview())
	h.add_child(ob)
	rows[key] = ob


func _random() -> void:
	for k in ["body", "skin", "hair", "top", "bottom", "shoes", "hat", "hatc"]:
		var n: int = {"body": L.BODIES.size(), "skin": L.SKIN.size(), "hair": L.HAIR.size(), "hat": L.HATS.size()}.get(k, L.CLOTH.size())
		look[k] = randi() % n
		if rows.has(k):
			rows[k].selected = look[k]
	_show_preview()


func _save_and_go() -> void:
	var nm := name_edit.text.strip_edges()
	var rx := RegEx.create_from_string("^[\\p{L}\\p{N}_\\- ]{3,16}$")
	if rx.search(nm) == null:
		_say("The name needs 3 to 16 letters or numbers", true)
		return
	look.name = nm
	var f := FileAccess.open(_profile_file(), FileAccess.WRITE)
	f.store_string(JSON.stringify(look))
	_pick_region()


## Where to start (regions.js pickRegion): carry on where you were, or one of the towns.
var region := ""


func _pick_region() -> void:
	var v := _panel(560)
	_label(v, "Where do you start?", 24)
	_button(v, "Carry on where you were", _go)
	var rs = JSON.parse_string(FileAccess.get_file_as_string("res://assets/regions.json")) if FileAccess.file_exists("res://assets/regions.json") else []
	for r in rs:
		var b := _button(v, "%s   (%s)" % [r.name, r.dead], _go_region.bind(str(r.id)))
		b.tooltip_text = r.line
	_button(v, "Back", func(): _ready_screen(user_id != ""))


func _go_region(id: String) -> void:
	region = id
	_go()


func _go_story() -> void:
	story = true
	_go()


func _go() -> void:
	if user_id != "" and token != "":  # the survivor kept with your account, when it is newer than this computer's
		_say("Fetching your survivor...")
		var cl := preload("res://scripts/cloud.gd").new()
		add_child(cl)
		cl.sb_url = sb_url
		cl.sb_key = sb_key
		cl.token = token
		cl.user_id = user_id
		var cs = await cl.pull()
		var path := "user://survivor_%s.json" % user_id.substr(0, 8)
		var mine = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if cs is Dictionary and (not mine is Dictionary or float(cs.get("at", 0)) > float(mine.get("at", 0))):
			var f := FileAccess.open(path, FileAccess.WRITE)
			f.store_string(JSON.stringify(cs))
			f.close()
		cl.queue_free()
	if preview:
		preview.queue_free()
	cam.queue_free()
	var prof := look.duplicate()
	prof["account"] = user_id
	prof["email"] = email
	prof["story"] = story
	prof["region"] = region
	done.emit(prof)
	queue_free()


# ---------- the preview ----------

func _place_cam() -> void:
	cam.global_position = at + Vector3(-2.6, 1.35, -0.9)
	cam.look_at(at + Vector3(0, 1.0, -0.9))


func _show_preview() -> void:
	var mp := L.model_path(look)
	if preview == null or mp != preview_model:
		if preview:
			preview.queue_free()
		preview = preload("res://scripts/character.gd").new()
		preview.model_path = mp
		preview.height = L.body_of(look).h
		preview.hip_ref = 209.15
		get_parent().add_child(preview)
		preview.global_position = at
		preview_model = mp
	L.apply(preview, look)
	_place_cam()


func _process(dt: float) -> void:
	if preview:
		preview.rotation.y += dt * 0.5
