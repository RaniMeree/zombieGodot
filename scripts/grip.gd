extends SkeletonModifier3D
## Closes the right hand round whatever it holds: the animations come with an open
## hand, so after them each finger joint is bent in (the thumb less).

var bones: Array = []   # [bone index, angle]
var on := false
var axis := Vector3(1, 0, 0)


func setup(sk: Skeleton3D, bone_for: Callable) -> void:
	for f in ["Index", "Middle", "Ring", "Pinky"]:
		for j in [1, 2, 3]:
			var b := sk.find_bone(bone_for.call("mixamorigRightHand%s%d" % [f, j]))
			if b >= 0:
				bones.append([b, deg_to_rad(80.0 if j == 1 else 70.0)])
	for j in [1, 2]:
		var b := sk.find_bone(bone_for.call("mixamorigRightHandThumb%d" % j))
		if b >= 0:
			bones.append([b, deg_to_rad(25.0)])


func _process_modification() -> void:
	if not on:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	for e in bones:
		var b: int = e[0]
		sk.set_bone_pose_rotation(b, sk.get_bone_pose_rotation(b) * Quaternion(axis, float(e[1])))
