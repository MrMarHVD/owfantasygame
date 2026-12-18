extends SceneTree
## godot --headless --path . -s res://tests/forest_billboards.gd
## Check the actual imported mip chain and the UVs used by distant_tree.

var _failed := false


func _initialize() -> void:
	var distant := DistantTrees.new()
	var bounds: PackedVector4Array = distant._material.get_shader_parameter("cell_bounds")
	var texture: Texture2D = distant._material.get_shader_parameter("atlas")
	var atlas := texture.get_image()
	var mesh := distant._mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = mesh[Mesh.ARRAY_TEX_UV]
	_check(bounds.size() == TreeSpecies.TREE_VARIANTS.size(), "Missing tree crop")
	_check(atlas.get_size() == Vector2i(2048, 1024) and atlas.get_mipmap_count() >= 7, "Missing atlas detail")
	var broadleaf := 0.0
	for i in bounds.size():
		var box := bounds[i]
		if TreeSpecies.TREE_VARIANTS[i].species.leaf != "conifer":
			broadleaf += (box.z - box.x) * (box.w - box.y)
		# The shader assumes this relation between UV and local position.
		for j in vertices.size():
			var uv := uvs[j]
			var crop := Vector2(lerpf(box.x, box.z, uv.x), lerpf(box.y, box.w, uv.y))
			var p := Vector2(vertices[j].x, vertices[j].y) + (crop - uv) * Vector2(24, -24)
			_check(p.is_equal_approx(Vector2(crop.x * 24 - 12, 22 - crop.y * 24)), "Billboard origin shifted")
	print("Mean deciduous billboard area %.1f%% of original" % (100 * broadleaf / 6))
	_check(broadleaf < 0.4 * 6, "Excess transparent area")

	var pixels := atlas.get_data()
	for level in 7:
		var data := pixels.slice(atlas.get_mipmap_offset(level), atlas.get_mipmap_offset(level + 1))
		var mip := Image.create_from_data(atlas.get_width() >> level, atlas.get_height() >> level,
				false, atlas.get_format(), data)
		var size := mip.get_width() >> 2
		for i in bounds.size():
			var start := Vector2i(i % 4, i >> 2) * size
			var kept := 0
			var clipped := 0
			var box := bounds[i]
			for y in size:
				for x in size:
					if mip.get_pixel(start.x + x, start.y + y).a < 0.32:
						continue
					kept += 1
					var uv := Vector2(x + 0.5, y + 0.5) / size
					if uv.x < box.x or uv.y < box.y or uv.x > box.z or uv.y > box.w:
						clipped += 1
			_check(kept > 0 and clipped == 0, "Empty or clipped tree %d in mip %d" % [i, level])
	quit(1 if _failed else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true
