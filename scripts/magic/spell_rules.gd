class_name SpellRules
extends RefCounted
## Pay on release and on each sustained Lightning Bolt pulse. Damage to
## multiple bodies from one cast or storm never multiplies the cost.

const STARTERS := [&"fireball", &"ice_storm"]


## Demo characters begin with the learned spells. A class, when present,
## still imposes tier limits. Neither kind of grant opens a chakra.
static func granted(id: StringName) -> bool:
	return id in STARTERS or String(id) in ItemCatalog.LEARNED


static func pay(caster: CharacterSheet, spell: SpellDef) -> bool:
	if not caster or caster.get_stat(&"hp") <= 0.0 or not spell:
		return false
	if not granted(spell.id):
		return false
	for reason in caster.check_spell(spell).get_reason_codes():
		if reason not in [SpellAccess.REASON_NO_CLASS, SpellAccess.REASON_CHAKRA_NOT_OPEN]:
			return false
	for stat_id in spell.costs:
		caster.stats.add_to_base_value(stat_id, -spell.costs[stat_id])
	return true


## Check once before applying a spell's payload, including secondary effects.
## Tethers that apply custom damage can use the same interception rule.
static func warded(caster: CharacterSheet, target: Combatant, spell: SpellDef = null) -> bool:
	if target.has_method("resists_spell") and target.resists_spell(caster, spell):
		return true
	var body := target.get_parent()
	var ward := body.get_node_or_null("OcoptonWard") if body else null
	return ward != null and ward.intercept(caster)


static func hit(caster: CharacterSheet, target: Combatant, spell: SpellDef, strength := 1.0) -> bool:
	if not caster or not spell or not target or not target.sheet:
		return false
	if target.sheet == caster or target.action == &"death":
		return false
	var magnitude := SpellCaster.get_spell_magnitude(caster, spell) * strength
	if magnitude <= 0.0 or warded(caster, target, spell):
		return false
	var hp_before := target.sheet.get_stat(&"hp")
	for effect in spell.target_effects:
		target.sheet.effects.apply_effect(effect, caster, magnitude)
		if target.action == &"death":
			break
	if target.sheet.get_stat(&"hp") < hp_before and caster.get_parent():
		target.spell_damaged.emit(caster.get_parent().get_node_or_null("Combatant") as Combatant)
	# The initial blast interrupts. Periodic damage and repeated area
	# pulses leave the target free to retaliate or escape.
	if spell.targeting == SpellDef.Targeting.PROJECTILE:
		target.react_to_blast()
	return true
