class_name CharacterSheet
extends Node
## Single entry point for a character's RPG state. Add one to any humanoid
## (player or NPC) and set `initial_class_id`; it creates and wires the
## components:
##   Stats (StatsComponent)          base values, modifiers, HP/mana pools
##   Effects (EffectsComponent)      buffs/debuffs, ticked from here
##   Progression (LevelProgression)  experience, level, chakra slots
##   Chakras (ChakraProgression)     open chakras, opening rules and costs
## and applies the class (modifiers, favours, passives, starting chakras) with
## `CLASS_SOURCE` as the source so a class change cleanly undoes the old class.
##
## Other systems should talk to the sheet (or its public components) rather
## than to each other. Find a character's sheet with `CharacterSheet.find_on()`.

signal class_changed(new_class: CharacterClassDef)

## Modifier/effect/chakra-grant source used for everything the class gives.
const CLASS_SOURCE: StringName = &"class"
const GROUP: StringName = &"character_sheets"
const SAVE_VERSION: int = 1

## Class applied on initialization (id in the GameDatabase); empty = no class.
@export var initial_class_id: StringName = &""
@export var initial_level: int = 1
## Level curve to use; when null, `level_curve_id` is looked up in the database.
@export var level_curve: LevelCurveDef
@export var level_curve_id: StringName = &"default"
## Where chakra opening costs are paid from; defaults to SpendablePoolXpPolicy.
@export var xp_policy: ChakraXpPolicy
@export var levels_per_chakra_slot: int = 10
## Initialize in `_ready()` using `GameDatabase.get_default()`. Disable to call
## `initialize()` yourself (e.g. with a custom database).
@export var auto_initialize: bool = true
## Advance effects and regeneration in `_physics_process()`. Disable if a
## central ticker calls `tick()` instead.
@export var process_ticks: bool = true

var database: GameDatabase
var character_class: CharacterClassDef
var tags: TagContainer
var stats: StatsComponent
var effects: EffectsComponent
var progression: LevelProgression
var chakras: ChakraProgression

var _initialized: bool = false


func _init() -> void:
	tags = TagContainer.new()
	stats = StatsComponent.new()
	stats.name = "Stats"
	add_child(stats)
	effects = EffectsComponent.new()
	effects.name = "Effects"
	add_child(effects)
	progression = LevelProgression.new()
	progression.name = "Progression"
	add_child(progression)
	chakras = ChakraProgression.new()
	chakras.name = "Chakras"
	add_child(chakras)


func _ready() -> void:
	add_to_group(GROUP)
	if auto_initialize and not _initialized:
		initialize()


func _physics_process(delta: float) -> void:
	if process_ticks and _initialized:
		tick(delta)


## Wires components and applies the initial class and level. Safe to call once;
## pass a database to use something other than `GameDatabase.get_default()`.
func initialize(definitions: GameDatabase = null) -> void:
	if _initialized:
		return
	database = definitions if definitions != null else GameDatabase.get_default()
	stats.register_stats(database.get_all_stats())
	effects.setup(stats, tags)
	progression.setup(_resolve_level_curve(), levels_per_chakra_slot)
	if xp_policy == null:
		xp_policy = SpendablePoolXpPolicy.new()
	chakras.setup(database, progression, xp_policy)
	chakras.open_cost_multiplier_provider = _get_chakra_open_cost_multiplier
	_initialized = true

	if initial_class_id != &"":
		var initial_class: CharacterClassDef = database.get_character_class(initial_class_id)
		if initial_class == null:
			push_warning("CharacterSheet: unknown class '%s'" % initial_class_id)
		set_character_class(initial_class)
	if initial_level > 1:
		progression.set_level(initial_level)
	stats.refill_resource_pools()


func is_initialized() -> bool:
	return _initialized


func _resolve_level_curve() -> LevelCurveDef:
	if level_curve != null:
		return level_curve
	var curve: LevelCurveDef = database.get_level_curve(level_curve_id)
	if curve == null:
		push_warning("CharacterSheet: level curve '%s' not found; using formula defaults" % level_curve_id)
		curve = LevelCurveDef.new()
	return curve


## Advances effects and resource regeneration.
func tick(delta: float) -> void:
	effects.tick(delta)
	stats.tick_regeneration(delta)


# --- Class ----------------------------------------------------------------------

