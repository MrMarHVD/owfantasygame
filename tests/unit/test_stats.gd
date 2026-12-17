extends TestCase


func _make_stats() -> StatsComponent:
	var stats: StatsComponent = track(StatsComponent.new())
	var max_hp := StatDef.new()
	max_hp.id = &"max_hp"
	max_hp.default_value = 100.0
	var hp := StatDef.new()
	hp.id = &"hp"
	hp.max_stat_id = &"max_hp"
	hp.starts_full = true
	var speed := StatDef.new()
	speed.id = &"move_speed"
	speed.default_value = 1.0
	stats.register_stats([max_hp, hp, speed])
	return stats


func test_resource_pool_starts_full() -> void:
	var stats := _make_stats()
	assert_near(stats.get_value(&"hp"), 100.0, "hp")


func test_modifier_aggregation_order() -> void:
	var stats := _make_stats()
	# (100 + 20) × (1 + 0.1 + 0.4) × 2 = 360
	stats.add_modifier(StatModifier.create(&"max_hp", StatModifier.Op.ADD_FLAT, 20.0), &"a")
	stats.add_modifier(StatModifier.create(&"max_hp", StatModifier.Op.ADD_PCT, 0.1), &"a")
	stats.add_modifier(StatModifier.create(&"max_hp", StatModifier.Op.ADD_PCT, 0.4), &"b")
	stats.add_modifier(StatModifier.create(&"max_hp", StatModifier.Op.MUL, 2.0), &"b")
	assert_near(stats.get_value(&"max_hp"), 360.0, "aggregated max_hp")


func test_override_wins() -> void:
	var stats := _make_stats()
	stats.add_modifier(StatModifier.create(&"move_speed", StatModifier.Op.ADD_PCT, 0.5), &"buff")
	stats.add_modifier(StatModifier.create(&"move_speed", StatModifier.Op.OVERRIDE, 0.0), &"root_spell")
	assert_near(stats.get_value(&"move_speed"), 0.0, "overridden")
	stats.remove_modifiers_from_source(&"root_spell")
	assert_near(stats.get_value(&"move_speed"), 1.5, "after override removed")


func test_remove_by_source_only_removes_that_source() -> void:
	var stats := _make_stats()
	var item := RefCounted.new()
	stats.add_modifier(StatModifier.create(&"max_hp", StatModifier.Op.ADD_FLAT, 50.0), &"class")
	stats.add_modifier(StatModifier.create(&"max_hp", StatModifier.Op.ADD_FLAT, 25.0), item)
	assert_near(stats.get_value(&"max_hp"), 175.0, "both")
	stats.remove_modifiers_from_source(item)
	assert_near(stats.get_value(&"max_hp"), 150.0, "item removed")
	assert_false(stats.has_modifiers_from_source(item), "item source gone")
	stats.remove_modifiers_from_source(&"class")
	assert_near(stats.get_value(&"max_hp"), 100.0, "class removed")


func test_hp_clamped_to_max_hp() -> void:
	var stats := _make_stats()
	stats.add_to_base_value(&"hp", 500.0)
	assert_near(stats.get_value(&"hp"), 100.0, "cannot overheal")
	stats.add_modifier(StatModifier.create(&"max_hp", StatModifier.Op.ADD_FLAT, -40.0), &"curse")
	assert_near(stats.get_value(&"hp"), 60.0, "clamped when max drops")
	stats.remove_modifiers_from_source(&"curse")
	assert_near(stats.get_value(&"hp"), 60.0, "does not refill when max rises")
	stats.add_to_base_value(&"hp", -1000.0)
	assert_near(stats.get_value(&"hp"), 0.0, "not below min")


func test_stat_changed_signal() -> void:
	var stats := _make_stats()
	var changes: Array = []
	stats.stat_changed.connect(func(stat_id: StringName, old_value: float, new_value: float) -> void:
		changes.append([stat_id, old_value, new_value]))
	stats.add_modifier(StatModifier.create(&"move_speed", StatModifier.Op.ADD_FLAT, 0.5), &"x")
	assert_eq(changes.size(), 1, "one change")
	assert_eq(changes[0][0], &"move_speed", "stat id")
	assert_near(changes[0][2], 1.5, "new value")


func test_base_change_percent_of_pool_max() -> void:
	var stats := _make_stats()
	stats.set_base_value(&"hp", 10.0)
	stats.apply_base_change(StatModifier.create(&"hp", StatModifier.Op.ADD_PCT, 0.25))
	assert_near(stats.get_value(&"hp"), 35.0, "heal 25 % of max")
