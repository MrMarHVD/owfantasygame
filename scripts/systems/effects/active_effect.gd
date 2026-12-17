class_name ActiveEffect
extends RefCounted
## Runtime instance of an `EffectDef` on one character. The instance itself is
## the modifier source in `StatsComponent`, so ending it removes exactly its
## modifiers.

var definition: EffectDef
## Unique per `EffectsComponent`; use it to remove this instance.
var handle: int = 0
## Who applied the effect (a CharacterSheet, `&"class"`, an item, ...).
var instigator: Variant = null
## Strength multiplier (e.g. spell power); scales modifiers and base changes.
var magnitude: float = 1.0
var stacks: int = 1
var remaining_time: float = 0.0
var period_elapsed: float = 0.0
## False for effects whose owner reapplies them on load (see EffectDef).
var persistent: bool = true


func is_expired() -> bool:
	if definition.duration_policy != EffectDef.DurationPolicy.HAS_DURATION:
		return false
	return remaining_time <= 0.0


## Strength used for modifiers and base changes: magnitude × stacks.
func get_strength() -> float:
	return magnitude * stacks
