extends TestCase

var database := GameDatabase.get_default()
var fireball := database.get_spell(&"fireball")
var ice_storm := database.get_spell(&"ice_storm")


func _fighter() -> Combatant:
	var sheet := track(CharacterSheet.new()) as CharacterSheet
	sheet.initialize()
	var fighter := track(Combatant.new()) as Combatant
	fighter.setup(sheet)
	return fighter


func test_item_access_preserves_progression_and_checks_costs() -> void:
	var caster := _fighter().sheet
	assert_true(caster.check_spell(fireball).has_reason(SpellAccess.REASON_NO_CLASS))
	assert_true(SpellRules.pay(caster, fireball))
	assert_true(SpellRules.pay(caster, ice_storm))
	assert_near(caster.get_stat(&"mana"), 45)
	assert_false(caster.chakras.is_open(&"solar"))
	assert_true(caster.character_class == null)
	caster.tags.add_tag(&"state.silenced")
	assert_false(SpellRules.pay(caster, fireball))
	assert_near(caster.get_stat(&"mana"), 45)
	caster.tags.remove_tag(&"state.silenced")
	caster.stats.set_base_value(&"mana", 19.99)
	assert_false(SpellRules.pay(caster, fireball))
	assert_near(caster.get_stat(&"mana"), 19.99)
	caster.stats.set_base_value(&"mana", 35)
	assert_true(SpellRules.pay(caster, ice_storm))
	assert_near(caster.get_stat(&"mana"), 0)


func test_fireball_burns_eight_times_without_stun_or_extra_mana() -> void:
	var caster := _fighter()
	var target := _fighter()
	assert_true(SpellRules.pay(caster.sheet, fireball))
	assert_false(SpellRules.hit(caster.sheet, caster, fireball))
	assert_true(SpellRules.hit(caster.sheet, target, fireball))
	assert_true(target.sheet.tags.has_tag(&"burning"))
	assert_near(target.sheet.get_stat(&"hp"), 800)
	assert_eq(target.action, &"hit")
	target.advance(0.5)
	for i in 8:
		target.sheet.tick(0.499)
		assert_near(target.sheet.get_stat(&"hp"), 800 - 35 * i)
		target.sheet.tick(0.001)
		assert_near(target.sheet.get_stat(&"hp"), 800 - 35 * (i + 1))
		assert_eq(target.action, &"ready")
	assert_false(target.sheet.tags.has_tag(&"burning"))
	target.sheet.tick(5)
	assert_near(target.sheet.get_stat(&"hp"), 520)
	assert_near(caster.sheet.get_stat(&"hp"), 1000)
	assert_near(caster.sheet.get_stat(&"mana"), 80)


func test_burn_refresh_keeps_tick_phase_and_cast_power() -> void:
	var caster := _fighter().sheet
	var target := _fighter()
	caster.stats.set_base_value(&"solar_spell_power", 1.25)
	SpellRules.hit(caster, target, fireball)
	target.sheet.tick(0.75)
	caster.stats.set_base_value(&"solar_spell_power", 1.0)
	SpellRules.hit(caster, target, fireball)
	target.sheet.tick(0.25)
	assert_near(target.sheet.get_stat(&"hp"), 1000 - 250 - 200 - 2 * 35 * 1.25)
	assert_eq(target.sheet.effects.get_active_effects().size(), 1)
	target.sheet.tick(3.75)
	assert_near(target.sheet.get_stat(&"hp"), 1000 - 250 - 200 - 9 * 35 * 1.25)
	assert_false(target.sheet.tags.has_tag(&"burning"))


func test_ice_storm_refreshes_slow_without_stacking_or_interrupting() -> void:
	var caster := _fighter().sheet
	var target := _fighter()
	target.sheet.stats.set_base_value(&"stamina", 0)
	for i in 5:
		if i > 0:
			target.sheet.tick(0.6)
		assert_true(SpellRules.hit(caster, target, ice_storm))
		assert_true(target.sheet.tags.has_tag(&"chilled"))
		assert_near(target.sheet.get_stat(&"move_speed"), 0.5)
		assert_near(target.sheet.get_stat(&"stamina_regen"), 70)
		assert_eq(target.action, &"ready")
	assert_near(target.sheet.get_stat(&"stamina"), 2.4 * 70)
	assert_near(target.sheet.get_stat(&"hp"), 675)
	target.set_guard(true)
	assert_near(target.sheet.get_stat(&"stamina_regen"), 0)
	target.set_guard(false)
	assert_near(target.sheet.get_stat(&"stamina_regen"), 70)
	target.sheet.tick(2.49)
	assert_true(target.sheet.tags.has_tag(&"chilled"))
	target.sheet.tick(0.01)
	assert_false(target.sheet.tags.has_tag(&"chilled"))
	assert_near(target.sheet.get_stat(&"move_speed"), 1.0)
	assert_near(target.sheet.get_stat(&"stamina_regen"), 200)


func test_one_death_impact_for_direct_or_periodic_damage() -> void:
	var caster := _fighter().sheet
	for hp in [200, 235]:
		var target := _fighter()
		var impacts: Array[StringName] = []
		target.impact.connect(func(kind): impacts.append(kind))
		target.sheet.stats.set_base_value(&"hp", hp)
		assert_true(SpellRules.hit(caster, target, fireball))
		target.sheet.tick(4)
		assert_eq(target.action, &"death")
		assert_eq(impacts.count(&"death"), 1)
		assert_eq(impacts.count(&"hit"), 0 if hp == 200 else 1)
		assert_false(SpellRules.hit(caster, target, ice_storm))
		assert_false(target.sheet.tags.has_tag(&"chilled"))
