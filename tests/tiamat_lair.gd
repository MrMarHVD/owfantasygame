extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/tiamat_lair.gd
## Check travel, initial sight line, acquisition and the lifetime of the lair.

const Lair := preload("res://scripts/world/atlas/tiamat_lair.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _run() -> void:
	var scene := preload("res://scenes/world/journey.tscn").instantiate()
	root.add_child(scene)
	var lair: Lair = scene._lair
	var stop: Vector2 = scene.route.stops[Lair.STOP]
	scene._visit(stop)
	# Hold the arrival on screen regardless of the machine's loading speed.
	scene._arrival.set_process(false)
	for i in 10:
		await process_frame
	_check(is_instance_valid(lair._chunk), "Missing caldera tile")
	_check(not is_instance_valid(lair._queen), "Spawned before arrival")
	scene._arrival.hide()
	var queen := lair._queen
	if not is_instance_valid(queen):
		push_error("No Tiamat at Mt. Davimishi")
		scene.free()
		quit(1)
		return
	_check(queen.get_parent() == lair._chunk, "Dragon must leave with the tile")
	_check(not queen.start_airborne, "Arrival should begin on the summit trail")
	var camera := root.get_camera_3d()
	_check(camera.is_position_in_frustum(queen.global_position), "Arrival camera missed Tiamat")
	var to_player := queen.global_position.direction_to(scene.player.global_position).slide(Vector3.UP)
	_check(queen.global_basis.z.dot(to_player.normalized()) > .99, "Dragon facing away from arrival")
	for i in 24:
		await physics_frame
	var space := queen.get_world_3d().direct_space_state
	var footing := DragonMotion.ground_site(space, queen.global_position, queen.global_basis.z)
	_check(footing.is_finite() and footing.distance_to(queen.global_position) < 0.1, "Blocked summit footing")
	_check(queen.target == scene.player, "Tiamat failed to acquire the arriving player")
	scene._visit(stop)
	scene._arrival.set_process(false)
	var held := queen.state_time
	for i in 8:
		await physics_frame
	_check(queen.state_time == held, "Attack continued behind arrival screen")
	scene._arrival.hide()
	await physics_frame
	await physics_frame
	_check(lair._queen == queen and queen.state_time != held, "Revisit must resume the same encounter")
	var player_sheet: CharacterSheet = scene.player.combatant.sheet
	var hp := player_sheet.get_stat(&"hp")
	for i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
		if player_sheet.get_stat(&"hp") < hp:
			break
	_check(player_sheet.get_stat(&"hp") < hp, "First breath cannot reach the summit trail")
	queen.combatant.sheet.stats.set_base_value(&"hp", 0.0)
	_check(lair.defeated, "Unrecorded kill")
	scene._visit(scene.route.stops["Amenge"])
	for i in 5:
		await process_frame
	_check(not is_instance_valid(queen), "Queen survived tile unload")
	scene._visit(stop)
	for i in 10:
		await process_frame
	scene._arrival.hide()
	_check(not is_instance_valid(lair._queen), "Defeated queen returned on a later visit")
	scene.free()
	print("Tiamat lair ", "failed" if _failed else "passed")
	quit(int(_failed))
