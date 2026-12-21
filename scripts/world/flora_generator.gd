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
	"cornflower": {"notch": 0.13, "petal": Color(0.22, 0.35, 0.95), "center": Color(0.25, 0.2, 0.55), "petals": 8,
		"head_radius": 0.024, "petal_width": 0.7, "height": Vector2(0.35, 0.55), "count": 18, "cup": 0.15},
	"poppy": {"petal": Color(0.82, 0.05, 0.03), "center": Color(0.08, 0.06, 0.05), "petals": 4,
		"head_radius": 0.038, "petal_width": 1.3, "height": Vector2(0.4, 0.62), "count": 20, "cup": 0.4},
	"campion": {"notch": 0.23, "petal": Color(0.92, 0.35, 0.62), "center": Color(0.95, 0.75, 0.85), "petals": 5,
		"head_radius": 0.022, "petal_width": 0.9, "height": Vector2(0.3, 0.5), "count": 20, "cup": 0.1},
	"knapweed": {"notch": 0.17, "petal": Color(0.62, 0.25, 0.7), "center": Color(0.45, 0.2, 0.45), "petals": 12,
		"head_radius": 0.02, "petal_width": 0.5, "height": Vector2(0.45, 0.7), "count": 10, "cup": 0.5},
}
const STEM_COLOR := Color(0.2, 0.32, 0.1)
const LEAF_COLOR := Color(0.17, 0.3, 0.08)
const CLUMP_RADIUS := 0.45
## Keep a single vertex buffer and wind phase across all index LODs.
## Field silhouettes add one five-vertex cup per bloom.
const MID_EDGE := 0.007
const LOD_EDGE := 0.025
const FIELD_EDGE := 0.065
const STEM_NODES := [0.0, 0.18, 0.34, 0.57, 1.0]
const LEAVES := 3
const LEAF_STEPS := 8
const LIP_STEPS := 12
const PETAL_VERTICES := 20 + LIP_STEPS + 1


class BloomArrays extends TreeGenerator.SurfaceArrays:
	var middle := PackedInt32Array()
	var distant := PackedInt32Array()


class FieldArrays extends BloomArrays:
	var field := PackedInt32Array()


static func build_flower_clumps(material: Material) -> Dictionary:
	var clumps := {}
	var seed_value := 9000
	for species_name: String in SPECIES:
		seed_value += 17
		clumps[species_name] = build_clump(SPECIES[species_name], seed_value, material)
	return clumps


static func build_clump(species: Dictionary, seed_value: int, material: Material, compact := false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var surface := FieldArrays.new()
	var count: int = 4 if compact else species.count
	var heights: Vector2 = species.height
	for i in count:
		var radius := .029 * i if compact else CLUMP_RADIUS * sqrt(rng.randf())
		var angle := i * TreeGenerator.GOLDEN_ANGLE if compact else rng.randf() * TAU
		var outward := Vector3.RIGHT.rotated(Vector3.UP, angle)
		var base := outward * radius + Vector3.DOWN * .028
		var height := rng.randf_range(heights.x, heights.y)
		var lean := .032 * i if compact else height * rng.randf_range(-.12, .17)
		var top := base + Vector3.UP * height + outward * lean
		var phase := rng.randf()
		var bow := outward.rotated(Vector3.UP, phase * TAU) * height * .045
		_add_stem(surface, base, top, phase, height, bow)
		for j in LEAVES:
			var t: float = STEM_NODES[j + 1]
			var node := base.lerp(top, t) + bow * sin(t * PI)
			_add_leaf(surface, rng, node, height * (1.0 - j * .17), phase, angle + j * TreeGenerator.GOLDEN_ANGLE)
		var tilt := outward.rotated(Vector3.UP, rng.randf_range(-.65, .65)) * rng.randf_range(.1, .75)
		_add_head(surface, rng, species, top, (Vector3.UP + tilt).normalized(), phase)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface.to_mesh_arrays(), [],
			{MID_EDGE: surface.middle, LOD_EDGE: surface.distant, FIELD_EDGE: surface.field})
	mesh.surface_set_material(0, material)
	return mesh


static func _wind_uv2(position: Vector3) -> Vector2:
	var height := maxf(position.y, 0.0)
	return Vector2(height * height * 0.25, clampf(height * 1.6, 0.0, 1.0))


