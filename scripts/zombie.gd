extends Node3D
## One of the dead. It only holds its state, its body and its hit box: the
## thinking (hearing, sight, memory, the chase, the bite) is done for all of
## them at once by zombies.gd, as in the browser game's zombies.js. The body (a
## skinned Mixamo model) is only made while it is within 48 m of you, and let go
## again past 90 m, because skeletons are what costs the laptop.

const CLIPS := {
	"Walk": "anim_walk", "Run": "anim_run", "Attack": "anim_attack", "Hit": "anim_reaction_hit",
	"Death": "anim_death", "Idle": "anim_idle", "Bite": "z_bite", "Eat": "z_eat", "Crawl": "z_crawl",
	"Scream": "z_scream", "Walk2": "z_walk2",
}
const LOOPS := ["Walk", "Run", "Attack", "Idle", "Bite", "Eat", "Crawl", "Walk2"]

var mgr  # zombies.gd
var id := 0
var model := "zombiegirl"
var h := 1.7
var tint := Color(1, 1, 1, 0)
var type := "civilian"
var hp := 2.0
var alive := true
var dead_t := 0.0
var speed_mul := 1.0
var speed := 0.0
var rot := 0.0
var wander_dir := 0.0
var wander_t := 0.0
var idle := false
var attack_t := 0.0
var kx := 0.0
var kz := 0.0
var hit_t := 0.0
var arm_side := 0.0  # which side the last arm shot came in on (it spins that way)
var chasing := false
var attacking := false
var close := false
var crawler := false
var shot := false
var fresh := false
var age := 0.0  # days since it turned (fresh ones: the brain dies over 3 days)
var sleep := false
var home := Rect2()
var roused := false
var hiding := false  # a fresh one going indoors at daybreak
var lost_t := 0.0
var alert_t := 0.0
var noise_at := Vector2.INF
var noise_t := 0.0
var mem_t := 0.0
var last_at := Vector2.INF
var search_t := 0.0
var los_t := 0.0
var seen := false
var scream_t := 0.0
var scream_cd := 0.0
var chase_at := -1e9
var feed: Array = []  # [x, z, body] while going to or eating a body
var feed_t := 0.0
var eating := false
var grabbing := false
var no_grab := 0.0
var far := true
var lv := 0
var climb = null  # climbing in through a window: {t, from, to}
var prey = null  # an animal it is after (animals.gd)
var prey_t := 0.0       # which floor (0 the street; upstairs: floors.gd)
var nv = null     # its floor's walk grid (null: the street's)
var shown := false
var walk_clip := "Walk"
var loot: Array = []  # what it carried: falls out when it dies

var body  # character.gd, while shown
var hitbox: AnimatableBody3D
var hit_shape: CollisionShape3D


func _ready() -> void:
	add_to_group("hittable")
	walk_clip = "Walk2" if id % 2 == 1 else "Walk"  # half of them creep (same for every player)
	hitbox = AnimatableBody3D.new()
	hitbox.sync_to_physics = false
	hitbox.collision_layer = 4
	hitbox.collision_mask = 0
	hit_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = h
	hit_shape.shape = cap
	hit_shape.position.y = h / 2.0
	hitbox.add_child(hit_shape)
	add_child(hitbox)


func make_body() -> void:
	if body != null:
		return
	body = preload("res://scripts/character.gd").new()
	body.model_path = "res://assets/zombies/%s.glb" % model
	body.clip_dir = "res://assets/zombies/"
	body.clips = CLIPS
	body.loops = LOOPS
	body.ref_clip = "anim_idle"
	body.stand_clip = "Scream"
	body.height = h
	body.with_hand = false
	body.tint = tint
	add_child(body)
	body.rotation.y = PI  # character.gd turns the model to face -z; zombies face +z along rot
	if not alive:
		_lie_dead()
	elif crawler:
		body.play("Crawl", 0.3)


func drop_body() -> void:
	if body != null:
		body.queue_free()
		body = null


func _lie_dead() -> void:
	var a: Animation = body.anim.get_animation("Death")
	body.once = "Death"
	body.anim.play("Death")
	body.anim.seek(a.length, true)


## The weapons call these (group "hittable").
func melee_hit(dmg: float, crit: float, sneak: bool, dir: Vector3) -> void:
	if not alive:
		return
	# A clean hit to the head drops them at once; one on the ground: a kick to the head.
	# Sneaking up on one that has not noticed you: one blow to the back of the head.
	var unaware := sneak and not chasing and not attacking and alert_t <= 0.0 and not crawler
	var dm := 99.0 if crawler or unaware or randf() < crit else dmg
	mgr.wound(self, dm, Vector2(dir.x, dir.z).normalized(), 8.0, "")
	mgr.blood(global_position + Vector3(0, h * 0.75 if not crawler else 0.3, 0), dir)


func shot_hit(dmg: float, at: Vector3, dir: Vector3) -> void:
	if not alive:
		return
	var y := at.y - global_position.y
	var part := "body"
	if not crawler:
		# off to the side of the middle at shoulder height: an arm (main.js shootPlayers)
		var side := Vector3(-dir.z, 0, dir.x).normalized()
		var off := absf((at - global_position).dot(side))
		if y > h * 0.8 and off < 0.17:
			part = "head"
		elif y < h * 0.47:
			part = "leg"
		elif off > 0.2:
			part = "arm"
			arm_side = signf((at - global_position).dot(side))
	mgr.wound(self, dmg, Vector2(dir.x, dir.z).normalized(), 4.0, part)
	mgr.blood(at, dir)


func set_crawler_box() -> void:
	var b := BoxShape3D.new()
	b.size = Vector3(0.6, 0.5, 1.7)
	hit_shape.shape = b
	hit_shape.position = Vector3(0, 0.25, 0.0)


## Pose and clip for this frame (zombies.js, the animate loop).
func animate(dt: float) -> void:
	rotation.y = rot
	if body == null:
		return
	if not alive:
		return
	if hit_t > 0.0:
		return  # the flinch plays out
	if crawler:
		body.play("Crawl", 1.4 if attacking else (maxf(0.6, speed / 0.45) if speed > 0.0 else 0.3))
	elif eating and not chasing:
		body.play("Eat")
	elif grabbing:
		body.play("Bite")
	elif scream_t > 0.0:
		body.play("Scream")
	elif attacking:
		body.play("Attack")
	elif speed > 2.0:
		body.play("Run", speed / 3.2)
	elif speed > 0.0:
		body.play(walk_clip, clampf(speed / 1.1, 0.5, 1.6))
	else:
		body.play("Idle")
