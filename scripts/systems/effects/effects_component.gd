class_name EffectsComponent
extends Node
## Holds a character's active effects and applies them to its `StatsComponent`
## and `TagContainer`.
##
## Effects are advanced by a single `tick(delta)` call per character (no Timer
## node per effect). `CharacterSheet` drives the tick; a global ticker could do
## the same later.

signal effect_applied(effect: ActiveEffect)
signal effect_removed(effect: ActiveEffect)
signal effect_stacks_changed(effect: ActiveEffect)

const _TIME_EPSILON: float = 0.00001

var stats: StatsComponent
var tags: TagContainer

var _active_effects: Array[ActiveEffect] = []
var _next_handle: int = 1


func setup(target_stats: StatsComponent, target_tags: TagContainer) -> void:
	stats = target_stats
	tags = target_tags


# --- Application ----------------------------------------------------------------

## Applies an effect. Returns the active instance (new or existing), or null if
## the effect was instant, blocked or ignored.
func apply_effect(definition: EffectDef, instigator: Variant = null, magnitude: float = 1.0,
		persistent: bool = true) -> ActiveEffect:
	if definition == null:
		return null
	if tags.has_any(definition.blocked_by_tags):
		return null
	if definition.is_instant():
		_execute_base_changes(definition, magnitude)
		return null

	if definition.stacking != EffectDef.StackingPolicy.INDEPENDENT:
		var existing: ActiveEffect = find_effect(definition)
		if existing != null:
			_reapply(existing, magnitude)
			return existing

	var effect := ActiveEffect.new()
	effect.definition = definition
	effect.handle = _next_handle
	_next_handle += 1
	effect.instigator = instigator
	effect.magnitude = magnitude
	effect.remaining_time = definition.duration
	effect.persistent = persistent and definition.save_with_character
	_activate(effect)
	if not definition.is_periodic() or definition.execute_period_on_apply:
		_execute_base_changes(definition, effect.get_strength())
	return effect


func _reapply(existing: ActiveEffect, magnitude: float) -> void:
	var definition: EffectDef = existing.definition
	match definition.stacking:
		EffectDef.StackingPolicy.IGNORE:
			return
		EffectDef.StackingPolicy.REFRESH:
			existing.remaining_time = definition.duration
			existing.magnitude = maxf(existing.magnitude, magnitude)
			_reapply_modifiers(existing)
		EffectDef.StackingPolicy.STACK:
			existing.remaining_time = definition.duration
			if existing.stacks < definition.max_stacks:
				existing.stacks += 1
				_reapply_modifiers(existing)
				effect_stacks_changed.emit(existing)


func _activate(effect: ActiveEffect) -> void:
	_active_effects.append(effect)
	_apply_modifiers(effect)
	for tag in effect.definition.granted_tags:
		tags.add_tag(tag)
	effect_applied.emit(effect)


func _apply_modifiers(effect: ActiveEffect) -> void:
	var strength: float = effect.get_strength()
	var scaled_modifiers: Array[StatModifier] = []
	for modifier in effect.definition.modifiers:
		scaled_modifiers.append(modifier.scaled(strength))
	stats.add_modifiers(scaled_modifiers, effect)


func _reapply_modifiers(effect: ActiveEffect) -> void:
	stats.remove_modifiers_from_source(effect)
	_apply_modifiers(effect)


func _execute_base_changes(definition: EffectDef, strength: float) -> void:
	for change in definition.base_changes:
		stats.apply_base_change(change.scaled(strength))


# --- Removal --------------------------------------------------------------------

func remove_effect(effect: ActiveEffect) -> void:
	if not _active_effects.has(effect):
		return
	_active_effects.erase(effect)
	stats.remove_modifiers_from_source(effect)
	for tag in effect.definition.granted_tags:
		tags.remove_tag(tag)
	effect_removed.emit(effect)


func remove_effect_by_handle(handle: int) -> void:
	for effect in _active_effects.duplicate():
		if effect.handle == handle:
			remove_effect(effect)


## Removes all instances applied by `instigator` (e.g. everything the class granted).
func remove_effects_from_instigator(instigator: Variant) -> void:
	for effect in _active_effects.duplicate():
		if StatsComponent._is_same_source(effect.instigator, instigator):
			remove_effect(effect)


func remove_effects_with_definition(definition: EffectDef) -> void:
	for effect in _active_effects.duplicate():
		if effect.definition == definition:
			remove_effect(effect)


func clear() -> void:
	for effect in _active_effects.duplicate():
		remove_effect(effect)


# --- Queries --------------------------------------------------------------------

func find_effect(definition: EffectDef) -> ActiveEffect:
	for effect in _active_effects:
		if effect.definition == definition:
			return effect
	return null


func get_active_effects() -> Array[ActiveEffect]:
	return _active_effects.duplicate()


func has_effect(definition: EffectDef) -> bool:
	return find_effect(definition) != null


# --- Ticking --------------------------------------------------------------------

## Advances durations and periodic executions; removes expired effects.
func tick(delta: float) -> void:
	for effect in _active_effects.duplicate():
		if not _active_effects.has(effect):
			continue # removed by an earlier effect this tick
		_tick_effect(effect, delta)


func _tick_effect(effect: ActiveEffect, delta: float) -> void:
	var definition: EffectDef = effect.definition
	var has_duration: bool = definition.duration_policy == EffectDef.DurationPolicy.HAS_DURATION
	# Periodic executions only count time while the effect is still running,
	# so a 5 s effect with a 1 s period executes exactly 5 times.
	var active_time: float = delta
	if has_duration:
		active_time = minf(delta, effect.remaining_time)
	if definition.is_periodic():
		effect.period_elapsed += active_time
		while effect.period_elapsed + _TIME_EPSILON >= definition.period:
			effect.period_elapsed -= definition.period
			_execute_base_changes(definition, effect.get_strength())
	if has_duration:
		effect.remaining_time -= delta
		if effect.remaining_time <= _TIME_EPSILON:
			remove_effect(effect)


# --- Persistence ----------------------------------------------------------------

## Saves persistent effects that have a definition id. Instigators are not saved.
func to_dict() -> Dictionary:
	var saved: Array[Dictionary] = []
	for effect in _active_effects:
		if not effect.persistent or effect.definition.id == &"":
			continue
		saved.append({
			"id": String(effect.definition.id),
			"magnitude": effect.magnitude,
			"stacks": effect.stacks,
			"remaining_time": effect.remaining_time,
			"period_elapsed": effect.period_elapsed,
		})
	return {"effects": saved}


## Restores saved effects without re-running their on-apply base changes.
## `resolve_effect` maps an effect id to its `EffectDef` (e.g. GameDatabase.get_effect).
func from_dict(data: Dictionary, resolve_effect: Callable) -> void:
	for saved in data.get("effects", []):
		var definition: EffectDef = resolve_effect.call(StringName(saved["id"]))
		if definition == null:
			push_warning("EffectsComponent: saved effect '%s' no longer exists" % saved["id"])
			continue
		var effect := ActiveEffect.new()
		effect.definition = definition
		effect.handle = _next_handle
		_next_handle += 1
		effect.magnitude = float(saved.get("magnitude", 1.0))
		effect.stacks = int(saved.get("stacks", 1))
		effect.remaining_time = float(saved.get("remaining_time", definition.duration))
		effect.period_elapsed = float(saved.get("period_elapsed", 0.0))
		_activate(effect)
