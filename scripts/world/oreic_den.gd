class_name OreicDen
extends Node3D
## Each streamed cave owns its approach, underground rooms and occupants.
## The outside rock stays visible at range. Build the inhabited part only
## when near enough to encounter a patrol.

var plan: CavePlan
var routine: DenRoutine
var residents: Node3D
var jail: OreicJail
var visit: PrisonVisit
var _interior: Node3D
var _seed: int
var _den: bool
var _showcase: bool


func build(site: Dictionary, showcase: bool) -> void:
	_seed = site.seed
	_den = site.den
	_showcase = showcase
	plan = CavePlan.new(_seed, _den, _showcase)
	CaveMouth.build(self, _seed, _den)


func update_visit(feet: Vector3, night: bool) -> float:
	var p := feet - global_position
	var near := Vector2(p.x, p.z).length_squared() < 78.0 * 78.0
	if near and not _interior:
		_excavate()
	if not _interior:
		return 0.0

	# Above the roof the player should see daylight, even directly over
	# an underground torch. Along the ramp the light falls off gradually.
	var depth := 0.0
	if p.z <= -24.0 and p.z > -63.0 and absf(p.x) < 25.0 and p.y < -5.0:
		depth = 1.0
	elif p.z < 0.0 and p.z > -24.0 and absf(p.x) < 3.0 and p.y < 3.5 + p.z * (10.0 / 24.0):
		depth = smoothstep(0.0, 15.0, -p.z)
	_interior.visible = depth > 0.0 or (p.z > -12.0 and p.z < 10.0 and absf(p.x) < 6.0)
	if routine:
		# Do not simulate patrols beyond the streamed terrain collision.
		var mode := Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED
		if residents.process_mode != mode:
			residents.process_mode = mode
			routine.process_mode = mode
			residents.visible = near
		routine.night = night
	return depth


func _excavate() -> void:
	_interior = Node3D.new()
	_interior.name = "Interior"
	add_child(_interior)
	CaveRock.build(_interior, _seed, plan.footprint, _den)
	if not _den:
		return
	_furnish(Transform3D(Basis.IDENTITY, CavePlan.HALL), &"hall", false, _seed)
	for i in plan.rooms.size():
		_furnish(plan.rooms[i], plan.kinds[i], plan.doors[i], _seed + 37 * (i + 1))
	_garrison()
	if jail:
		var keys := OreicKeys.new()
		keys.name = "StudyKeys"
		_interior.add_child(keys)
		keys.setup(_interior.get_node("Lab"), jail, _seed)
		visit = PrisonVisit.new()
		visit.name = "PrisonVisit"
		routine.add_child(visit)
		visit.setup(self, _seed, _showcase)


func _furnish(frame: Transform3D, kind: StringName, door: bool, room_seed: int) -> void:
	var room := OreicJail.new() if kind == &"jail" else Node3D.new()
	room.name = String(kind).capitalize()
	room.transform = frame
	_interior.add_child(room)
	OreicFurnishings.build(room, room_seed, kind, door)
	if kind == &"lab":
		OreicLab.build(room, room_seed)
	elif room is OreicJail:
		jail = room
		jail.build(room_seed)


func _garrison() -> void:
	# Combat VFX, arrows and dropped weapons use world coordinates. Keep
	# their parent at identity while retaining the chunk's lifetime.
	residents = Node3D.new()
	residents.name = "Garrison"
	residents.top_level = true
	add_child(residents)
	residents.global_transform = Transform3D.IDENTITY
	if not _showcase:
		residents.add_to_group(&"oreic_defenders")
	routine = DenRoutine.new()
	routine.name = "Watch"
	routine.jail_index = plan.jail_index
	add_child(routine)
	var skeletons: Array[CharacterBody3D] = []
	var aptynes: Array[CharacterBody3D] = []
	for i in plan.skeleton_count:
		var kind := &"skeleton"
		if i == 2:
			kind = &"skeleton_archer"
		elif i == 3:
			kind = &"mage"
		var sentry := FighterSpawner.make_fighter(kind, _seed + 119 * i, _seed) as FactionFighter
		sentry.faction = &"skeleton"
		sentry.name = "Sentry%d" % (i + 1)
		sentry.routine = routine
		residents.add_child(sentry)
		ArmorLoadout.outfit(sentry)
		skeletons.append(sentry)
	for i in plan.aptyne_count:
		var caster := AptyneCaster.new()
		caster.name = "Aptyne%d" % (i + 1)
		caster.appearance_seed = _seed + 73 + i
		caster.routine = routine
		residents.add_child(caster)
		aptynes.append(caster)
	var group := skeletons + aptynes
	# Looking closely at a desk or standing in the gate should not block
	# the demonstration. Exploration retains the player's normal collision.
	var observer := get_tree().get_first_node_in_group("player") as CharacterBody3D if _showcase else null
	for i in group.size():
		if observer:
			group[i].add_collision_exception_with(observer)
			observer.add_collision_exception_with(group[i])
		for j in i:
			group[i].add_collision_exception_with(group[j])
			group[j].add_collision_exception_with(group[i])
	routine.setup(skeletons, aptynes, plan.rooms, _seed, _showcase)
