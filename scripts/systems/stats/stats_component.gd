class_name StatsComponent
extends Node
## Per-character stat container: base values, persistent modifiers grouped by
## source, cached final values and resource pools (HP, mana).
##
## Every system that changes stats (class, equipment, effects, chakras) adds
## modifiers under its own *source* key (any Variant: a StringName like
## `&"class"`, or an object such as an active effect) and later removes them
## with `remove_modifiers_from_source()`, so changes are always cleanly undone.
##
## Final values are cached and only recomputed for stats whose inputs changed.

signal stat_changed(stat_id: StringName, old_value: float, new_value: float)

var _definitions: Dictionary[StringName, StatDef] = {}
var _base_values: Dictionary[StringName, float] = {}
var _final_values: Dictionary[StringName, float] = {}
## stat id -> Array of { "modifier": StatModifier, "source": Variant }, in insertion order.
var _modifiers_by_stat: Dictionary[StringName, Array] = {}
## source -> Array[StatModifier] added under that source.
var _modifiers_by_source: Dictionary = {}
## stat id -> Array[StringName] of resource stats clamped by it (max_hp -> [hp]).
var _clamped_dependents: Dictionary[StringName, Array] = {}


# --- Registration -----------------------------------------------------------

## Registers stat definitions. Resource pools flagged `starts_full` begin at max.
func register_stats(definitions: Array) -> void:
	for definition in definitions:
		_register_one(definition)
	for definition in definitions:
		_rebuild_dependents_for(definition)
	for definition in definitions:
		var stat_def: StatDef = definition
		if stat_def.starts_full and stat_def.is_resource_pool():
			_base_values[stat_def.id] = get_value(stat_def.max_stat_id)
		_refresh(stat_def.id)


func has_stat(stat_id: StringName) -> bool:
	return _definitions.has(stat_id)


func get_definition(stat_id: StringName) -> StatDef:
	return _definitions.get(stat_id)


func get_stat_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	ids.assign(_definitions.keys())
	return ids


func _register_one(stat_def: StatDef) -> void:
	if stat_def.id == &"":
		push_error("StatsComponent: stat definition without id")
		return
	_definitions[stat_def.id] = stat_def
	if not _base_values.has(stat_def.id):
		_base_values[stat_def.id] = stat_def.default_value


func _rebuild_dependents_for(stat_def: StatDef) -> void:
	if not stat_def.is_resource_pool():
		return
	var dependents: Array = _clamped_dependents.get(stat_def.max_stat_id, [])
	if not dependents.has(stat_def.id):
		dependents.append(stat_def.id)
	_clamped_dependents[stat_def.max_stat_id] = dependents


# --- Queries ----------------------------------------------------------------

## Final value after modifiers and clamping. Unknown stats return 0.
func get_value(stat_id: StringName) -> float:
	if not _definitions.has(stat_id):
		return 0.0
	if not _final_values.has(stat_id):
		_final_values[stat_id] = _compute_final(stat_id)
	return _final_values[stat_id]


func get_base_value(stat_id: StringName) -> float:
	return _base_values.get(stat_id, 0.0)


## Fraction of a resource pool that is filled (hp / max_hp), 0..1.
func get_fraction(stat_id: StringName) -> float:
	var stat_def: StatDef = _definitions.get(stat_id)
	if stat_def == null or not stat_def.is_resource_pool():
		return 0.0
	var maximum: float = get_value(stat_def.max_stat_id)
	if maximum <= 0.0:
		return 0.0
	return get_value(stat_id) / maximum


# --- Base values --------------------------------------------------------------

func set_base_value(stat_id: StringName, new_base: float) -> void:
	if not _definitions.has(stat_id):
		push_warning("StatsComponent: unknown stat '%s'" % stat_id)
		return
	_base_values[stat_id] = _clamp_base(stat_id, new_base)
	_refresh(stat_id)


