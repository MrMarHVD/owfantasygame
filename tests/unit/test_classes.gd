extends TestCase

var database: GameDatabase = FixtureFactory.create_database()


func _sheet(class_id: StringName) -> CharacterSheet:
	return track(FixtureFactory.create_sheet(database, class_id))


func test_warrior_has_more_hp_than_wizard() -> void:
	var warrior := _sheet(&"fixture_warrior")
	var wizard := _sheet(&"fixture_wizard")
	assert_near(warrior.get_stat(&"max_hp"), 1050.0, "warrior max hp")
	assert_near(wizard.get_stat(&"max_hp"), 980.0, "wizard max hp")
	assert_near(warrior.get_stat(&"hp"), 1050.0, "warrior spawns full")
	assert_true(warrior.get_stat(&"max_hp") > wizard.get_stat(&"max_hp"), "warrior > wizard")
	assert_near(wizard.get_stat(&"max_mana"), 150.0, "wizard mana")


func test_rogue_stealth_threshold() -> void:
	var rogue := _sheet(&"fixture_rogue")
	var warrior := _sheet(&"fixture_warrior")
	assert_near(rogue.get_stat(&"stealth_detection_threshold"), 1.5, "rogue stealth")
	assert_near(warrior.get_stat(&"stealth_detection_threshold"), 1.0, "baseline stealth")


func test_class_change_undoes_old_class() -> void:
	var sheet := _sheet(&"fixture_warrior")
	var classes_seen: Array = []
	sheet.class_changed.connect(func(new_class: CharacterClassDef) -> void: classes_seen.append(new_class.id))
	sheet.set_character_class(database.get_character_class(&"fixture_rogue"))
	assert_near(sheet.get_stat(&"max_hp"), 1000.0, "warrior hp bonus removed")
	assert_near(sheet.get_stat(&"solar_spell_power"), 1.0, "warrior favour removed")
	assert_near(sheet.get_stat(&"stealth_detection_threshold"), 1.5, "rogue bonus applied")
	assert_eq(classes_seen, [&"fixture_rogue"], "signal")


func test_class_passive_effect() -> void:
	var passive: EffectDef = database.get_effect(&"fixture_haste").duplicate()
	passive.duration_policy = EffectDef.DurationPolicy.INFINITE
	var class_def: CharacterClassDef = database.get_character_class(&"fixture_rogue").duplicate()
	class_def.passive_effects = [passive]
	var sheet := _sheet(&"")
	sheet.set_character_class(class_def)
	assert_near(sheet.get_stat(&"move_speed"), 1.2, "passive active")
	sheet.set_character_class(null)
	assert_near(sheet.get_stat(&"move_speed"), 1.0, "passive removed with class")


func test_npc_only_flag_and_tier_list() -> void:
	var class_def := CharacterClassDef.new()
	class_def.npc_only = true
	class_def.allowed_tier_indices = [1, 3]
	assert_true(class_def.allows_tier(3), "listed tier")
	assert_false(class_def.allows_tier(2), "unlisted tier")
	assert_eq(class_def.get_max_tier_index(), 3, "max of list")


func test_sheet_in_scene_tree_ticks() -> void:
	var host: Node3D = track(Node3D.new())
	var sheet := CharacterSheet.new()
	sheet.auto_initialize = false
	host.add_child(sheet)
	sheet.initialize(database)
	assert_true(CharacterSheet.find_on(host) == sheet, "find_on")
	sheet.apply_effect(database.get_effect(&"fixture_haste"))
	sheet.tick(10.0)
	assert_near(sheet.get_stat(&"move_speed"), 1.0, "ticked off")
