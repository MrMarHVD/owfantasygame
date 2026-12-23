class_name TiamatGuard
extends Combatant
## Scales turn mundane weapons and low-tier magic. A physical hit is
## already resolved by the game's weapon sweep, so there is no second AC roll.

signal repelled(point: Vector3, source: CharacterSheet)
signal lost_action

const ELEMENTS := [&"acid", &"cold", &"ice", &"fire", &"shock", &"lightning", &"poison"]
const CONDITIONS := [&"state.blinded", &"state.charmed", &"state.deafened",
	&"state.frightened", &"state.poisoned", &"state.stunned"]
var resistances := 5
var _rng := RandomNumberGenerator.new()


func can_harm(other: Combatant) -> bool:
	return other != self and RedDragon.can_attack(other.get_parent() as CharacterBody3D)


func receive_arrow(attacker: Combatant, point: Vector3, direction: Vector3, damage: float) -> bool:
	if not is_instance_valid(attacker) or not attacker.sheet or action == &"death":
		return false
	if not attacker.sheet.tags.has_tag(&"weapon.magical"):
		repelled.emit(point, attacker.sheet)
		return true
	return super.receive_arrow(attacker, point, direction, damage)


func receive_strike(attacker: Combatant, move: MoveDef, offset: Vector3,
		point: Vector3, sweep := Vector3.ZERO) -> void:
	if action == &"death":
		return
	if move.damage_type in ELEMENTS or not attacker.sheet.tags.has_tag(&"weapon.magical"):
		repelled.emit(point, attacker.sheet)
		return
	super.receive_strike(attacker, move, offset, point, sweep)


func resists_spell(caster: CharacterSheet, spell: SpellDef) -> bool:
	if caster == sheet:
		return false
	if spell and spell.tier_index > 6 and not _immune(spell):
		# Two wisdom rolls against a tier-scaled DC. Spend a resistance
		# only on an actual failure, never on an immune element.
		var roll := maxi(_rng.randi_range(1, 20), _rng.randi_range(1, 20))
		if roll + 17 < 16 + spell.tier_index:
			if resistances <= 0:
				return false
			resistances -= 1
	var body := get_parent() as Node3D
	repelled.emit(body.to_global(RedDragon.CHEST), caster)
	return true


func _immune(spell: SpellDef) -> bool:
	for element in spell.element_ids:
		if element in ELEMENTS:
			return true
	for effect in spell.target_effects:
		for tag in effect.granted_tags:
			if tag in CONDITIONS:
				if tag == &"state.stunned" and maxi(_rng.randi_range(1, 20), _rng.randi_range(1, 20)) + 10 < 16 + spell.tier_index:
					lost_action.emit()
				return true
	return false
