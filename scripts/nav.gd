extends RefCounted
## Where the dead can walk, and the way to you (nav.js). A grid of 0.5 m cells
## over the whole City: a cell is blocked when a solid thing between knee and
## head height lies within 0.25 m of its centre (the collision boxes of
## buildings, walls, furniture, cars, lamp posts). From the player a breadth-
## first search fills in the walking distance of every cell up to 60 m away;
## every zombie then steps to the neighbouring cell that is closest to you, so
## they come round walls and through doors instead of into them.

const CELL := 0.5
const R := 0.25
static var doors = null  # doors.gd: shut street doors block the dead too
static var built = null  # build.gd: walls you built block them too
const LIMIT := 60.0  # metres of path the search reaches (they only hear you within that)

var x0 := 0.0
var z0 := 0.0
var nx := 0
var nz := 0
var block := PackedByteArray()
var dist := PackedInt32Array()
var queue := PackedInt32Array()
var y_base := 0.0  # the floor this grid is for (an upper floor: floors.gd's height)


## The grid over a square of the world round (cx, cz), half-size `half`,
## from the solid things under `roots` (the City and the old world's squares).
## Rebuilt as you go (zombies.gd); outside it the dead stand still.
var win := Rect2()


func build_window(roots: Array, c: Vector2, half: float) -> void:
	win = Rect2(c.x - half, c.y - half, half * 2.0, half * 2.0)
	var lst: Array = []
	for r in roots:
		if is_instance_valid(r):
			lst.append_array((r as Node).find_children("*", "CollisionShape3D", true, false))
	_fill(lst, win)


func inside(x: float, z: float) -> bool:
	return x > x0 + 1.0 and z > z0 + 1.0 and x < x0 + nx * CELL - 1.0 and z < z0 + nz * CELL - 1.0


func build(city: Node) -> void:
	_fill(city.find_children("*", "CollisionShape3D", true, false), Rect2())


func _fill(shapes: Array, area: Rect2) -> void:
	var boxes: Array[AABB] = []
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	if area.size != Vector2.ZERO:
		lo = area.position
		hi = area.end
	for n in shapes:
		var cs := n as CollisionShape3D
		if cs.disabled or cs.shape == null:
			continue
		var local: AABB
		if cs.shape is BoxShape3D:
			var s: Vector3 = (cs.shape as BoxShape3D).size
			local = AABB(-s / 2.0, s)
		elif cs.shape is CylinderShape3D:
			var c := cs.shape as CylinderShape3D
			local = AABB(Vector3(-c.radius, -c.height / 2.0, -c.radius), Vector3(c.radius * 2.0, c.height, c.radius * 2.0))
		else:
			continue
		var g: AABB = cs.global_transform * local
		if area.size != Vector2.ZERO:
			if g.end.x < area.position.x or g.position.x > area.end.x or g.end.z < area.position.y or g.position.z > area.end.y:
				continue
			if g.size.x > area.size.x and g.size.z > area.size.y:
				continue  # the endless ground
		else:
			lo = Vector2(minf(lo.x, g.position.x), minf(lo.y, g.position.z))
			hi = Vector2(maxf(hi.x, g.end.x), maxf(hi.y, g.end.z))
		if g.end.y < y_base + 0.3 or g.position.y > y_base + 1.6:
			continue  # the ground, kerbs, awnings and signs overhead
		boxes.append(g)
	x0 = lo.x - 2.0
	z0 = lo.y - 2.0
	nx = int(ceil((hi.x - lo.x + 4.0) / CELL))
	nz = int(ceil((hi.y - lo.y + 4.0) / CELL))
	block.resize(nx * nz)
	block.fill(0)
	dist.resize(nx * nz)
	dist.fill(-1)
	queue.resize(nx * nz)
	for b in boxes:
		var i0 := maxi(0, int(ceil((b.position.x - R - x0) / CELL - 0.5)))
		var i1 := mini(nx - 1, int(floor((b.end.x + R - x0) / CELL - 0.5)))
		var j0 := maxi(0, int(ceil((b.position.z - R - z0) / CELL - 0.5)))
		var j1 := mini(nz - 1, int(floor((b.end.z + R - z0) / CELL - 0.5)))
		for j in range(j0, j1 + 1):
			var row := j * nx
			for i in range(i0, i1 + 1):
				block[row + i] = 1


