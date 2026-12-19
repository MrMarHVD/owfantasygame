class_name DenRoutine
extends Node3D
## A watch shared by one den. Routes are local floor positions. The combat
## controllers own gravity, turning, collisions and any interruption for battle.

enum Duty { GUARD, INSPECT, WORK, SCOUT, LEAD, ESCORT, VISIT }

const HUB := Vector3(0, -10, -36)
const ASSEMBLY := Vector3(0, -10, -32)
const CLEARING := Vector3(0, 0, 7)
const SEATS := [Vector3(-2.4, 0, -2), Vector3(2.4, 0, -2), Vector3(3.6, 0, 1.5)]
const JOBS := [&"alchemy", &"write", &"sit"]
const PATROL_CHANCE := 0.64
const EXCURSION_CHANCE := 0.23


class Resident:
	var body: CharacterBody3D
	var slot: int
	var duty: Duty
	var path: Array[Vector3] = []
	var face := Vector3.BACK
	var watch := Vector3.BACK
	var wait := 0.0
	var speed := 1.5
	var stand_up := 0.0
	var settle := 0.0
	var seat := -1
	var flank := 0.0

	func alive() -> bool:
		return is_instance_valid(body) and body.combatant.action != &"death"


var night := false
var jail_index := -1
var _on_watch := false
var _showcase := false
var _residents: Dictionary[CharacterBody3D, Resident] = {}
var _seats := SEATS
var _rooms: Array[Transform3D]
var _rng := RandomNumberGenerator.new()
var _leader: Resident
var _escorts: Array[Resident] = []
var _assembled := false
var _course := Vector3.BACK


func setup(skeletons: Array[CharacterBody3D], aptynes: Array[CharacterBody3D],
		rooms: Array[Transform3D], site_seed: int, showcase: bool) -> void:
	_rooms = rooms
	_showcase = showcase
	_rng.seed = site_seed
	for i in skeletons.size():
		var guard := _assign(skeletons[i], i)
		_guard(guard)
		_place(guard, guard.body.get_node("Model"))
	for i in aptynes.size():
		var caster := _assign(aptynes[i], i)
		_work(caster, i)
		_place(caster, caster.body)


## A temporary guard may rise in a doorway or on a resident's route.
## Remove references to its physics body before it disappears.
func allow_passage(ally: CharacterBody3D) -> void:
	var bodies := _residents.keys()
	if _showcase:
		var observer := get_tree().get_first_node_in_group("player") as CharacterBody3D
		if observer:
			bodies.append(observer)
	for body in bodies:
		if not is_instance_valid(body):
			continue
		ally.add_collision_exception_with(body)
		body.add_collision_exception_with(ally)
		ally.tree_exiting.connect(body.remove_collision_exception_with.bind(ally))


func _assign(body: CharacterBody3D, slot: int) -> Resident:
	var member := Resident.new()
	member.body = body
	member.slot = slot
	_residents[body] = member
	return member


func _place(member: Resident, facing_node: Node3D) -> void:
	member.body.global_position = to_global(member.path.back()) + Vector3.UP * 0.04
	member.path.clear()
	member.face = member.watch
	facing_node.global_rotation.y = atan2(member.face.x, member.face.z)
	member.settle = 0.0


func facing(actor: CharacterBody3D) -> Vector3:
	return _residents[actor].face


func activity(actor: CharacterBody3D) -> StringName:
	var member := _residents[actor]
	if member.duty == Duty.WORK and member.path.is_empty() and member.settle <= 0.0:
		return JOBS[member.seat]
	return &""


