extends RefCounted
## Your survivor's look (the browser game's look.js): ten bodies, skin, hair,
## clothes colours and a hat; sent to the others as eight numbers
## [skin, hair, top, bottom, shoes, hat, hat colour, body]. Remy has separate
## clothes to recolour; the others come dressed and only skin and hair change.

const SKIN := ["#f3d5c0", "#e6b896", "#cf9670", "#a8714c", "#7e5236", "#57351f", "#fae6d8", "#d8a77e", "#93603f", "#3b2416"]
const HAIR := ["#1c1612", "#3e2a1c", "#6b4226", "#a8743f", "#dcbc78", "#8c8c88", "#e6e2da", "#8a2e1e", "#efe2b8", "#5a2418"]
const CLOTH := ["#2c3038", "#5c6470", "#d8d2c4", "#7a2c26", "#2c4a78", "#3d5a32", "#b8923e", "#5a4430", "#151515", "#b5582c", "#6a3a6a", "#4a7a86"]
const CLOTH_NAMES := ["charcoal", "grey", "white", "red", "blue", "green", "mustard", "brown", "black", "orange", "purple", "teal"]
const HATS := ["None", "Cap", "Beanie", "Helmet"]
const BODIES := [
	{"id": "remy", "name": "Remy (man)", "h": 1.8},
	{"id": "char_elizabeth", "name": "Elizabeth (woman)", "h": 1.7}, {"id": "char_martha", "name": "Martha (woman)", "h": 1.7},
	{"id": "char_megan", "name": "Megan (woman)", "h": 1.7}, {"id": "char_sophie", "name": "Sophie (woman)", "h": 1.7}, {"id": "char_jody", "name": "Jody (woman)", "h": 1.7},
	{"id": "char_david", "name": "David (man)", "h": 1.8}, {"id": "char_leonard", "name": "Leonard (man)", "h": 1.8},
	{"id": "char_adam", "name": "Adam (man)", "h": 1.8}, {"id": "char_pete", "name": "Pete (man)", "h": 1.8},
]
const PERSONAS := {
	"survivor": {"name": "Survivor", "tip": "No training. Starts with a snack and water", "items": [["chips", 1], ["water", 1]]},
	"carpenter": {"name": "Carpenter", "tip": "+1 Carpentry. Hammer and nails", "skill": "carpentry", "items": [["hammer", 1], ["nails", 6]]},
	"nurse": {"name": "Nurse", "tip": "+1 First Aid. 2 bandages", "skill": "firstaid", "items": [["bandage", 2]]},
	"athlete": {"name": "Athlete", "tip": "+1 Fitness. Runs faster from the start", "skill": "fitness", "items": [["water", 1]]},
	"fisher": {"name": "Fisher", "tip": "+1 Fishing. A fishing rod", "skill": "fishing", "items": [["rod", 1]]},
	"labourer": {"name": "Labourer", "tip": "+1 Strength. Hits harder, carries more", "skill": "strength", "items": []},
	"mechanic": {"name": "Mechanic", "tip": "+1 Mechanics. Can fix cars from the start. Screwdriver and screws", "skill": "mechanics", "items": [["screwdriver", 1], ["screws", 4]]},
	"farmer": {"name": "Farmer", "tip": "+1 Farming. Can grow crops from the start. Seeds", "skill": "farming", "items": [["seed_potato", 1], ["seed_carrot", 1]]},
}
const DEFAULT := {"skin": 1, "hair": 1, "top": 1, "bottom": 4, "shoes": 8, "hat": 0, "hatc": 0, "persona": "survivor", "body": 0}
const PART := {"Bodymat": "skin", "Hairmat": "hair", "Topmat": "top", "Bottommat": "bottom", "Shoesmat": "shoes"}
const SHADER := preload("res://shaders/look.gdshader")

static var _avg := {}
static var _skin := {}
const BASE_SKIN := Color("#e7bfa5")  # the skin painted in Remy's texture


static func code(l: Dictionary) -> Array:
	return [int(l.skin), int(l.hair), int(l.top), int(l.bottom), int(l.shoes), int(l.hat), int(l.hatc), int(l.get("body", 0))]


static func from_code(k) -> Dictionary:
	if not k is Array:
		return {}
	var a: Array = k
	var n := func(i: int, mx: int) -> int: return clampi(int(a[i]) if i < a.size() else 0, 0, mx - 1)
	return {"skin": n.call(0, SKIN.size()), "hair": n.call(1, HAIR.size()), "top": n.call(2, CLOTH.size()), "bottom": n.call(3, CLOTH.size()),
		"shoes": n.call(4, CLOTH.size()), "hat": n.call(5, HATS.size()), "hatc": n.call(6, CLOTH.size()), "body": n.call(7, BODIES.size())}


static func body_of(l: Dictionary) -> Dictionary:
	return BODIES[clampi(int(l.get("body", 0)), 0, BODIES.size() - 1)]


static func model_path(l: Dictionary) -> String:
	return "res://assets/chars/%s.glb" % body_of(l).id


