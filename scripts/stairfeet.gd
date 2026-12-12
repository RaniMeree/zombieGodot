extends SkeletonModifier3D
## Feet on the steps: while you take the stairs (player.gd climb) you glide up a
## straight line from one floor to the next, and the steps stick up through it
## (up to a whole step), so the walking feet went into them. After the animation,
## each foot that is below the step under it is lifted onto it: the knee bends and
## the thigh turns so the foot lands on the tread (two-bone IK), the foot keeps
## its own angle. `tread` gives the top of the step under a point (NAN: none).

var tread: Callable
var legs: Array = []   # [thigh, shin, foot] bone indices, left then right
var ankle := 0.09      # the ankle bone above the sole (skeleton units, measured at rest)


func setup(sk: Skeleton3D, bone_for: Callable) -> void:
	for side in ["Left", "Right"]:
		var a := sk.find_bone(bone_for.call("mixamorig%sUpLeg" % side))
		var b := sk.find_bone(bone_for.call("mixamorig%sLeg" % side))
		var c := sk.find_bone(bone_for.call("mixamorig%sFoot" % side))
		if a >= 0 and b >= 0 and c >= 0:
			legs.append([a, b, c])
	var f := sk.find_bone(bone_for.call("mixamorigLeftFoot"))
	var t := sk.find_bone(bone_for.call("mixamorigLeftToeBase"))
	if f >= 0 and t >= 0:
		ankle = maxf(0.04, sk.get_bone_global_rest(f).origin.y - sk.get_bone_global_rest(t).origin.y) + 0.025 * _unit(sk)


## Skeleton units per metre's worth of 1 (Mixamo rigs come in cm sometimes).
func _unit(sk: Skeleton3D) -> float:
	if legs.is_empty():
		return 1.0
	var y := absf(sk.get_bone_global_rest(int(legs[0][0])).origin.y)
	return 1.0 if y < 5.0 else 100.0


func _process_modification() -> void:
	if not tread.is_valid():
		return
	var sk := get_skeleton()
	if sk == null:
		return
	var to_world := sk.global_transform
	var to_skel := to_world.affine_inverse()
	for leg in legs:
		var a: int = leg[0]
		var b: int = leg[1]
		var c: int = leg[2]
		var gc := sk.get_bone_global_pose(c)
		var foot_w := to_world * gc.origin
		var top = tread.call(foot_w)
		if typeof(top) != TYPE_FLOAT or is_nan(top):
			continue
		# How high the ankle must be over this step, in world metres.
		var ankle_w := (to_world.basis * Vector3(0, ankle, 0)).length()
		var want: float = float(top) + ankle_w
		if foot_w.y >= want - 0.005:
			continue
		var target := to_skel * Vector3(foot_w.x, want, foot_w.z)
		_solve(sk, a, b, c, target, gc.basis)


func _solve(sk: Skeleton3D, a: int, b: int, c: int, target: Vector3, foot_basis: Basis) -> void:
	var ga := sk.get_bone_global_pose(a)
	var gb := sk.get_bone_global_pose(b)
	var gc := sk.get_bone_global_pose(c)
	var H := ga.origin
	var K := gb.origin
	var F := gc.origin
	var la := (K - H).length()
	var lb := (F - K).length()
	if la < 1e-4 or lb < 1e-4:
		return
	var dist := clampf((target - H).length(), absf(la - lb) + 1e-3, la + lb - 1e-3)
	# 1. the knee: bend it to the angle that puts the foot `dist` from the hip
	var u := (H - K).normalized()
	var v := (F - K).normalized()
	var n := u.cross(v)
	if n.length() < 1e-4:
		n = ga.basis.x.normalized()  # leg straight: bend about the hip's side axis
	n = n.normalized()
	var now := acos(clampf(u.dot(v), -1.0, 1.0))
	var want := acos(clampf((la * la + lb * lb - dist * dist) / (2.0 * la * lb), -1.0, 1.0))
	var r1 := Basis(n, want - now)
	gb.basis = r1 * gb.basis
	sk.set_bone_global_pose(b, gb)
	var F2 := K + r1 * (F - K)
	# 2. the hip: turn the whole leg so the foot reaches the target
	var from := (F2 - H).normalized()
	var to := (target - H).normalized()
	var ax := from.cross(to)
	if ax.length() > 1e-5:
		var r2 := Basis(ax.normalized(), acos(clampf(from.dot(to), -1.0, 1.0)))
		ga.basis = r2 * ga.basis
		sk.set_bone_global_pose(a, ga)
	# 3. the foot keeps the angle the walk gave it
	var gc2 := sk.get_bone_global_pose(c)
	gc2.basis = foot_basis
	sk.set_bone_global_pose(c, gc2)