func add_to_base_value(stat_id: StringName, delta: float) -> void:
	set_base_value(stat_id, get_base_value(stat_id) + delta)


## Applies a modifier once to the base value (instant/periodic effects).
## ADD_PCT adds a fraction of the stat's maximum for resource pools (so
## "heal 10 %" means 10 % of max HP), otherwise of the current base.
func apply_base_change(modifier: StatModifier) -> void:
	var stat_id: StringName = modifier.stat_id
	var base: float = get_base_value(stat_id)
	match modifier.op:
		StatModifier.Op.ADD_FLAT:
			set_base_value(stat_id, base + modifier.value)
		StatModifier.Op.ADD_PCT:
			var reference: float = base
			var stat_def: StatDef = _definitions.get(stat_id)
			if stat_def != null and stat_def.is_resource_pool():
				reference = get_value(stat_def.max_stat_id)
			set_base_value(stat_id, base + reference * modifier.value)
		StatModifier.Op.MUL:
			set_base_value(stat_id, base * modifier.value)
		StatModifier.Op.OVERRIDE:
			set_base_value(stat_id, modifier.value)


func _clamp_base(stat_id: StringName, base: float) -> float:
	var stat_def: StatDef = _definitions[stat_id]
	if not stat_def.is_resource_pool():
		return base
	return clampf(base, stat_def.min_value, get_value(stat_def.max_stat_id))


# --- Modifiers ----------------------------------------------------------------

func add_modifier(modifier: StatModifier, source: Variant) -> void:
	add_modifiers([modifier], source)


## Adds modifiers under `source`. Remove them all later with
## `remove_modifiers_from_source(source)`.
func add_modifiers(modifiers: Array, source: Variant) -> void:
	var touched: Dictionary[StringName, bool] = {}
	var source_list: Array = _modifiers_by_source.get(source, [])
	for entry in modifiers:
		var modifier: StatModifier = entry
		if not _definitions.has(modifier.stat_id):
			push_warning("StatsComponent: modifier for unknown stat '%s'" % modifier.stat_id)
			continue
		var stat_list: Array = _modifiers_by_stat.get(modifier.stat_id, [])
		stat_list.append({"modifier": modifier, "source": source})
		_modifiers_by_stat[modifier.stat_id] = stat_list
		source_list.append(modifier)
		touched[modifier.stat_id] = true
	if not source_list.is_empty():
		_modifiers_by_source[source] = source_list
	for stat_id in touched:
		_refresh(stat_id)


func remove_modifiers_from_source(source: Variant) -> void:
	if not _modifiers_by_source.has(source):
		return
	var touched: Dictionary[StringName, bool] = {}
	for modifier: StatModifier in _modifiers_by_source[source]:
		touched[modifier.stat_id] = true
	_modifiers_by_source.erase(source)
	for stat_id in touched:
		var kept: Array = []
		for entry in _modifiers_by_stat.get(stat_id, []):
			if not _is_same_source(entry["source"], source):
				kept.append(entry)
		_modifiers_by_stat[stat_id] = kept
		_refresh(stat_id)


func has_modifiers_from_source(source: Variant) -> bool:
	return _modifiers_by_source.has(source)


func get_modifiers_for_stat(stat_id: StringName) -> Array[StatModifier]:
	var result: Array[StatModifier] = []
	for entry in _modifiers_by_stat.get(stat_id, []):
		result.append(entry["modifier"])
	return result