## The typical brightness of a texture (cloth and hair are repainted relative to it).
static func _brightness(t: Texture2D) -> float:
	if t == null:
		return 0.25
	if _avg.has(t):
		return _avg[t]
	var v := 0.25
	var img := t.get_image()
	if img:
		if img.is_compressed():
			img.decompress()
		img.resize(32, 32)
		var ls: Array = []
		for y in range(32):
			for x in range(32):
				var c := img.get_pixel(x, y)
				var l := 0.299 * pow(c.r, 2.2) + 0.587 * pow(c.g, 2.2) + 0.114 * pow(c.b, 2.2)
				if l > 0.01:
					ls.append(l)
		ls.sort()
		if not ls.is_empty():
			v = ls[int(ls.size() * 0.6)]
	_avg[t] = v
	return v


## The skin colour painted in a body's texture: the average of its skin-coloured pixels (linear).
static func _skin_base(t: Texture2D, remy: bool) -> Color:
	if remy or t == null:
		return BASE_SKIN.srgb_to_linear()
	if _skin.has(t):
		return _skin[t]
	var base := BASE_SKIN
	var img := t.get_image()
	if img:
		if img.is_compressed():
			img.decompress()
		img.resize(64, 64)
		var sum := Vector3.ZERO
		var n := 0
		for y in range(64):
			for x in range(64):
				var c := img.get_pixel(x, y)
				var hu := (c.g - c.b) / maxf(0.001, c.r - c.b)
				if c.r - c.b > 0.08 and c.r > 0.15 and c.r >= c.g and hu > 0.25 and hu < 0.8:
					sum += Vector3(c.r, c.g, c.b)
					n += 1
		if n > 50:
			sum /= n
			base = Color(sum.x, sum.y, sum.z)
	_skin[t] = base  # as look.js: the canvas average, not linearised (Remy's is)
	return _skin[t]


## Dress a body (character.gd) in a look. Safe to call again with a new look.
static func apply(ch, l: Dictionary) -> void:
	var look := DEFAULT.duplicate()
	look.merge(l, true)
	for mi in ch.body.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in range(m.mesh.get_surface_count()):
			var base := m.mesh.surface_get_material(s) as StandardMaterial3D
			if base == null:
				continue
			var nm := base.resource_name
			var part: String = PART.get(nm, "skin" if RegEx.create_from_string("_body\\d*$").search(nm) else ("hair" if nm.ends_with("_hair") else ""))
			if part == "":
				continue
			var hex: String = SKIN[look.skin] if part == "skin" else (HAIR[look.hair] if part == "hair" else CLOTH[look[part]])
			var sm := ShaderMaterial.new()
			sm.shader = SHADER
			sm.set_shader_parameter("tex", base.albedo_texture)
			sm.set_shader_parameter("tint", Color(hex))
			sm.set_shader_parameter("skin_mode", part == "skin")
			if part != "skin":
				sm.set_shader_parameter("avg", _brightness(base.albedo_texture))
			else:
				var b := _skin_base(base.albedo_texture, nm == "Bodymat")
				sm.set_shader_parameter("base_skin", Vector3(b.r, b.g, b.b))
			m.set_surface_override_material(s, sm)
	_hat(ch, int(look.hat), Color(CLOTH[look.hatc]))


## The hat sits on the head bone, so it moves with every nod and step.
static func _hat(ch, kind: int, c: Color) -> void:
	var old: Node = ch.get_node_or_null("Hat")
	if old:
		old.free()
	if kind == 0:
		return
	var ba := BoneAttachment3D.new()
	ba.name = "Hat"
	ba.bone_name = ch.bone_for("mixamorigHeadTop_End") if ch.skel.find_bone(ch.bone_for("mixamorigHeadTop_End")) >= 0 else ch.bone_for("mixamorigHead")
	ch.skel.add_child(ba)
	ch.set_meta("hat", ba)
	var g := Node3D.new()
	ba.add_child(g)
	# Bone space is in the model's units: undo the body's scale.
	g.scale = Vector3.ONE / ch.body.scale.x
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c if kind != 3 else Color("#3f4a34")
	mat.roughness = 0.9 if kind != 3 else 0.6
	var dome := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.11 if kind != 3 else 0.125
	sp.height = sp.radius * 2.0
	sp.is_hemisphere = true
	dome.mesh = sp
	dome.material_override = mat
	dome.scale = Vector3(1.0, 0.8 if kind == 1 else 0.9, 1.08)
	dome.position.y = -0.1
	g.add_child(dome)
	if kind == 1:  # the cap's brim, forward (+z on the Mixamo head)
		var brim := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = 0.085
		cy.bottom_radius = 0.085
		cy.height = 0.012
		brim.mesh = cy
		brim.material_override = mat
		brim.position = Vector3(0, -0.095, 0.08)
		brim.scale = Vector3(1, 1, 1.1)
		g.add_child(brim)
	elif kind == 2:
		var fold := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.095
		tm.outer_radius = 0.118
		fold.mesh = tm
		fold.material_override = mat
		fold.position.y = -0.125
		g.add_child(fold)
