extends SceneTree
## Check the mesh inputs used to keep bark seams closed across distance
## changes and when a batched tree becomes a cuttable tree.

const Roots := preload("res://scripts/highroad/highroad_roots.gd")

var _failed := false


func _initialize() -> void:
	var library := VegetationLibrary.new()
	library.generate_now()
	var shader := preload("res://assets/shaders/bark.gdshader")
	_check(not shader.get_shader_uniform_list().is_empty(), "Bark shader did not parse")
	_check(not Roots.ROOT.get_shader_uniform_list().is_empty(), "Root shader did not parse")
	for kind in TreeSpecies.TREE_VARIANTS.size():
		var variant: Dictionary = TreeSpecies.TREE_VARIANTS[kind]
		var species: String = variant.species.bark
		var material: ShaderMaterial = library.bark_materials[species]
		var tree: Dictionary = library.trees[variant.name]
		_check(material.shader == shader, variant.name + " bark material")
		for uniform_name in ["bark_albedo", "bark_normal", "bark_roughness", "bark_relief"]:
			var texture: Texture2D = material.get_shader_parameter(uniform_name)
			_check(texture and texture.resource_path.contains(VegetationLibrary.BARK_TEXTURES[species]),
				variant.name + " missing " + uniform_name)
		_check(material.get_shader_parameter("weathering") == library.bark_materials.oak.get_shader_parameter("bark_albedo"),
			variant.name + " missing wide fissures")
		var depth: float = material.get_shader_parameter("bark_depth")
		_check(depth > 0.0 and depth < 0.025, variant.name + " relief out of scale")
		if species in Roots.SPECIES:
			_check_root(tree, kind, material)
		var cut := CutTrunk.new(tree)
		var reference := _mapping(tree.near, material)
		for mesh: Mesh in [tree.far, tree.woods_near, tree.woods_far, cut.crown,
				cut.section(0.8, [], true), cut.section(0.8, [], false)]:
			var mapping := _mapping(mesh, material)
			_check(reference.is_equal_approx(mapping), variant.name + " bark phase or scale changed")
		print(variant.name, " repeats, metres per UV, phase ", reference)
	quit(1 if _failed else 0)


func _check_root(tree: Dictionary, kind: int, trunk: ShaderMaterial) -> void:
	var roots := Roots.new()
	var host := Node3D.new()
	var x := HighroadPlan.road_x(200.0) + 8.0
	var foot := Vector3(x, HighroadTerrain.visual_height(x, 200.0), 200.0)
	roots.grow(Transform3D(Basis.IDENTITY, foot), tree, tree.trunk_radius, kind, 8.0, false)
	roots.finish(host)
	if not host.get_child_count():
		_check(false, "No fitted roots generated")
		host.free()
		return
	var buttress := host.get_child(0) as MeshInstance3D
	var material: ShaderMaterial = buttress.mesh.surface_get_material(0)
	_check(material.shader == Roots.ROOT, "Missing root bark shader")
	for parameter in ["bark_albedo", "bark_normal", "bark_relief", "bark_depth"]:
		_check(material.get_shader_parameter(parameter) == trunk.get_shader_parameter(parameter),
			"Root and trunk differ in " + parameter)
	host.free()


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
