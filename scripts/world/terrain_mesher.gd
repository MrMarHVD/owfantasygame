class_name TerrainMesher
extends RefCounted
## Pure, thread-safe terrain mesh/collision data generation from WorldGen.
## Every node mesh is a (cells + 1)^2 vertex grid plus a skirt ring hanging
## below its border, which hides cracks between neighbours of different LOD.
## Only cave entrances require a cut in the shared index buffer.


## A lowered heightfield alone would fold up across the tunnel at its
## far end. Leave an opening under the overhang instead. All cuts are
## internal to one leaf and leave the shared edge and skirt untouched.
const HALF_WIDTH := 3
const DEPTH := 13


## Vertex arrays for a square terrain node with its local origin at
## (origin_x, 0, origin_z), side length `size` and `cells` quads per side.
## Returns an Array ready for ArrayMesh.add_surface_from_arrays (indices
## included). COLOR.rgb = moisture, dirt, canopy (TerrainSurface).
## COLOR.a = height relative to lake level (±2 m), or road distance on the atlas.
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

	# Detailed leaves match the physical terrain metre for metre. Keep the
	# shared coarse grids intact beyond the streamed landmark distance.
	if size == WorldGen.CHUNK_SIZE and cell_size == 1.0:
		var coord := WorldGen.chunk_coord_for(Vector3(origin_x, 0, origin_z))
		var cave := CaveSites.site(coord)
		if not cave.is_empty():
			var mouth := Vector2i(cave.center - Vector2(origin_x, origin_z))
			if _fits(mouth, cells):
				_lower_threshold(heights, row, mouth + Vector2i.ONE)
				indices = _open_entrance(indices, cells, mouth)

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
	var lakes := WorldGen.lakes_in_rect(bounds)
	var water := PackedVector2Array()
	if WorldGen.atlas and not lakes.is_empty():
		water.resize(total)
	for lake in lakes:
		_paint_basin(lake, bounds.position, cell_size, cells, vertices, colors, water)

	# Skirt vertices: copies of the border vertices pushed straight down.
	var skirt_depth := cell_size * 2.0 + 1.0
	var border := border_vertex_indices(cells)
	for i in border.size():
		var source := border[i]
		var skirt_index := grid_vertex_count + i
		vertices[skirt_index] = vertices[source] - Vector3(0.0, skirt_depth, 0.0)
		normals[skirt_index] = normals[source]
		colors[skirt_index] = colors[source]
		if not water.is_empty():
			water[skirt_index] = water[source]

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	if not water.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = water
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## A coarse terrain tile can contain several lakes. Only visit the grid
## points in each basin, reusing the terrain elevations already sampled.
## Encoding signed height lets the shader intersect a sloping triangle at
## the waterline, with centimetre-scale accuracy in the RGBA8 mesh.
static func _paint_basin(lake: Dictionary, origin: Vector2, step: float, cells: int,
		vertices: PackedVector3Array, colors: PackedColorArray, water: PackedVector2Array) -> void:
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
				var height := vertices[index].y - level
				if water.is_empty():
					colors[index].a = clampf(height * .25 + .5, 0., 1.)
				else:
					# Atlas alpha already stores the road. Zero UV means dry land.
					water[index] = Vector2(clampf(2. - height, 0., 4.), 0.)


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


static func _fits(mouth: Vector2i, cells: int) -> bool:
	return mouth.x > HALF_WIDTH and mouth.x < cells - HALF_WIDTH \
			and mouth.y > DEPTH and mouth.y < cells - 1


static func _lower_threshold(heights: PackedFloat32Array, row: int, mouth: Vector2i) -> void:
	var index := mouth.x + row * mouth.y
	var level := heights[index]
	for x in range(-HALF_WIDTH, HALF_WIDTH + 1):
		heights[index + x] = minf(heights[index + x], level - 0.35)
		heights[index + row + x] = minf(heights[index + row + x], level)


static func _open_entrance(indices: PackedInt32Array, cells: int, mouth: Vector2i) -> PackedInt32Array:
	var cut := PackedInt32Array()
	var cursor := 0
	for z in range(mouth.y - DEPTH, mouth.y):
		var start := (z * cells + mouth.x - HALF_WIDTH) * 6
		cut.append_array(indices.slice(cursor, start))
		cursor = start + HALF_WIDTH * 2 * 6
	cut.append_array(indices.slice(cursor))
	return cut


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
	if spacing == 1.0:
		var cave := CaveSites.site(coord)
		if not cave.is_empty():
			var mouth := Vector2i(cave.center - Vector2(origin.x, origin.z))
			_lower_threshold(heights, samples_per_side, mouth)
			# NaN removes all adjoining faces, so inset the samples one
			# metre from the desired rim. No NaNs reach render vertices.
			for z in range(mouth.y - DEPTH + 1, mouth.y):
				for x in range(mouth.x - HALF_WIDTH + 1, mouth.x + HALF_WIDTH):
					heights[z * samples_per_side + x] = NAN
	return heights


