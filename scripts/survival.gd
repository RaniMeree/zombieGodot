extends Node
## The body's needs, from the browser game (player.js update, main.js updateCold,
## sleep and the infection), with the same numbers:
## - Food runs out in about 90 minutes, water in about 60 (25% faster during offline sprints); empty either and you
##   lose 1 health a second. Fed and watered and left alone for 4 s, wounds heal
##   1.5 a second.
## - Rest drains over a day awake (faster sprinting); standing still takes the
##   edge off; a bed (E) fills it. Under 15 you walk slower.
## - Cold: the air (clock), wind, how wet you are and what you wear; walls and a
##   roof keep half the cold out. Body temperature drops, you shiver (slower),
##   then lose health, and at 30 °C you die.
## - Fresh food goes bad: every `rot` days one of a stack turns rotten.
## - A bite can break the skin (30%, less in tough clothes): you turn in 3 days.
##   Antibiotics buy a day each (up to 3); the army serum cures it on the first day.

const IT := preload("res://scripts/items.gd")
const INFECT_CHANCE := 0.3
const TURN_DAYS := 3
const MAX_EXTRA := 3

var player
var clock  # world_clock.gd
var warm := false  # by a fire (water.gd)
var shelter_timer := 0.0
var house_shelter := false
var indoor: Array = []  # Rect2s of the walk-in rooms (a roof over you)
var beds: Array = []    # Vector3s
var calm_t := 10.0
var energy := 100.0
var temp := 37.0
var wet := 0.0
var cold_mul := 1.0
var cold_stage := 0
var under_roof := false
var sleeping := false
var sleep_left := 0.0
var sleep_hp := 100.0
var rot_t := {}
var infection := {}   # {at, extra}
var cough_t := 20.0
var froze := false
var turned := false


func setup(p, c, city: Node) -> void:
	player = p
	clock = c
	indoor = city.get_meta("interior_rects", [])
	for s in city.get_meta("containers", []):
		if s[1] == "bed":
			beds.append(s[0])


func say(t: String) -> void:
	player.weapons._say(t)


## Every bite comes through here (player.take_damage).
func bitten() -> void:
	calm_t = 0.0
	if sleeping:
		_wake("You wake up to teeth")
	if not player.alive or not infection.is_empty():
		return
	var a: float = player.inv.armor()
	var chance := INFECT_CHANCE * maxf(0.2, 1.0 - 1.5 * a) * (0.8 if player.inv.count("vest") > 0 else 1.0)
	if randf() < chance:
		infection = {"at": clock.t, "extra": 0}
		say("That one broke the skin. It burns... Antibiotics buy time; only the army serum cures it, and only today")


func inf_k() -> float:
	if infection.is_empty():
		return 0.0
	return minf(1.0, (clock.t - infection.at) / ((TURN_DAYS + infection.extra) * clock.CYCLE))


func turns_in() -> String:
	var s: float = infection.at + (TURN_DAYS + infection.extra) * clock.CYCLE - clock.t
	var h := maxi(0, roundi(s / clock.hour_len()))
	return "%dd %dh" % [h / 24, h % 24] if h >= 24 else "%dh" % h


func take_antibiotics() -> void:
	if infection.is_empty():
		say("You feel fine. Keep them for when you're bitten")
		return
	if infection.extra >= MAX_EXTRA:
		say("They don't help any more. Only the army serum can stop it now")
		return
	player.inv.remove("antibiotics")
	infection.extra += 1
	say("The fever drops a little. One more day (turns in %s)" % turns_in())


func inject_serum() -> void:
	if infection.is_empty():
		say("You're not infected. Keep it: it's the only cure")
		return
	if clock.t - infection.at > clock.CYCLE:
		say("Too late: the serum only works in the first day after the bite")
		return
	player.inv.remove("serum")
	infection = {}
	say("The burning stops. You're clean")


