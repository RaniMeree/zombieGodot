## Hand weapons drawn from simple parts, the way the browser game's
## weapons3d.js does it (same sizes). Grip at the origin; clubs and blades run
## along +y from the hand, guns lie along -z (forward) with y up. A gun has a
## "Muzzle" node at the barrel tip.

static var _mats := {}


static func _m(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var k := "%s%s%s" % [c, rough, metal]
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic = metal
		_mats[k] = m
	return _mats[k]


static func _box(p: Node3D, size: Vector3, at: Vector3, m: Material, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = at
	mi.rotation = rot
	p.add_child(mi)


static func _cyl(p: Node3D, r_top: float, r_bot: float, length: float, at: Vector3, m: Material, axis := "y") -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = length
	c.radial_segments = 10
	c.rings = 1
	mi.mesh = c
	mi.material_override = m
	mi.position = at
	if axis == "z":
		mi.rotation.x = PI / 2.0
	elif axis == "x":
		mi.rotation.z = PI / 2.0
	p.add_child(mi)


## Real models (Poly Haven, CC0, assets/items) for these: [file, parts to keep (name
## contains), parts to leave out, gun?, the span it is fitted to: guns [muzzle z, rear z,
## bottom y], clubs and blades [bottom y, top y]].
const REAL := {
	"pistol": ["pistol", ["pistol_a", "slide_a", "hammer_a", "trigger_a"], [], true, [-0.17, 0.045, -0.085]],
	"sniper50": ["rifle_bolt", [], ["bolt_b", "bullet"], true, [-1.02, 0.45, -0.1]],
	"bat": ["bat", [], [], false, [-0.12, 0.78]],
	"crowbar": ["crowbar", [], [], false, [-0.14, 0.62]],
	"axe": ["hatchet", [], [], false, [-0.14, 0.7]],
	"knife": ["machete", [], [], false, [-0.07, 0.33]],
}
static var _real_cache := {}


static func _real(id: String) -> Node3D:
	var r: Array = REAL[id]
	if not _real_cache.has(id):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(ProjectSettings.globalize_path("res://assets/items/" + str(r[0]) + ".glb"), st) != OK:
			return null
		var src := doc.generate_scene(st) as Node3D
		# the parts wanted, as [mesh, transform in the model]
		var parts: Array = []
		for mi in src.find_children("*", "MeshInstance3D", true, false):
			var nm := str(mi.name)
			var keep: bool = (r[1] as Array).is_empty()
			for k in r[1]:
				if nm.contains(k):
					keep = true
			for k in r[2]:
				if nm.contains(k):
					keep = false
			if keep:
				var xf := Transform3D.IDENTITY
				var p: Node = mi
				while p != null and p != src:
					xf = (p as Node3D).transform * xf
					p = p.get_parent()
				parts.append([(mi as MeshInstance3D).mesh, xf])
		src.free()
		_real_cache[id] = parts
	var parts2: Array = _real_cache[id]
	if parts2.is_empty():
		return null
	# the model's box (and the handle's box: the lowest sixth, for clubs and blades)
	var box := AABB()
	var first := true
	for pt in parts2:
		var b: AABB = (pt[1] as Transform3D) * (pt[0] as Mesh).get_aabb()
		box = b if first else box.merge(b)
		first = false
	var g := Node3D.new()
	var inner := Node3D.new()
	g.add_child(inner)
	var span: Array = r[4]
	var xf: Transform3D
	if bool(r[3]):
		# guns lie along +x in the files (muzzle +x): turn to -z, fit muzzle to rear
		var k := (float(span[1]) - float(span[0])) / box.size.x
		var rot := Basis(Vector3.UP, PI / 2.0)
		xf = Transform3D(rot.scaled(Vector3.ONE * k), Vector3.ZERO)
		var b2 := xf * box
		xf.origin = Vector3(-b2.get_center().x, float(span[2]) - b2.position.y, float(span[0]) - b2.position.z)
	else:
		var k := (float(span[1]) - float(span[0])) / box.size.y
		xf = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), Vector3.ZERO)
		var b2 := xf * box
		# the handle at the hand: centre the bottom of it on the y axis
		var hx := 0.0
		var hz := 0.0
		var hn := 0
		for pt in parts2:
			var arr := (pt[0] as Mesh).surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in range(0, v.size(), 3):
				var q: Vector3 = xf * ((pt[1] as Transform3D) * v[i])
				if q.y < b2.position.y + b2.size.y * 0.12:
					hx += q.x
					hz += q.z
					hn += 1
		var hc := Vector3(hx / maxi(hn, 1), 0, hz / maxi(hn, 1))
		xf.origin = Vector3(-hc.x, float(span[0]) - b2.position.y, -hc.z)
	inner.transform = xf
	for pt in parts2:
		var mi := MeshInstance3D.new()
		mi.mesh = pt[0]
		mi.transform = pt[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inner.add_child(mi)
	return g


static func make(id: String) -> Node3D:
	if REAL.has(id):
		var rg := _real(id)
		if rg != null:
			rg.name = id
			if bool(REAL[id][3]):
				var mz := Vector3(0, 0.035, -0.17) if id == "pistol" else Vector3(0, 0.06, -1.02)
				_muzzle(rg, mz)
			return rg
	var g := Node3D.new()
	g.name = id
	var steel := _m(Color(0.64, 0.66, 0.68), 0.32, 0.85)
	var gunmetal := _m(Color(0.17, 0.18, 0.19), 0.42, 0.7)
	var poly := _m(Color(0.11, 0.12, 0.13), 0.75)
	var wood := _m(Color(0.55, 0.38, 0.22), 0.7)
	match id:
		"bat":
			_cyl(g, 0.034, 0.016, 0.84, Vector3(0, 0.34, 0), wood)
			_cyl(g, 0.022, 0.022, 0.03, Vector3(0, -0.09, 0), wood)
			_cyl(g, 0.018, 0.018, 0.14, Vector3(0, -0.02, 0), _m(Color(0.12, 0.1, 0.09), 0.9))  # grip tape
		"knife":
			_box(g, Vector3(0.024, 0.11, 0.018), Vector3(0, 0.0, 0), poly)
			_box(g, Vector3(0.03, 0.012, 0.024), Vector3(0, 0.06, 0), steel)
			_box(g, Vector3(0.028, 0.18, 0.004), Vector3(0.002, 0.155, 0), steel)
		"crowbar":
			var red := _m(Color(0.45, 0.08, 0.06), 0.5, 0.4)
			_cyl(g, 0.012, 0.012, 0.7, Vector3(0, 0.25, 0), red)
			_box(g, Vector3(0.022, 0.09, 0.016), Vector3(0.03, 0.62, 0), red, Vector3(0, 0, -0.9))  # the bent claw
			_box(g, Vector3(0.03, 0.05, 0.01), Vector3(0, -0.12, 0), steel, Vector3(0.3, 0, 0))
		"axe":
			_cyl(g, 0.017, 0.019, 0.8, Vector3(0, 0.28, 0), wood)
			_box(g, Vector3(0.2, 0.09, 0.025), Vector3(0.07, 0.63, 0), _m(Color(0.6, 0.08, 0.06), 0.45, 0.3))
			_box(g, Vector3(0.04, 0.11, 0.012), Vector3(0.18, 0.63, 0), steel)  # the edge
		"pistol":
			_box(g, Vector3(0.03, 0.11, 0.05), Vector3(0, -0.04, 0.01), poly, Vector3(-0.25, 0, 0))
			_box(g, Vector3(0.032, 0.035, 0.2), Vector3(0, 0.035, -0.06), gunmetal)
			_box(g, Vector3(0.012, 0.03, 0.04), Vector3(0, -0.005, -0.015), gunmetal)  # trigger guard
			_muzzle(g, Vector3(0, 0.035, -0.17))
		"shotgun":
			_cyl(g, 0.014, 0.014, 0.62, Vector3(0, 0.05, -0.36), gunmetal, "z")
			_cyl(g, 0.012, 0.012, 0.5, Vector3(0, 0.02, -0.3), gunmetal, "z")      # the magazine tube
			_box(g, Vector3(0.05, 0.045, 0.13), Vector3(0, 0.02, -0.3), wood)        # pump
			_box(g, Vector3(0.05, 0.07, 0.22), Vector3(0, 0.04, 0.02), gunmetal)     # receiver
			_box(g, Vector3(0.045, 0.1, 0.32), Vector3(0, -0.01, 0.27), wood, Vector3(0.18, 0, 0))  # stock
			_muzzle(g, Vector3(0, 0.05, -0.68))
		"esaw":  # a battery chainsaw: rounded orange body, rear grip, a loop handle over the top,
			# a hand guard, the battery pack, the bar with a rounded nose and the chain's teeth round it
			var orange := _m(Color(0.86, 0.4, 0.07), 0.45)
			var black := _m(Color(0.07, 0.07, 0.08), 0.85)
			var bar_m := _m(Color(0.62, 0.64, 0.66), 0.35, 0.8)
			_cyl(g, 0.06, 0.06, 0.22, Vector3(0, 0.0, -0.02), orange, "z")            # the motor housing
			_box(g, Vector3(0.1, 0.09, 0.16), Vector3(0, -0.035, 0.0), orange)
			_box(g, Vector3(0.085, 0.07, 0.1), Vector3(0, 0.07, 0.04), black)            # the battery on top
			_box(g, Vector3(0.09, 0.012, 0.1), Vector3(0, 0.107, 0.04), _m(Color(0.86, 0.4, 0.07), 0.45))
			_cyl(g, 0.016, 0.016, 0.13, Vector3(0, -0.02, 0.15), black, "z")           # the rear grip
			_box(g, Vector3(0.02, 0.03, 0.02), Vector3(0, -0.045, 0.12), black)          # the trigger
			# the loop handle over the top, from one side down to the other
			for i in range(7):
				var a2 := PI * float(i) / 6.0
				_box(g, Vector3(0.018, 0.018, 0.034), Vector3(cos(a2) * 0.075, 0.03 + sin(a2) * 0.1, -0.09), black, Vector3(0, 0, a2))
			_box(g, Vector3(0.11, 0.1, 0.008), Vector3(0, 0.07, -0.135), black)        # the hand guard
			# the bar: flat steel with a rounded nose
			_box(g, Vector3(0.008, 0.055, 0.36), Vector3(0, -0.005, -0.31), bar_m)
			_cyl(g, 0.0275, 0.0275, 0.008, Vector3(0, -0.005, -0.49), bar_m, "x")
			_cyl(g, 0.006, 0.006, 0.01, Vector3(0, -0.005, -0.49), black, "x")           # the nose sprocket
			# the chain: teeth round the bar (weapons.gd runs them round while the motor is on)
			var chain := Node3D.new()
			chain.name = "Chain"
			g.add_child(chain)
			var tooth := _m(Color(0.2, 0.2, 0.21), 0.4, 0.9)
			for i in range(34):
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.014, 0.012, 0.016)
				mi.mesh = bm
				mi.material_override = tooth
				chain.add_child(mi)
			chain_place(chain, 0.0)
		"rpg":  # an olive tube with a grip and a sight
			var olive := _m(Color(0.29, 0.35, 0.2), 0.6)
			_cyl(g, 0.045, 0.045, 1.0, Vector3(0, 0.07, -0.15), olive, "z")
			_cyl(g, 0.065, 0.045, 0.12, Vector3(0, 0.07, -0.68), olive, "z")
			_box(g, Vector3(0.03, 0.1, 0.04), Vector3(0, -0.02, 0.0), poly, Vector3(-0.2, 0, 0))
			_box(g, Vector3(0.02, 0.05, 0.03), Vector3(0.04, 0.13, -0.1), gunmetal)
			_muzzle(g, Vector3(0, 0.07, -0.72))
		"devrpg":  # the developer's launcher: a red-banded tube
			var olive2 := _m(Color(0.29, 0.35, 0.2), 0.6)
			_cyl(g, 0.045, 0.045, 1.0, Vector3(0, 0.07, -0.15), olive2, "z")
			_cyl(g, 0.05, 0.05, 0.08, Vector3(0, 0.07, -0.5), _m(Color(0.7, 0.1, 0.08), 0.6), "z")
			_box(g, Vector3(0.03, 0.1, 0.04), Vector3(0, -0.02, 0.0), poly, Vector3(-0.2, 0, 0))
			_muzzle(g, Vector3(0, 0.07, -0.66))
		"sniper50":  # long heavy barrel, big scope, bipod
			_cyl(g, 0.014, 0.014, 0.75, Vector3(0, 0.06, -0.6), gunmetal, "z")
			_box(g, Vector3(0.05, 0.08, 0.42), Vector3(0, 0.05, -0.05), gunmetal)
			_cyl(g, 0.025, 0.025, 0.3, Vector3(0, 0.13, -0.05), poly, "z")
			_box(g, Vector3(0.03, 0.12, 0.07), Vector3(0, -0.05, -0.02), gunmetal)
			_box(g, Vector3(0.03, 0.09, 0.04), Vector3(0, -0.03, 0.13), poly, Vector3(-0.3, 0, 0))
			_box(g, Vector3(0.045, 0.1, 0.26), Vector3(0, 0.03, 0.32), poly)
			_cyl(g, 0.03, 0.022, 0.06, Vector3(0, 0.06, -0.99), gunmetal, "z")
			_muzzle(g, Vector3(0, 0.06, -1.02))
		"rifle":
			_cyl(g, 0.011, 0.011, 0.36, Vector3(0, 0.06, -0.42), gunmetal, "z")
			_box(g, Vector3(0.05, 0.06, 0.3), Vector3(0, 0.05, -0.12), poly)          # handguard
			_box(g, Vector3(0.045, 0.08, 0.26), Vector3(0, 0.05, 0.1), gunmetal)     # receiver
			_box(g, Vector3(0.03, 0.14, 0.06), Vector3(0, -0.06, 0.0), gunmetal, Vector3(0.2, 0, 0))  # magazine
			_box(g, Vector3(0.03, 0.09, 0.04), Vector3(0, -0.03, 0.12), poly, Vector3(-0.3, 0, 0))   # pistol grip
			_box(g, Vector3(0.04, 0.08, 0.24), Vector3(0, 0.03, 0.34), poly)          # stock
			_box(g, Vector3(0.02, 0.03, 0.12), Vector3(0, 0.1, 0.05), gunmetal)       # carry rail
			_muzzle(g, Vector3(0, 0.06, -0.6))
	for c in g.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return g


