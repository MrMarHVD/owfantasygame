extends "res://scripts/dev/landscape_study.gd"
## Follow the dry moraine upstream to the mouth of the glacier.

const Land := preload("res://scripts/world/frostfall/land.gd")
const Chart := preload("res://scripts/world/frostfall/chart.gd")
const VIEWS := ["outwash", "ford", "gate", "saxifrage", "moraine", "divide"]
var land := Land.new()


func blast_water_level(point: Vector3) -> float:
	return _water(point.x, point.z)


func _ready() -> void:
	add_to_group(&"blast_water")
	_layer("Weather", preload("res://scripts/world/frostfall/light.gd"), land)
	_rendering($Weather/Afternoon, 265.0, 1440 * 810)
	_layer("Divide", preload("res://scripts/world/frostfall/peaks.gd"), land)
	_layer("Ground", preload("res://scripts/world/frostfall/ground.gd"), land)
	_layer("Glacier", preload("res://scripts/world/frostfall/ice.gd"), land)
	_layer("Moraine", preload("res://scripts/world/frostfall/moraine.gd"), land)
	_layer("Meltwater", preload("res://scripts/world/frostfall/streams.gd"), land)
	_layer("Flora", preload("res://scripts/world/frostfall/plants.gd"), land)
	_start(Chart, land, "frostfall", VIEWS, 2600)


func _water(x: float, z: float) -> float:
	return land.level(z) if land.channel(x, z) < 0.0 else -INF


func _visit(index: int) -> void:
	match index:
		0: _view(0, 46, 1.48, -3, 6, 53)
		1: _view(-2.35, 29, 1.22, 13, 6, 55)
		2: _view(0, 3, 1.61, 12, 13, 51)
		3: _view(1.4, 44, .58, -27, -18, 42)
		4: _view(0, 24, 1.58, -25, 7, 57)
		5: _view(0, 50, 1.65, -4, 19, 33)


func _view(x: float, z: float, height: float, yaw: float, pitch: float, fov: float) -> void:
	_place(Vector3(x, land.height(x, z), z), height, yaw, pitch, fov)


func _physics_process(_delta: float) -> void:
	var p := player.position
	if maxf(absf(p.x), absf(p.z)) > Chart.STUDY or p.y < land.height(p.x, p.z) - 10.0:
		_visit(0)
		player.get_node("Inventory")._tell("End of the glacier study")
