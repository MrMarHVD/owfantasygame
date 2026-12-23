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
	fighter.advance(0.48)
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
	target.advance(0.50)
	target.request_attack()
	_strike(target, _fighter())
	target.advance(1)
	target.set_guard(true)
	assert_false(target.request_attack())
	assert_eq(target.action, &"death")
	assert_near(target.sheet.get_stat(&"hp"), 0)


func test_late_defence_buffer_respects_recovery_and_grounding() -> void:
	var fighter := _fighter()
	fighter.request_attack()
	fighter.advance(0.479)
	assert_false(fighter.request_dodge(Vector3.LEFT))
	fighter.advance(0.001)
	assert_true(fighter.request_dodge(Vector3.LEFT))
	assert_false(fighter.request_attack())
	assert_near(fighter.sheet.get_stat(&"stamina"), 820)
	fighter.advance(0.149)
	assert_eq(fighter.action, &"cut_left")
	fighter.advance(0.001)
	assert_eq(fighter.action, &"dodge")
	assert_eq(fighter.dodge_direction, Vector3.LEFT)
	assert_near(fighter.sheet.get_stat(&"stamina"), 570)
	fighter.advance(0.34)
	assert_true(fighter.request_parry())
	fighter.advance(0.11, false)
	assert_eq(fighter.action, &"ready")
	assert_near(fighter.sheet.get_stat(&"stamina"), 570)


func test_contact_stop_preserves_total_lunge_and_guard_deflects() -> void:
	for rate in [30, 60, 120]:
		var fighter := _fighter()
		var target := _fighter()
		fighter.request_attack()
		var delta := 1.0 / float(rate)
		var distance := 0.0
		for i in rate:
			fighter.advance(delta)
			target.advance(delta)
			distance += fighter.movement_velocity(Vector3.BACK).z * delta
			if i == int(rate * 0.36):
				_strike(target, fighter)
		assert_near(distance, 0.28)
		assert_eq(fighter.action, &"ready")
		fighter.request_attack()
		fighter.advance(0.35)
		target.set_guard(true)
		_strike(target, fighter)
		assert_eq(fighter.action, &"deflected")
		assert_near(target.sheet.get_stat(&"hp"), 750)
		fighter.advance(0.40)
		assert_eq(fighter.action, &"ready")


func test_queue_opens_at_contact_and_does_not_redirect_live_blade() -> void:
	var fighter := _fighter()
	fighter.request_attack()
	fighter.advance(0.299)
	assert_false(fighter.request_attack())
	fighter.advance(0.001)
	assert_true(fighter.request_attack())
	assert_eq(fighter.follow_up(), &"")
	fighter.advance(0.161)
	assert_eq(fighter.follow_up(), &"cut_right")
	fighter.advance(0.169)
	assert_eq(fighter.action, &"cut_right")
	assert_near(fighter.elapsed, 0.08)
	assert_near(fighter.sheet.get_stat(&"stamina"), 640)


func test_idle_restart_only_for_contextual_lights() -> void:
	for variant in [&"light", &""]:
		var fighter := _fighter()
		assert_true(fighter.request_attack(variant))
		fighter.advance(0.63)
		fighter.advance(1.0)
		assert_true(fighter.request_attack(variant))
		assert_eq(fighter.action, &"cut_left" if variant == &"light" else &"cut_right")


func test_spin_requires_a_link_and_spends_only_on_commitment() -> void:
	for opener in [&"light", &"thrust", &"running_cut"]:
		var fighter := _fighter()
		assert_false(fighter.request_attack(&"spin"))
		assert_true(fighter.request_attack(opener))
		var move := fighter.active_move()
		assert_false(fighter.request_attack(&"heavy"))
		fighter.advance(move.wind_up)
		assert_true(fighter.request_attack(&"heavy"))
		assert_false(fighter.request_attack(&"light"))
		assert_eq(fighter.follow_up(), &"")
		fighter.advance(move.active)
		assert_eq(fighter.follow_up(), &"spin")
		assert_near(fighter.sheet.get_stat(&"stamina"), 1000 - move.stamina_cost)
		fighter.advance(move.recovery)
		assert_eq(fighter.action, &"spin")
		assert_near(fighter.elapsed, Combatant.LINK)
		assert_near(fighter.sheet.get_stat(&"stamina"), 730 - move.stamina_cost)
		fighter.advance(1.0)
		assert_true(fighter.request_attack(&"light"))
		assert_eq(fighter.action, &"cut_left")


func test_dodge_exit_commits_captured_move_after_travel() -> void:
	for variant in [&"heavy", &"thrust"]:
		var fighter := _fighter()
		assert_true(fighter.request_dodge(Vector3.LEFT))
		fighter.advance(0.224)
		assert_false(fighter.request_attack(variant))
		fighter.advance(0.001)
		assert_true(fighter.request_attack(variant))
		assert_eq(fighter.follow_up(), &"")
		fighter.advance(0.09)
		var clip := &"spin" if variant == &"heavy" else &"thrust"
		assert_eq(fighter.follow_up(), clip)
		assert_eq(fighter.action, &"dodge")
		assert_near(fighter.sheet.get_stat(&"stamina"), 750)
		fighter.advance(0.135)
		assert_eq(fighter.action, clip)
		assert_near(fighter.elapsed, Combatant.LINK)
		assert_near(fighter.sheet.get_stat(&"stamina"), 480 if variant == &"heavy" else 530)


