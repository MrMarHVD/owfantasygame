extends RefCounted
## Cloned, fully modelled racemes. Each floret has a broad, upturned standard,
## folded wings and a darker keel. The newest buds close at the tip.

const VARIANTS := 6
const PALETTE := ["ac79e0", "d990c8", "8655c3", "b698eb", "bc86e8", "aa6bbc"]
var _groups: Array[Array] = []
var _rng := RandomNumberGenerator.new()
var _mesh: TreeGenerator.SurfaceArrays
var _middle := PackedInt32Array()
var _distant := PackedInt32Array()


func _init() -> void:
	for i in VARIANTS:
		_groups.append([])


func hang(origin: Vector3, length: float, rng: RandomNumberGenerator) -> void:
	var width := clampf(length * 1.28, 0.78, 1.42) * rng.randf_range(0.78, 1.2)
	var frame := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(width, length, width))
	_groups[rng.randi_range(0, VARIANTS - 1)].append(Transform3D(frame, origin))


func plant(parent: Node3D) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/world/groves/wisteria_blooms.gdshader")
	for i in VARIANTS:
		if _groups[i].is_empty():
			continue
		_rng.seed = 840 + i
		var mesh := _raceme(Color(PALETTE[i]).srgb_to_linear(), material)
		# Separate groves so an arch near the viewer doesn't force every
		# raceme in the entire valley to use its close-up geometry.
		var groves := {}
		for pose: Transform3D in _groups[i]:
			var p := Vector2(pose.origin.x, pose.origin.z)
			var cell := Vector2i((p / 16.0).round())
			groves.get_or_add(cell, []).append(pose)
		for batch: Array in groves.values():
			var group := MultiMesh.new()
			group.transform_format = MultiMesh.TRANSFORM_3D
			group.mesh = mesh
			group.instance_count = batch.size()
			for j in group.instance_count:
				group.set_instance_transform(j, batch[j])
			var sprays := MultiMeshInstance3D.new()
			sprays.name = "Racemes%d" % i
			sprays.multimesh = group
			sprays.extra_cull_margin = 0.12
			parent.add_child(sprays)


func _raceme(color: Color, mat: Material) -> ArrayMesh:
	_mesh = TreeGenerator.SurfaceArrays.new()
	_middle.clear()
	_distant.clear()
	var slant := _rng.randf_range(-0.07, 0.08)
	var count := _rng.randi_range(36, 52)
	var previous := Vector3.ZERO
	for i in count:
		var t := float(i) / (count - 1)
		var node := Vector3(slant * t + 0.015 * sin(7.2 * t), -0.071 - t * 0.92, 0.015 * sin(4.3 * t))
		var girth := 0.004 * (1.0 - 0.65 * t)
		var start := _mesh.vertices.size()
		for j in 3:
			var n := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 3.0)
			for p in [previous, node]:
				_mesh.add_vertex(p + n * girth, n, Vector3.UP, Vector2.ZERO, Vector2.ZERO, Color("7a803c").srgb_to_linear())
		for j in 3:
			var a := start + 2 * j
			var b := start + 2 * ((j + 1) % 3)
			_mesh.indices.append_array([a, a + 1, b, b, a + 1, b + 1])
		_middle.append_array([start, start + 1, start + 2, start + 2, start + 1, start + 3])
		previous = node
		var ray := Vector3.RIGHT.rotated(Vector3.UP, i * TreeGenerator.GOLDEN_ANGLE + _rng.randf_range(-0.26, 0.26))
		var side := ray.cross(Vector3.UP)
		var open := 1.0 - smoothstep(0.54, 1.0, t)
		var size := (0.025 + open * 0.052) * _rng.randf_range(0.8, 1.18)
		var axis := ray * (0.22 + open * 0.77) + Vector3.DOWN * (1.15 - open * 0.67)
		var throat := node + axis * size * 0.35
		var dye := color.lerp(Color("f7cdff").srgb_to_linear(), _rng.randf_range(0.0, 0.31)).darkened(0.33 * t)
		_petal(node, axis * size, side * size * 0.33, dye.darkened(0.45), false)
		if open > 0.12:
			_petal(throat, (ray * 0.59 + Vector3.UP * open * 0.55) * size,
					side * size * 0.61, dye, true)
			for sign_x: int in [-1, 1]:
				var wing := (ray * 0.47 + Vector3.DOWN * 0.63 + side * sign_x * 0.26) * size
				_petal(throat, wing, side.rotated(wing.normalized(), sign_x * 0.96) * size * 0.34,
						dye.darkened(0.20), false)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _mesh.to_mesh_arrays(), [], {0.009: _middle, 0.036: _distant})
	mesh.surface_set_material(0, mat)
	return mesh


func _petal(p: Vector3, axis: Vector3, edge: Vector3, color: Color, guide: bool) -> void:
	var n := axis.cross(edge).normalized()
	var tangent := edge.normalized()
	var first := _mesh.vertices.size()
	var uv2 := Vector2(1.0 if guide else 0.0, 0)
	_mesh.add_vertex(p, n, tangent, Vector2.ZERO, uv2, color.darkened(0.58))
	for k in 2:
		for i: int in [-1, 0, 1]:
			var t := 0.62 if k == 0 else 1.0 - absf(i) * 0.11
			var v := p + axis * t + edge * i * (1.0 if k == 0 else 0.68)
			v += n * axis.length() * (0.22 * absf(i) - 0.1 * k)
			var shade := color.lerp(Color(1.0, 0.73, 1.0), k * 0.19 + absf(i) * 0.065)
			_mesh.add_vertex(v, (n - tangent * i * 0.54).normalized(), tangent, Vector2(i, t), uv2, shade)
	for i in [0,1,2,0,2,3,1,4,2,2,4,5,2,5,3,3,5,6]:
		_mesh.indices.append(first + i)
	_middle.append_array([first, first + 1, first + 3, first + 1, first + 5, first + 3])
	# Beyond the folded detail, retain each floret's tip and full
	# width. The four-millimetre stem is hidden among the petals.
	_distant.append_array([first, first + 4, first + 6])
