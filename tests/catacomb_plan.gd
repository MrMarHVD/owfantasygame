extends SceneTree
## godot --headless -s res://tests/catacomb_plan.gd

const Plan := preload("res://scripts/world/catacomb_plan.gd")


func _initialize() -> void:
	var layouts := {}
	for key in 128:
		var plan := Plan.new(key)
		var replay := Plan.new(key)
		var distance := plan.distances(Vector2i.ZERO)
		var counts := {}
		var links := 0
		var signature := []
		for cell in plan.rooms:
			var room := plan.rooms[cell]
			var other := replay.rooms[cell]
			assert(room.doors == other.doors and room.kind == other.kind)
			signature.append(room.doors)
			counts[room.kind] = counts.get(room.kind, 0) + 1
			for i in 4:
				if room.doors & (1 << i) == 0 or (cell == Vector2i.ZERO and i == 2):
					continue
				var next: Vector2i = cell + Plan.DIRECTIONS[i]
				assert(plan.rooms.has(next))
				assert(plan.rooms[next].doors & (1 << ((i + 2) % 4)))
				links += 1
			var path := plan.return_path(room.center, Plan.ENTRY)
			assert(path.size() == distance[cell] + 1 and path.back() == Plan.ENTRY)
			for i in range(1, path.size()):
				assert(path[i].distance_to(path[i - 1]) == Plan.PITCH)
		assert(plan.rooms.size() == 23 and distance.size() == plan.rooms.size())
		assert(links == 2 * (plan.rooms.size() + 2))
		assert(counts[&"lab"] == 2 and counts[&"archive"] == 2 and counts[&"crypt"] == 4)
		assert(counts[&"treasury"] == 2 and counts[&"sanctum"] == 1)
		layouts[hash(signature)] = true
	assert(layouts.size() > 120)
	print("Catacomb: %d unique layouts, all reachable, three cycles each" % layouts.size())
	quit()
