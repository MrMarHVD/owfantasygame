extends SceneTree
## Check the mesh inputs used to keep bark seams closed across distance
## changes and when a batched tree becomes a cuttable tree.

var _failed := false


func _initialize() -> void:
	var library := VegetationLibrary.new()
	library.generate_now()
	var shader := preload("res://assets/shaders/bark.gdshader")
	_check(not shader.get_shader_uniform_list().is_empty(), "Bark shader did not parse")
	for variant: Dictionary in TreeSpecies.TREE_VARIANTS:
		var species: String = variant.species.bark
		var material: ShaderMaterial = library.bark_materials[species]
		var tree: Dictionary = library.trees[variant.name]
		_check(material.shader == shader, variant.name + " bark material")
		for uniform_name in ["bark_albedo", "bark_normal", "bark_roughness"]:
			var texture: Texture2D = material.get_shader_parameter(uniform_name)
			_check(texture and texture.resource_path.contains(VegetationLibrary.BARK_TEXTURES[species]),
				variant.name + " missing " + uniform_name)
		_check(material.get_shader_parameter("weathering") == library.bark_materials.oak.get_shader_parameter("bark_albedo"),
			variant.name + " missing wide fissures")
		var cut := CutTrunk.new(tree)
		var reference := _mapping(tree.near, material)
		for mesh: Mesh in [tree.far, tree.woods_near, tree.woods_far, cut.crown,
				cut.section(0.8, [], true), cut.section(0.8, [], false)]:
			var mapping := _mapping(mesh, material)
			_check(reference.is_equal_approx(mapping), variant.name + " bark phase or scale changed")
		print(variant.name, " repeats, metres per UV, phase ", reference)
	quit(1 if _failed else 0)


func _mapping(mesh: Mesh, material: ShaderMaterial) -> Vector3:
	_check(mesh.surface_get_material(0) == material, "Lost bark PBR material")
	var arrays := mesh.surface_get_arrays(0)
	var data: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	var phase: float = arrays[Mesh.ARRAY_COLOR][0].b
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var seam := 1
	while seam < uv.size() and uv[seam].x > 0:
		seam += 1
	_check(data[0] >= 1.0 and data[1] > 0.0, "Missing circumference")
	_check(is_equal_approx(uv[seam - 1].x, data[0]), "Open bark seam")
	return Vector3(data[0], data[1], phase)


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true