func motion(actor: CharacterBody3D, delta: float) -> Vector3:
	if night != _on_watch:
		_on_watch = night
		if night:
			_dusk()
		else:
			_recall()
	elif _leader and (not _leader.alive() or not _escorts[0].alive() or not _escorts[1].alive()):
		_recall()
	var member := _residents[actor]
	var here := to_local(actor.global_position)
	if member.stand_up > 0.0:
		member.stand_up -= delta
		return Vector3.ZERO

	# If combat moved a seated caster, line up with the station again.
	if member.duty == Duty.WORK and member.path.is_empty():
		var seat: Vector3 = _rooms[0] * _seats[member.seat]
		if (here - seat).slide(Vector3.UP).length() > 0.06:
			_return_to_work(member, here, seat)
	while not member.path.is_empty():
		var offset := (member.path[0] - here).slide(Vector3.UP)
		var arriving := member.path.size() == 1
		var seating := arriving and member.duty == Duty.WORK
		var tolerance := 0.016 if seating else (0.15 if arriving else 0.42)
		if offset.length() > tolerance:
			member.face = member.watch if seating and offset.length() < 0.5 else offset.normalized()
			return (offset * 2.6).limit_length(member.speed) if arriving else member.face * member.speed
		member.path.pop_front()

	member.face = member.watch
	if member.duty == Duty.ESCORT:
		return _follow(member, here)
	if member.duty == Duty.LEAD and not _assembled:
		for escort in _escorts:
			if not escort.path.is_empty():
				return Vector3.ZERO
		_assembled = true
	if member.settle > 0.0:
		member.settle -= delta
		return Vector3.ZERO
	member.wait -= delta
	if member.wait <= 0.0:
		match member.duty:
			Duty.GUARD:
				_inspect(member)
			Duty.INSPECT:
				_to_hub(member)
				_guard(member)
			Duty.WORK:
				_leave_chair(member)
				_change_station(member)
			Duty.LEAD, Duty.SCOUT:
				_walk_outside(member, here)
	return Vector3.ZERO


## A door sentry steps aside from the traffic lane, beyond the door trigger.
## Extra guards hold the approach and the two unoccupied side rooms.
func _guard(member: Resident) -> void:
	member.duty = Duty.GUARD
	var index := member.slot
	var count := _rooms.size()
	if index < count:
		member.path.append(_rooms[index] * Vector3(1.1, 0, 7.9))
		member.watch = _rooms[index].basis.z
	elif index == count or index >= count * 2:
		member.path.append(ASSEMBLY + Vector3(1.2 if index == count else -1.2, 0, 4))
		member.watch = Vector3.BACK
	else:
		var room := _rooms[index - count]
		if index - count == jail_index:
			# Clear the doorway before turning toward the jailer's post.
			member.path.append(room * Vector3(0, 0, 2.1))
			member.path.append(room * Vector3(3.45, 0, 2.0))
			member.watch = -room.basis.x
		else:
			member.path.append(room * Vector3(-1.05, 0, 1.6))
			member.watch = room.basis.z
	member.speed = _rng.randf_range(1.27, 1.66)
	member.wait = _rng.randf_range(9.0, 18.0) if index < count else _rng.randf_range(1.0, 6.0)


func _inspect(member: Resident) -> void:
	member.duty = Duty.INSPECT
	_to_hub(member)
	var room := _rooms[_rng.randi_range(0, _rooms.size() - 1)]
	member.path.append(room * Vector3(-0.72, 0, _rng.randf_range(5.6, 6.5)))
	member.watch = -room.basis.z
	member.wait = _rng.randf_range(2.0, 5.0)


func _return_to_work(member: Resident, here: Vector3, seat: Vector3) -> void:
	if (here - seat).length() > 4.0:
		_to_hub(member)
		member.path.append(_rooms[0].origin)
	_work(member, member.seat)


func _work(member: Resident, seat: int) -> void:
	member.duty = Duty.WORK
	member.seat = seat
	var point: Vector3 = _seats[seat]
	member.path.append(_rooms[0] * Vector3(point.x, 0, 0.3))
	member.path.append(_rooms[0] * point)
	member.watch = _rooms[0].basis * (Vector3.LEFT if seat == 2 else Vector3.FORWARD)
	member.settle = 0.5
	member.speed = 1.75
	# A complete sitting lasts about a minute. Keep the accelerated
	# demonstration short enough to show every pose before the watch.
	member.wait = 7.0 if _showcase else _rng.randf_range(48.0, 87.0)


func _change_station(member: Resident) -> void:
	var next := (member.seat + 1) % _seats.size()
	for other in _residents.values():
		if other.alive() and other.duty == Duty.WORK and other.seat == next:
			next = (next + 1) % _seats.size()
	_work(member, next)


func _leave_chair(member: Resident) -> void:
	var point := _rooms[0].affine_inverse() * to_local(member.body.global_position)
	if absf(point.z) < 3.0 and absf(point.x) < 4.5:
		member.path.append(_rooms[0] * Vector3(point.x, 0, 0.3))
	member.stand_up = 0.75
	member.settle = 0.0


