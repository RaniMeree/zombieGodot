extends Node3D
## The survivor's body: Remy (Mixamo), the same model and clips as the browser
## game. The clips come in separate files without a skin; when the body is built
## their tracks are moved onto Remy's skeleton. Like models.js fitNewClips, the
## clips made on the second Mixamo rig ("mixamorig1...") get their hip height
## scaled to Remy's, and every clip is made to stay in place (the code moves you).

const CLIPS := {
	"Idle": "p_idle", "Walk": "p_walk", "Run": "p_run", "Swing": "p_swing", "Death": "p_death",
	"CrouchIdle": "p_crouch_idle", "CrouchWalk": "p_crouch_walk", "Jump": "p_jump", "Vault": "p_vault",
	"Aim": "p_aim", "Reload": "p_reload",
}
const LOOPS := ["Idle", "Walk", "Run", "CrouchIdle", "CrouchWalk", "Aim"]

# Set these before the body enters the tree to build someone else on the same
# Mixamo rig (zombies.gd does: their models and clips, same conversion).
var model_path := "res://assets/chars/remy.glb"
var clip_dir := "res://assets/chars/"
var clips: Dictionary = CLIPS
var loops: Array = LOOPS
var ref_clip := "p_idle"
var height := 1.78
var with_hand := true
var stand_clip := "Aim"  # a standing clip of the second rig (zombies: "Scream")
var tint := Color(1, 1, 1, 0)
# The other survivor bodies (look.gd) have their own bone prefixes (mixamorig7...)
# and helper copies of some bones (Hips_2, children of Hips) that are left alone.
# hip_ref: Remy's hip height at rest; other bodies scale the hip motion to theirs.
var hip_ref := 0.0
var _names := {}  # canonical bone name -> [bone names in this skeleton]  # alpha > 0: the skin is shaded towards this colour (a uniform)

# One converted clip library per model and clip set: the first zombie of a kind
# pays for the conversion, the rest share it.
static var _libs := {}
static var _infected_models := {}
static var _tinted := {}

var body: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var hand: BoneAttachment3D
var feet  # stairfeet.gd: feet onto the steps on the stairs
var grip  # grip.gd: the right hand closed round what it holds
var current := ""
var once := ""  # a one-shot clip that is playing (Swing, Reload, Jump, Death)


func _ready() -> void:
	if model_path.begins_with("res://assets/zombies/"):
		if not _infected_models.has(model_path):
			_infected_models[model_path] = load(model_path)
		body = _infected_models[model_path].instantiate()
	else:
		body = (load(model_path) as PackedScene).instantiate()
	add_child(body)
	skel = body.find_children("*", "Skeleton3D", true, false)[0]
	var meshes := skel.find_children("*", "MeshInstance3D", true, false)
	var mesh: MeshInstance3D = meshes[0]
	for m in meshes:
		if (m as MeshInstance3D).get_aabb().size.y > mesh.get_aabb().size.y:
			mesh = m
	body.scale = Vector3.ONE * (height / mesh.get_aabb().size.y)
	body.rotation.y = PI  # Mixamo faces +z; the body faces -z like the camera
	if tint.a > 0.0:
		for m in meshes:
			var mi := m as MeshInstance3D
			for s in range(mi.get_surface_override_material_count()):
				var base := mi.mesh.surface_get_material(s)
				if base is StandardMaterial3D:
					var shade_key := str(base.get_instance_id()) + tint.to_html()
					if not _tinted.has(shade_key):
						var mat := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
						# Skin shares the main atlas. Keep the wash subtle.
						var weight := tint.a * (0.32 if s == 0 and tint.g > 0.6 else 1.0)
						mat.albedo_color *= Color.WHITE.lerp(Color(tint.r, tint.g, tint.b),weight)
						mat.roughness = maxf(mat.roughness,0.68)
						_tinted[shade_key] = mat
					mi.set_surface_override_material(s, _tinted[shade_key])
	var re := RegEx.create_from_string("^mixamorig\\d*")
	var re2 := RegEx.create_from_string("_\\d+$")
	for b in range(skel.get_bone_count()):
		var bn := skel.get_bone_name(b)
		if re2.search(bn):
			continue  # Hips_2 and the like: helper copies under the real bone, left alone
		var canon := re.sub(bn, "mixamorig")
		if not _names.has(canon):
			_names[canon] = []
		_names[canon].append(bn)
	var hip_s := 1.0
	if hip_ref > 0.0 and _names.has("mixamorigHips"):
		hip_s = skel.get_bone_rest(skel.find_bone(_names["mixamorigHips"][0])).origin.y / hip_ref
	anim = AnimationPlayer.new()
	body.add_child(anim)
	var skel_path := String(body.get_path_to(skel))
	var key := model_path + "|" + ",".join(clips.keys())
	if not _libs.has(key):
		var lib := AnimationLibrary.new()
		var idle_y := _hips_mean_y(_source(ref_clip))
		# One factor for all the second rig's clips, from one of its standing clips (models.js
		# fitNewClips): per clip it would lift a crawl or a kneel up to standing height.
		var k_new := 1.0
		if clips.has(stand_clip):
			var st := _source(clips[stand_clip])
			if st != null and _is_new_rig(st):
				k_new = idle_y / _hips_mean_y(st)
		for clip in clips:
			var src := _source(clips[clip])
			if src == null:
				continue
			var new_rig := _is_new_rig(src)
			var k := k_new if new_rig else 1.0
			lib.add_animation(clip, _convert(src, skel_path, k, clip in loops, hip_s))
		if lib.has_animation("Walk") and lib.has_animation("Aim"):
			lib.add_animation("AimWalk", _aim_walk(lib.get_animation("Walk"), lib.get_animation("Aim")))
		_libs[key] = lib
	anim.add_animation_library("", _libs[key])
	if with_hand:
		hand = BoneAttachment3D.new()
		hand.bone_name = bone_for("mixamorigRightHand")
		skel.add_child(hand)
		grip = preload("res://scripts/grip.gd").new()
		skel.add_child(grip)
		grip.setup(skel, bone_for)
		feet = preload("res://scripts/stairfeet.gd").new()
		skel.add_child(feet)
		feet.setup(skel, bone_for)
	anim.animation_finished.connect(func(_n): once = "")
	play("Idle")


