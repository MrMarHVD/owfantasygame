extends SceneTree
## Verify the five render batches and their geometry without a display.

const TRIANGLE_BUDGET := {"fern": 90, "wood_sorrel": 130, "leaf_litter": 45, "bramble": 20, "plantain": 44}

var failed := false


func _init() -> void:
	var start := Time.get_ticks_usec()
	var clumps := ForestFlora.new().build_clumps()
	print("Generated in %d μs" % (Time.get_ticks_usec() - start))
	var library := VegetationLibrary.new()
	for species: String in ForestFlora.DISTANCES:
		var mesh: ArrayMesh = library.forest_plants[species]
		var material: ShaderMaterial = mesh.surface_get_material(0)
		var data := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var litter := species == "leaf_litter"
		var phase: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
		var details := 0
		print(species, " triangles ", indices.size() / 3, " ", mesh.get_aabb())
		_check(mesh.get_surface_count() == 1, species + ": Single surface")
		_check(vertices == clumps[species].surface_get_arrays(0)[Mesh.ARRAY_VERTEX], species + ": Identical clumps across sessions")
		_check(material.get_shader_parameter("leaves") == ForestFlora.ATLAS, species + ": Atlas assigned")
		_check(material.get_shader_parameter("fade_end") == ForestFlora.DISTANCES[species], species + ": Cull distance matches fade")
		_check(material.get_shader_parameter("fallen") == litter, species + ": Material wind setting")
		_check(indices.size() / 3 <= TRIANGLE_BUDGET[species], species + ": Triangle budget")
		_check(mesh.get_aabb().position.y < (0.01 if litter else -0.02), species + ": Grounded at the base")
		_check(mesh.get_aabb().end.y < (0.03 if litter else 0.9), species + ": Upper height limit")
		for i in vertices.size():
			_check(vertices[i].is_finite() and normals[i].is_normalized(), species + ": Finite vertices and unit normals")
			var uv: Vector2 = data[Mesh.ARRAY_TEX_UV][i]
			_check(uv.is_equal_approx(uv.clampf(0.0, 1.0)), species + ": UV inside atlas")
			if litter or vertices[i].y < 0:
				_check(data[Mesh.ARRAY_TEX_UV2][i].y == 0.0, species + ": No wind below ground or in litter")
		for i in range(0, indices.size(), 3):
			var a := indices[i]
			var b := indices[i + 1]
			var c := indices[i + 2]
			# Only isolated geometry can collapse independently at range.
			var close := phase[a].x >= ForestFlora.DETAIL
			_check(close == (phase[b].x >= ForestFlora.DETAIL) and close == (phase[c].x >= ForestFlora.DETAIL),
					species + ": Mixed visibility on one face")
			if close:
				details += 1
			var face := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
			_check(face.dot(normals[a] + normals[b] + normals[c]) > 0.0, species + ": Consistent winding and nondegenerate faces")
		if species in ["wood_sorrel", "plantain", "leaf_litter"]:
			_check(details > 0 and details * 6 < indices.size(), species + ": Missing detail or underlying plant")
	quit(1 if failed else 0)


func _check(condition: bool, description: String) -> void:
	if not condition:
		push_error(description)
		failed = true