static func _add_vertex(surface: TreeGenerator.SurfaceArrays, position: Vector3, normal: Vector3,
		color: Color, phase: float) -> int:
	return surface.add_vertex(position, normal, TreeGenerator._perpendicular(normal),
			Vector2(phase, 0.0), _wind_uv2(position), color.srgb_to_linear())


## Tapered stem with a ring at every leaf attachment.
static func _add_stem(surface: TreeGenerator.SurfaceArrays, base: Vector3, top: Vector3,
		phase: float, height: float, bow := Vector3.ZERO) -> void:
	var first := surface.vertices.size()
	for t: float in STEM_NODES:
		var center := base.lerp(top, t) + bow * sin(PI * t)
		var radius := clampf(height * .007, .002, .0035) * (1.0 - .49 * t)
		for j in 4:
			var axis := Vector3.RIGHT.rotated(Vector3.UP, j * PI * .5)
			var pigment := STEM_COLOR.lerp(Color(.50, .60, .22), .65 * t)
			var a := _add_vertex(surface, center + axis * radius, axis, Color(pigment, .54 + .46 * t), phase)
			if t > 0.0:
				var b := a + 1 if j < 3 else a - 3
				surface.indices.append_array([a - 4, a, b, a - 4, b, b - 4])
	if surface is BloomArrays:
		# Opposing rim vertices form two crossed strips at distance.
		var end := surface.vertices.size() - 4
		for i in 2:
			var a := first + i
			var b := first + 8 + i
			var c := end + i
			surface.middle.append_array([a, b, b + 2, a, b + 2, a + 2, b, c, c + 2, b, c + 2, b + 2])
			surface.distant.append_array([a, c, c + 2, a, c + 2, a + 2])
	if surface is FieldArrays:
		# A single tapered strip at field distance. Vary its orientation
		# across stems so an entire clump cannot turn edge-on together.
		var side := int(phase * 2.0) % 2
		var bottom := first + side
		var tip := surface.vertices.size() - 4 + side
		surface.field.append_array([bottom, tip, tip + 2, bottom, tip + 2, bottom + 2])


## Fold an arching leaf along its paler central vein.
static func _add_leaf(surface: TreeGenerator.SurfaceArrays, rng: RandomNumberGenerator, base: Vector3,
		height: float, phase: float, angle := 0.0) -> void:
	var outward := Vector3.RIGHT.rotated(Vector3.UP, angle + rng.randf_range(-.29, .29))
	if not surface is BloomArrays:
		outward = outward.rotated(Vector3.UP, rng.randf() * TAU)
	var side := outward.cross(Vector3.UP)
	var length := height * rng.randf_range(.25, .41)
	var twist := rng.randf_range(-.64, .64)
	var first := surface.vertices.size()
	var green := LEAF_COLOR.lerp(Color(.39, .53, .18), .32 + .4 * phase)
	for j in LEAF_STEPS:
		var t := float(j) / LEAF_STEPS
		var point := base + length * (outward * t + Vector3.UP * (t * .21 + .31 * sin(t * PI)))
		var across := side.rotated(outward, twist * t)
		var width := length * (.012 * (1.0 - t) + .102 * sin(t * PI))
		var normal := across.cross(outward + Vector3.UP * (.21 + .97 * cos(PI * t))).normalized()
		for k: int in [-1, 0, 1]:
			var p := point + across * (k * width) + normal * (.24 * absf(k) * width)
			var tint := green * (1.12 if k == 0 else .81 + .084 * sin(t * 9.0 + phase * 5.0))
			var a := _add_vertex(surface, p, (normal - across * (.29 * k)).normalized(), Color(tint, .58 + .4 * t), phase)
			if j > 0 and k != 1:
				surface.indices.append_array([a - 3, a, a + 1, a - 3, a + 1, a - 2])
	var tip := _add_vertex(surface, base + length * (outward + Vector3.UP * .21),
			(Vector3.UP + outward * .76).normalized(), green, phase)
	surface.indices.append_array([tip - 3, tip, tip - 2, tip - 2, tip, tip - 1])
	if surface is BloomArrays:
		var a := first + 1
		surface.middle.append_array([a, a + 5, a + 7, a + 5, a + 17, a + 19, a + 5, a + 19, a + 7, a + 17, tip, a + 19])
		surface.distant.append_array([a, a + 11, a + 13, a + 11, tip, a + 13])


