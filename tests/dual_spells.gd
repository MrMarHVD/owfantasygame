extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/dual_spells.gd

var _failed := false
var _stage := Node3D.new()
var _player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _press(action: StringName, down: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _run() -> void:
	root.add_child(_stage)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	_stage.add_child(ground)
	_player = load("res://scenes/player/player.tscn").instantiate()
	_stage.add_child(_player)
	var hands: SpellHands = _player.spells
	var sheet: CharacterSheet = _player.combatant.sheet
	sheet.process_ticks = false
	await _frames(12)
	_check(not _player.equip_spell(&"ocopton_chain", true), "Boss lightning must stay unavailable to players")
	_check(_player.equip_spell(&"lightning_bolt", true) and _player.equip_spell(&"fireball", false),
			"Equip both hands")
	await _frames(16)
	var left: Node3D = _player.animator.spell_socket(true)
	var right: Node3D = _player.animator.spell_socket(false)
	var rest_left := left.position
	var rest_right := right.position
	_press(&"attack", true)
	await _frames(28)
	_check(_player.has_node("LightningBolt"), "Left palm should channel lightning")
	_press(&"guard", true)
	_press(&"guard", false)
	await _frames(20)
	_check(left.position.distance_to(rest_left) > .18 and right.position.distance_to(rest_right) > .18,
			"Both wrists should extend while casting")
	await _frames(4)
	_check(hands.cooldown(&"fireball") > 0.0 and _player.has_node("LightningBolt"),
			"Right palm releases without breaking left channel")
	_check(sheet.get_stat(&"mana") == 62, "Pay for three pulses and one fireball")
	_press(&"attack", false)
	await _frames(2)
	_check(not _player.has_node("LightningBolt") and hands.cooldown(&"lightning_bolt") > 0,
			"Releasing the held action ends lightning")
	await _frames(90)

	# Both palms can carry the same spell, but cannot race its cooldown.
	_check(_player.equip_spell(&"fireball", true), "Equip a second fireball")
	hands.press(false)
	hands.press(true)
	await _frames(27)
	_check(sheet.get_stat(&"mana") == 42, "Duplicate simultaneous presses must pay and cast once")
	await _frames(50)
	# Both spells are affordable before release, only the first can be paid.
	_check(_player.equip_spell(&"ice_storm", false), "Replace right fireball")
	hands.press(true)
	hands.press(false)
	await _frames(4)
	_check(_player.has_node("SpellCast") and _player.has_node("SpellCastRight"), "Two voices during windup")
	await _frames(35)
	_check(sheet.get_stat(&"mana") == 22 and hands.cooldown(&"ice_storm") == 0,
			"Second spell must recheck the shared mana pool at release")
	_stage.queue_free()
	await _frames(3)
	print("Dual spell checks ", "FAILED" if _failed else "passed")
	quit(int(_failed))
