extends Node3D
## Dev lineup of every plant variant, rock and flower clump for close-up
## screenshots (`scenes/dev/vegetation_preview.tscn`). Trees stand in a row
## along +X starting at `origin_xz`, 16 m apart.

@export var origin_xz := Vector2(0, 0)

func _ready() -> void:
	var library := VegetationLibrary.new()
	library.generate_now()
	var x := origin_xz.x
	var all_plants: Array = []
	for variant: Dictionary in TreeSpecies.TREE_VARIANTS:
		all_plants.append(library.trees[variant["name"]])
	for variant: Dictionary in TreeSpecies.BUSH_VARIANTS:
		all_plants.append(library.bushes[variant["name"]])
	var use_far := OS.get_cmdline_user_args().has("--far")
	for plant: Dictionary in all_plants:
		var instance := MeshInstance3D.new()
		instance.mesh = plant["far" if use_far else "near"]
		_place(instance, x, origin_xz.y)
		x += 16.0 if plant["height"] > 5.0 else 6.0
	x = origin_xz.x
	for rock_name: String in library.rocks:
		var instance := MeshInstance3D.new()
		instance.mesh = library.rocks[rock_name]["mesh"]
		_place(instance, x, origin_xz.y - 10.0)
		x += 5.0
	x = origin_xz.x
	for flower_name: String in library.flowers:
		var instance := MeshInstance3D.new()
		instance.mesh = library.flowers[flower_name]
		_place(instance, x, origin_xz.y - 4.0)
		x += 1.2


func _place(instance: MeshInstance3D, x: float, z: float) -> void:
	add_child(instance)
	instance.global_position = Vector3(x, WorldGen.get_height(x, z), z)
