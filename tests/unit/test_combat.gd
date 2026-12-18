extends TestCase


func _fighter() -> Combatant:
	var body := track(CharacterBody3D.new())
	var model := Node3D.new()
	model.name = "Model"
	body.add_child(model)
	var sheet := CharacterSheet.new()
	body.add_child(sheet)
	sheet.initialize()
	var fighter := Combatant.new()
	fighter.name = "Combatant"
	body.add_child(fighter)
	fighter.setup(sheet)
	return fighter


func _strike(target: Combatant, attacker: Combatant, offset := Vector3.BACK) -> void:
	target.receive_strike(attacker, Combatant.MOVES[0], offset, Vector3.ZERO)


func test_resource_precision_and_regeneration() -> void:
	var fighter := _fighter()
	var sheet := fighter.sheet
	assert_near(sheet.get_stat(&"hp"), 1000)
	assert_near(sheet.get_stat(&"stamina"), 1000)
	assert_true(fighter.spend_sprint(0.125))
	fighter.advance(0.59)
	sheet.tick(0.59)
	assert_near(sheet.get_stat(&"stamina"), 987.5)
	fighter.advance(0.01)
	sheet.tick(0.03)
	assert_near(sheet.get_stat(&"stamina"), 993.5)
	fighter.set_guard(true)
	sheet.tick(5)
	assert_near(sheet.get_stat(&"stamina"), 993.5)
	fighter.set_guard(false)
	sheet.tick(5)
	assert_near(sheet.get_stat(&"stamina"), 1000)


func test_attack_sequence_queue_and_costs() -> void:
	var fighter := _fighter()
	fighter.sheet.stats.set_base_value(&"stamina", 179.99)
	assert_false(fighter.request_attack())
	fighter.sheet.stats.refill_resource_pools()
	assert_true(fighter.request_attack())
	assert_eq(fighter.action, &"cut_left")
	assert_false(fighter.request_parry())
	assert_false(fighter.request_dodge(Vector3.LEFT))
	assert_false(fighter.request_attack())
	fighter.advance(0.65)
	assert_true(fighter.request_attack())
	assert_false(fighter.request_attack())
	assert_near(fighter.sheet.get_stat(&"stamina"), 820)
	fighter.advance(0.15)
	assert_eq(fighter.action, &"cut_right")
	fighter.advance(0.8)
	assert_true(fighter.request_attack())
	assert_eq(fighter.action, &"thrust")
	assert_near(fighter.sheet.get_stat(&"stamina"), 420)
	fighter.advance(0.94)
	fighter.request_attack()
	assert_eq(fighter.action, &"cut_left")


func test_guard_direction_and_exhaustion() -> void:
	var target := _fighter()
	var attacker := _fighter()
	target.set_guard(true)
	target.sheet.stats.set_base_value(&"stamina", 399.5)
	_strike(target, attacker, Vector3.BACK.rotated(Vector3.UP, deg_to_rad(60.0)))
	assert_eq(target.action, &"block")
	assert_near(target.sheet.get_stat(&"hp"), 1000)
	target.advance(0.2)
	_strike(target, attacker)
	assert_eq(target.action, &"guard_break")
	assert_near(target.sheet.get_stat(&"stamina"), 0)
	assert_near(target.sheet.get_stat(&"hp"), 750)
	target.advance(0.7)
	_strike(target, attacker, Vector3.FORWARD)
	assert_eq(target.action, &"hit")
	assert_near(target.sheet.get_stat(&"hp"), 500)


func test_defensive_windows() -> void:
	for time: float in [0.049, 0.05, 0.22, 0.221]:
		var attacker := _fighter()
		var target := _fighter()
		target.request_parry()
		target.advance(time)
		_strike(target, attacker)
		var caught := time >= 0.05 and time <= 0.22
		assert_eq(attacker.action == &"recoil", caught)
		assert_near(target.sheet.get_stat(&"hp"), 1000 if caught else 750)
	for time: float in [0.079, 0.08, 0.25, 0.251]:
		var target := _fighter()
		target.request_dodge(Vector3.ZERO)
		assert_eq(target.dodge_direction, Vector3.FORWARD)
		target.advance(time)
		_strike(target, _fighter(), Vector3.FORWARD)
		assert_near(target.sheet.get_stat(&"hp"), 1000 if time >= 0.08 and time <= 0.25 else 750)


func test_lethal_damage_clears_queued_attack() -> void:
	var target := _fighter()
	target.sheet.stats.set_base_value(&"hp", 250)
	target.request_attack()
	target.advance(0.7)
	target.request_attack()
	_strike(target, _fighter())
	target.advance(1)
	target.set_guard(true)
	assert_false(target.request_attack())
	assert_eq(target.action, &"death")
	assert_near(target.sheet.get_stat(&"hp"), 0)