## Each spoke meets at the same open hub. From outdoors retrace the
## approach first, so a returning resident never aims through the hillside.
func _to_hub(member: Resident) -> void:
	var here := to_local(member.body.global_position)
	if here.z > 9.0 or (here.z > 0.0 and absf(here.x) > 1.6):
		member.path.append(CLEARING)
	if here.z > 0.0:
		member.path.append(Vector3.ZERO)
	if jail_index >= 0:
		var jail := _rooms[jail_index]
		var aisle := jail.affine_inverse() * here
		if absf(aisle.x) < 5.0 and absf(aisle.z) < 5.0 and absf(aisle.x) > 1.0:
			member.path.append(jail * Vector3(0, 0, 2.1))
	member.path.append(HUB)


## Finish the current task before leaving the desk, especially after dawn.
func can_visit(caster: CharacterBody3D) -> bool:
	return activity(caster) != &"" and _residents[caster].wait < 2.0


## Both wings connect to the hub. Respect the narrow cell gate and face
## the captive only after rounding the corner at the end of the aisle.
func visit_cell(caster: CharacterBody3D, lane: float) -> void:
	var member := _residents[caster]
	var jail := _rooms[jail_index]
	_leave_chair(member)
	member.duty = Duty.VISIT
	member.path.append(_rooms[0].origin)
	member.path.append(HUB)
	member.path.append(jail * Vector3(0, 0, 2.1))
	member.path.append(jail * Vector3(lane, 0, 1.65))
	member.watch = -jail.basis.z
	member.speed = 2.05
	member.wait = INF


func at_cell(caster: CharacterBody3D) -> bool:
	var member := _residents[caster]
	return member.duty == Duty.VISIT and member.path.is_empty() and caster.global_basis.z.dot(member.watch) > 0.98


func leave_cell(caster: CharacterBody3D) -> void:
	var member := _residents[caster]
	if member.duty != Duty.VISIT:
		return
	member.path.clear()
	_to_hall(member)
	member.path.append(_rooms[0].origin)
	_change_station(member)


## A time skip or combat can interrupt a visit in any wing. Clear the
## doorway of the current room before heading for the assembly point.
func _to_hall(member: Resident) -> void:
	var here := to_local(member.body.global_position)
	var lab_point := _rooms[0].affine_inverse() * here
	if absf(lab_point.x) < 5.0 and absf(lab_point.z) < 5.0:
		_leave_chair(member)
		member.path.append(_rooms[0].origin)
	_to_hub(member)


func _dusk() -> void:
	var guards: Array[Resident] = []
	var casters: Array[Resident] = []
	for member in _residents.values():
		if member.alive():
			if member.duty in [Duty.WORK, Duty.VISIT]:
				casters.append(member)
			else:
				guards.append(member)
	# Shuffle on the site's stream, leaving a minimum watch at home.
	for i in guards.size():
		var swap := _rng.randi_range(i, guards.size() - 1)
		var guard := guards[i]
		guards[i] = guards[swap]
		guards[swap] = guard
	if guards.size() >= 4 and not casters.is_empty() and (_showcase or _rng.randf() < EXCURSION_CHANCE):
		_leader = casters[_rng.randi_range(0, casters.size() - 1)]
		_leader.path.clear()
		_to_hall(_leader)
		_leader.duty = Duty.LEAD
		_leader.path.append(ASSEMBLY)
		_leader.speed = 2.1
		_leader.wait = 0.4
		_leader.watch = Vector3.BACK
		for side: float in [-1.0, 1.0]:
			var escort: Resident = guards.pop_back()
			_escorts.append(escort)
			escort.duty = Duty.ESCORT
			escort.flank = side
			escort.speed = 2.35
			escort.path.clear()
			_to_hub(escort)
			escort.path.append(ASSEMBLY + Vector3(side, 0, -1.2))
			escort.watch = Vector3.BACK
	if guards.size() >= 3 and (_showcase or _rng.randf() < PATROL_CHANCE):
		for i in _rng.randi_range(1, mini(2, guards.size() - 2)):
			var scout := guards[i]
			scout.duty = Duty.SCOUT
			scout.speed = _rng.randf_range(1.85, 2.15)
			scout.path.clear()
			_to_hub(scout)
			scout.path.append(CLEARING + Vector3.RIGHT * (0.7 if i else -0.7))
			scout.watch = Vector3.BACK
			scout.wait = 1.0


