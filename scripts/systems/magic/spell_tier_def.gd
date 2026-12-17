class_name SpellTierDef
extends GameDefinition
## A spell tier. Access requires the class to allow `tier_index` and the
## character to have reached `required_level`.

## Ordering of tiers; classes cap access by this index (1 = lowest).
@export var tier_index: int = 1
@export var required_level: int = 1


func get_kind() -> StringName:
	return &"spell_tier"