## Keep the walk's hips and legs, replacing only rotations under the spine.
## Bake once per shared library so movement still uses a single animation.
func _aim_walk(walk: Animation, aim: Animation) -> Animation:
	var combined := walk.duplicate() as Animation
	var spine := skel.find_bone(bone_for("mixamorigSpine"))
	if spine < 0:
		return combined
	for t in range(combined.get_track_count()):
		if combined.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var path := combined.track_get_path(t)
		var bone := skel.find_bone(path.get_subname(0))
		while bone >= 0 and bone != spine:
			bone = skel.get_bone_parent(bone)
		if bone < 0:
			continue
		var source := aim.find_track(path, Animation.TYPE_ROTATION_3D)
		if source < 0:
			continue
		for i in range(combined.track_get_key_count(t)):
			var time := combined.track_get_key_time(t, i) * aim.length / walk.length
			combined.track_set_key_value(t, i, aim.rotation_track_interpolate(source, time))
	return combined


func _source(file: String) -> Animation:
	var s: Node = (load(clip_dir + file + ".glb") as PackedScene).instantiate()
	var ap: AnimationPlayer = s.find_children("*", "AnimationPlayer", true, false)[0]
	var a: Animation = ap.get_animation(ap.get_animation_list()[0]).duplicate()
	s.free()
	return a


func _is_new_rig(a: Animation) -> bool:
	return String(a.track_get_path(0)).contains("mixamorig1")


func _bone(path: String) -> String:
	var b := path.get_file()
	var re := RegEx.create_from_string("^mixamorig\\d+")
	return re.sub(b, "mixamorig")


func _hips_mean_y(a: Animation) -> float:
	for t in range(a.get_track_count()):
		if a.track_get_type(t) == Animation.TYPE_POSITION_3D and _bone(String(a.track_get_path(t))) == "mixamorigHips":
			var y := 0.0
			var n := a.track_get_key_count(t)
			for i in range(n):
				y += (a.track_get_key_value(t, i) as Vector3).y
			return y / maxf(1.0, n)
	return 1.0


## This skeleton's bone for a canonical Mixamo name ("mixamorigHead").
func bone_for(canon: String) -> String:
	return _names[canon][0] if _names.has(canon) else canon


func _convert(src: Animation, skel_path: String, hip_k: float, loop: bool, hip_s := 1.0) -> Animation:
	var a := Animation.new()
	a.length = src.length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for t in range(src.get_track_count()):
		var ty := src.track_get_type(t)
		var bone := _bone(String(src.track_get_path(t)))
		var targets: Array = _names.get(bone, [])
		if targets.is_empty():
			continue
		if ty == Animation.TYPE_ROTATION_3D:
			for tb in targets:
				var nt := a.add_track(ty)
				a.track_set_path(nt, skel_path + ":" + tb)
				for i in range(src.track_get_key_count(t)):
					a.rotation_track_insert_key(nt, src.track_get_key_time(t, i), src.track_get_key_value(t, i))
		elif ty == Animation.TYPE_POSITION_3D and bone == "mixamorigHips":
			# In place: keep the bob and sway, drop the drift across the clip.
			var n := src.track_get_key_count(t)
			var first: Vector3 = src.track_get_key_value(t, 0)
			var last: Vector3 = src.track_get_key_value(t, n - 1)
			for tb in targets:
				var nt := a.add_track(ty)
				a.track_set_path(nt, skel_path + ":" + tb)
				for i in range(n):
					var tm := src.track_get_key_time(t, i)
					var f := tm / maxf(src.length, 0.001)
					var v: Vector3 = src.track_get_key_value(t, i)
					var drift := first.lerp(last, f)
					a.position_track_insert_key(nt, tm, Vector3(v.x - drift.x, v.y * hip_k, v.z - drift.z) * hip_s)
	return a


## Switch to a looping clip (blended). One-shot clips go through play_once.
func play(clip: String, speed := 1.0) -> void:
	if once != "":
		return
	if clip != current or not anim.is_playing():
		anim.play(clip, 0.2)
		current = clip
	anim.speed_scale = speed


## A clip that plays to its end (Swing, Reload, Jump, Death), sped up to last `seconds`.
func play_once(clip: String, seconds := 0.0) -> void:
	var a := anim.get_animation(clip)
	if a == null:
		return
	var speed := a.length / seconds if seconds > 0.0 else 1.0
	once = clip
	current = clip
	anim.speed_scale = 1.0
	anim.play(clip, 0.1, speed)
	anim.seek(0.0, true)


## The top of the head now, in world height (the head bone plus about 12 cm).
func head_y() -> float:
	if skel == null:
		return global_position.y + 1.7
	var i := skel.find_bone(bone_for("mixamorigHead"))
	if i < 0:
		return global_position.y + 1.7
	return (skel.global_transform * skel.get_bone_global_pose(i)).origin.y + 0.12
