extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/swimming.gd
## Walk and swim both ways on real collision triangles. Skip distant streaming.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _run() -> void:
	await _cross_shore(preload("res://scenes/dev/lake.tscn"), false)
	await _cross_shore(preload("res://scenes/dev/sea.tscn"), true)
	quit(1 if _failed else 0)


func _cross_shore(preview: PackedScene, ocean: bool) -> void:
	var arena := preview.instantiate()
	root.add_child(arena)
	var player: CharacterBody3D = arena.get_node("Player")
	arena.get_node("World").set_process(false)
	arena.get_node("Vegetation").set_process(false)
	if ocean:
		player.equip_spell(&"ice_storm", false)
		player.equip_spell(&"fireball", true)
	else:
		player._toggle_sneak()
	player.set_first_person(true)
	for i in 15:
		await physics_frame
	_check(player.is_on_floor() and not player.is_swimming, "Dry start")
	var waded := false
	var splashed := false
	var entries := 0
	Input.action_press("move_forward")
	for i in 1100:
		var before: bool = player.is_swimming
		await physics_frame
		var feet := player.global_position
		var depth := WorldGen.get_water_depth(feet.x, feet.z)
		if depth > 0.7 and depth < 1.05 and player.is_on_floor():
			waded = true
		splashed = splashed or player.has_node("EntrySplash")
		if not before and player.is_swimming:
			entries += 1
		if depth >= 2.4:
			break
	Input.action_release("move_forward")
	for i in 90:
		await physics_frame
	var deep := player.global_position
	var level: float = player.water_level
	print("Swimming at ", player.global_position, ", water level ", level)
	_check(waded and splashed, "Shallow approach and entry spray")
	_check(entries == 1 and player.is_swimming, "Single transition into swimming")
	_check(not player.spells.equipped() and not player.is_sneaking, "Free hands and uncrouched")
	_check(not player.has_node("EntrySplash"), "Entry droplets expired")
	_check((level == WorldGen.SEA_LEVEL) == ocean and is_finite(level), "Correct water body")
	_check(not player.equip_spell(&"fireball", true), "No spell cast while swimming")
	Input.action_press("jump")
	for i in 120:
		await physics_frame
		_check(absf(level - player.global_position.y - SwimMotion.WATERLINE) < 0.05, "Stable tread")
		_check(player.camera.global_position.y > level + 0.27, "Eyes above waves")
	Input.action_release("jump")
	player.set_first_person(false)
	Input.action_press("move_back")
	Input.action_press("sprint")
	for i in 40:
		await physics_frame
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	_check(speed > SwimMotion.SPEED and speed <= SwimMotion.FAST_SPEED + 0.001, "Fast stroke")
	Input.action_release("sprint")
	for i in 840:
		await physics_frame
		if player.water_level == -INF and player.is_on_floor():
			break
	Input.action_release("move_back")
	print("Exit at ", player.global_position)
	_check(not player.is_swimming and player.water_level == -INF and player.is_on_floor(), "Climb out")
	_check(player.floor_snap_length > 0, "Recover floor snap")
	if ocean:
		_check(player.spells.spell(true) == &"fireball" and player.spells.spell(false) == &"ice_storm", "Restore both hands")
	else:
		await _jump_in(player, deep)
	arena.queue_free()
	await process_frame


## A plunge would otherwise be held indefinitely waiting for a dry landing.
func _jump_in(player: CharacterBody3D, deep: Vector3) -> void:
	player.equip_weapon(&"sword")
	player.global_position = deep + Vector3.UP * 6.0
	player.velocity = Vector3.ZERO
	await physics_frame
	_check(player.combatant.request_attack(&"plunge"), "Start plunge")
	var fell := false
	for i in 120:
		await physics_frame
		if player.global_position.y > deep.y + 2.0:
			fell = fell or player.velocity.y < -2.0
			_check(not player.is_swimming, "No swimming above the lake")
	_check(fell and player.is_swimming, "Fall into the water")
	_check(player.combatant.action == &"ready", "Water interrupts the plunge")
	_check(absf(player.water_level - player.global_position.y - SwimMotion.WATERLINE) < 0.05, "Recover buoyancy")