## Eating or drinking something: sick food can make you throw up.
## Wounds on the body (player.js wound): the body bleeds most, an arm less, a leg a
## little and you limp. A bandage halves the bleeding; only a first aid kit stops it.
var bleed := 0.0
var wounds := {}   # part -> true ("torso", "arm", "leg")
var limp_t := 0.0  # seconds left limping (a shot leg, a hard fall)


func wound(part: String) -> void:
	wounds[part] = true
	bleed = minf(2.2, bleed + (0.8 if part == "torso" else (0.45 if part == "arm" else 0.3)))
	if part == "leg":
		limp_t = maxf(limp_t, 600.0)
	say({"torso": "Shot in the body: you're bleeding badly", "arm": "Shot in the arm: you're bleeding", "leg": "Shot in the leg: you're limping and bleeding"}.get(part, "You're bleeding"))


func injuries() -> String:
	var t: Array = []
	for p in wounds:
		t.append({"torso": "body", "arm": "arm", "leg": "leg"}.get(p, p))
	var s := ""
	if bleed > 0.0:
		s = "Bleeding (%s)" % ", ".join(t)
	if limp_t > 0.0:
		s += ("  " if s != "" else "") + "Limping"
	return s


func eat(u: Dictionary, id := "") -> void:
	player.food = minf(100.0, player.food + float(u.get("food", 0)))
	if u.has("sick") and randf() < float(u.sick):
		player.hp = maxf(1.0, player.hp - 20.0)
		player.water = maxf(0.0, player.water - 15.0)
		say("You throw up. That was bad")
	player.water = minf(100.0, player.water + float(u.get("water", 0)))
	if u.has("hp") and bleed > 0.0:
		if id == "medkit":
			bleed = 0.0
			wounds = {}
			limp_t = 0.0
			say("You clean and dress the wounds. The bleeding stops")
		else:
			bleed /= 2.0
			say("The bandage slows the bleeding. A first aid kit would stop it")
	if u.has("hp"):  # medicine heals more with First Aid
		player.hp = minf(100.0, player.hp + float(u.hp) * (1.0 + 0.2 * player.skills.level("firstaid")))
		player.skills.gain("firstaid", 6)


func near_bed() -> bool:
	var p: Vector3 = player.global_position
	for b in beds:
		if Vector2(b.x - p.x, b.z - p.z).length() < 2.0:
			return true
	return false


## Lie down: up to 14 s with your eyes shut fills Rest; needs drain at half speed.
func sleep() -> void:
	if energy > 90.0:
		say("You're not tired")
		return
	var zm: Node = player.get_tree().get_first_node_in_group("zombies")
	if zm:
		var p: Vector3 = player.global_position
		for z in zm.list:
			if z.alive and z.chasing and z.position.distance_to(p) < 25.0:
				say("Not with them after you")
				return
	sleeping = true
	sleep_left = maxf(2.0, (100.0 - energy) / 7.0)
	sleep_hp = player.hp


func _wake(t: String) -> void:
	sleeping = false
	say(t)


func tick(dt: float, moving: bool, sprinting: bool, swinging: bool) -> void:
	if not player.alive:
		return
	calm_t += dt
	var half := 0.5 if sleeping else 1.0
	player.food = maxf(0.0, player.food - dt * 0.0185 * half)
	var water_rate := 0.028
	if moving and sprinting and not sleeping:
		var net := get_tree().get_first_node_in_group("net")
		if net == null or not net.online():
			water_rate *= 1.25
	player.water = maxf(0.0, player.water - dt * water_rate * half)
	_rot(dt)
	limp_t = maxf(0.0, limp_t - dt)
	if bleed > 0.0:
		player.lose(dt * bleed)
		calm_t = 0.0  # no healing while you bleed
	if player.food <= 0.0 or player.water <= 0.0:
		player.lose(dt)
	elif calm_t > 4.0 and player.food > 20.0 and player.water > 20.0:
		player.hp = minf(100.0, player.hp + dt * 1.5)
	# Rest.
	if sleeping:
		energy = minf(100.0, energy + dt * 7.0)
		sleep_left -= dt
		if moving or player.hp < sleep_hp - 0.5:
			_wake("Woken up")
		elif sleep_left <= 0.0:
			_wake("You wake up rested")
	elif not moving and not swinging and calm_t > 3.0:
		energy = minf(100.0, energy + dt * 0.2)
	else:
		energy = maxf(0.0, energy - dt * (0.1 if sprinting else 0.03))
	_cold(dt)
	_infection(dt)


