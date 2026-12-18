extends SceneTree
## Ensure the same scanned leaf detail reaches every mesh distance.

var _failed := false


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _initialize() -> void:
	var library := VegetationLibrary.new()
	library.generate_now()
	var textures := {}
	for variant: Dictionary in TreeSpecies.TREE_VARIANTS + TreeSpecies.BUSH_VARIANTS:
		var name: String = variant.name
		var plant: Dictionary = library.trees.get(name, library.bushes.get(name))
		var species: String = variant.species.leaf
		var material: ShaderMaterial = library.leaf_materials[species]
		for key: String in ["near", "far", "woods_near", "woods_far"]:
			if plant.has(key):
				var mesh: ArrayMesh = plant[key]
				_check(mesh.surface_get_material(1) == material, name + " " + key + " missing leaf material")
		if textures.has(species):
			continue
		var leaves: Texture2D = material.get_shader_parameter("leaf_texture")
		var normals: Texture2D = material.get_shader_parameter("leaf_normal")
		_check(leaves.resource_path.ends_with("leaf_cluster_" + species + ".png"), species + " wrong leaf")
		_check(normals.resource_path.ends_with("leaf_cluster_" + species + "_normal.png"), species + " wrong normals")
		_check(leaves.get_size() == normals.get_size() and leaves.get_width() >= 512, species + " texture detail")
		var image := leaves.get_image()
		_check(image.has_mipmaps(), species + " missing mipmaps")
		if image.is_compressed():
			image.decompress()
		var solid := 0
		for x in 64:
			for y in 64:
				var pixel := image.get_pixel((2 * x + 1) * image.get_width() / 128, (2 * y + 1) * image.get_height() / 128)
				if pixel.a >= 0.45:
					solid += 1
		_check(solid > 100 and solid < 3800, species + " invalid cutout coverage")
		textures[species] = solid
		print(species, " leaf size ", leaves.get_size(), ", alpha coverage ", solid / 4096.0)
	quit(1 if _failed else 0)
