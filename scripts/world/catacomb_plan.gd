class_name CatacombPlan
extends RefCounted
## A floor plan in metres relative to the cave lip. Bits run clockwise
## from -Z. Each link owns two open doors but only one passage mesh.

const DIRECTIONS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const PITCH := 17.0
const HALF_ROOM := 6.0
const ENTRY := Vector3(0, -16, -42)


class Room:
	var cell: Vector2i
	var center: Vector3
	var doors := 0
	var kind: StringName
	var seed_value: int
	var guard: StringName

	func _init(at: Vector2i, key: int) -> void:
		cell = at
		center = ENTRY + Vector3(at.x, 0, at.y) * PITCH
		seed_value = hash([key, at])


var rooms: Dictionary[Vector2i, Room] = {}
var _rng := RandomNumberGenerator.new()


func _init(site_seed: int) -> void:
	_rng.seed = site_seed
	# Leave a wedge of unexcavated stone on either flank.
	var west := _rng.randi_range(-4, 0)
	var east := _rng.randi_range(-4, 0)
	for z in range(0, -5, -1):
		for x in range(-2, 3):
			var cell := Vector2i(x, z)
			if cell != Vector2i(-2, west) and cell != Vector2i(2, east):
				rooms[cell] = Room.new(cell, site_seed)
	_dig()
	_assign()


func _link(at: Vector2i, direction: int) -> void:
	rooms[at].doors |= 1 << direction
	rooms[at + DIRECTIONS[direction]].doors |= 1 << ((direction + 2) % 4)


func _dig() -> void:
	# Backtrack from each blind end until every vault can be reached.
	rooms[Vector2i.ZERO].doors = 4
	var stack: Array[Vector2i] = [Vector2i.ZERO]
	while not stack.is_empty():
		var here := stack[-1]
		var choices: Array[int] = []
		for i in 4:
			var next: Vector2i = here + DIRECTIONS[i]
			if rooms.has(next) and rooms[next].doors == 0:
				choices.append(i)
		if choices.is_empty():
			stack.pop_back()
			continue
		var direction := choices[_rng.randi_range(0, choices.size() - 1)]
		_link(here, direction)
		stack.append(here + DIRECTIONS[direction])

	# Break through three party walls. Prefer links that offer a meaningful
	# shortcut, starting with a second route out of the vestibule.
	for passage in 3:
		var best := -1
		var start := Vector2i.ZERO
		var side := 0
		for cell in rooms:
			if passage == 0 and cell != Vector2i.ZERO:
				continue
			var cost := distances(cell)
			for i in 4:
				var end: Vector2i = cell + DIRECTIONS[i]
				if not rooms.has(end) or rooms[cell].doors & (1 << i):
					continue
				var score := cost[end] * 2 + _rng.randi_range(0, 3)
				if score > best:
					best = score
					start = cell
					side = i
		_link(start, side)


func distances(origin: Vector2i) -> Dictionary[Vector2i, int]:
	var hops: Dictionary[Vector2i, int] = {origin: 0}
	var queue: Array[Vector2i] = [origin]
	while not queue.is_empty():
		var here: Vector2i = queue.pop_front()
		for i in 4:
			var next: Vector2i = here + DIRECTIONS[i]
			if rooms[here].doors & (1 << i) and rooms.has(next) and not hops.has(next):
				hops[next] = hops[here] + 1
				queue.append(next)
	return hops


func _assign() -> void:
	var entry := rooms[Vector2i.ZERO]
	entry.kind = &"vestibule"
	# The first burial is visible early on either fork. Empty rooms between
	# later graves keep each awakening local to one stretch of the route.
	for i in [0, 1, 3]:
		if entry.doors & (1 << i):
			rooms[DIRECTIONS[i]].kind = &"crypt"
			break
	var steps := distances(entry.cell)
	var deepest := entry
	for cell in rooms:
		if steps[cell] > steps[deepest.cell]:
			deepest = rooms[cell]
	deepest.kind = &"sanctum"
	deepest.guard = &"mage"

	# Maximise walking distance between workshops. The second pass spreads
	# occupied graves along both the direct route and optional branches.
	for group in [[&"lab", &"archive", &"lab", &"archive"], [&"crypt", &"crypt", &"crypt"]]:
		var nearest := steps.duplicate()
		for room in rooms.values():
			if room.kind == group.front():
				var distance := distances(room.cell)
				for cell in rooms:
					nearest[cell] = mini(nearest[cell], distance[cell])
		for kind: StringName in group:
			var chosen := entry
			for cell in rooms:
				if rooms[cell].kind == &"" and nearest[cell] > nearest[chosen.cell]:
					chosen = rooms[cell]
			chosen.kind = kind
			var away := distances(chosen.cell)
			for cell in rooms:
				nearest[cell] = mini(nearest[cell], away[cell])

	# Reserve two deep side branches for the grave goods.
	for i in 2:
		var vault := entry
		var best := -1
		for cell in rooms:
			var room := rooms[cell]
			var blind := (room.doors & (room.doors - 1)) == 0
			var score := steps[cell] + (5 if blind else 0)
			if room.kind == &"" and score > best:
				best = score
				vault = room
		vault.kind = &"treasury"
		vault.guard = &"skeleton" if i == 0 else &"skeleton_archer"
	var unused := [&"ossuary", &"gallery", &"chapel", &"ossuary", &"gallery", &"chapel"]
	for room in rooms.values():
		if room.kind:
			continue
		if unused.is_empty():
			unused.assign([&"ossuary", &"gallery", &"chapel"])
		room.kind = unused.pop_at(_rng.randi_range(0, unused.size() - 1))
		if room.kind == &"gallery":
			room.guard = &"skeleton"


## Recover after a fight across a doorway. Room centres connect along the
## clear cross aisles. In a passage, start on the end closer to home.
func return_path(origin: Vector3, destination: Vector3) -> Array[Vector3]:
	var start := _cell(origin)
	var goal := _cell(destination)
	var route: Array[Vector3] = []
	if not rooms.has(goal):
		return route
	if not rooms.has(start):
		if origin.z < ENTRY.z or absf(origin.x) > 3.0:
			return route
		start = Vector2i.ZERO
	var steps := distances(goal)
	var delta := origin - rooms[start].center
	var in_hall := maxf(absf(delta.x), absf(delta.z)) > HALF_ROOM
	if not in_hall:
		# Approach an aisle before crossing the room diagonally.
		var bend := rooms[start].center
		if absf(delta.x) < absf(delta.z):
			bend.z = origin.z
		else:
			bend.x = origin.x
		if bend.distance_to(rooms[start].center) > 1.0:
			route.append(bend)
	route.append(rooms[start].center)
	while start != goal:
		for i in 4:
			var next: Vector2i = start + DIRECTIONS[i]
			if rooms[start].doors & (1 << i) and steps.get(next, 100) < steps[start]:
				if in_hall and delta.dot(rooms[next].center - rooms[start].center) > HALF_ROOM * PITCH:
					route.clear()
				in_hall = false
				route.append(rooms[next].center)
				start = next
				break
	return route


static func _cell(point: Vector3) -> Vector2i:
	return Vector2i(roundi((point.x - ENTRY.x) / PITCH), roundi((point.z - ENTRY.z) / PITCH))