func idx(x: float, z: float) -> int:
	var i := clampi(int((x - x0) / CELL), 0, nx - 1)
	var j := clampi(int((z - z0) / CELL), 0, nz - 1)
	return j * nx + i


func cx(i: int) -> float:
	return x0 + (i + 0.5) * CELL


func cz(j: int) -> float:
	return z0 + (j + 0.5) * CELL


func blocked(x: float, z: float) -> bool:
	if x <= x0 or z <= z0 or x >= x0 + nx * CELL or z >= z0 + nz * CELL:
		return true
	if doors != null and doors.shut_at(x, z, y_base):
		return true
	if built != null and not built.pieces.is_empty() and built.solid_at(x, z, y_base):
		return true
	return block[idx(x, z)] == 1


## Walking distance from (x, z) to the player in metres, or -1 when out of reach.
func path_dist(x: float, z: float) -> float:
	var d := dist[idx(x, z)]
	return d * CELL if d >= 0 else -1.0


## Fill in the distances from the player (every 0.2 s).
func update(tx: float, tz: float) -> void:
	dist.fill(-1)
	var start := idx(tx, tz)
	if block[start] == 1:
		# Pressed up against something: start from the nearest open cell.
		for r in range(1, 4):
			var found := false
			for dj in range(-r, r + 1):
				for di in range(-r, r + 1):
					var c2 := start + dj * nx + di
					if c2 >= 0 and c2 < nx * nz and block[c2] == 0:
						start = c2
						found = true
						break
				if found:
					break
			if found:
				break
	var head := 0
	var tail := 0
	dist[start] = 0
	queue[tail] = start
	tail += 1
	var limit := int(LIMIT / CELL)
	var n := nx
	var last := nx * nz
	while head < tail:
		var c := queue[head]
		head += 1
		var d := dist[c] + 1
		if d > limit:
			break
		var i := c % n
		if i > 0 and dist[c - 1] < 0 and block[c - 1] == 0:
			dist[c - 1] = d
			queue[tail] = c - 1
			tail += 1
		if i < n - 1 and dist[c + 1] < 0 and block[c + 1] == 0:
			dist[c + 1] = d
			queue[tail] = c + 1
			tail += 1
		if c >= n and dist[c - n] < 0 and block[c - n] == 0:
			dist[c - n] = d
			queue[tail] = c - n
			tail += 1
		if c + n < last and dist[c + n] < 0 and block[c + n] == 0:
			dist[c + n] = d
			queue[tail] = c + n
			tail += 1


## Unit direction (x, z) towards the neighbouring cell closest to the player,
## or Vector2.ZERO when there is no way.
func dir(x: float, z: float) -> Vector2:
	var i := clampi(int((x - x0) / CELL), 0, nx - 1)
	var j := clampi(int((z - z0) / CELL), 0, nz - 1)
	var best := -1
	var bi := 0
	var bj := 0
	for dj in [-1, 0, 1]:
		for di in [-1, 0, 1]:
			if di == 0 and dj == 0:
				continue
			var ni: int = i + di
			var nj: int = j + dj
			if ni < 0 or nj < 0 or ni >= nx or nj >= nz:
				continue
			var c: int = nj * nx + ni
			if dist[c] < 0:
				continue
			# No cutting corners past walls.
			if di != 0 and dj != 0 and (block[j * nx + ni] == 1 or block[nj * nx + i] == 1):
				continue
			if best < 0 or dist[c] < best:
				best = dist[c]
				bi = ni
				bj = nj
	if best < 0:
		return Vector2.ZERO
	return Vector2(cx(bi) - x, cz(bj) - z).normalized()
