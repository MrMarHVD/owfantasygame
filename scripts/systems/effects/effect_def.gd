class_name EffectDef
extends GameDefinition
## Data for a buff, debuff, heal, damage-over-time or passive bonus.
##
## - `modifiers` are persistent: applied to the target's stats while the effect
##   is active and removed when it ends (e.g. +20 % move speed for 10 s).
## - `base_changes` change base values directly (e.g. -15 hp, +30 mana). They
##   run once for INSTANT effects, once on application for effects with
##   `period == 0`, or every `period` seconds otherwise.
## - `granted_tags` are held by the target while the effect is active (e.g.
##   `&"state.silenced"`); `blocked_by_tags` prevent application.

enum DurationPolicy {
	INSTANT, ## Applies `base_changes` once; never becomes an active effect.
	HAS_DURATION, ## Active for `duration` seconds.
	INFINITE, ## Active until removed explicitly (class passives, auras, equipment).
}

enum StackingPolicy {
	REFRESH, ## One instance; re-applying resets its duration.
	STACK, ## One instance; re-applying adds a stack (up to `max_stacks`) and resets duration.
	INDEPENDENT, ## Every application is a separate instance with its own timer.
	IGNORE, ## One instance; re-applying while active does nothing.
}

@export var duration_policy: DurationPolicy = DurationPolicy.HAS_DURATION
## Seconds; only used by HAS_DURATION.
@export var duration: float = 0.0
## Seconds between `base_changes` executions; 0 = execute once on application.
@export var period: float = 0.0
## For periodic effects: also execute `base_changes` immediately on application.
@export var execute_period_on_apply: bool = false
@export var modifiers: Array[StatModifier] = []
@export var base_changes: Array[StatModifier] = []
@export var stacking: StackingPolicy = StackingPolicy.REFRESH
@export var max_stacks: int = 1
@export var granted_tags: Array[StringName] = []
@export var blocked_by_tags: Array[StringName] = []
## Whether active instances are written to save games. Effects owned by
## something that reapplies them on load (class passives) are not saved.
@export var save_with_character: bool = true


func get_kind() -> StringName:
	return &"effect"


func is_instant() -> bool:
	return duration_policy == DurationPolicy.INSTANT


func is_periodic() -> bool:
	return period > 0.0 and not is_instant()
