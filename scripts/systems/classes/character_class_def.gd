class_name CharacterClassDef
extends GameDefinition
## A class: magical potential (tier access, chakra favours, starting chakras)
## plus non-magic characteristics (base stat modifiers such as extra HP or a
## higher stealth detection threshold). Applied by `CharacterSheet` with the
## class as modifier source, so changing class cleanly undoes the old one.

## Classes only NPCs may have (hidden from character creation).
@export var npc_only: bool = false
## Highest spell tier index this class can ever access. Ignored when
## `allowed_tier_indices` is non-empty.
@export var max_tier_index: int = 0
## Explicit list of accessible tier indices, for non-contiguous access.
@export var allowed_tier_indices: Array[int] = []
## Non-magic and magic stat adjustments (max_hp, move_speed, ...).
@export var base_modifiers: Array[StatModifier] = []
## Infinite effects held while the character has this class (class passives).
@export var passive_effects: Array[EffectDef] = []
@export var chakra_favours: Array[ChakraFavour] = []
## Chakras open for free from the start (no slot or experience used).
@export var starting_chakras: Array[StringName] = []


func get_kind() -> StringName:
	return &"character_class"


## Whether the class permits `tier_index`, optionally for spells of `chakra_id`
## (favours can raise the cap within a chakra).
func allows_tier(tier_index: int, chakra_id: StringName = &"") -> bool:
	if not allowed_tier_indices.is_empty():
		return allowed_tier_indices.has(tier_index)
	return tier_index <= get_max_tier_index(chakra_id)


func get_max_tier_index(chakra_id: StringName = &"") -> int:
	if not allowed_tier_indices.is_empty():
		return allowed_tier_indices.max()
	var bonus: int = 0
	var favour: ChakraFavour = get_favour(chakra_id)
	if favour != null:
		bonus = favour.tier_cap_bonus
	return max_tier_index + bonus


func get_favour(chakra_id: StringName) -> ChakraFavour:
	if chakra_id == &"":
		return null
	for favour in chakra_favours:
		if favour.chakra_id == chakra_id:
			return favour
	return null


func is_favoured(chakra_id: StringName) -> bool:
	return get_favour(chakra_id) != null


func get_open_cost_multiplier(chakra_id: StringName) -> float:
	var favour: ChakraFavour = get_favour(chakra_id)
	if favour == null:
		return 1.0
	return favour.open_cost_multiplier
