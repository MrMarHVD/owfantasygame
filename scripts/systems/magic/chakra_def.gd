class_name ChakraDef
extends GameDefinition
## One chakra: a category of magic with its own stat.
##
## Names, categories and requirements are data so they can change without code
## changes. Spells reference a chakra by `id`.

## Stat measuring this chakra's strength (e.g. `&"force"` for Solar).
@export var stat_id: StringName
## Stat multiplying the power of spells in this chakra (class favours, gear).
@export var spell_power_stat_id: StringName
## Category of magic this chakra governs (e.g. `&"attack"`), for UI/AI grouping.
@export var magic_category: StringName
## Ordering for UI and for "bottom-up" listings (Root = 0 ... Crown = 6).
@export var sort_order: int = 0
## Chakras that must already be open before this one can be opened.
@export var prerequisite_chakras: Array[StringName] = []
## Minimum character level to open this chakra (on top of needing a free slot).
@export var min_level: int = 0
## Experience spent to open this chakra (before class/other multipliers).
@export var open_cost_xp: int = 0
## While the character has any of these tags, spells of this chakra are blocked
## (e.g. a future "sealed chakra" debuff).
@export var blocked_by_tags: Array[StringName] = []


func get_kind() -> StringName:
	return &"chakra"
