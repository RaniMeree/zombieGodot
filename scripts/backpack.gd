extends CanvasLayer
## The backpack window (the browser game's ui.js, 23-30 Nov): your backpack on
## the left, the place or pile in front of you on the right, item pictures in
## square slots with a count and a wear bar, tabs by kind, and a strip with what
## the selected thing is and what you can do with it.
##
## Tab opens and closes it. E at a place opens it with that place; E or Space
## then takes everything and closes. Click selects; double-click uses, holds,
## wears or takes; Shift+click moves the whole stack across; right-click drops
## (or takes) one. You can keep walking while it is open.

const I := preload("res://scripts/items.gd")
const TABS := ["All", "Food", "Medical", "Weapons", "Ammo", "Clothes", "Tools"]
const SLOT := 64

var player
var loot  # loot.gd
var box := {}           # the open place or pile ({} = none)
var box_only := false   # opened with E: only the box until Tab
var tab := "All"
var sel_id := ""
var sel_side := ""      # "bag" or "box"
var root: Control
var bag_title: Label
var bag_grid: GridContainer
var box_panel: PanelContainer
var box_title: Label
var box_grid: GridContainer
var worn_line: Label
var info: Label
var buttons: HBoxContainer
var tabs_row: HBoxContainer
var last_click := 0
var last_click_id := ""


func _ready() -> void:
	layer = 5
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.custom_minimum_size = Vector2(1000, 620)
	col.position = Vector2(-500, -310)
	col.add_theme_constant_override("separation", 8)
	root.add_child(col)
	tabs_row = HBoxContainer.new()
	col.add_child(tabs_row)
	for t in TABS:
		var b := Button.new()
		b.text = t
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): tab = t; refresh())
		tabs_row.add_child(b)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	var left := _panel(row)
	var lv := VBoxContainer.new()
	left.add_child(lv)
	bag_title = _text(lv, 20)
	worn_line = _text(lv, 14)
	worn_line.autowrap_mode = TextServer.AUTOWRAP_WORD
	worn_line.custom_minimum_size.x = 460
	bag_grid = _grid(lv)
	box_panel = _panel(row)
	var rv := VBoxContainer.new()
	box_panel.add_child(rv)
	box_title = _text(rv, 20)
	var all := Button.new()
	all.text = "Take all  (E)"
	all.focus_mode = Control.FOCUS_NONE
	all.pressed.connect(take_all)
	rv.add_child(all)
	box_grid = _grid(rv)
	var strip := _panel(col)
	strip.custom_minimum_size.y = 96
	var sv := VBoxContainer.new()
	strip.add_child(sv)
	info = _text(sv, 16)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD
	info.custom_minimum_size.x = 960
	buttons = HBoxContainer.new()
	sv.add_child(buttons)
	visible = false
	player.inv.changed.connect(func(): if visible: refresh())


func _panel(parent: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.085, 0.09, 0.92)
	sb.border_color = Color(0.3, 0.3, 0.3)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(10)
	sb.set_corner_radius_all(4)
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	return p


func _text(parent: Control, size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.9, 0.88, 0.82))
	parent.add_child(l)
	return l


func _grid(parent: Control) -> GridContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.custom_minimum_size = Vector2(470, 380)
	parent.add_child(sc)
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	sc.add_child(g)
	return g


# ---------- open and close ----------

func toggle() -> void:
	if visible and not box_only:
		close()
	else:
		open(loot.nearest(player.global_position), false)


func open(s: Dictionary, only: bool) -> bool:
	if not s.is_empty() and not loot.open(s):
		return false
	box = s
	box_only = only and not s.is_empty()
	sel_id = ""
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()
	return true


func close() -> void:
	visible = false
	box = {}
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	player.settle = 0.2


func _process(_dt: float) -> void:
	if visible and not box.is_empty():
		var p: Vector3 = player.global_position
		if Vector2(box.pos.x - p.x, box.pos.z - p.z).length() > loot.REACH + 0.6:
			box = {}  # walked away from it
			if box_only:
				close()
			else:
				refresh()


func take_all() -> void:
	if box.is_empty():
		return
	var r: Array = loot.take_all(box)
	if not r[1].is_empty():
		player.weapons._say("Your backpack is full")
	if box_only:
		close()
	else:
		refresh()


# ---------- drawing ----------

