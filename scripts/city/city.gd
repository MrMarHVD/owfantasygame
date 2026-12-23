class_name City
extends Node3D
## Assemble the same seeded district for live play, tests and offline previews.
## Emit one surface per house to keep detail behind the camera out of the draw.

const DEFAULT_SEED := 7301
const StreetGround := preload("res://scripts/city/street_ground.gd")
var plan: Dictionary
var _material: Material
var _streets: StreetGround


func generate(seed_value: int) -> void:
	generate_plan(CityPlan.generate(seed_value))


## A story district can reserve space in its plan before constructing the city.
func generate_plan(layout: Dictionary, include_surroundings := true) -> void:
	for child in get_children():
		child.free()
	add_to_group(&"city_districts")
	_material = CityPaint.material()
	plan = layout
	_streets = StreetGround.new()
	_streets.name = "StreetGround"
	add_child(_streets)
	build(plan, _add_batch, true, include_surroundings)
	for i in plan.houses.size():
		var lot: Dictionary = plan.houses[i]
		var rooms := get_node("Rooms%02d" % i) as MeshInstance3D
		# The outer shell and the room partitions have separate materials.
		var shell := house(i)
		shell.add_to_group(&"blast_managed")
		rooms.add_to_group(&"blast_managed")
		var pattern := float(lot.seed % 997) / 997.0
		shell.set_instance_shader_parameter(&"wall_seed", pattern)
		rooms.set_instance_shader_parameter(&"wall_seed", pattern)
		var door := CityDoorway.new()
		shell.add_child(door)
		door.install(lot, _material, rooms)
		CityInterior.light_rooms(rooms, lot)


## Each lot owns its facade fittings, including interactive ones, so they
## leave the world together when a house is destroyed.
func house(index: int) -> MeshInstance3D:
	return get_node_or_null("House%02d" % index) as MeshInstance3D


func _add_batch(mesh: CityMesh, label: String, layer: int) -> void:
	if label == "FountainWater":
		# Parent to the basin so exterior material swaps leave the water intact.
		var water := ShaderMaterial.new()
		water.shader = preload("res://assets/shaders/fountain.gdshader")
		water.set_shader_parameter(&"wind", preload("res://assets/textures/water/wind.png"))
		var flow := mesh.instantiate(get_node("Market"), label, water)
		flow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	var batch := mesh.instantiate(self, label, _material, layer)
	if _streets and (label == "Ground" or label.begins_with("Streets")):
		_streets.register(batch, mesh)
	if label.begins_with("Rooms"):
		var right := mesh.frame.basis.x
		batch.set_instance_shader_parameter(&"board_axis", Vector2(right.x, right.z))
		batch.visibility_range_end = 22.0
		batch.visibility_range_end_margin = 2.0


static func build(layout: Dictionary, emit: Callable, interactive := false, include_surroundings := true) -> void:
	if include_surroundings:
		var ground := CityMesh.new()
		ground.quad(Vector3(-330, -0.06, 330), Vector3(330, -0.06, 330),
				Vector3(330, -0.06, -330), Vector3(-330, -0.06, -330), &"grass")
		ground.collider(Vector3(0, -0.5, 0), Vector3(136, 1, 136))
		emit.call(ground, "Ground", 1)

	var road := CityStreets.Partition.new() if interactive else CityMesh.new()
	CityStreets.build(road, layout)
	emit.call(road, "Streets", 1)
	if road is CityStreets.Partition:
		for key: Vector2i in road.tiles:
			emit.call(road.tiles[key], "Streets_%d_%d" % [key.x, key.y], 1)
	var tower := CityMesh.new()
	CityLandmark.build(tower, layout)
	emit.call(tower, "Belfry", 2)
	var square := CityMesh.new()
	CityProps.build(square, layout)
	emit.call(square, "Market", 2)
	var water := CityMesh.new()
	water.frame.origin = layout.plaza
	CityProps.fountain_flow(water)
	emit.call(water, "FountainWater", 0)
	if include_surroundings:
		var outskirts := CityMesh.new()
		CityBackdrop.build(outskirts, layout)
		emit.call(outskirts, "Gardens", 2)

	for i in layout.houses.size():
		var lot: Dictionary = layout.houses[i]
		var house := CityMesh.new()
		house.frame = lot.frame
		CityHouse.build(house, lot)
		CityProps.house(house, lot)
		CityFlora.house(house, lot)
		if not interactive:
			var side := -1.0 if lot.style % 2 == 0 else 1.0
			house.frame = lot.frame.translated_local(Vector3(lot.width * 0.31 * side, 0, 0))
			CityDoors.leaf(house, lot.style)
		emit.call(house, "House%02d" % i, 2)
		emit.call(CityInterior.build(lot), "Rooms%02d" % i, 2)
