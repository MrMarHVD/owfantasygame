class_name SpellCaster
extends RefCounted
## Minimal spell execution: check, pay costs, apply effects scaled by power.
## Cast times, cooldowns, projectiles and animation are future work; this is
## the rules core they will call.

## Global spell power stat (multiplier, default 1). Missing stats count as 1.
const GLOBAL_SPELL_POWER_STAT: StringName = &"spell_power"


## Placeholder formula: global spell power × the spell's chakra spell power.
## Chakra stats, element affinities and tier scaling are deliberately not part
## of it yet (undecided); extend here.
static func get_spell_magnitude(caster: CharacterSheet, spell: SpellDef) -> float:
	var magnitude: float = _multiplier_stat(caster, GLOBAL_SPELL_POWER_STAT)
	var chakra: ChakraDef = caster.database.get_chakra(spell.chakra_id)
	if chakra != null:
		magnitude *= _multiplier_stat(caster, chakra.spell_power_stat_id)
	return magnitude


## Casts `spell` from `caster` at `target` (caster itself when null or SELF).
## Returns the check result; nothing happens unless it is allowed.
static func cast(caster: CharacterSheet, spell: SpellDef,
		target: CharacterSheet = null) -> CheckResult:
	var result: CheckResult = SpellAccess.check_spell(caster, spell, true)
	if not result.is_allowed():
		return result
	for stat_id in spell.costs:
		caster.stats.add_to_base_value(stat_id, -spell.costs[stat_id])
	var effect_target: CharacterSheet = target
	if effect_target == null or spell.targeting == SpellDef.Targeting.SELF:
		effect_target = caster
	var magnitude: float = get_spell_magnitude(caster, spell)
	for effect in spell.target_effects:
		effect_target.effects.apply_effect(effect, caster, magnitude)
	for effect in spell.caster_effects:
		caster.effects.apply_effect(effect, caster, magnitude)
	return result


static func _multiplier_stat(sheet: CharacterSheet, stat_id: StringName) -> float:
	if stat_id == &"" or not sheet.stats.has_stat(stat_id):
		return 1.0
	return sheet.stats.get_value(stat_id)
