extends SceneTree
## godot --headless -s res://tests/den_routine.gd
## Run a watch in each orientation with simulated locomotion and real world queries.

class Actor extends CharacterBody3D:
	var combatant := Combatant.new()

	func _ready() -> void:
		add_child(combatant)
		var model := Node3D.new()
		model.name = "Model"
		add_child(model)


var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		_failed = true


func _run() -> void:
	await physics_frame
	for i in 3:
		_watch(i, i % 2 + 1, i + 5)
	if not _failed:
		print("Den watches passed")
	quit(int(_failed))


func _watch(orientation: int, casters: int, guards: int) -> void:
	var routine := DenRoutine.new()
	root.add_child(routine)
	routine.position = Vector3(24, WorldGen.get_height(24, 60), 60)
	var rooms: Array[Transform3D] = []
	for i in 3:
		var yaw := [-PI/2, PI/2, 0.0][(orientation + i) % 3] as float
		var axes := Basis(Vector3.UP, yaw)
		rooms.append(Transform3D(axes, DenRoutine.HUB - axes.z * (16 + i)))
	var people: Array[CharacterBody3D] = []
	for i in guards + casters:
		var actor := Actor.new()
		routine.add_child(actor)
		people.append(actor)
	routine.setup(people.slice(0, guards), people.slice(guards), rooms, 344 + orientation, true)
	var worker := people[guards]
	var journal := {}
	var scouts := 0
	var min_distance := INF
	var max_distance := 0.0
	var moved := false
	var resumed := false
	var dt := 1.0/30.0
	for step in 30 * 165:
		var seconds := step * dt
		routine.night = seconds >= 45 and seconds < 102
		for actor in people:
			var desired := routine.motion(actor, dt)
			var face := routine.facing(actor)
			if actor == worker:
				var job := routine.activity(actor)
				if job != &"":
					journal[job] = true
					if seconds > 135:
						resumed = true
					var station: Vector3 = rooms[0] * DenRoutine.SEATS[DenRoutine.JOBS.find(job)]
					if (actor.position - station).slide(Vector3.UP).length() > 0.03:
						_check(false, "Missed station")
						return
			actor.velocity = actor.velocity.lerp(desired, 1 - exp(-6.75 * dt))
			actor.position += actor.velocity * dt
			actor.rotation.y = rotate_toward(actor.rotation.y, atan2(face.x, face.z), dt * 4.25)
			if seconds < 45 and actor.position.z > -24.0:
				_check(false, "Watch left before night")
				return
			if seconds < 20 and actor == people[0] and actor.velocity.length() > 1.0:
				moved = true
		if step == 30 * 90:
			_check(routine._leader.body.position.z > 4, "Aptyne stayed indoors")
			_check(routine._escorts.size() == 2, "Expected a pair of guards")
			for member in routine._residents.values():
				if member.duty == DenRoutine.Duty.SCOUT and member.body.position.z > 4:
					scouts += 1
		if seconds > 82 and seconds < 102:
			for escort in routine._escorts:
				var distance := escort.body.position.distance_to(routine._leader.body.position)
				min_distance = minf(min_distance, distance)
				max_distance = maxf(max_distance, distance)
	_check(moved, "Door guard never broke watch")
	_check(journal.size() == 3, "Missing chair occupations")
	_check(scouts > 0, "No independent scout left")
	_check(max_distance < 4.5 and min_distance > 0.5, "Escort formation broke")
	for actor in people:
		_check(actor.position.z < -24.0, "Night patrol did not return")
	_check(resumed, "Lab did not resume")
	print("Watch ", orientation, " escort gap ", min_distance, " to ", max_distance, " work ", journal)
	if orientation == 0:
		_check_chances(routine, people)
	routine.free()


func _check_chances(routine: DenRoutine, people: Array[CharacterBody3D]) -> void:
	routine._showcase = false
	var patrols := 0
	var leaders := 0
	for i in 120:
		routine.night = true
		routine.motion(people[0], 0.03)
		if routine._leader:
			leaders += 1
		for member in routine._residents.values():
			if member.duty == DenRoutine.Duty.SCOUT:
				patrols += 1
				break
		routine.night = false
		routine.motion(people[0], 0.03)
	_check(leaders > 0 and leaders < patrols and patrols < 120, "Natural dusk probabilities")
	routine._showcase = true
	routine.night = true
	routine.motion(people[0], 0.03)
	routine._escorts[0].body.combatant.action = &"death"
	routine.motion(people.back(), 0.03)
	_check(routine._leader == null and routine._escorts.is_empty(), "Escort casualty should force a return")
	print("Across 120 natural nights, ", patrols, " scout patrols and ", leaders, " caster outings")
