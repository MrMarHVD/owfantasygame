class_name City
extends Node3D
## Assemble the same seeded district for live play, tests and offline previews.
## Emit one surface per house to keep detail behind the camera out of the draw.

const DEFAULT_SEED := 7301
var plan: Dictionary
var _material: Material


func generate(seed_value: int) -> void:
	for child in get_children():
		child.free()
	_material = CityPaint.material()
	plan = CityPlan.generate(seed_value)
	build(plan, _add_batch)


func _add_batch(mesh: CityMesh, label: String, layer: int) -> void:
	mesh.instantiate(self, label, _material, layer)


static func build(layout: Dictionary, emit: Callable) -> void:
	var ground := CityMesh.new()
	ground.quad(Vector3(-330, -0.06, 330), Vector3(330, -0.06, 330),
			Vector3(330, -0.06, -330), Vector3(-330, -0.06, -330), &"grass")
	ground.collider(Vector3(0, -0.5, 0), Vector3(136, 1, 136))
	emit.call(ground, "Ground", 1)

	var road := CityMesh.new()
	CityStreets.build(road, layout)
	emit.call(road, "Streets", 1)
	var tower := CityMesh.new()
	CityLandmark.build(tower, layout)
	emit.call(tower, "Belfry", 2)
	var square := CityMesh.new()
	CityProps.build(square, layout)
	emit.call(square, "Market", 2)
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
		emit.call(house, "House%02d" % i, 2)