## Use a common bend for the corolla so a gust cannot shear the stamens
## from the disk or pull the petals away from the tip of the stem.
static func _add_head(surface: BloomArrays, rng: RandomNumberGenerator, species: Dictionary,
		center: Vector3, normal: Vector3, phase: float) -> void:
	var first := surface.vertices.size()
	var first_triangle := surface.distant.size()
	var petals: int = species.petals
	var radius: float = species.head_radius * rng.randf_range(1.36, 1.86)
	var tangent := TreeGenerator._perpendicular(normal).rotated(normal, rng.randf() * TAU)
	for petal in petals:
		var angle := TAU * (petal + rng.randf_range(-.055, .055)) / petals
		var direction := tangent.rotated(normal, angle)
		var pigment: Color = species.petal * rng.randf_range(.92, 1.07)
		var cup: float = species.cup + rng.randf_range(-.08, .12)
		_petal(surface, species, center, normal, direction, radius * rng.randf_range(.92, 1.06),
				cup, pigment, phase)
	# Thin rays collapse to a scalloped rim once the space between them
	# falls below one pixel. Retain the gaps as a reduced outline.
	if petals >= 8:
		var hub := _add_vertex(surface, center, normal, species.petal, phase)
		var rim := PackedInt32Array()
		for i in petals:
			var start := first + PETAL_VERTICES * i
			if species.petal_width < .4:
				rim.append(start + (12 if i % 2 else 17))
			else:
				rim.append(start + (17 if i % 3 == 0 else 23))
		for i in petals:
			surface.distant.append_array([hub, rim[(i + 1) % petals], rim[i]])
	_disk(surface, center, normal, tangent, radius, species.center, phase)
	if surface is FieldArrays:
		_field_head(surface, first_triangle, center, normal, tangent, radius, species, phase)
	var wind := _wind_uv2(center)
	for i in range(first, surface.vertices.size()):
		surface.uv2s[i] = wind


## Once individual petals are subpixel, preserve the colour and surface
## area of each bloom with a cupped four-sided rim. Measure the existing
## distant corolla because the spacing and breadth vary across species.
static func _field_head(surface: FieldArrays, first: int, center: Vector3, normal: Vector3,
		tangent: Vector3, radius: float, species: Dictionary, phase: float) -> void:
	var area := 0.0
	for i in range(first, surface.distant.size(), 3):
		var a := surface.vertices[surface.distant[i]]
		var b := surface.vertices[surface.distant[i + 1]]
		var c := surface.vertices[surface.distant[i + 2]]
		area += (b - a).cross(c - a).length() * .5
	var lift: float = radius * species.cup
	# A square cup with half-width w has area 4w * sqrt(w² + lift²).
	var span := sqrt(sqrt(lift ** 4 + area * area * .25) - lift * lift)
	var pigment: Color = species.petal
	var hub := _add_vertex(surface, center, normal, pigment.lerp(species.center, .25), phase)
	for i in 4:
		var side := tangent.rotated(normal, i * TAU * .25)
		var point := center + side * span + normal * lift
		var tip := _add_vertex(surface, point, (normal - side * species.cup).normalized(), pigment, phase)
		surface.field.append_array([hub, hub + 1 + (i + 1) % 4, tip])


