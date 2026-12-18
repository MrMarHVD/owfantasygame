class_name FloraGenerator
extends RefCounted
## Procedural wildflower clump meshes: each clump is a small patch of stems
## with leaves and a vertex-coloured flower head per stem. Clumps are
## scattered as MultiMesh instances to form drifts.
##
## Wind data for `foliage_flower.gdshader`: UV2.x = bend metres,
## UV2.y = sway weight, UV.x = phase.

## Flower species: petal colour, centre colour, petal count, head radius,
## stem height range, flowers per clump.
const SPECIES := {
	"daisy": {"petal": Color(0.95, 0.95, 0.9), "center": Color(0.95, 0.75, 0.1), "petals": 14,
		"head_radius": 0.032, "petal_width": 0.35, "height": Vector2(0.28, 0.45), "count": 24, "cup": 0.05},
	"buttercup": {"petal": Color(1.0, 0.82, 0.05), "center": Color(0.85, 0.7, 0.1), "petals": 5,
		"head_radius": 0.024, "petal_width": 0.9, "height": Vector2(0.25, 0.42), "count": 30, "cup": 0.35},
	"cornflower": {"petal": Color(0.22, 0.35, 0.95), "center": Color(0.25, 0.2, 0.55), "petals": 8,
		"head_radius": 0.024, "petal_width": 0.7, "height": Vector2(0.35, 0.55), "count": 18, "cup": 0.15},
	"poppy": {"petal": Color(0.82, 0.05, 0.03), "center": Color(0.08, 0.06, 0.05), "petals": 4,
		"head_radius": 0.038, "petal_width": 1.3, "height": Vector2(0.4, 0.62), "count": 20, "cup": 0.4},
	"campion": {"petal": Color(0.92, 0.35, 0.62), "center": Color(0.95, 0.75, 0.85), "petals": 5,
		"head_radius": 0.022, "petal_width": 0.9, "height": Vector2(0.3, 0.5), "count": 20, "cup": 0.1},
	"knapweed": {"petal": Color(0.62, 0.25, 0.7), "center": Color(0.45, 0.2, 0.45), "petals": 12,
		"head_radius": 0.02, "petal_width": 0.5, "height": Vector2(0.45, 0.7), "count": 10, "cup": 0.5},
}
const STEM_COLOR := Color(0.2, 0.32, 0.1)
const LEAF_COLOR := Color(0.17, 0.3, 0.08)
const CLUMP_RADIUS := 0.45
## Forward+ switches the whole batch when 25 mm at its nearest bound is
## under a pixel (about 21 m at 1080p, 65° vertical FOV).
const LOD_EDGE := 0.025


static func build_flower_clumps(material: Material) -> Dictionary:
	var clumps := {}
	var seed_value := 9000
	for species_name: String in SPECIES:
		seed_value += 17
		clumps[species_name] = build_clump(SPECIES[species_name], seed_value, material)
	return clumps


static func build_clump(species: Dictionary, seed_value: int, material: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var surface := TreeGenerator.SurfaceArrays.new()
	var distant := PackedInt32Array()
	var count: int = species["count"]
	for flower_index in count:
		var radius := CLUMP_RADIUS * sqrt(rng.randf())
		var angle := rng.randf() * TAU
		var base := Vector3(cos(angle) * radius, -0.02, sin(angle) * radius)
		var height_range: Vector2 = species["height"]
		var height := rng.randf_range(height_range.x, height_range.y)
		var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * 0.12
		var top := base + (Vector3.UP + lean).normalized() * height
		var phase := rng.randf()
		var stem := surface.indices.size()
		_add_stem(surface, base, top, phase, height)
		distant.append_array(surface.indices.slice(stem))
		for leaf_index in 2:
			var leaf := surface.vertices.size()
			_add_leaf(surface, rng, base, height, phase)
			distant.append_array([leaf, leaf + 2, leaf + 3, leaf + 2, leaf + 4, leaf + 3])
		var head_normal := (Vector3.UP + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * 0.45).normalized()
		var head := surface.vertices.size()
		_add_head(surface, rng, species, top, head_normal, phase, height)
		_distant_head(distant, head, species)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface.to_mesh_arrays(), [], {LOD_EDGE: distant})
	mesh.surface_set_material(0, material)
	return mesh


## Reuse the original vertex colours and wind weights. Thin petals leave
## more space between tips, so pull the outline inward to their shoulders.
static func _distant_head(indices: PackedInt32Array, first: int, species: Dictionary) -> void:
	var petals: int = species["petals"]
	var width: float = species["petal_width"]
	var hub := first + 4 * petals
	var step := 2 if petals >= 8 else 1
	var rim := PackedInt32Array()
	for i in range(0, petals, step):
		var start := first + i * 4
		if width > 1.0:
			# On poppies the broad shoulders extend past the petal tips.
			rim.append_array([start + 1, start + 3])
		elif width >= 0.7 or i == 0 or (width >= 0.5 and i % (2 * step) == 0):
			rim.append(start + 3)
		else:
			rim.append(start + 2)
	# A fan entirely centred on the hub would spread the contrasting
	# centre colour over a third of every petal. Limit it to one sector.
	var left := (rim.size() - 1) / 2
	var right := rim.size() / 2 + 1
	if width > 1.0:
		# The rim starts one vertex earlier with the extra shoulders.
		left += 1
	if width < 0.5 and rim.size() >= 6:
		# A daisy has a proportionally larger visible centre.
		left -= 1
		right += 1
	indices.append_array([hub, first, rim[left], hub, rim[right], first])
	for i in rim.size():
		var pivot := hub if i >= left and i < right else first
		indices.append_array([pivot, rim[i], rim[(i + 1) % rim.size()]])


