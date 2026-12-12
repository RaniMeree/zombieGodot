extends RefCounted
## Your backpack (player.js inv/bag): item id -> count, in the order you got
## them. The bag on your back sets how many kilos you can carry: a new survivor
## has the old 12 kg one; a bigger bag you find replaces it. Clothes you wear
## and the bag are not carried, they are on you.

const I := preload("res://scripts/items.gd")

signal changed

var items := {}          # id -> count
var bag := "oldbag"
var worn := {}           # slot -> item id (top, bottom, shoes, hat, hands, neck)


var skills = null  # skills.gd: each level of Strength carries 1 kg more


func capacity() -> float:
	return float(I.item(bag).get("bag", 12)) + (skills.level("strength") if skills else 0)


func weight() -> float:
	var w := 0.0
	for id in items:
		w += I.kg(id) * items[id]
	return w


func count(id: String) -> int:
	return items.get(id, 0)


func fits(id: String, n := 1) -> bool:
	return weight() + I.kg(id) * n <= capacity() + 1e-6


func give(id: String, n := 1) -> void:
	if n <= 0:
		return
	items[id] = items.get(id, 0) + n
	changed.emit()


func remove(id: String, n := 1) -> int:
	var have: int = items.get(id, 0)
	var k := mini(n, have)
	if have - k <= 0:
		items.erase(id)
	else:
		items[id] = have - k
	if k > 0:
		changed.emit()
	return k


## Armour from what you wear and carry: how much less a bite hurts (at most 40%).
## A police vest in the backpack counts too.
func armor() -> float:
	var a := 0.0
	for s in worn:
		a += float(I.item(worn[s]).get("armor", 0.0))
	if count("vest") > 0:
		a += 0.4
	return minf(0.4, a)


func warmth() -> float:
	var w := 0.0
	for s in worn:
		w += float(I.item(worn[s]).get("warm", 0.0))
	return minf(1.0, w)


## Put on a piece of clothing from the backpack; what was in that slot goes back in.
func wear(id: String) -> bool:
	var it := I.item(id)
	if not it.has("wear") or count(id) <= 0:
		return false
	var slot: String = it.wear.slot
	remove(id)
	if worn.has(slot):
		give(worn[slot])
	worn[slot] = id
	changed.emit()
	return true


func take_off(slot: String) -> void:
	if worn.has(slot):
		give(worn[slot])
		worn.erase(slot)
		changed.emit()
