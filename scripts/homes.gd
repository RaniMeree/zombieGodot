extends Node
## Shelters and homes (main.js, shelters.js): stand in a building with nobody dead
## left in it and it is cleared ("Clear. Fit a lock on its door (L) to make it your
## home"). Locking a door of a cleared building makes it your home (3 at most).
## The dead don't settle in cleared buildings, piles you leave in your home never
## go, and both are saved with your survivor and shared online.

const WT = preload("res://scripts/world_tiles.gd")
const MAX_HOMES := 3

var player
var doors
var list: Array = []    # {key, rect (godot), doors: [ids], claimed, owner}
const CELL := 32.0
var by_cell := {}
var by_key := {}
var by_door := {}       # door id -> house
var t := 0.0
var me := "me"          # whose home it is (the account's name online)


func setup(p, dr) -> void:
	player = p
	doors = dr
	var net := get_tree().get_first_node_in_group("net")
	if net:
		me = str(net.my_name)
	for h in dr.houses:
		var key := "%d_%d" % [roundi(float(h.x0)), roundi(float(h.z0))]
		if by_key.has(key):
			continue
		var g := WT.to_godot(float(h.x0), float(h.z0))
		var rec := {"key": key, "rect": Rect2(g.x, g.z, float(h.w), float(h.d)), "doors": h.get("doors", []), "claimed": false, "owner": ""}
		by_key[key] = rec
		list.append(rec)
		var rect: Rect2 = rec.rect
		for i in range(floori(rect.position.x/CELL),floori(rect.end.x/CELL)+1):
			for j in range(floori(rect.position.y/CELL),floori(rect.end.y/CELL)+1):
				var cell := Vector2i(i,j)
				if not by_cell.has(cell):
					by_cell[cell] = []
				by_cell[cell].append(rec)
		for id in rec.doors:
			by_door[str(id)] = rec


func _say(s: String) -> void:
	player.weapons._say(s)


func house_at(p: Vector3):
	var q := Vector2(p.x, p.z)
	for h in by_cell.get(Vector2i(floori(p.x/CELL),floori(p.z/CELL)),[]):
		if (h.rect as Rect2).has_point(q):
			return h
	return null


func is_cleared(p: Vector3) -> bool:
	var h = house_at(p)
	return h != null and h.claimed


func in_my_home(p: Vector3) -> bool:
	var h = house_at(p)
	return h != null and h.owner == me


func my_homes() -> int:
	var n := 0
	for h in list:
		if h.owner == me:
			n += 1
	return n


func _process(dt: float) -> void:
	t -= dt
	if t > 0.0 or player == null or not player.alive or player.in_car != null:
		return
	t = 0.5
	var h = house_at(player.global_position)
	if h == null or h.claimed:
		return
	var zs := get_tree().get_first_node_in_group("zombies")
	if zs:
		for z in zs.list:
			if z.alive and (h.rect as Rect2).has_point(Vector2(z.position.x, z.position.z)):
				return
	h.claimed = true
	if not _try_home(h, true):
		_say("Clear." if h.owner != "" else "Clear. Fit a lock on its door (L) to make it your home")


## A door was locked: if it belongs to a cleared building, that's your home now.
func on_lock(door_id: String) -> void:
	var h = by_door.get(door_id)
	if h != null:
		_try_home(h, false)


func _try_home(h: Dictionary, quiet: bool) -> bool:
	if h.owner == me:
		return false
	var locked := false
	for id in h.doors:
		var d = doors.by_id.get(str(id))
		if d != null and d.get("mine", false):
			locked = true
	if not locked:
		return false
	if h.owner != "":
		if not quiet:
			_say("Someone else lives here")
		return true
	if not h.claimed:
		if not quiet:
			_say("Clear the dead out of this building to make it your home")
		return true
	if my_homes() >= MAX_HOMES:
		_say("You already have %d homes: take a lock off one to move" % MAX_HOMES)
		return true
	h.owner = me
	_say("Your home now (%d/%d). Lock every outside door to rest here safely" % [my_homes(), MAX_HOMES])
	return true


## A lock taken off: with no lock left on it, it's not your home any more.
func on_unlock(door_id: String) -> void:
	var h = by_door.get(door_id)
	if h == null or h.owner != me:
		return
	for id in h.doors:
		var d = doors.by_id.get(str(id))
		if d != null and d.get("mine", false):
			return
	h.owner = ""
	_say("This isn't your home any more")


func save_state() -> Dictionary:
	var out := {}
	for h in list:
		if h.claimed or h.owner != "":
			out[h.key] = [1 if h.claimed else 0, 1 if h.owner == me else 0]
	return out


func load_state(s: Dictionary) -> void:
	for k in s:
		if by_key.has(k):
			var v: Array = s[k]
			by_key[k].claimed = int(v[0]) == 1
			if int(v[1]) == 1:
				by_key[k].owner = me
