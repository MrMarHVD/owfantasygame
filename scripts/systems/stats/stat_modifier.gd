class_name StatModifier
extends Resource
## One change to one stat. Used in two ways:
##
## - As a *persistent modifier* (class bonuses, equipment, buffs): added to a
##   `StatsComponent` under a source and aggregated into the final value until
##   that source is removed.
## - As a *base change* (instant/periodic effects, spell costs): applied once to
##   the stat's base value via `StatsComponent.apply_base_change()`.
##
## Aggregation of persistent modifiers:
##   final = (base + Σ ADD_FLAT) × (1 + Σ ADD_PCT) × Π MUL, or the latest OVERRIDE.

enum Op {
	ADD_FLAT, ## Adds `value`.
	ADD_PCT, ## Adds `value` as a fraction (0.25 = +25 %); percentages sum.
	MUL, ## Multiplies by `value`; multipliers compound.
	OVERRIDE, ## Replaces the value entirely (latest override wins).
}

@export var stat_id: StringName
@export var op: Op = Op.ADD_FLAT
@export var value: float = 0.0


static func create(target_stat: StringName, operation: Op, amount: float) -> StatModifier:
	var modifier := StatModifier.new()
	modifier.stat_id = target_stat
	modifier.op = operation
	modifier.value = amount
	return modifier


## Copy with its strength scaled by `factor` (effect magnitude, stack count).
## Additive ops scale linearly, MUL scales its distance from 1, OVERRIDE is unscaled.
func scaled(factor: float) -> StatModifier:
	var scaled_value: float = value
	match op:
		Op.ADD_FLAT, Op.ADD_PCT:
			scaled_value = value * factor
		Op.MUL:
			scaled_value = 1.0 + (value - 1.0) * factor
		Op.OVERRIDE:
			scaled_value = value
	return StatModifier.create(stat_id, op, scaled_value)


func _to_string() -> String:
	return "StatModifier(%s %s %s)" % [stat_id, Op.keys()[op], value]