## A sparse, scene-local displacement field per damaged leaf. Keep a one-metre
## apron so the central-difference normals agree on both sides of a seam.
## Applied on the main thread, after any cave cuts and worker generation.
class Excavation:
	const Profile := preload("res://scripts/world/blast_crater.gd")
	const SIDE := int(WorldGen.CHUNK_SIZE)
	const ROW := SIDE + 1
	var _depth: Dictionary[Vector2i, float] = {}
	var _affected: Dictionary[Vector2i, bool] = {}

	func stamp(center: Vector2, radius: float) -> bool:
		var first := Vector2i((center - Vector2.ONE * radius).ceil()).max(-Vector2i.ONE)
		var last := Vector2i((center + Vector2.ONE * radius).floor()).min(Vector2i.ONE * ROW)
		var changed := false
		for z in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var p := Vector2i(x, z)
				var cut := Profile.depth(Vector2(p) - center, radius)
				if cut <= _depth.get(p, 0.0):
					continue
				_depth[p] = cut
				for vertex in [p, p + Vector2i.LEFT, p + Vector2i.RIGHT, p + Vector2i.UP, p + Vector2i.DOWN]:
					if vertex.x >= 0 and vertex.y >= 0 and vertex.x <= SIDE and vertex.y <= SIDE:
						_affected[vertex] = true
						changed = true
		return changed

	func heights(source: PackedFloat32Array) -> PackedFloat32Array:
		var result := source.duplicate()
		for p: Vector2i in _affected:
			result[p.y * ROW + p.x] -= _depth.get(p, 0.0)
		return result

	func surface(source: Array) -> Array:
		var arrays := source.duplicate()
		var vertices: PackedVector3Array = source[Mesh.ARRAY_VERTEX].duplicate()
		var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL].duplicate()
		var colors: PackedColorArray = source[Mesh.ARRAY_COLOR].duplicate()
		var water := PackedVector2Array()
		if source[Mesh.ARRAY_TEX_UV] != null:
			water = source[Mesh.ARRAY_TEX_UV].duplicate()
		for p: Vector2i in _affected:
			var i := p.y * ROW + p.x
			# Recover the original height differences before adding the cut.
			var slope := normals[i] * (2.0 / normals[i].y)
			slope.x += _depth.get(p + Vector2i.RIGHT, 0.0) - _depth.get(p + Vector2i.LEFT, 0.0)
			slope.z += _depth.get(p + Vector2i.DOWN, 0.0) - _depth.get(p + Vector2i.UP, 0.0)
			normals[i] = slope.normalized()
			var cut: float = _depth.get(p, 0.0)
			vertices[i].y -= cut
			# Strip grass and gravel to expose damp, rough subsoil.
			var bare := smoothstep(0.0, 0.12, cut)
			colors[i].g = maxf(colors[i].g, bare)
			colors[i].r = maxf(colors[i].r, smoothstep(0.1, 1.5, cut))
			if WorldGen.atlas:
				colors[i].a = maxf(colors[i].a, bare)
				if not water.is_empty() and water[i].x > 0.0:
					water[i].x = minf(4.0, water[i].x + cut)
			elif colors[i].a < 1.0:
				colors[i].a = maxf(0.0, colors[i].a - cut * 0.25)
		var border := TerrainMesher.border_vertex_indices(SIDE)
		for j in border.size():
			var i := border[j]
			var skirt := ROW * ROW + j
			vertices[skirt] = vertices[i] - Vector3.UP * 3.0
			normals[skirt] = normals[i]
			colors[skirt] = colors[i]
			if not water.is_empty():
				water[skirt] = water[i]
		# Jolt's heightmap splits every quad from top right to bottom left.
		# A checkerboard diagonal through a steep cut can miss by 15 cm.
		# Traverse actual quads so omitted cave entrances remain open.
		var indices: PackedInt32Array = source[Mesh.ARRAY_INDEX].duplicate()
		var skirt_indices := 4 * SIDE * 12
		for offset in range(0, indices.size() - skirt_indices, 6):
			var corner := indices[offset]
			if indices[offset + 2] == corner + ROW:
				continue
			@warning_ignore("integer_division")
			var cell := Vector2i(corner % ROW, corner / ROW)
			if not _affected.has(cell) and not _depth.has(cell + Vector2i.ONE):
				continue
			indices[offset + 2] = corner + ROW
			indices[offset + 3] = corner + 1
		arrays[Mesh.ARRAY_INDEX] = indices
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		if not water.is_empty():
			arrays[Mesh.ARRAY_TEX_UV] = water
		return arrays
