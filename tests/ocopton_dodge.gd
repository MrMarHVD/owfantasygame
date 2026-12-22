extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/ocopton_dodge.gd
## Allow a third of a second for the player to notice a warning, then use
## normal movement from rest. No sprint, dodge invulnerability or teleport.

const REACTION := 20
const START := Vector3(0, 0, 6)
var _stage := Node3D.new()
var _boss := Ocopton.new()
var _player := preload("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _reset() -> void:
	_player.position = START
	_player.velocity = Vector3.ZERO
	_player.rotate_camera(-_player._camera_yaw, 0)
	for frame in 3:
		await physics_frame


func _run() -> void:
	root.add_child(_stage)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	_stage.add_child(ground)
	_player.position = START
	_stage.add_child(_player)
	_stage.add_child(_boss)
	_boss.set_physics_process(false)
	await _reset()
	var hp: float = _player.combatant.sheet.get_stat(&"hp")
	_check(_boss.combatant.can_harm(_player.combatant), "Player must be a valid target")
	var field := MassWither.begin(_boss, START)
	for frame in ceili(MassWither.SPELL.cast_time * 60) + 3:
		if frame == REACTION:
			Input.action_press(&"move_right")
		await physics_frame
		field.advance(1.0 / 60, _boss._body.palm(true))
	Input.action_release(&"move_right")
	_check(field.charge() == 1.0 and not OcoptonHold.held(_player)
			and _player.position.distance_to(field.center) > MassWither.RADIUS,
			"Normal movement clears Mass Wither from its centre")
	field.stop()
	var lashes := _boss._tentacles
	for kind: StringName in Ocopton.STRIKES:
		await _reset()
		var action := &"move_back" if kind == &"cleave" else &"move_right"
		_check(lashes.begin(_player, kind), "Target player for " + kind)
		var mark := lashes._stroke._mark
		var footprint := mark.global_transform
		_check(mark.is_visible_in_tree(), "Immediate warning for " + kind)
		for frame in 132:
			if frame == REACTION:
				Input.action_press(action)
			await physics_frame
			lashes.advance(1.0 / 60)
			if lashes.charge < 1.0 and lashes.active:
				_check(mark.is_visible_in_tree() and mark.global_transform == footprint, "Fixed mark for " + kind)
		Input.action_release(action)
		_check(not mark.is_visible_in_tree() and not OcoptonHold.held(_player)
				and _player.combatant.sheet.get_stat(&"hp") == hp, "Escape " + kind)
		lashes.cancel()
	await _reset()
	_check(lashes.begin(_player, &"impale"), "Impale a stationary player")
	for frame in 132:
		await physics_frame
		lashes.advance(1.0 / 60)
	_check(_player.position.z > START.z + 2.8 and _player.position.z < START.z + 3.6
			and _player.combatant.sheet.get_stat(&"hp") == hp - 410,
			"Unarmed player takes one outward impulse")
	_stage.queue_free()
	await process_frame
	await process_frame
	print("Ocopton dodge ", "FAILED" if _failed else "passed")
	quit(int(_failed))
