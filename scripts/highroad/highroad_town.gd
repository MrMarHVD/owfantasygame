class_name HighroadTown
extends Node3D
## Reuse the playable district on the mountain terrace, with a gate over the
## road and a continuous view out to the surrounding forest from the houses.

const Skyline := preload("res://scripts/highroad/highroad_town_skyline.gd")
const Gate := preload("res://scripts/highroad/highroad_town_gate.gd")
const Gardens := preload("res://scripts/highroad/highroad_town_gardens.gd")
const Facades := preload("res://scripts/highroad/highroad_town_facades.gd")

var city: City
var finish := create_finish()


class MountainDistrict extends City:
	func _add_batch(mesh: CityMesh, label: String, layer: int) -> void:
		if label == "Ground" or label == "Gardens":
			return
		if label.begins_with("House"):
			Facades.dress_ashlar(mesh, plan.houses[label.trim_prefix("House").to_int()])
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
	for batch in city.get_children():
		if batch is MeshInstance3D and not batch.name.begins_with("Rooms"):
			batch.material_override = finish
	for i in plan.houses.size():
		Skyline.new().build(city, i, finish)
	for node in city.find_children("Leaf", "MeshInstance3D", true, false):
		node.material_override = finish
		node.visibility_range_end = Skyline.CHANGEOVER + Skyline.BLEND
	Gate.new().build(self, gate, finish)
	Facades.build(self, plan, finish)
	Gardens.build(self, plan, library, finish)


static func create_finish() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	# Keep indoor finishes unchanged. The house walls, open streets, moving
	# doors, shop fittings and towers share one outdoor shader.
	material.shader = preload("res://assets/shaders/highroad_town.gdshader")
	material.set_shader_parameter(&"limestone", preload("res://assets/textures/highroad_village/sandstone_cracks_diff_1k.jpg"))
	material.set_shader_parameter(&"mineral_normal", preload("res://assets/textures/highroad_village/sandstone_cracks_nor_gl_1k.jpg"))
	material.set_shader_parameter(&"mineral_rough", preload("res://assets/textures/highroad_village/sandstone_cracks_rough_1k.jpg"))
	material.set_shader_parameter(&"stains", preload("res://assets/textures/highroad_village/worn_mossy_plasterwall_diff_1k.jpg"))
	material.set_shader_parameter(&"timber", preload("res://assets/textures/highroad_village/rough_wood_diff_1k.jpg"))
	material.set_shader_parameter(&"timber_normal", preload("res://assets/textures/highroad_village/rough_wood_nor_gl_1k.jpg"))
	material.set_shader_parameter(&"timber_rough", preload("res://assets/textures/highroad_village/rough_wood_rough_1k.jpg"))
	return material