func _recall() -> void:
	_course = Vector3.BACK
	_escorts.clear()
	_assembled = false
	_leader = null
	for member in _residents.values():
		if not member.alive() or member.duty not in [Duty.SCOUT, Duty.LEAD, Duty.ESCORT]:
			continue
		member.path.clear()
		_to_hub(member)
		if member.duty == Duty.LEAD:
			member.path.append(_rooms[0].origin)
			_change_station(member)
		else:
			_guard(member)


## Pick the nearest flank once per leg. Pivoting the formation with the
## caster's shoulders makes the guards trade places on every about-face.
func _escort_course(here: Vector3, destination: Vector3) -> void:
	var heading := (destination - here).slide(Vector3.UP)
	if heading.length_squared() < 0.25:
		return
	_course = heading.normalized()
	var across := Vector3.UP.cross(_course)
	var span := _escorts[1].body.global_position - _escorts[0].body.global_position
	if absf(span.dot(across)) > 0.2:
		_escorts[1].flank = signf(span.dot(across))
		_escorts[0].flank = -_escorts[1].flank


func _follow(member: Resident, here: Vector3) -> Vector3:
	if not _assembled:
		return Vector3.ZERO
	var lead := to_local(_leader.body.global_position)
	var side := Vector3.UP.cross(_course) * member.flank
	var separation := (lead - here).slide(Vector3.UP)
	var gap := separation.dot(_course)
	# One sentry hangs back a little. On the return leg let the Aptyne
	# pass between them instead of backpedalling into an exact slot.
	var trail := 1.05 if member == _escorts[0] else 1.42
	var pace := maxf(0.0, _leader.body.velocity.dot(_course))
	var advance := clampf(pace + (gap - trail) * 1.65, 0.0, 3.15)
	var width := -separation.dot(side)
	var spread := clampf(width, 0.93, 1.28) - width
	var correction := clampf(spread * 2.7, -1.7, 1.7)
	if _leader.path.is_empty() and separation.length() < 2.35:
		member.face = (_course + side * 0.65).normalized()
		return Vector3.ZERO
	if gap < 0.45:
		advance = 0.0
		if width > 0.75:
			correction = 0.0
	var desired := _course * advance + side * correction
	if desired.length_squared() < 0.04:
		member.face = _course
		return Vector3.ZERO
	member.face = desired.normalized()
	# Turn on planted feet before taking a step in the new direction.
	var model := member.body.get("model") as Node3D
	var forward := model.global_basis.z if model else member.body.global_basis.z
	return desired.limit_length(3.15) * smoothstep(0.28, 0.93, forward.dot(member.face))


## Patrol from the clearing along different spokes. Check for trunks and
## water before committing the party to a leg, then retrace it on the way in.
func _walk_outside(member: Resident, here: Vector3) -> void:
	if (here - CLEARING).slide(Vector3.UP).length() > 2.0:
		member.path.append(CLEARING)
		if member == _leader:
			_escort_course(here, CLEARING)
		member.wait = 0.5
		member.watch = Vector3.BACK
		return
	var destination := CLEARING
	for attempt in 12:
		var offset := Vector3.BACK.rotated(Vector3.UP, _rng.randf_range(-1.4, 1.4))
		offset *= _rng.randf_range(6.0, 16.0) * (1.0 - attempt * 0.055)
		if _path_clear(offset):
			destination += offset
			break
	member.path.append(destination)
	if member == _leader:
		_escort_course(here, destination)
	member.watch = (destination - CLEARING).normalized() if destination != CLEARING else Vector3.BACK
	member.wait = _rng.randf_range(2.5, 6.5)
	member.speed = 1.46


func _path_clear(offset: Vector3) -> bool:
	var start := to_global(CLEARING)
	start.y = WorldGen.get_height(start.x, start.z)
	var previous := start
	var steps := ceili(offset.length() / 1.6)
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.46
	shape.height = 2.3
	query.shape = shape
	query.collision_mask = 2
	var space := get_world_3d().direct_space_state
	for i in range(1, steps + 1):
		var sample := start + offset * (float(i) / steps)
		sample.y = WorldGen.get_height(sample.x, sample.z)
		if WorldGen.get_water_level(sample.x, sample.z) != -INF or WorldGen.get_slope_degrees(sample.x, sample.z) > 34.0:
			return false
		query.transform.origin = previous + Vector3.UP * 1.15
		query.motion = sample - previous
		if space.cast_motion(query)[0] < 1.0:
			return false
		previous = sample
	return true
