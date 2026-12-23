extends RefCounted
## A short curved stalk flares into a pleated oyster. Ribs on the underside
## alternate between long gills reaching the foot and short secondary folds.
const Surface := TreeGenerator.SurfaceArrays
const PROFILE := [
	# Radius, rise, luminous tissue. Travel up the stalk and in over the lip.
	Vector3(.21, -.09, .10), Vector3(.15, .28, .25), Vector3(.18, .46, .50),
	Vector3(.25, .62, .90), Vector3(.44, .78, 1.0), Vector3(.72, .90, .94),
	Vector3(.94, .94, .61), Vector3(1.0, .98, .38), Vector3(.98, 1.078, .38),
	Vector3(.90, 1.12, .27), Vector3(.71, 1.09, .16), Vector3(.43, .989, .13),
	Vector3(.20, .916, .04), Vector3(.002, .91, .04)
]
const IVORY := Color(.79, .68, .45)
const CREAM := Color(.91, .82, .63)
const OCHRE := Color(.39, .253, .135)
var tissue := Surface.new()


## Returns a perch at the centre of the upper face for a drifting petal.
func oyster(foot: Vector3, out: Vector3, size: float, delay: float, phase: float, detailed: bool) -> Vector3:
	var side := Vector3.UP.cross(out).normalized()
	var axis := (Vector3.UP + out * .08).normalized()
	var forward := side.cross(axis)
	var count := 72 if detailed else 24
	var start := tissue.vertices.size()
	var stride := count + 1
	var curve := out * size * 1.16
	for row in PROFILE.size():
		var section: Vector3 = PROFILE[row]
		var r := section.x
		var h := section.y
		var center := foot + axis * (size * h * 1.34) + curve * smoothstep(-.12, .98, h)
		var tone := IVORY.lerp(CREAM, smoothstep(.0, .92, h))
		if row < 7:
			tone *= lerpf(.41, .83, h)
		elif row > 8:
			tone = CREAM.lerp(OCHRE, 1.0 - r)
		for j in stride:
			var a := (j % count) * TAU / count
			var folds := sin(7.0 * a + phase) + .48 * sin(13.0 * a + 2.0 * phase) + .27 * cos(19.0 * a)
			var width := 1.0 + r * (.093 * folds + .17 * cos(a))
			var spoke := side * sin(a) + forward * cos(a) * lerpf(1.0, .74, r)
			var edge := (.069 * folds + .07 * cos(3.0 * a) + .18 * cos(a)) * r * r
			var p := center + (spoke * width + axis * edge) * (r * size)
			var tangent := side * cos(a) - forward * sin(a)
			var uv := Vector2(float(j) / count, float(row) / (PROFILE.size() - 1))
			var k := tissue.add_vertex(p, Vector3.UP, tangent, uv, Vector2(delay, section.z), tone)
			if row and j:
				tissue.indices.append_array([k-stride-1, k-1, k, k-stride-1, k, k-stride])
	# Derivatives of the folded surface give the correct normals at the rim.
	for row in PROFILE.size():
		for j in stride:
			var k := start + row * stride + j
			var along := tissue.vertices[k + stride if row < PROFILE.size() - 1 else k] \
					- tissue.vertices[k - stride if row else k]
			var across := tissue.vertices[k + 1 if j < count else k + 1 - count] \
					- tissue.vertices[k - 1 if j > 0 else k + count - 1]
			tissue.normals[k] = across.cross(along).normalized()
	if detailed:
		for j in range(0, count, 2):
			_lamella(start + j, stride, size, delay, j % 4 == 0)
	return foot + curve + axis * (size * 1.25)


func _lamella(base: int, stride: int, radius: float, delay: float, long_gill: bool) -> void:
	var first := 2 if long_gill else 4
	for row in range(first, 8):
		var index := base + stride * row
		var normal := tissue.normals[index]
		var across := tissue.tangents.slice(4 * index, 4 * index + 3)
		var side := Vector3(across[0], across[1], across[2])
		var depth := sin(PI * (row - first + .3) / (7.5 - first))
		for rib in 3:
			var ridge := rib == 1
			var tip := normal * (.076 * depth if ridge else -.01) + side * (rib - 1) * .016
			var point := tissue.vertices[index] + tip * radius
			var n := (normal + side * float(rib - 1) * 1.53).normalized()
			var mask := depth * (.95 if ridge else .41)
			var shade := CREAM * (1.0 if ridge else .48)
			var k := tissue.add_vertex(point, n, side, tissue.uvs[index], Vector2(delay, mask), shade)
			if rib and row > first:
				tissue.indices.append_array([k-4, k-1, k, k-4, k, k-3])
