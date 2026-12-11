extends RefCounted
## Every item, what can be found where, and the rules for searching (the browser
## game's loot.js). The tables themselves are in assets/items.json, exported
## straight from loot.js and zombies.js so the numbers stay exactly the same:
## names, weights, what using it does, the [item, chance] lists of each kind of
## place, and what each kind of zombie carried. Pictures (assets/icons.json) are
## the game-icons.net shapes the browser game used (CC BY 3.0, see CREDITS).

const ONE_EMPTY := 0.3                    # a place holds one thing at most; this share hold nothing
const MANY := ["airdrop", "armory"]       # ... except these: the big finds stay full
const CLOTH_COLORS := ["#4a4a4e", "#9a9a9e", "#f2f0ea", "#c8362c", "#3a6ec8", "#3f9a4a", "#d4a53a", "#7a5434", "#26262a", "#e07a24", "#7a4ab0", "#2a9a94"]

static var _data := {}
static var _icons := {}
static var _tex := {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/items.json"))
	return _data


static func item(id: String) -> Dictionary:
	return data().items.get(id, {"name": id, "kg": 0.0})


static func has(id: String) -> bool:
	return data().items.has(id)


static func item_name(id: String) -> String:
	return item(id).get("name", id)


static func kg(id: String) -> float:
	return float(item(id).get("kg", 0.0))


## Which tab of the backpack it belongs to.
static func kind(id: String) -> String:
	var it := item(id)
	if it.has("gun") or it.has("melee") or it.has("throw"):
		return "Weapons"
	if it.has("pack"):
		return "Ammo"
	if it.has("wear") or it.has("bag") or id == "vest":
		return "Clothes"
	var u: Dictionary = it.get("use", {})
	if u.has("hp") or id in ["antibiotics", "serum"]:
		return "Medical"
	if u.has("food") or u.has("water"):
		return "Food"
	return "Tools"


static func any_cloth() -> String:
	var r := randf()
	var c := randi() % CLOTH_COLORS.size()
	if r < 0.08:
		return ["leather", "workboots"][randi() % 2]
	return ["top_", "top_", "bottom_", "bottom_", "shoes_", "cap_", "beanie_"][randi() % 7] + str(c)


static func any_winter() -> String:
	var r := randf()
	return "wintercoat" if r < 0.22 else "parka" if r < 0.27 else "sweater" if r < 0.47 else "thermals" if r < 0.6 else "winterboots" if r < 0.72 else "gloves" if r < 0.87 else "scarf"


static func _resolve(id: String) -> String:
	return any_cloth() if id == "anycloth" else any_winter() if id == "anywinter" else id


## Roll a list of [item, chance] once: each comes up on its own.
static func roll(list: Array, mul := 1.0) -> Array:
	var out: Array = []
	for e in list:
		if randf() < float(e[1]) * mul:
			out.append(_resolve(e[0]))
	return out


## Ammo comes in boxes of several rounds; everything else is one.
static func pack_size(id: String) -> int:
	var p = item(id).get("pack")
	return randi_range(int(p[0]), int(p[1])) if p != null else 1


## What is in a place of this kind, decided the first time someone looks:
## one thing at most (about 30% hold nothing), except supply drops and armouries.
static func fill(kind_id: String) -> Array:
	var table: Array = data().tables.get(kind_id, [])
	var got := roll(table)
	if not kind_id in MANY:
		got = [] if randf() < ONE_EMPTY or got.is_empty() else [got[randi() % got.size()]]
	return got


## What a dead one carried: walkers have lost most of it (a fifth, or half for
## civilians, of the chances); fresh ones still have theirs. One thing at most.
static func zombie_loot(type: String, fresh: bool) -> Array:
	var t: Dictionary = data().ztypes.get(type, data().ztypes.civilian)
	var got := roll(t.loot, 1.0 if fresh else (0.5 if type == "civilian" else 0.2))
	return [] if got.is_empty() else [got[randi() % got.size()]]


static func zombie_label(type: String) -> String:
	return data().ztypes.get(type, {}).get("label", "dead one")


# ---------- pictures ----------

static func _icon_paths(id: String) -> Array:
	if _icons.is_empty():
		_icons = JSON.parse_string(FileAccess.get_file_as_string("res://assets/icons.json"))
	var key := id
	var re := RegEx.create_from_string("^(top|bottom|shoes|cap|beanie)_\\d+$")
	var m := re.search(id)
	if m:
		key = m.get_string(1)
	return _icons.get(key, _icons.get("canned", []))


static func icon_color(id: String) -> Color:
	var re := RegEx.create_from_string("^(top|bottom|shoes|cap|beanie)_(\\d+)$")
	var m := re.search(id)
	if m:
		return Color(CLOTH_COLORS[int(m.get_string(2)) % CLOTH_COLORS.size()])
	match kind(id):
		"Weapons": return Color("#e8d8c0")
		"Ammo": return Color("#e8c060")
		"Medical": return Color("#f08080")
		"Food": return Color("#a8e090")
		"Clothes": return Color("#90b8f0")
	return Color("#ece6da")


## A square picture of the item, `px` pixels wide.
static func icon(id: String, px := 64) -> ImageTexture:
	var key := "%s@%d" % [id, px]
	if _tex.has(key):
		return _tex[key]
	var col := icon_color(id).to_html(false)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">'
	for d in _icon_paths(id):
		svg += '<path fill="#%s" stroke="#000000" stroke-opacity="0.55" stroke-width="10" d="%s"/>' % [col, d]
	svg += "</svg>"
	var img := Image.new()
	img.load_svg_from_string(svg, px / 512.0)
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	return t
