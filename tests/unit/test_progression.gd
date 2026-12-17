extends TestCase


func _progression() -> LevelProgression:
	var progression: LevelProgression = track(LevelProgression.new())
	progression.setup(FixtureFactory.create_level_curve(), 10)
	return progression


func test_level_from_thresholds() -> void:
	var progression := _progression()
	assert_eq(progression.level, 1, "start")
	progression.add_experience(99)
	assert_eq(progression.level, 1, "just below level 2")
	progression.add_experience(1)
	assert_eq(progression.level, 2, "level 2 at 100")
	progression.add_experience(250)
	assert_eq(progression.level, 4, "350 xp -> level 4")
	assert_eq(progression.get_experience_into_level(), 50, "into level")
	assert_eq(progression.get_experience_to_next_level(), 50, "to next")


func test_level_up_signal_per_level() -> void:
	var progression := _progression()
	var levels: Array[int] = []
	progression.leveled_up.connect(func(new_level: int, _old: int) -> void: levels.append(new_level))
	progression.add_experience(400)
	assert_eq(levels, [2, 3, 4, 5] as Array[int], "every level reported")


func test_chakra_slot_every_tenth_level() -> void:
	var progression := _progression()
	var slot_events: Array[int] = []
	progression.chakra_slot_earned.connect(func(total: int) -> void: slot_events.append(total))
	progression.add_experience(800) # level 9
	assert_eq(progression.get_chakra_slots_earned(), 0, "level 9: no slot")
	progression.add_experience(100) # level 10
	assert_eq(progression.get_chakra_slots_earned(), 1, "level 10: one slot")
	progression.add_experience(1000) # level 20
	assert_eq(progression.level, 20, "level 20")
	assert_eq(progression.get_chakra_slots_earned(), 2, "level 20: two slots")
	assert_eq(slot_events, [1, 2] as Array[int], "slot signals")


func test_slot_interval_is_configurable() -> void:
	var progression := _progression()
	progression.levels_per_chakra_slot = 5
	progression.set_level(10)
	assert_eq(progression.get_chakra_slots_earned(), 2, "every 5 levels")


func test_formula_curve() -> void:
	var curve := LevelCurveDef.new()
	curve.formula_base = 100.0
	curve.formula_exponent = 1.0
	curve.formula_max_level = 5
	assert_eq(curve.get_xp_for_level(3), 200, "formula")
	assert_eq(curve.get_level_for_xp(100000), 5, "max level cap")


func test_spending_never_lowers_level() -> void:
	var progression := _progression()
	progression.add_experience(950)
	progression.spend_experience(500)
	assert_eq(progression.level, 10, "level kept")
	assert_eq(progression.spendable_experience, 950, "pool untouched")