func _rot(dt: float) -> void:
	for id in player.inv.items.keys():
		var r: float = float(IT.item(id).get("rot", 0.0))
		if r <= 0.0:
			continue
		var t: float = rot_t.get(id, r * clock.CYCLE) - dt
		if t <= 0.0:
			player.inv.remove(id)
			player.inv.give("rotten")
			t = r * clock.CYCLE
			say("Some of your %s went bad" % IT.item_name(id).to_lower())
		if player.inv.count(id) > 0:
			rot_t[id] = t
		else:
			rot_t.erase(id)


func _cold(dt: float) -> void:
	var air: float = clock.air_temp()
	var w: Dictionary = clock.wx()
	var p: Vector3 = player.global_position
	shelter_timer -= dt
	if shelter_timer <= 0.0:
		shelter_timer = 0.25
		var homes := get_tree().get_first_node_in_group("homes")
		house_shelter = homes != null and homes.house_at(p) != null
	under_roof = house_shelter
	for r in indoor:
		if (r as Rect2).has_point(Vector2(p.x, p.z)):
			under_roof = true
	var env := air
	var wind := 5.0 if w.has("wind") else 0.0
	if under_roof:
		env = air * 0.45 + 11.0
		wind = 0.0
	if warm:  # by a fire
		env = maxf(env + 16.0, 24.0)
	if not under_roof and w.has("wet"):
		wet = minf(1.0, wet + dt * float(w.wet))
	else:
		wet = maxf(0.0, wet - dt * (0.02 if warm else 0.004))
	var comfort: float = 24.0 - 34.0 * player.inv.warmth() + 10.0 * wet + wind
	var cold := comfort - env
	if cold > 5.0:
		temp -= dt * (cold - 5.0) * 0.00035
		player.food = maxf(0.0, player.food - dt * 0.005)  # shivering burns food
	elif cold < 2.0:
		temp = minf(37.0, temp + dt * (0.05 if warm else 0.02))
	temp = maxf(29.9, temp)
	cold_mul = 0.7 if temp < 33.5 else (0.85 if temp < 35.0 else 1.0)
	if temp < 33.0:
		player.lose(dt * 0.6 * (33.0 - temp))
	if temp <= 30.0 and player.alive:
		froze = true
		player.lose(1000.0)
		return
	var stage := 3 if temp < 33.0 else (2 if temp < 34.5 else (1 if temp < 35.8 else 0))
	if stage > cold_stage:
		say(["", "You're getting cold. Find a roof or warmer clothes", "Shivering: you move and hit slower", "Hypothermia: you're losing health. Get warm NOW"][stage])
	if stage == 0 and cold_stage > 1:
		say("Warm again")
	cold_stage = stage


func _infection(dt: float) -> void:
	if infection.is_empty():
		return
	var k := inf_k()
	if k >= 1.0:
		turned = true
		infection = {}
		player.lose(1000.0)
		return
	if k > 0.33:
		player.water = maxf(0.0, player.water - dt * 0.035)  # fever: thirsty all the time
	if k > 0.66:
		player.stamina = minf(player.stamina, 100.0 - 50.0 * k)  # weak
	if k > 0.25:
		cough_t -= dt
		if cough_t <= 0.0:
			cough_t = randf_range(15.0, 35.0)
			say("*cough*")
			var snd: Node = player.get_tree().get_first_node_in_group("sound")
			if snd:
				snd.play("cough")
			var zm: Node = player.get_tree().get_first_node_in_group("zombies")
			if zm:
				zm.alert(player.global_position, 12.0)  # the cough gives you away