static func _wind_uv2(position: Vector3) -> Vector2:
	var height := maxf(position.y, 0.0)
	return Vector2(height * height * 0.25, clampf(height * 1.6, 0.0, 1.0))


static func _add_vertex(surface: TreeGenerator.SurfaceArrays, position: Vector3, normal: Vector3, color: Color, phase: float) -> int:
	# Colours above are authored in sRGB; the shader expects linear albedo.
	return surface.add_vertex(position, normal, Vector3.RIGHT, Vector2(phase, 0.0), _wind_uv2(position), color.srgb_to_linear())


## Two crossed thin quads.
static func _add_stem(surface: TreeGenerator.SurfaceArrays, base: Vector3, top: Vector3, phase: float, height: float) -> void:
	var width := 0.0035
	for side in [Vector3.RIGHT, Vector3.BACK]:
		var offset: Vector3 = side * width
		var normal: Vector3 = side.cross(Vector3.UP)
		var first := surface.vertices.size()
		_add_vertex(surface, base - offset, normal, Color(STEM_COLOR, 0.6), phase)
		_add_vertex(surface, base + offset, normal, Color(STEM_COLOR, 0.6), phase)
		_add_vertex(surface, top - offset * 0.6, normal, Color(STEM_COLOR, 1.0), phase)
		_add_vertex(surface, top + offset * 0.6, normal, Color(STEM_COLOR, 1.0), phase)
		surface.indices.append_array([first, first + 2, first + 3, first, first + 3, first + 1])


## A narrow, arching basal leaf.
static func _add_leaf(surface: TreeGenerator.SurfaceArrays, rng: RandomNumberGenerator, base: Vector3, height: float, phase: float) -> void:
	var direction_angle := rng.randf() * TAU
	var outward := Vector3(cos(direction_angle), 0, sin(direction_angle))
	var side := outward.cross(Vector3.UP)
	var length := height * rng.randf_range(0.25, 0.4)
	var width := length * 0.08
	var points := [base, base + outward * length * 0.4 + Vector3.UP * length * 0.5, base + outward * length * 0.9 + Vector3.UP * length * 0.35]
	var widths := [width * 0.5, width, 0.0]
	var first := surface.vertices.size()
	for index in 3:
		var normal := (Vector3.UP + outward * 0.3).normalized()
		var color := Color(LEAF_COLOR * rng.randf_range(0.85, 1.1), lerpf(0.5, 0.9, index / 2.0))
		color.a = lerpf(0.5, 0.9, index / 2.0)
		_add_vertex(surface, points[index] - side * widths[index], normal, color, phase)
		_add_vertex(surface, points[index] + side * widths[index], normal, color, phase)
	for index in 2:
		var a := first + index * 2
		surface.indices.append_array([a, a + 2, a + 3, a, a + 3, a + 1])


## Petal ring around a small raised centre, slightly cupped.
static func _add_head(surface: TreeGenerator.SurfaceArrays, rng: RandomNumberGenerator, species: Dictionary,
		center: Vector3, normal: Vector3, phase: float, height: float) -> void:
	var petal_count: int = species["petals"]
	var head_radius: float = species["head_radius"] * rng.randf_range(0.85, 1.2) * 1.6
	var petal_width: float = species["petal_width"]
	var cup: float = species["cup"]
	var petal_color: Color = species["petal"]
	var center_color: Color = species["center"]
	var brightness := rng.randf_range(0.9, 1.05)
	var tangent := TreeGenerator._perpendicular(normal)
	var bitangent := normal.cross(tangent)
	var center_radius := head_radius * 0.28
	var angle_offset := rng.randf() * TAU
	for petal in petal_count:
		var angle := angle_offset + TAU * petal / petal_count
		var direction := tangent * cos(angle) + bitangent * sin(angle)
		var side := normal.cross(direction)
		var half_width := head_radius * petal_width * PI / petal_count
		var inner := center + direction * center_radius * 0.6
		var middle := center + direction * head_radius * 0.6 + normal * head_radius * cup * 0.5
		var tip := center + direction * head_radius + normal * head_radius * cup
		var petal_normal := (normal + direction * 0.25).normalized()
		var color := Color(petal_color * brightness, 1.0)
		var first := surface.vertices.size()
		_add_vertex(surface, inner, petal_normal, color, phase)
		_add_vertex(surface, middle - side * half_width, petal_normal, color, phase)
		_add_vertex(surface, middle + side * half_width, petal_normal, color, phase)
		_add_vertex(surface, tip, petal_normal, color, phase)
		surface.indices.append_array([first, first + 1, first + 3, first, first + 3, first + 2])
	# Centre: a small raised fan.
	var hub := surface.vertices.size()
	_add_vertex(surface, center + normal * head_radius * 0.18, normal, Color(center_color, 1.0), phase)
	var ring_count := 6
	for index in ring_count:
		var angle := TAU * index / ring_count
		var direction := tangent * cos(angle) + bitangent * sin(angle)
		_add_vertex(surface, center + direction * center_radius + normal * 0.002, (normal + direction * 0.5).normalized(), Color(center_color * 0.8, 1.0), phase)
	for index in ring_count:
		surface.indices.append_array([hub, hub + 1 + index, hub + 1 + (index + 1) % ring_count])
