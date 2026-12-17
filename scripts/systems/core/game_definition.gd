class_name GameDefinition
extends Resource
## Base class for every data definition (stats, chakras, classes, spells, ...).
##
## Definitions are authored as `.tres` files under `res://data/` and looked up
## by `id` through `GameDatabase`. Gameplay code refers to definitions by id
## only, so display names can change freely without touching logic.

## Unique id within this definition's kind (e.g. `&"max_hp"`, `&"solar"`).
@export var id: StringName
## Player-facing name. Purely cosmetic; never used by logic.
@export var display_name: String = ""
@export_multiline var description: String = ""


## Kind of definition, used by `GameDatabase` to group definitions.
## Subclasses override this; ids only need to be unique within one kind.
func get_kind() -> StringName:
	return &"definition"


func get_display_name() -> String:
	if display_name.is_empty():
		return String(id)
	return display_name
