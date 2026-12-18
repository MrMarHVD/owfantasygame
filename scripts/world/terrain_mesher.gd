class_name TerrainMesher
extends RefCounted
## Pure, thread-safe terrain mesh/collision data generation from WorldGen.
## Every node mesh is a (cells + 1)^2 vertex grid plus a skirt ring hanging
## below its border, which hides cracks between neighbours of different LOD.
## All nodes share one index buffer (see build_indices).


## Vertex arrays for a square terrain node with its local origin at
## (origin_x, 0, origin_z), side length `size` and `cells` quads per side.
## Returns an Array ready for ArrayMesh.add_surface_from_arrays (indices
## included). COLOR.rgb = moisture, dirt, canopy (TerrainSurface).
## COLOR.a = height relative to lake level, saturated outside ±2 m.
static func build_node_arrays(origin_x: float, origin_z: float, size: float, cells: int, indices: PackedInt32Array) -> Array:
	var cell_size := size / cells
	var row := cells + 3  # One extra sample on each side for normals.
	var sampler := WorldGen.HeightSampler.new()
	var heights := PackedFloat32Array()
	heights.resize(row * row)
	for gz in row:
		var world_z := origin_z + (gz - 1) * cell_size
		for gx in row:
			var world_x := origin_x + (gx - 1) * cell_size
			heights[gz * row + gx] = sampler.get_height(world_x, world_z)

	var clearings := WorldGen.ClearingSampler.new()
	var grid_row := cells + 1
	var grid_vertex_count := grid_row * grid_row
	var skirt_vertex_count := grid_row * 4
	var total := grid_vertex_count + skirt_vertex_count
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	vertices.resize(total)
	normals.resize(total)
	colors.resize(total)

	for z in grid_row:
		for x in grid_row:
			var sample_index := (z + 1) * row + (x + 1)
			var height := heights[sample_index]
			var height_left := heights[sample_index - 1]
			var height_right := heights[sample_index + 1]
			var height_back := heights[sample_index - row]
			var height_front := heights[sample_index + row]
			var normal := Vector3(height_left - height_right, 2.0 * cell_size, height_back - height_front).normalized()
			var local_x := x * cell_size
			var local_z := z * cell_size
			var world_x := origin_x + local_x
			var world_z := origin_z + local_z
			var vertex_index := z * grid_row + x
			vertices[vertex_index] = Vector3(local_x, height, local_z)
			normals[vertex_index] = normal
			colors[vertex_index] = TerrainSurface.get_cover(world_x, world_z, clearings)

	# Ocean height is uniform. Only lake banks need a local waterline.
	var bounds := Rect2(origin_x, origin_z, size, size)
	for lake in WorldGen.lakes_in_rect(bounds):
		_paint_basin(lake, bounds.position, cell_size, cells, vertices, colors)

	# Skirt vertices: copies of the border vertices pushed straight down.
	var skirt_depth := cell_size * 2.0 + 1.0
	var border := border_vertex_indices(cells)
	for i in border.size():
		var source := border[i]
		var skirt_index := grid_vertex_count + i
		vertices[skirt_index] = vertices[source] - Vector3(0.0, skirt_depth, 0.0)
		normals[skirt_index] = normals[source]
		colors[skirt_index] = colors[source]

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## A coarse terrain tile can contain several lakes. Only visit the grid
## points in each basin, reusing the terrain elevations already sampled.
## Encoding signed height lets the shader intersect a sloping triangle at
## the waterline, with centimetre-scale accuracy in the RGBA8 mesh.
static func _paint_basin(lake: Dictionary, origin: Vector2, step: float, cells: int,
		vertices: PackedVector3Array, colors: PackedColorArray) -> void:
	var center: Vector2 = lake.center - origin
	var radius: float = lake.radius
	var level: float = lake.level
	var start := Vector2i(((center - Vector2.ONE * radius) / step).ceil()).max(Vector2i.ZERO)
	var end := Vector2i(((center + Vector2.ONE * radius) / step).floor()).min(Vector2i(cells, cells))
	for z in range(start.y, end.y + 1):
		var dz := z * step - center.y
		for x in range(start.x, end.x + 1):
			var dx := x * step - center.x
			if dx * dx + dz * dz <= radius * radius:
				var index := z * (cells + 1) + x
				colors[index].a = clampf((vertices[index].y - level) * 0.25 + 0.5, 0.0, 1.0)


## Grid indices of the border, as four edges of (cells + 1) vertices each:
## north (z = 0), south (z = cells), west (x = 0), east (x = cells).
static func border_vertex_indices(cells: int) -> PackedInt32Array:
	var grid_row := cells + 1
	var result := PackedInt32Array()
	for x in grid_row:
		result.append(x)
	for x in grid_row:
		result.append(cells * grid_row + x)
	for z in grid_row:
		result.append(z * grid_row)
	for z in grid_row:
		result.append(z * grid_row + cells)
	return result


## Shared index buffer for every node with `cells` quads per side.
## Godot treats clockwise triangles as front-facing.
static func build_indices(cells: int) -> PackedInt32Array:
	var grid_row := cells + 1
	var indices := PackedInt32Array()
	for z in cells:
		for x in cells:
			var top_left := z * grid_row + x
			var top_right := top_left + 1
			var bottom_left := top_left + grid_row
			var bottom_right := bottom_left + 1
			# Alternate the diagonal for a less directional look.
			if (x + z) % 2 == 0:
				indices.append_array([top_left, top_right, bottom_left, top_right, bottom_right, bottom_left])
			else:
				indices.append_array([top_left, top_right, bottom_right, top_left, bottom_right, bottom_left])

	# Skirts are emitted with both windings so they are visible from any side.
	var grid_vertex_count := grid_row * grid_row
	var border := border_vertex_indices(cells)
	for edge in 4:
		for i in cells:
			var border_offset := edge * grid_row + i
			var top_a := border[border_offset]
			var top_b := border[border_offset + 1]
			var low_a := grid_vertex_count + border_offset
			var low_b := low_a + 1
			indices.append_array([top_a, top_b, low_a, top_b, low_b, low_a])
			indices.append_array([top_a, low_a, top_b, top_b, low_a, low_b])
	return indices


## Heights for a HeightMapShape3D covering one chunk at 1 sample per metre.
## Row-major, (samples_per_side)^2 values starting at the chunk origin.
static func build_collision_heights(coord: Vector2i, samples_per_side: int) -> PackedFloat32Array:
	var origin := WorldGen.chunk_origin(coord)
	var spacing := WorldGen.CHUNK_SIZE / (samples_per_side - 1)
	var sampler := WorldGen.HeightSampler.new()
	var heights := PackedFloat32Array()
	heights.resize(samples_per_side * samples_per_side)
	for z in samples_per_side:
		for x in samples_per_side:
			heights[z * samples_per_side + x] = sampler.get_height(origin.x + x * spacing, origin.z + z * spacing)
	return heights
