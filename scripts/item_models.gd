extends RefCounted
## Real 3D models for items lying on the ground or in a pile (Poly Haven, CC0,
## assets/items): [file, longest side in metres]. Weapons use their held models.
## Anything without one keeps its picture.

const WT = preload("res://scripts/world_tiles.gd")
const WM = preload("res://scripts/weapon_models.gd")
const DIR := "res://assets/items/"

const MAP := {
	"canned": ["food_cans", 0.14], "rotten": ["can_rusted", 0.12],
	"chips": ["long_life_food", 0.2], "energy": ["long_life_food", 0.14], "bread": ["long_life_food", 0.25],
	"water": ["water_bottle", 0.32], "soda": ["water_bottle", 0.22], "lakewater": ["water_bottle", 0.32], "boiled": ["water_bottle", 0.32],
	"medkit": ["medical_box", 0.32], "pills": ["medical_box", 0.12], "antibiotics": ["medical_box", 0.12], "serum": ["medical_box", 0.16],
	"bandage": ["medical_tape", 0.1], "sewing": ["medical_tape", 0.1],
	"ammo9": ["ammo_box", 0.22], "shells": ["ammo_box", 0.26], "ammo556": ["ammo_box", 0.3], "ammo50": ["ammo_box", 0.34], "rocket": ["ammo_box", 0.5],
	"flashlight": ["torch", 0.2], "apple": ["apple", 0.1], "cherry": ["apple", 0.06], "plum": ["apple", 0.07], "berries": ["apple", 0.05],
	"pear": ["pears", 0.16], "potato": ["potato", 0.13], "seed_potato": ["potato", 0.1], "carrot": ["potato", 0.12], "tomato": ["apple", 0.08],
	"fuel": ["jerrycan", 0.45], "hammer": ["hammer", 0.32], "screwdriver": ["screwdriver", 0.22], "saw": ["handsaw", 0.55],
	"lighter": ["lighter", 0.07], "radio": ["radio", 0.3], "bucket": ["bucket", 0.32], "alarmclock": ["alarm_clock", 0.15],
	"generator": ["generator", 0.65], "gloves": ["gloves", 0.26], "workboots": ["boots", 0.32], "armyboots": ["boots", 0.32],
	"winterboots": ["boots", 0.34], "sparewheel": ["tyre", 0.62], "repairkit": ["toolbox", 0.45], "jack": ["wrench", 0.35],
	"patchkit": ["spray", 0.18], "map": ["notebook", 0.28], "townmap": ["notebook", 0.28], "manual_mech": ["notebook", 0.26],
	"manual_farm": ["notebook", 0.26], "manual_carp": ["notebook", 0.26], "manual_aid": ["notebook", 0.26], "manual_fish": ["notebook", 0.26],
}
static var _fit := {}  # "file@size" -> [mesh, transform]


static func has(id: String) -> bool:
	return MAP.has(id) or id.begins_with("shoes_") or WM.REAL.has(id) or id in ["shotgun", "rifle", "rpg", "esaw"]


## The item as it lies on the ground (its bottom on y = 0), or null.
static func make(id: String) -> Node3D:
	if id.begins_with("shoes_"):
		id = "workboots"
	if MAP.has(id):
		var e: Array = MAP[id]
		var key := "%s@%s" % [e[0], e[1]]
		if not _fit.has(key):
			var m: ArrayMesh = WT.real_mesh_at(DIR, str(e[0]))
			if m == null or m.get_surface_count() == 0:
				_fit[key] = null
			else:
				var a := m.get_aabb()
				var k := float(e[1]) / maxf(a.size.x, maxf(a.size.y, a.size.z))
				_fit[key] = [m, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), Vector3(-a.get_center().x * k, -a.position.y * k, -a.get_center().z * k))]
		var f = _fit[key]
		if f == null:
			return null
		var mi := MeshInstance3D.new()
		mi.mesh = f[0]
		mi.transform = f[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var g := Node3D.new()
		g.add_child(mi)
		return g
	if WM.REAL.has(id) or id in ["shotgun", "rifle", "rpg", "esaw"]:
		# a weapon lies on its side on the ground
		var w := WM.make(id)
		var g2 := Node3D.new()
		g2.add_child(w)
		if WM.is_gun(id) or id == "esaw":
			w.rotation = Vector3(0, 0, PI / 2.0)
			w.position.y = 0.03
		else:
			w.rotation = Vector3(PI / 2.0, 0, 0)
			w.position = Vector3(0, 0.03, -0.3)
		return g2
	return null
