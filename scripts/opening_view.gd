extends RefCounted
## Existing 4 m grids index openings by their segments. A single record can occur
## in more than one cell. The node check prevents duplicate builds.
var active := {}

func update(at: Vector3, grid: Dictionary, cell: float, radius: float, build: Callable) -> void:
	for id in active.keys():
		var entry: Dictionary = active[id]
		var p: Vector3 = entry.pos
		if entry.node == null:
			active.erase(id)
		elif absf(p.x-at.x) > radius+15.0 or absf(p.z-at.z) > radius+15.0:
			entry.node.queue_free()
			entry.node = null
			active.erase(id)
	for x in range(floori((at.x-radius)/cell),floori((at.x+radius)/cell)+1):
		for z in range(floori((at.z-radius)/cell),floori((at.z+radius)/cell)+1):
			var key := Vector2i(x,z)
			if not grid.has(key):
				continue
			for entry in grid[key]:
				if entry.node == null and absf(entry.pos.x-at.x) < radius and absf(entry.pos.z-at.z) < radius:
					build.call(entry)