func refresh() -> void:
	for b in tabs_row.get_children():
		(b as Button).button_pressed = b.text == tab
	var inv = player.inv
	bag_title.text = "%s   %.1f / %.0f kg" % [I.item_name(inv.bag), inv.weight(), inv.capacity()]
	var sk: Array = []  # your skills, the ones you have any of
	for k in player.skills.SKILLS:
		if player.skills.level(k) > 0:
			sk.append("%s %d" % [player.skills.SKILLS[k].name, player.skills.level(k)])
	if not sk.is_empty():
		bag_title.text += "      " + ", ".join(sk)
	var w: Array = []
	for s in inv.worn:
		w.append(I.item_name(inv.worn[s]))
	worn_line.text = "Wearing: " + (", ".join(w) if not w.is_empty() else "your own clothes")
	_fill(bag_grid, inv.items, "bag")
	box_panel.visible = not box.is_empty()
	bag_grid.get_parent().get_parent().get_parent().visible = not box_only
	if not box.is_empty():
		box_title.text = box.label + ("   (empty)" if box.items.is_empty() else "")
		_fill(box_grid, box.items, "box")
	_info()


func _fill(grid: GridContainer, items: Dictionary, side: String) -> void:
	for c in grid.get_children():
		c.queue_free()
	for id in items:
		if tab != "All" and I.kind(id) != tab:
			continue
		var b := Button.new()
		b.custom_minimum_size = Vector2(SLOT + 8, SLOT + 8)
		b.icon = I.icon(id, SLOT)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.expand_icon = false
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "%s  (%.2f kg)" % [I.item_name(id), I.kg(id)]
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.14, 0.14, 0.15) if not (id == sel_id and side == sel_side) else Color(0.25, 0.24, 0.2)
		sb.border_color = I.icon_color(id).darkened(0.3)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(3)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		var n: int = items[id]
		if n > 1:
			var l := Label.new()
			l.text = str(n)
			l.add_theme_font_size_override("font_size", 14)
			l.add_theme_color_override("font_outline_color", Color.BLACK)
			l.add_theme_constant_override("outline_size", 4)
			l.position = Vector2(4, SLOT - 14)
			b.add_child(l)
		if side == "bag" and player.weapons.wear.has(id):
			var d: Dictionary = player.weapons.DATA[id].melee
			var bar := ColorRect.new()
			bar.color = Color(0.4, 0.85, 0.4) if player.weapons.wear[id] > d.uses * 0.3 else Color(0.9, 0.4, 0.3)
			bar.size = Vector2((SLOT) * player.weapons.wear[id] / float(d.uses), 4)
			bar.position = Vector2(4, SLOT + 2)
			b.add_child(bar)
		if side == "bag" and id == player.weapons.current:
			b.text = "✋"
		b.gui_input.connect(func(e): _slot_input(e, id, side))
		grid.add_child(b)


func _info() -> void:
	for c in buttons.get_children():
		c.queue_free()
	if sel_id == "" or (sel_side == "bag" and player.inv.count(sel_id) <= 0) or (sel_side == "box" and (box.is_empty() or not box.items.has(sel_id))):
		sel_id = ""
		info.text = "Click a thing to see it. Double-click uses or takes it; Shift+click moves the whole stack; right-click drops or takes one."
		return
	var it := I.item(sel_id)
	var t := "%s   %.2f kg" % [it.get("name", sel_id), I.kg(sel_id)]
	if it.has("use"):
		var parts: Array = []
		for k in it.use:
			if k != "sick":
				parts.append("+%d %s" % [it.use[k], {"hp": "health", "food": "food", "water": "water"}.get(k, k)])
		if it.use.has("sick"):
			parts.append("may make you sick")
		t += "   " + ", ".join(parts)
	if it.has("melee"):
		t += "   damage %s, reach %s m" % [it.melee.dmg, it.melee.reach]
	if it.has("gun"):
		t += "   damage %s, range %s m, %s rounds" % [it.gun.dmg, it.gun.range, it.gun.get("mag", 1)]
	if it.has("bag"):
		t += "   holds %s kg" % it.bag
	if it.has("armor"):
		t += "   bites hurt %d%% less" % roundi(float(it.armor) * 100.0)
	if it.has("rot"):
		t += "   goes bad in %s days" % it.rot
	info.text = t
	if sel_side == "bag":
		var a := _action(sel_id)
		if a != "":
			_button(a, func(): _use(sel_id))
		if player.weapons.DATA.has(sel_id) and player.weapons.DATA[sel_id].get("melee", {}).get("charged", false):
			_button("Charge", func(): player.weapons.charge(sel_id))
		_button("Drop one", func(): loot.drop(sel_id, 1))
		if player.inv.count(sel_id) > 1:
			_button("Drop all", func(): loot.drop(sel_id, player.inv.count(sel_id)))
	else:
		_button("Take", func(): _take(sel_id, 1))
		if box.items.get(sel_id, 0) > 1:
			_button("Take all of these", func(): _take(sel_id, box.items[sel_id]))


