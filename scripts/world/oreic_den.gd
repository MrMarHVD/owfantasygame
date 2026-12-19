class_name OreicDen
extends Node3D
## Each streamed cave owns its approach, underground rooms and occupants.
## The outside rock stays visible at range. Build the inhabited part only
## when near enough to encounter a patrol.

const PREPARE_DISTANCE := 126.0
const PATROL_DISTANCE := 78.0

var plan: CavePlan
var routine: DenRoutine
var residents: Node3D
var jail: OreicJail
var visit: PrisonVisit
var _interior: Node3D
var _seed: int
var _den: bool
var _showcase: bool

# Geometry jobs have no access to this node, even if the chunk unloads.
var _shell: CaveRock
var _lab: OreicLab
var _tasks: Dictionary[int, RefCounted] = {}
var _stages: Array[Callable] = []
var _skeletons: Array[CharacterBody3D] = []
var _aptynes: Array[CharacterBody3D] = []
var _waiting := Node.new()


func build(site: Dictionary, showcase: bool, mouth: CaveMouth = null) -> void:
	_seed = site.seed
	_den = site.den
	_showcase = showcase
	plan = CavePlan.new(_seed, _den, _showcase)
	if mouth:
		mouth.install(self, _den)
	else:
		CaveMouth.build(self, _seed, _den)


func update_visit(feet: Vector3, night: bool) -> float:
	var p := feet - global_position
	var distance_squared := Vector2(p.x, p.z).length_squared()
	var near := distance_squared < PATROL_DISTANCE * PATROL_DISTANCE
	if _waiting:
		if distance_squared >= PREPARE_DISTANCE * PREPARE_DISTANCE:
			return 0.0
		_prepare(near)
		if not near:
			return 0.0
		_activate()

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


## Hand off both task IDs and job owners. A queued Callable alone is not
## sufficient to keep its target alive after chunk destruction.
func retire_jobs(retired: Dictionary[int, RefCounted]) -> void:
	retired.merge(_tasks)
	_tasks.clear()


func _exit_tree() -> void:
	for task in _tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	if _waiting:
		_waiting.free()
		if _interior:
			_interior.free()


## The 48 m approach gives the workers and staged scene builds a head start.
## A teleport or preview starting inside must have a floor before physics.
func _prepare(urgent: bool) -> void:
	if not _interior:
		_interior = Node3D.new()
		_interior.name = "Interior"
		_shell = CaveRock.new()
		var shell_job := _shell.generate.bind(_seed, plan.footprint, _den)
		_tasks[WorkerThreadPool.add_task(shell_job, false, "Cave shell")] = _shell
		_stages.append(_install_rock)
		if _den:
			_lab = OreicLab.new()
			var lab_job := _lab.generate.bind(_seed + 37)
			_tasks[WorkerThreadPool.add_task(lab_job, false, "Den laboratory")] = _lab
			_stages.append(_furnish.bind(Transform3D(Basis.IDENTITY, CavePlan.HALL), &"hall", false, _seed))
			for i in plan.rooms.size():
				_stages.append(_furnish.bind(plan.rooms[i], plan.kinds[i], plan.doors[i], _seed + 37 * (i + 1)))
			_stages.append(_garrison)
			for i in plan.skeleton_count:
				_stages.append(_sentry.bind(i))
			for i in plan.aptyne_count:
				_stages.append(_caster.bind(i))
			for i in plan.prisoner_count:
				_stages.append(_prisoner)

	for task in _tasks:
		if not urgent and not WorkerThreadPool.is_task_completed(task):
			return
	for task in _tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()
	while not _stages.is_empty():
		var stage: Callable = _stages.pop_front()
		stage.call()
		if not urgent:
			break


func _install_rock() -> void:
	_shell.install(_interior)
	_shell = null


func _activate() -> void:
	add_child(_interior)
	for body in _waiting.get_children():
		body.reparent(residents, false)
	_waiting.free()
	_waiting = null
	if not _den:
		return
	_start_watch()
	if jail:
		var keys := OreicKeys.new()
		keys.name = "StudyKeys"
		_interior.add_child(keys)
		keys.setup(_interior.get_node("Lab"), jail, _seed)


func _furnish(frame: Transform3D, kind: StringName, door: bool, room_seed: int) -> void:
	var room := OreicJail.new() if kind == &"jail" else Node3D.new()
	room.name = String(kind).capitalize()
	room.transform = frame
	_interior.add_child(room)
	OreicFurnishings.build(room, room_seed, kind, door)
	if kind == &"lab":
		_lab.install(room)
		_lab = null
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
	routine.process_mode = PROCESS_MODE_DISABLED
	residents.process_mode = PROCESS_MODE_DISABLED
	if jail:
		visit = PrisonVisit.new()
		visit.name = "PrisonVisit"
		routine.add_child(visit)
		visit.setup(self, _seed, _showcase)


## Equipment requires the rig's _ready. Detach again in the same call to
## keep partially built actors out of physics, AI groups and the renderer.
func _sentry(i: int) -> void:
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
	sentry.reparent(_waiting, false)
	_skeletons.append(sentry)


func _caster(i: int) -> void:
	var caster := AptyneCaster.new()
	caster.name = "Aptyne%d" % (i + 1)
	caster.appearance_seed = _seed + 73 + i
	caster.routine = routine
	residents.add_child(caster)
	caster.reparent(_waiting, false)
	_aptynes.append(caster)


func _prisoner() -> void:
	var body := visit.prepare_prisoner()
	residents.add_child(body)
	body.reparent(_waiting, false)


func _start_watch() -> void:
	var group := _skeletons + _aptynes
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
	routine.setup(_skeletons, _aptynes, plan.rooms, _seed, _showcase)
	_skeletons.clear()
	_aptynes.clear()
