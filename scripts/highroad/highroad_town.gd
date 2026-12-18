class_name HighroadTown
extends Node3D
## Reuse the playable district on the mountain terrace, with a gate over the
## road and a continuous view out to the surrounding forest from the houses.

const Skyline := preload("res://scripts/highroad/highroad_town_skyline.gd")
const Gate := preload("res://scripts/highroad/highroad_town_gate.gd")
const Gardens := preload("res://scripts/highroad/highroad_town_gardens.gd")
const Facades := preload("res://scripts/highroad/highroad_town_facades.gd")

var city: City


class MountainDistrict extends City:
	func _add_batch(mesh: CityMesh, label: String, layer: int) -> void:
		if label != "Ground" and label != "Gardens":
			super._add_batch(mesh, label, layer)


func build(library: VegetationLibrary) -> void:
	var plan := CityPlan.generate(City.DEFAULT_SEED)
	# Reserve the south-facing lot across the end of the main street.
	var gate := Vector3(HighroadPlan.road_x(53.0), 0.0, 53.0)
	for lot: Dictionary in plan.houses.duplicate():
		var door: Vector3 = lot.frame.origin
		if door.z > 46.0 and absf(door.x - gate.x) < 8.0:
			plan.houses.erase(lot)

	city = MountainDistrict.new()
	city.name = "City"
	add_child(city)
	city.generate_plan(plan)
	var finish := CityPaint.material()
	for i in plan.houses.size():
		Skyline.new().build(city, i, finish)
	for node in city.find_children("Leaf", "MeshInstance3D", true, false):
		node.visibility_range_end = Skyline.CHANGEOVER + Skyline.BLEND
	Gate.new().build(self, gate, finish)
	Facades.build(self, plan, finish)
	Gardens.build(self, plan, library)
