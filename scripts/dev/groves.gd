extends "res://scripts/dev/landscape_study.gd"
## Two independent walking studies. Reserve the oldest trees and decaying
## timber first so younger plants and terrain shading can follow their feet.

const Land := preload("res://scripts/world/groves/land.gd")
const VIEWS := ["trail", "canopy", "detail", "hollow", "glade", "boughs"]

@export var magic := false
var land: Land


func _ready() -> void:
	land = Land.new(magic)
	var daylight := preload("res://scripts/world/groves/light.gd").new()
	daylight.name = "GroveLight"
	add_child(daylight)
	daylight.illuminate(magic)
	_rendering(daylight.sun, 96.0)
	if magic:
		_layer("Wisteria", preload("res://scripts/world/groves/wisteria.gd"), land)
		_layer("Petalfall", preload("res://scripts/world/groves/petalfall.gd"), land)
	else:
		_layer("Giants", preload("res://scripts/world/groves/giants.gd"), land)
	_layer("Woodland", preload("res://scripts/world/groves/woodland.gd"), land)
	_layer("Debris", preload("res://scripts/world/groves/debris.gd"), land)
	_layer("Ground", preload("res://scripts/world/groves/ground.gd"), land)
	_layer("Flora", preload("res://scripts/world/groves/flora.gd"), land)
	$Ground/Trail.flora = $Flora

	_start(preload("res://scripts/world/groves/chart.gd"), land, "magic_forest" if magic else "elderwood", VIEWS, 510)
	if player:
		FighterSpawner.for_player(player).height_query = $Ground/Trail.height


## The puddles are shallow films on the path.
func _water(_x: float, _z: float) -> float:
	return -INF


func _visit(index: int) -> void:
	match index:
		0: _view(22, 0, 1.61, 0, -1 if magic else 12, 67)
		1:
			if magic:
				_view(20, .55, 1.6, 19, 14, 55)
			else:
				_view(1, 0, 1.6, 18, 64, 69)
		2:
			if magic:
				_view(-11.35, .0, 1.3, 54, -9, 46)
			else:
				_view(17, -.5, 1.6, -36, 25, 69)
		3: _view(-18, -.65, 1.61, 0, -10 if magic else 4, 58)
		4: _view(3, 0, 1.61, 4, -4 if magic else 7, 62)
		5:
			if magic:
				_view(20.55, .35, 1.61, -33, 23, 46)
			else:
				_view(-8, .25, 1.61, 18, 32, 65)


func _view(z: float, offset: float, height: float, yaw: float, pitch: float, fov: float) -> void:
	var x := land.path_x(z) + offset
	var ground := Vector3(x, land.height(x, z), z)
	_place(ground, height, yaw, pitch, fov)


func _physics_process(_delta: float) -> void:
	var p := player.position
	if Vector2(p.x, p.z).length() > Land.STUDY_RADIUS or p.y < land.height(p.x, p.z) - 10.0:
		_visit(0)
		player.get_node("Inventory")._tell("End of the forest study")
