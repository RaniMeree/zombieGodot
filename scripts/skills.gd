extends RefCounted
## Skills (the browser game's skills.js): they get better by doing. Every action of a
## kind gives experience (XP) in that skill, up to level 5. Mechanics and Farming are
## needed at level 1 before you can do them at all (a Mechanic or a Farmer starts with
## it; anyone else reads a manual). Saved with the survivor.

const SKILLS := {
	"carpentry": {"name": "Carpentry", "tip": "Stronger boards, faster to nail up"},
	"strength": {"name": "Strength", "tip": "More head hits, carry more"},
	"fitness": {"name": "Fitness", "tip": "Run faster"},
	"firstaid": {"name": "First Aid", "tip": "Medicine heals more"},
	"fishing": {"name": "Fishing", "tip": "Fish bite sooner and more often, bigger catches"},
	"mechanics": {"name": "Mechanics", "tip": "Change wheels, fit batteries, fix engines; faster with each level"},
	"farming": {"name": "Farming", "tip": "Plant crops; bigger harvests with each level"},
}
const MAX_LEVEL := 5

var xp := {}
var lv := {}
var say: Callable  # shows a line on the screen


func _init() -> void:
	reset()


func reset() -> void:
	for k in SKILLS:
		xp[k] = 0.0
		lv[k] = 0


static func need(level: int) -> float:
	return 15.0 * (level + 1)


func level(k: String) -> int:
	return int(lv.get(k, 0))


## Experience in a skill; says so when it goes up a level.
func gain(k: String, amount: float) -> void:
	if level(k) >= MAX_LEVEL:
		return
	xp[k] = float(xp.get(k, 0.0)) + amount
	if xp[k] < need(level(k)):
		return
	xp[k] -= need(level(k))
	lv[k] = level(k) + 1
	if say.is_valid():
		say.call("%s level %d!  %s" % [SKILLS[k].name, lv[k], SKILLS[k].tip])


## Reading a manual: learn the skill, or most of the way to the next level.
func read(k: String) -> String:
	if level(k) >= MAX_LEVEL:
		return "You already know everything in it"
	if level(k) < 1:
		lv[k] = 1
		xp[k] = 0.0
		return "You learned %s! %s" % [SKILLS[k].name, SKILLS[k].tip]
	gain(k, ceilf(need(level(k)) * 0.6))
	return "%s: a good way towards the next level" % SKILLS[k].name


func save_state() -> Dictionary:
	return {"xp": xp, "lv": lv}


func load_state(d: Dictionary) -> void:
	reset()
	for k in d.get("lv", {}):
		if SKILLS.has(k):
			lv[k] = int(d.lv[k])
			xp[k] = float(d.get("xp", {}).get(k, 0.0))
