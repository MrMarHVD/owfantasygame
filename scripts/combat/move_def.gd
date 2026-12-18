class_name MoveDef
extends Resource
## Longsword timing in seconds, displacement in metres, costs in pool units.

@export var clip: StringName
@export var damage_type: StringName
@export var damage: float
@export var stamina_cost: float
@export var block_cost := 200.0
@export var hit_stop := 0.033
@export var wind_up: float
@export var active: float
@export var recovery: float
@export var lunge: float


func duration() -> float:
	return wind_up + active + recovery