## The chain's teeth round the bar, `phase` metres along (it loops every lap).
static func chain_place(chain: Node3D, phase: float) -> void:
	var L := 0.36   # the straight run
	var r := 0.031  # round the nose and round the drive sprocket
	var z0 := -0.13
	var lap := 2.0 * L + 2.0 * PI * r
	var n := chain.get_child_count()
	for i in range(n):
		var d := fposmod(phase + lap * float(i) / n, lap)
		var p: Vector3
		var ang := 0.0
		if d < L:  # along the top, out to the nose
			p = Vector3(0, -0.005 + r, z0 - d)
		elif d < L + PI * r:  # round the nose
			ang = (d - L) / r
			p = Vector3(0, -0.005 + r * cos(ang), z0 - L - r * sin(ang) * 0.6)
		elif d < 2.0 * L + PI * r:  # back along the bottom
			p = Vector3(0, -0.005 - r, z0 - L + (d - L - PI * r))
			ang = PI
		else:  # round the drive sprocket in the body
			ang = PI + (d - 2.0 * L - PI * r) / r
			p = Vector3(0, -0.005 + r * cos(ang), z0 - r * sin(ang) * 0.6)
		var t := chain.get_child(i) as Node3D
		t.position = p
		t.rotation = Vector3(ang, 0, 0)


static func _muzzle(g: Node3D, at: Vector3) -> void:
	var m := Node3D.new()
	m.name = "Muzzle"
	m.position = at
	g.add_child(m)


static func is_gun(id: String) -> bool:
	return id in ["pistol", "shotgun", "rifle", "rpg", "devrpg", "sniper50"]
