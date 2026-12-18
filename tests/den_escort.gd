extends SceneTree
## godot --headless --fixed-fps 30 -s res://tests/den_escort.gd
## Follow a real patrol to its first forest stop and observe the about-face.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, reason: String) -> void:
	if not condition and not _failed:
		push_error(reason)
		_failed = true


func _run() -> void:
	change_scene_to_file("res://scenes/dev/oreic_den.tscn")
	await scene_changed
	for i in 30:
		await physics_frame
	var origin := CavePlan.origin(current_scene.site)
	var cave := current_scene.get_node("World/Caves").caves[WorldGen.chunk_coord_for(origin)] as OreicDen
	var watch := cave.routine
	var clock := current_scene.get_node("World/DayNight")
	clock.hour = 19.0
	current_scene._view(KEY_F7)
	var step := Engine.physics_ticks_per_second
	var before: Array[Vector3] = []
	var turn := -1
	var old_course := Vector3.ZERO
	var max_slide := 0.0
	var least_progress := INF
	for frame in step * 80:
		await physics_frame
		if not watch._assembled:
			continue
		var leader := watch._leader
		var lead := watch.to_local(leader.body.global_position)
		var remaining := (lead - DenRoutine.CLEARING).slide(Vector3.UP).length()
		if turn < 0:
			if leader.path.is_empty() and lead.z > 5.0 and remaining > 2.0:
				old_course = watch._course
			if old_course.is_zero_approx() or old_course.dot(watch._course) > -0.9:
				continue
			turn = frame
			for guard in watch._escorts:
				before.append(guard.body.global_position)
		for i in 2:
			var fighter := watch._escorts[i].body as FactionFighter
			var movement := (fighter.global_position - before[i]).slide(Vector3.UP)
			if frame - turn < step / 2:
				max_slide = maxf(max_slide, movement.length())
			if frame - turn == step:
				_check(fighter.model.global_basis.z.dot(watch._course) > 0.8, "Guard missed the pivot")
			if frame - turn == step * 3:
				least_progress = minf(least_progress, movement.dot(watch._course))
				_check(absf(movement.dot(Vector3.UP.cross(watch._course))) < 0.7, "Guard crossed the formation")
		if frame - turn == step * 3:
			break
	print("Turn frame ", turn, ", slide ", max_slide, ", forward travel ", least_progress)
	_check(turn >= 0 and is_finite(least_progress), "Pair never followed an about-face")
	_check(max_slide < 0.20 and least_progress > 0.45, "Guards should plant, pivot and follow")
	clock.hour = 6.5
	for i in 50 * step:
		await physics_frame
	_check(watch._escorts.is_empty(), "Escorts still assigned after recall")
	for resident in watch._residents.values():
		_check(watch.to_local(resident.body.global_position).z < -24, "Stranded resident after recall")
	quit(int(_failed))
