class_name LevelCurveDef
extends GameDefinition
## Experience milestones: the total experience needed to reach each level.
##
## Either list the thresholds explicitly in `thresholds` (index 0 = level 2,
## index 1 = level 3, ...; values must increase), or leave it empty and use the
## formula `formula_base × (level - 1) ^ formula_exponent`.

## Explicit total-XP thresholds; `thresholds[i]` is the XP needed for level i + 2.
@export var thresholds: PackedInt64Array = PackedInt64Array()
@export var formula_base: float = 100.0
@export var formula_exponent: float = 1.5
## Highest reachable level when using the formula (ignored with explicit thresholds).
@export var formula_max_level: int = 100


func get_kind() -> StringName:
	return &"level_curve"


func get_max_level() -> int:
	if not thresholds.is_empty():
		return thresholds.size() + 1
	return formula_max_level


## Total experience required to be at `level` (level 1 requires 0).
func get_xp_for_level(level: int) -> int:
	if level <= 1:
		return 0
	var capped_level: int = mini(level, get_max_level())
	if not thresholds.is_empty():
		return thresholds[capped_level - 2]
	return int(round(formula_base * pow(capped_level - 1, formula_exponent)))


## Highest level whose threshold `total_xp` meets.
func get_level_for_xp(total_xp: int) -> int:
	var level: int = 1
	while level < get_max_level() and total_xp >= get_xp_for_level(level + 1):
		level += 1
	return level
