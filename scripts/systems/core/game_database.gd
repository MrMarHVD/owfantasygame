class_name GameDatabase
extends RefCounted
## Registry of all `GameDefinition`s, grouped by kind and looked up by id.
##
## Content is pure data: drop a `.tres` file anywhere under `res://data/` and
## `get_default()` picks it up. Tests and tools can build their own database
## and register definitions directly.
##
## Recommended later: expose `get_default()` through an autoload. Until then
## this works as a lazily created static singleton.

const DEFAULT_DATA_ROOT: String = "res://data"

static var _default_database: GameDatabase = null

## kind -> (id -> GameDefinition)
var _definitions: Dictionary[StringName, Dictionary] = {}


## Shared database loaded from `res://data/` on first use.
static func get_default() -> GameDatabase:
	if _default_database == null:
		_default_database = GameDatabase.new()
		_default_database.load_directory(DEFAULT_DATA_ROOT)
	return _default_database


## Replaces the shared database (tests, mods, reloading).
static func set_default(database: GameDatabase) -> void:
	_default_database = database


# --- Loading --------------------------------------------------------------------

## Recursively loads every resource file under `path` and registers each
## `GameDefinition`. Returns the number of definitions registered.
func load_directory(path: String) -> int:
	var directory := DirAccess.open(path)
	if directory == null:
		push_warning("GameDatabase: cannot open '%s'" % path)
		return 0
	var loaded_count: int = 0
	for subdirectory in directory.get_directories():
		loaded_count += load_directory(path.path_join(subdirectory))
	for file_name in directory.get_files():
		# Exported builds may list remapped files ("x.tres.remap").
		var resource_name: String = file_name.trim_suffix(".remap")
		if not (resource_name.ends_with(".tres") or resource_name.ends_with(".res")):
			continue
		var resource: Resource = load(path.path_join(resource_name))
		if resource is GameDefinition:
			register(resource)
			loaded_count += 1
	return loaded_count


## Adds a definition. A second definition with the same kind and id replaces
## the first; pass `replace_existing` to do that without a warning.
func register(definition: GameDefinition, replace_existing: bool = false) -> void:
	if definition.id == &"":
		push_error("GameDatabase: definition without id (%s)" % definition.resource_path)
		return
	var kind: StringName = definition.get_kind()
	if not _definitions.has(kind):
		_definitions[kind] = {}
	if _definitions[kind].has(definition.id) and not replace_existing:
		push_warning("GameDatabase: duplicate %s id '%s' replaced" % [kind, definition.id])
	_definitions[kind][definition.id] = definition


# --- Generic queries ------------------------------------------------------------

func get_definition(kind: StringName, id: StringName) -> GameDefinition:
	if not _definitions.has(kind):
		return null
	return _definitions[kind].get(id)


func get_all(kind: StringName) -> Array[GameDefinition]:
	var result: Array[GameDefinition] = []
	if _definitions.has(kind):
		result.assign(_definitions[kind].values())
	return result


func has_definition(kind: StringName, id: StringName) -> bool:
	return get_definition(kind, id) != null


# --- Typed convenience accessors ------------------------------------------------

func get_stat(id: StringName) -> StatDef:
	return get_definition(&"stat", id) as StatDef


func get_all_stats() -> Array[StatDef]:
	var result: Array[StatDef] = []
	result.assign(get_all(&"stat"))
	return result


func get_effect(id: StringName) -> EffectDef:
	return get_definition(&"effect", id) as EffectDef


func get_chakra(id: StringName) -> ChakraDef:
	return get_definition(&"chakra", id) as ChakraDef


## All chakras ordered by `ChakraDef.sort_order`.
func get_all_chakras() -> Array[ChakraDef]:
	var result: Array[ChakraDef] = []
	result.assign(get_all(&"chakra"))
	result.sort_custom(func(a: ChakraDef, b: ChakraDef) -> bool: return a.sort_order < b.sort_order)
	return result


func get_element(id: StringName) -> ElementDef:
	return get_definition(&"element", id) as ElementDef


func get_spell(id: StringName) -> SpellDef:
	return get_definition(&"spell", id) as SpellDef


func get_spell_tier(id: StringName) -> SpellTierDef:
	return get_definition(&"spell_tier", id) as SpellTierDef


func get_spell_tier_by_index(tier_index: int) -> SpellTierDef:
	for definition in get_all(&"spell_tier"):
		var tier: SpellTierDef = definition
		if tier.tier_index == tier_index:
			return tier
	return null


func get_character_class(id: StringName) -> CharacterClassDef:
	return get_definition(&"character_class", id) as CharacterClassDef


func get_level_curve(id: StringName) -> LevelCurveDef:
	return get_definition(&"level_curve", id) as LevelCurveDef
