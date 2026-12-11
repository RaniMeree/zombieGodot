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
const HEIGHT := 1.78

var body: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var hand: BoneAttachment3D
var current := ""
var once := ""  # a one-shot clip that is playing (Swing, Reload, Jump, Death)


func _ready() -> void:
	body = (load("res://assets/chars/remy.glb") as PackedScene).instantiate()
	add_child(body)
	skel = body.find_children("*", "Skeleton3D", true, false)[0]
	var mesh: MeshInstance3D = skel.find_children("*", "MeshInstance3D", true, false)[0]
	body.scale = Vector3.ONE * (HEIGHT / mesh.get_aabb().size.y)
	body.rotation.y = PI  # Mixamo faces +z; the survivor faces -z like the camera
	anim = AnimationPlayer.new()
	body.add_child(anim)
	var lib := AnimationLibrary.new()
	var skel_path := String(body.get_path_to(skel))
	var idle_y := _hips_mean_y(_source("p_idle"))
	for clip in CLIPS:
		var src := _source(CLIPS[clip])
		if src == null:
			continue
		var new_rig := _is_new_rig(src)
		var k := idle_y / _hips_mean_y(src) if new_rig else 1.0
		lib.add_animation(clip, _convert(src, skel_path, k, clip in LOOPS))
	anim.add_animation_library("", lib)
	hand = BoneAttachment3D.new()
	hand.bone_name = "mixamorigRightHand"
	skel.add_child(hand)
	anim.animation_finished.connect(func(_n): once = "")
	play("Idle")


func _source(file: String) -> Animation:
	var s: Node = (load("res://assets/chars/%s.glb" % file) as PackedScene).instantiate()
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


func _convert(src: Animation, skel_path: String, hip_k: float, loop: bool) -> Animation:
	var a := Animation.new()
	a.length = src.length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for t in range(src.get_track_count()):
		var ty := src.track_get_type(t)
		var bone := _bone(String(src.track_get_path(t)))
		if skel.find_bone(bone) < 0:
			continue
		if ty == Animation.TYPE_ROTATION_3D:
			var nt := a.add_track(ty)
			a.track_set_path(nt, skel_path + ":" + bone)
			for i in range(src.track_get_key_count(t)):
				a.rotation_track_insert_key(nt, src.track_get_key_time(t, i), src.track_get_key_value(t, i))
		elif ty == Animation.TYPE_POSITION_3D and bone == "mixamorigHips":
			# In place: keep the bob and sway, drop the drift across the clip.
			var n := src.track_get_key_count(t)
			var first: Vector3 = src.track_get_key_value(t, 0)
			var last: Vector3 = src.track_get_key_value(t, n - 1)
			var nt := a.add_track(ty)
			a.track_set_path(nt, skel_path + ":" + bone)
			for i in range(n):
				var tm := src.track_get_key_time(t, i)
				var f := tm / maxf(src.length, 0.001)
				var v: Vector3 = src.track_get_key_value(t, i)
				var drift := first.lerp(last, f)
				a.position_track_insert_key(nt, tm, Vector3(v.x - drift.x, v.y * hip_k, v.z - drift.z))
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
