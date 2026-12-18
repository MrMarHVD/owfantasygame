extends TestCase

var database: GameDatabase = FixtureFactory.create_database()


func test_save_load_round_trip() -> void:
	var original: CharacterSheet = track(FixtureFactory.create_sheet(database, &"fixture_warrior"))
	original.add_experience(1234) # level 13
	assert_true(original.open_chakra(&"root").is_allowed(), "open root")
	original.apply_effect(database.get_effect(&"fixture_haste"))
	original.apply_effect(database.get_effect(&"fixture_poison"))
	original.apply_effect(database.get_effect(&"fixture_poison"))
	original.effects.tick(2.5)
	original.stats.add_to_base_value(&"mana", -33.0)

	# Through JSON to prove the format is plain data.
	var json: String = JSON.stringify(original.to_dict())
	var data: Dictionary = JSON.parse_string(json)

	var restored: CharacterSheet = track(FixtureFactory.create_sheet(database, &"fixture_wizard"))
	restored.from_dict(data)

	assert_eq(restored.character_class.id, &"fixture_warrior", "class")
	assert_eq(restored.get_level(), original.get_level(), "level")
	assert_eq(restored.progression.experience, original.progression.experience, "experience")
	assert_eq(restored.progression.spendable_experience, original.progression.spendable_experience, "spendable")
	assert_eq(restored.chakras.get_chosen_chakras(), [&"root"] as Array[StringName], "chosen chakras")
	assert_true(restored.is_chakra_open(&"solar"), "class chakra regranted")
	assert_eq(restored.chakras.opening_history.size(), 1, "history")
	assert_near(restored.get_stat(&"max_hp"), 1050.0, "class modifiers")
	assert_near(restored.get_stat(&"hp"), original.get_stat(&"hp"), "hp")
	assert_near(restored.get_stat(&"mana"), original.get_stat(&"mana"), "mana")
	assert_near(restored.get_stat(&"move_speed"), 1.2, "haste restored")
	var poison: ActiveEffect = restored.effects.find_effect(database.get_effect(&"fixture_poison"))
	assert_true(poison != null, "poison restored")
	if poison != null:
		assert_eq(poison.stacks, 2, "stacks")
		assert_near(poison.remaining_time, 2.5, "remaining time")
		assert_near(poison.period_elapsed, 0.5, "period progress")
	assert_eq(restored.effects.get_active_effects().size(), 2, "no duplicated class effects")
