class_name SpellRules
extends RefCounted
## Inventory spells pay once at release. Delivery calls hit for each affected
## body, or once per body per storm pulse, without charging the caster again.

const STARTERS := [&"fireball", &"ice_storm"]


static func pay(caster: CharacterSheet, spell: SpellDef) -> bool:
	if not caster or caster.get_stat(&"hp") <= 0.0 or not spell:
		return false
	# These two starter items grant temporary access while equipped.
	# Keep resource, silence and level checks without changing progression.
	if spell.id not in STARTERS:
		return false
	for reason in caster.check_spell(spell).get_reason_codes():
		if reason not in [SpellAccess.REASON_NO_CLASS, SpellAccess.REASON_TIER_NOT_ALLOWED_BY_CLASS,
				SpellAccess.REASON_CHAKRA_NOT_OPEN]:
			return false
	for stat_id in spell.costs:
		caster.stats.add_to_base_value(stat_id, -spell.costs[stat_id])
	return true


static func hit(caster: CharacterSheet, target: Combatant, spell: SpellDef) -> bool:
	if not caster or not spell or not target or not target.sheet:
		return false
	if target.sheet == caster or target.action == &"death":
		return false
	var magnitude := SpellCaster.get_spell_magnitude(caster, spell)
	if magnitude <= 0.0:
		return false
	for effect in spell.target_effects:
		target.sheet.effects.apply_effect(effect, caster, magnitude)
		if target.action == &"death":
			return true
	# The initial blast interrupts. Periodic damage and repeated area
	# pulses leave the target free to retaliate or escape.
	if spell.targeting == SpellDef.Targeting.PROJECTILE:
		target.react_to_blast()
	return true