## A longitudinal crease, flared shoulders and a cupped lip. Campion
## petals divide into lobes, while the thinner rays on daisies taper.
static func _petal(surface: BloomArrays, species: Dictionary, center: Vector3, normal: Vector3,
		direction: Vector3, radius: float, cup: float, color: Color, phase: float) -> void:
	const WIDTHS := [.1, .55, .84, .98, 1.0]
	var notch: float = species.get("notch", 0.0)
	var side := normal.cross(direction)
	var breadth: float = sin(PI / species.petals) * species.petal_width * .85
	var first := surface.vertices.size()
	var skew := sin(cup * 31.0 + phase * 9.0)
	for j in 5:
		var t := j * .25
		var steps := LIP_STEPS if j == 4 else 4
		for k in steps + 1:
			var v := 2.0 * k / steps - 1.0
			var edge := v * v
			# A pair of elliptical lobes meets in a cleft on campion.
			var lobe := 2.0 * absf(v) - 1.0
			var cut := notch * (1.0 - sqrt(maxf(0.0, 1.0 - lobe * lobe)))
			if notch == 0.0:
				cut = .19 * (1.0 - sqrt(maxf(0.0, 1.0 - edge)))
			var length := .08 + t * .92 - pow(t, 5) * (cut + .018 * skew * v)
			var roll := .04 * sin(7.0 * v + skew * 3.0) * t * t
			var lift := cup * t * t + breadth * (edge * .18 + v * .06 + roll) * t
			var point: Vector3 = direction * length + side * (v * breadth * WIDTHS[j]) + normal * lift
			var n := (normal - direction * (cup * 2.0 * t) - side * (.42 * v + .06 + roll * 3.0)).normalized()
			var pigment := color * (.66 + .40 * t - .11 * edge)
			if absf(v) < .01:
				pigment = pigment.lightened(.12 * (1.0 - t))
			if j == 4:
				pigment = pigment.lightened(.065 * (.5 + .5 * sin(13.0 * v + skew)))
			var a := _add_vertex(surface, center + point * radius, n, Color(pigment, .72 + .28 * t), phase)
			if j > 0 and j < 4 and k > 0:
				surface.indices.append_array([a - 6, a, a - 1, a - 6, a - 5, a])
			if j in [2, 3] and k in [2, 4]:
				var back := 10 if j == 2 else 5
				surface.middle.append_array([a - back - 2, a, a - 2, a - back - 2, a - back, a])
	# Bridge the five shoulders to the curved rim, three intervals per span.
	for i in 4:
		var a := first + 15 + i
		var b := first + 20 + i * 3
		surface.indices.append_array([a, b + 1, b, a, a + 1, b + 1, a + 1, b + 2, b + 1, a + 1, b + 3, b + 2])
		if i % 2 == 0:
			surface.middle.append_array([a, a + 2, b + 3, a, b + 3, b, a + 2, b + 6, b + 3])
	# Keep the shoulders and outer lobes when a petal spans only a pixel.
	if species.petals < 8:
		var b := first + 2
		surface.distant.append_array([b, b + 7, b + 3, b + 3, b + 7, b + 17, b + 3, b + 17, b + 13,
				b + 13, b + 17, b + 21, b + 17, b + 27, b + 21])
		if notch == 0.0:
			surface.distant.append_array([b + 13, b + 21, b + 18, b + 17, b + 30, b + 27])


## A raised pollen disk, a green receptacle underneath and contrasting
## anthers arranged in a ring around the centre.
static func _disk(surface: BloomArrays, center: Vector3, normal: Vector3, tangent: Vector3,
		radius: float, color: Color, phase: float) -> void:
	const SEGMENTS := 10
	var hub := _add_vertex(surface, center + normal * radius * .18, normal, color, phase)
	var base := _add_vertex(surface, center - normal * radius * .17, -normal, STEM_COLOR, phase)
	for j in SEGMENTS:
		var outward := tangent.rotated(normal, j * TAU / SEGMENTS)
		var point := center + outward * radius * .24
		var a := _add_vertex(surface, point, (normal + outward).normalized(), color.darkened(.29), phase)
		var b := hub + 2 + (j + 1) % SEGMENTS
		surface.indices.append_array([hub, b, a, base, a, b])
		surface.middle.append_array([hub, b, a, base, a, b])
		if j % 2 == 0:
			var next := hub + 2 + (j + 2) % SEGMENTS
			surface.distant.append_array([hub, next, a, base, a, next])
	for j in SEGMENTS:
		var outward := tangent.rotated(normal, j * TAU / SEGMENTS)
		var foot := center + radius * (normal * .045 + outward * .14)
		var tip := center + radius * (normal * (.20 + .052 * sin(j * 7.1)) + outward * .21)
		var across := normal.cross(outward) * radius * .021
		var a := _add_vertex(surface, foot, outward, color, phase)
		_add_vertex(surface, tip - across, (normal - outward).normalized(), Color(1, .76, .31), phase)
		_add_vertex(surface, tip + across, (normal + outward).normalized(), Color(1, .93, .64), phase)
		surface.indices.append_array([a, a + 1, a + 2])