## Replaces the class: removes everything the old class granted, then applies
## the new one. Pass null for a classless character.
func set_character_class(new_class: CharacterClassDef) -> void:
	_remove_class_grants()
	character_class = new_class
	if new_class != null:
		_apply_class_grants(new_class)
	class_changed.emit(new_class)


func _apply_class_grants(class_def: CharacterClassDef) -> void:
	stats.add_modifiers(class_def.base_modifiers, CLASS_SOURCE)
	for effect in class_def.passive_effects:
		effects.apply_effect(effect, CLASS_SOURCE, 1.0, false)
	for favour in class_def.chakra_favours:
		stats.add_modifiers(favour.modifiers, CLASS_SOURCE)
		for effect in favour.effects:
			effects.apply_effect(effect, CLASS_SOURCE, 1.0, false)
	for chakra_id in class_def.starting_chakras:
		chakras.grant_chakra(chakra_id, CLASS_SOURCE)


func _remove_class_grants() -> void:
	stats.remove_modifiers_from_source(CLASS_SOURCE)
	effects.remove_effects_from_instigator(CLASS_SOURCE)
	chakras.revoke_source(CLASS_SOURCE)


func _get_chakra_open_cost_multiplier(chakra_id: StringName) -> float:
	if character_class == null:
		return 1.0
	return character_class.get_open_cost_multiplier(chakra_id)


# --- Convenience queries ----------------------------------------------------------

func get_stat(stat_id: StringName) -> float:
	return stats.get_value(stat_id)


func get_level() -> int:
	return progression.level


func add_experience(amount: int) -> void:
	progression.add_experience(amount)


func is_chakra_open(chakra_id: StringName) -> bool:
	return chakras.is_open(chakra_id)


func open_chakra(chakra_id: StringName) -> CheckResult:
	return chakras.open_chakra(chakra_id)


func check_tier_access(tier_index: int, chakra_id: StringName = &"") -> CheckResult:
	return SpellAccess.check_tier_access(self, tier_index, chakra_id)


func check_spell(spell: SpellDef, include_costs: bool = true) -> CheckResult:
	return SpellAccess.check_spell(self, spell, include_costs)


func cast_spell(spell: SpellDef, target: CharacterSheet = null) -> CheckResult:
	return SpellCaster.cast(self, spell, target)


func apply_effect(effect: EffectDef, instigator: Variant = null, magnitude: float = 1.0) -> ActiveEffect:
	return effects.apply_effect(effect, instigator, magnitude)


## Affinity for an element: its affinity stat if defined, else 1.0 (neutral).
## Hook only; how elements affect spells is not designed yet.
func get_element_affinity(element_id: StringName) -> float:
	var element: ElementDef = database.get_element(element_id)
	if element == null or element.affinity_stat_id == &"":
		return 1.0
	if not stats.has_stat(element.affinity_stat_id):
		return 1.0
	return stats.get_value(element.affinity_stat_id)


## Finds the CharacterSheet attached directly to `node` (or `node` itself).
static func find_on(node: Node) -> CharacterSheet:
	if node is CharacterSheet:
		return node
	for child in node.get_children():
		if child is CharacterSheet:
			return child
	return null


# --- Persistence ------------------------------------------------------------------

## Runtime state as plain data (JSON-safe). Definitions are referenced by id.
func to_dict() -> Dictionary:
	var class_id: String = ""
	if character_class != null:
		class_id = String(character_class.id)
	return {
		"version": SAVE_VERSION,
		"class_id": class_id,
		"progression": progression.to_dict(),
		"chakras": chakras.to_dict(),
		"effects": effects.to_dict(),
		"stats": stats.to_dict(),
	}


## Restores state saved by `to_dict()` onto an initialized sheet. The class is
## reapplied first (re-granting its modifiers, passives and starting chakras),
## then progression, chakras, effects and finally stat base values, so resource
## pools are clamped against fully restored maxima.
func from_dict(data: Dictionary) -> void:
	if not _initialized:
		initialize()
	effects.clear()
	var class_id := StringName(data.get("class_id", ""))
	var saved_class: CharacterClassDef = null
	if class_id != &"":
		saved_class = database.get_character_class(class_id)
		if saved_class == null:
			push_warning("CharacterSheet: saved class '%s' no longer exists" % class_id)
	set_character_class(saved_class)
	progression.from_dict(data.get("progression", {}))
	chakras.from_dict(data.get("chakras", {}))
	effects.from_dict(data.get("effects", {}), database.get_effect)
	stats.from_dict(data.get("stats", {}))