func _button(t: String, f: Callable) -> void:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): f.call(); refresh())
	buttons.add_child(b)


## What double-click does to a thing in the backpack.
func _action(id: String) -> String:
	var it := I.item(id)
	if player.weapons.DATA.has(id):
		return "Put away" if player.weapons.current == id else "Hold"
	if it.has("use"):
		return "Drink" if it.use.has("water") and not it.use.has("food") else ("Use" if it.use.has("hp") else "Eat")
	if it.has("wear"):
		return "Wear"
	if it.has("act"):
		return it.act
	return ""


func _use(id: String) -> void:
	var it := I.item(id)
	if player.weapons.DATA.has(id) or player.weapons.BOOM.is_throw(id):
		player.weapons.hold("fists" if player.weapons.current == id else id)
		return
	if id == "generator" or id == "radio":
		var gr := get_tree().get_first_node_in_group("gear")
		if gr:
			close()
			if id == "generator":
				gr.place_generator()
			else:
				gr.listen()
		return
	if it.has("make"):
		var bm := get_tree().get_first_node_in_group("boom")
		if bm:
			bm.make(id)
		refresh()
		return
	if it.has("use"):
		player.inv.remove(id)
		player.surv.eat(it.use, id)
		return
	if id == "antibiotics":
		player.surv.take_antibiotics()
		return
	var fm := get_tree().get_first_node_in_group("farm")
	if fm and id == "shovel":
		close()
		fm.dig()
		return
	if it.has("manual"):
		player.inv.remove(id, 1)
		player.weapons._say(player.skills.read(str(it.manual)))
		return
	if id == "fishtrap":
		var wa := get_tree().get_first_node_in_group("water")
		if wa:
			close()
			wa.place_trap()
			return
	if id == "hen":
		var an := get_tree().get_first_node_in_group("animals")
		if an:
			close()
			an.release_hen()
			return
	if fm and id == "soil":
		close()
		fm.place_soil()
		return
	if id == "serum":
		player.surv.inject_serum()
		return
	if it.has("wear"):
		player.inv.wear(id)
		return
	player.weapons._say("%s: not in this version yet" % it.get("name", id))


func _take(id: String, n: int) -> void:
	var k: int = loot.take(box, id, n)
	if k == 0:
		player.weapons._say("Your backpack is full")
	elif k < 0:
		player.weapons._say("Your backpack is bigger")


func _slot_input(e: InputEvent, id: String, side: String) -> void:
	if not (e is InputEventMouseButton and e.pressed):
		return
	var mb := e as InputEventMouseButton
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		if side == "bag":
			loot.drop(id, 1)
		else:
			_take(id, 1)
		refresh()
		return
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.shift_pressed:
		if side == "bag":
			loot.drop(id, player.inv.count(id))
		else:
			_take(id, box.items.get(id, 0))
		refresh()
		return
	var now := Time.get_ticks_msec()
	if mb.double_click or (now - last_click < 350 and last_click_id == id):
		if side == "bag":
			_use(id)
		else:
			_take(id, box.items.get(id, 0) if I.item(id).has("pack") else 1)
		last_click = 0
	else:
		last_click = now
		last_click_id = id
	sel_id = id
	sel_side = side
	refresh()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("backpack"):
		if box_only:
			box_only = false
			refresh()
		else:
			toggle()
		get_viewport().set_input_as_handled()
	elif visible and e.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	elif visible and not box.is_empty() and (e.is_action_pressed("interact") or (e is InputEventKey and e.pressed and e.keycode == KEY_SPACE)):
		take_all()
		get_viewport().set_input_as_handled()
	elif not visible and e.is_action_pressed("interact") and player.alive:
		if player.surv.near_bed():
			player.surv.sleep()
			get_viewport().set_input_as_handled()
			return
		var s: Dictionary = loot.nearest(player.global_position)
		if not s.is_empty():
			if not open(s, true):
				player.weapons._say("It's locked. A crowbar would open it")
			get_viewport().set_input_as_handled()