## Sources may be of mixed Variant types; GDScript errors when comparing
## incompatible types with `==`, so compare types first.
static func _is_same_source(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	return a == b


## Fills every resource pool to its maximum (spawn, full rest).
func refill_resource_pools() -> void:
	for stat_id in _definitions:
		var stat_def: StatDef = _definitions[stat_id]
		if stat_def.is_resource_pool():
			set_base_value(stat_id, get_value(stat_def.max_stat_id))


# --- Regeneration -------------------------------------------------------------

## Regenerates every resource pool that has a `regen_stat_id`.
func tick_regeneration(delta: float) -> void:
	for stat_id in _definitions:
		var stat_def: StatDef = _definitions[stat_id]
		if stat_def.regen_stat_id == &"" or not stat_def.is_resource_pool():
			continue
		var rate: float = get_value(stat_def.regen_stat_id)
		if rate == 0.0:
			continue
		var maximum: float = get_value(stat_def.max_stat_id)
		var current: float = get_base_value(stat_id)
		if rate > 0.0 and current >= maximum:
			continue
		add_to_base_value(stat_id, rate * delta)


# --- Aggregation --------------------------------------------------------------

func _compute_final(stat_id: StringName) -> float:
	var stat_def: StatDef = _definitions[stat_id]
	var flat_sum: float = 0.0
	var pct_sum: float = 0.0
	var mul_product: float = 1.0
	var has_override: bool = false
	var override_value: float = 0.0
	for entry in _modifiers_by_stat.get(stat_id, []):
		var modifier: StatModifier = entry["modifier"]
		match modifier.op:
			StatModifier.Op.ADD_FLAT:
				flat_sum += modifier.value
			StatModifier.Op.ADD_PCT:
				pct_sum += modifier.value
			StatModifier.Op.MUL:
				mul_product *= modifier.value
			StatModifier.Op.OVERRIDE:
				has_override = true
				override_value = modifier.value
	var value: float
	if has_override:
		value = override_value
	else:
		value = (get_base_value(stat_id) + flat_sum) * (1.0 + pct_sum) * mul_product
	value = clampf(value, stat_def.min_value, stat_def.max_value)
	if stat_def.is_resource_pool():
		value = minf(value, get_value(stat_def.max_stat_id))
	return value


## Recomputes one stat, emits `stat_changed` if it moved, and re-clamps any
## resource pools capped by it.
func _refresh(stat_id: StringName) -> void:
	var had_value: bool = _final_values.has(stat_id)
	var old_value: float = _final_values.get(stat_id, 0.0)
	_final_values.erase(stat_id)
	var new_value: float = get_value(stat_id)
	if had_value and not is_equal_approx(old_value, new_value):
		stat_changed.emit(stat_id, old_value, new_value)
	for dependent_id in _clamped_dependents.get(stat_id, []):
		var clamped_base: float = _clamp_base(dependent_id, get_base_value(dependent_id))
		_base_values[dependent_id] = clamped_base
		_refresh(dependent_id)


# --- Persistence --------------------------------------------------------------

## Saves resource pool levels and any base value that differs from its default.
## Modifiers are not saved: their owners (class, effects, equipment) reapply them.
func to_dict() -> Dictionary:
	var bases: Dictionary = {}
	for stat_id in _definitions:
		var stat_def: StatDef = _definitions[stat_id]
		var base: float = get_base_value(stat_id)
		if stat_def.is_resource_pool() or not is_equal_approx(base, stat_def.default_value):
			bases[String(stat_id)] = base
	return {"base_values": bases}


## Restores base values. Plain stats are restored before resource pools so that
## pools are clamped against already-restored maxima.
func from_dict(data: Dictionary) -> void:
	for stat_id in _definitions:
		_base_values[stat_id] = _definitions[stat_id].default_value
	for stat_id in _definitions:
		_refresh(stat_id)
	var bases: Dictionary = data.get("base_values", {})
	var pools: Array[StringName] = []
	for key in bases:
		var stat_id := StringName(key)
		if not _definitions.has(stat_id):
			push_warning("StatsComponent: saved stat '%s' no longer exists" % stat_id)
			continue
		if _definitions[stat_id].is_resource_pool():
			pools.append(stat_id)
		else:
			set_base_value(stat_id, float(bases[key]))
	for stat_id in pools:
		set_base_value(stat_id, float(bases[String(stat_id)]))
