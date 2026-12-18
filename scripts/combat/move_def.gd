class_name MoveDef
extends Resource
## Melee timing in seconds, displacement in metres, costs in pool units.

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

var _haft: MoveDef


## Cache a lighter impact for the haft without modifying the edge resource.
func haft_blow() -> MoveDef:
	if not _haft:
		_haft = duplicate()
		_haft.damage_type = &"blunt"
		_haft.damage *= 0.65
		_haft.block_cost *= 0.65
		_haft.hit_stop *= 0.65
	return _haft


func duration() -> float:
	return wind_up + active + recovery