func test_plunge_pauses_until_landing_and_cannot_repeat_in_air() -> void:
	var fighter := _fighter()
	var swings: Array[StringName] = []
	fighter.swing.connect(func(clip): swings.append(clip))
	assert_true(fighter.request_attack(&"plunge"))
	for i in 12:
		fighter.advance(0.1, false)
		assert_true(fighter.winding_up())
		assert_false(fighter.request_attack(&"plunge"))
		assert_false(fighter.request_attack(&"light"))
	assert_eq(swings.size(), 0)
	assert_near(fighter.elapsed, 0.20)
	assert_near(fighter.sheet.get_stat(&"stamina"), 720)
	fighter.advance(0.1)
	assert_false(fighter.winding_up())
	assert_eq(swings, [&"plunge"])
	assert_false(fighter.request_attack(&"plunge"))
	assert_false(fighter.request_attack(&"running_cut"))
	fighter.advance(0.54)
	assert_eq(fighter.action, &"ready")


func test_spin_interruption_and_stamina_recheck() -> void:
	for interrupted in [true, false]:
		var fighter := _fighter()
		fighter.request_attack(&"light")
		fighter.advance(0.35)
		assert_true(fighter.request_attack(&"heavy"))
		if interrupted:
			_strike(fighter, _fighter())
		else:
			fighter.sheet.stats.set_base_value(&"stamina", 269.9)
		fighter.advance(0.40)
		assert_eq(fighter.action, &"ready")
		assert_near(fighter.sheet.get_stat(&"stamina"), 820 if interrupted else 269.9)
		assert_eq(fighter.follow_up(), &"")


func test_advanced_moves_reject_axe_and_insufficient_stamina() -> void:
	var fighter := _fighter()
	fighter.using_axe = true
	for variant in [&"light", &"heavy", &"thrust", &"running_cut", &"plunge"]:
		assert_false(fighter.request_attack(variant))
	assert_near(fighter.sheet.get_stat(&"stamina"), 1000)
	fighter.using_axe = false
	fighter.sheet.stats.set_base_value(&"stamina", 309.9)
	assert_false(fighter.request_attack(&"heavy"))
	assert_eq(fighter.action, &"ready")
	assert_near(fighter.sheet.get_stat(&"stamina"), 309.9)


func test_heavy_guard_cost_break_and_damage_cue() -> void:
	for stamina: float in [500.0, 499.9]:
		var fighter := _fighter()
		var target := _fighter()
		target.sheet.stats.set_base_value(&"stamina", stamina)
		target.set_guard(true)
		var hits: Array[StringName] = []
		fighter.landed.connect(func(clip): hits.append(clip))
		assert_true(fighter.request_attack(&"heavy"))
		fighter.advance(0.60)
		target.receive_strike(fighter, fighter.active_move(), Vector3.BACK, Vector3.ZERO)
		assert_near(target.sheet.get_stat(&"stamina"), 0)
		if stamina == 500.0:
			assert_eq(target.action, &"block")
			assert_eq(fighter.action, &"deflected")
			assert_true(hits.is_empty())
			assert_near(target.sheet.get_stat(&"hp"), 1000)
		else:
			assert_eq(target.action, &"guard_break")
			assert_near(target.sheet.get_stat(&"hp"), 565)
			assert_eq(hits, [&"heavy"])
			fighter.advance(0.065)
			assert_near(fighter.elapsed, 0.60)


func test_new_lunges_integrate_once_including_hit_stop() -> void:
	for rate in [30, 60, 120]:
		for clip in [&"running_cut", &"heavy", &"spin", &"plunge"]:
			var fighter := _fighter()
			var target := _fighter()
			if clip == &"spin":
				fighter.request_dodge(Vector3.LEFT)
				fighter.advance(0.3)
				fighter.request_attack(&"heavy")
				fighter.advance(0.15)
			else:
				fighter.request_attack(clip)
			var move := fighter.active_move()
			var delta := 1.0 / float(rate)
			var distance := 0.0
			for i in range(2 * rate):
				fighter.advance(delta)
				var speed := fighter.movement_velocity(Vector3.BACK).z
				if clip == &"running_cut" and i == 0:
					assert_true(speed > 6.0 and speed < 6.6)
				distance += speed * delta
				if fighter.elapsed >= move.wind_up and target.action == &"ready":
					target.receive_strike(fighter, move, Vector3.BACK, Vector3.ZERO)
			assert_near(distance, move.lunge, clip)
			assert_eq(fighter.action, &"ready")


func test_heavy_can_buffer_a_dodge_after_contact_but_must_recover() -> void:
	var fighter := _fighter()
	fighter.request_attack(&"heavy")
	fighter.advance(0.69)
	assert_false(fighter.request_dodge(Vector3.LEFT))
	fighter.advance(0.01)
	assert_true(fighter.request_dodge(Vector3.RIGHT))
	assert_false(fighter.request_attack(&"light"))
	fighter.advance(0.37)
	assert_eq(fighter.action, &"heavy")
	assert_near(fighter.sheet.get_stat(&"stamina"), 690)
	fighter.advance(0.01)
	assert_eq(fighter.action, &"dodge")
	assert_eq(fighter.dodge_direction, Vector3.RIGHT)
	assert_near(fighter.sheet.get_stat(&"stamina"), 440)
