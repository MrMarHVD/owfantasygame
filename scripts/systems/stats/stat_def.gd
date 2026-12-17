class_name StatDef
extends GameDefinition
## Definition of one numeric stat (max HP, move speed, a chakra stat, ...).
##
## A stat whose `max_stat_id` is set is a *resource pool* (e.g. `hp` capped by
## `max_hp`): its base value is the current amount, it is clamped to the other
## stat's final value, and it is changed by instant/periodic effects rather
## than by persistent modifiers.

## Value a character starts with before any modifiers.
@export var default_value: float = 0.0
## Lower bound applied to the final value.
@export var min_value: float = 0.0
## Upper bound applied to the final value.
@export var max_value: float = INF
## If set, the final value (and base value) never exceeds this stat's final value.
@export var max_stat_id: StringName = &""
## For resource pools: start at the maximum instead of `default_value`.
@export var starts_full: bool = false
## For resource pools: stat giving the amount regenerated per second.
@export var regen_stat_id: StringName = &""
## Free-form grouping for UI (e.g. `&"resource"`, `&"chakra"`, `&"magic"`).
@export var category: StringName = &""


func get_kind() -> StringName:
	return &"stat"


func is_resource_pool() -> bool:
	return max_stat_id != &""
