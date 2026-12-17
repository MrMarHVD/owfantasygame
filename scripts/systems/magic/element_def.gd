class_name ElementDef
extends GameDefinition
## An element (aspect of magic independent of chakras). How elements combine
## with chakras is not designed yet; spells only list their elements.

## Optional per-character affinity stat for this element (e.g. `&"fire_affinity"`).
## Read through `CharacterSheet.get_element_affinity()`.
@export var affinity_stat_id: StringName = &""


func get_kind() -> StringName:
	return &"element"
