extends Node
## Test hook (`-- --survtest`): runs the survival numbers fast and prints them,
## crosses dusk and dawn to see the fresh ones come out and go in, sleeps in a
## bed, gets bitten until infected, and saves a day and a night picture.

var step := 0
var t := 0.0


func _process(dt: float) -> void:
	t += dt
	var p = get_tree().get_first_node_in_group("player")
	var ck = get_tree().get_first_node_in_group("clock")
	var zm = get_tree().get_first_node_in_group("zombies")
	var sv = p.surv
	if step == 0 and t > 3.0:
		step = 1
		var ws := []
		for k in range(8):
			ws.append(ck.weather(k * ck.PERIOD + 1.0).kind)
		print("SURV weather by half day: ", ws)
		print("SURV start %s %s %s air %.1f night %s" % [ck.clock_text(), ck.date_text(), ck.kind, ck.air_temp(), ck.night])
		# 10 game minutes of standing in the street.
		for i in range(600):
			sv.tick(1.0, false, false, false)
		print("SURV after 10 min: food %.1f water %.1f rest %.1f temp %.2f wet %.2f hp %.0f" % [p.food, p.water, sv.energy, sv.temp, sv.wet, p.hp])
		p.food = 0.0
		for i in range(10):
			sv.tick(1.0, false, false, false)
		print("SURV starving 10 s: hp %.1f" % p.hp)
		p.hp = 100.0
		p.food = 80.0
		p.inv.give("apple", 3)
		sv.rot_t["apple"] = 5.0
		sv.tick(6.0, false, false, false)
		print("SURV rot: apples %d rotten %d" % [p.inv.count("apple"), p.inv.count("rotten")])
		var n0: int = zm.list.size()
		ck.t = ck.DAY_LEN - 1.0
	elif step == 1 and t > 5.0:
		step = 2
		print("SURV dusk: night %s, zombies %d" % [ck.night, zm.list.size()])
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/surv_night.png"))
		ck.t = ck.CYCLE + 70.0  # mid-morning of day 2
	elif step == 2 and t > 8.0:
		step = 3
		var hiding := 0
		for z in zm.list:
			if z.hiding:
				hiding += 1
		print("SURV dawn: night %s, hiding %d, zombies %d, %s" % [ck.night, hiding, zm.list.size(), ck.clock_text()])
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://shots/surv_day.png"))
		sv.energy = 40.0
		var b: Vector3 = sv.beds[0]
		p.global_position = Vector3(b.x + 0.5, 0.2, b.z)
		for z in zm.list:
			z.chasing = false
	elif step == 3 and t > 9.0:
		step = 4
		print("SURV near bed %s" % sv.near_bed())
		sv.sleep()
		print("SURV sleeping %s for %.1f s" % [sv.sleeping, sv.sleep_left])
	elif step == 4 and t > 19.0:
		step = 5
		print("SURV after sleep: sleeping %s rest %.0f" % [sv.sleeping, sv.energy])
		var bites := 0
		while sv.infection.is_empty() and bites < 60:
			p.hp = 100.0
			p.take_damage(1.0)
			bites += 1
		print("SURV infected after %d bites: %s, turns in %s" % [bites, not sv.infection.is_empty(), sv.turns_in() if not sv.infection.is_empty() else "-"])
		p.inv.give("antibiotics")
		sv.take_antibiotics()
		print("SURV after antibiotics: turns in %s" % sv.turns_in())
		p.inv.give("serum")
		sv.inject_serum()
		print("SURV after serum: infected %s" % (not sv.infection.is_empty()))
		# Cold: a blizzard night in January in a T-shirt.
		sv.temp = 37.0
		var froze_at := -1
		for i in range(3600):
			var env := -14.0 * 1.0
			sv.temp -= 1.0 * ((24.0 - 34.0 * p.inv.warmth() + 10.0 + 5.0) - env - 5.0) * 0.00035
			if sv.temp <= 30.0 and froze_at < 0:
				froze_at = i
		print("SURV in a blizzard at -14 °C in your own clothes you freeze in %d s; warmth %.2f" % [froze_at, p.inv.warmth()])
		get_tree().quit()
