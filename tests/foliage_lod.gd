extends SceneTree
## godot --headless --path . -s res://tests/foliage_lod.gd
## Retained sprays must come from the visible tree, including their wind
## and cutout orientation. Check both sides of the woodland handoff.

var _failed := false
var _checked := 0


func _initialize() -> void:
	var plants := VegetationLibrary.new()
	plants.generate_now()
	var forest_triangles := 0
	for variant: Dictionary in VegetationLibrary.VARIANTS:
		var plant: Dictionary = plants.trees.get(variant.name, plants.bushes.get(variant.name))
		_compare(variant.name, plant.near, plant.far)
		if plant.near != plant.woods_near:
			_compare(variant.name + " woods", plant.woods_near, plant.woods_far)
		if variant.name in plants.trees:
			forest_triangles += plant.woods_far.surface_get_array_index_len(1) / 3
	var alpine := preload("res://scripts/world/alpine/forest.gd").new().prepare()
	var alpine_triangles := 0
	for i in alpine.close.size():
		_compare("alpine %d" % i, alpine.close[i], alpine.mid[i])
		alpine_triangles += alpine.mid[i].surface_get_array_index_len(1) / 3
	# Combined leaf counts for the original eight trees and six mountain variants.
	_check(forest_triangles <= 7304 and alpine_triangles <= 11330, "Distant leaf triangle budget")
	print("Matched sprays ", _checked, "  forest triangles ", forest_triangles, "  alpine ", alpine_triangles)
	quit(int(_failed))


func _compare(label: String, near: Mesh, far: Mesh) -> void:
	var a := near.surface_get_arrays(1)
	var b := far.surface_get_arrays(1)
	var roots: Dictionary[Vector2, Vector2i] = {}
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var i := 0
	while i < indices.size():
		var first := indices[i]
		var row := indices[i + 1] - first
		roots[_identity(a, first)] = Vector2i(first, row)
		i += 6 * (row - 1)
	var points: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
	var close: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bounds := AABB(points[0], Vector3.ZERO)
	for j in range(0, points.size(), 4):
		var key := _identity(b, j)
		if not roots.has(key):
			_check(false, label + " replaced a shoot")
			return
		var first := roots[key].x
		var row := roots[key].y
		var last := first + row * 2 - 1
		var centre := (close[first] + close[last]) * .5
		_check(centre.distance_to((points[j] + points[j + 3]) * .5) < .0001, label + " moved a shoot")
		for k in 4:
			var source := first + (row if k >= 2 else 0) + (row - 1) * (k % 2)
			for field in [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
				_check(a[field][source] == b[field][j + k], label + " changed wind or UVs")
			var direction := close[source] - centre
			var retained := points[j + k] - centre
			_check(direction.normalized().dot(retained.normalized()) > .999, label + " rotated a shoot")
			bounds = bounds.expand(points[j + k])
		_checked += 1
	# A sparse set of retained cards must still reach the outer boughs.
	var padded := bounds.grow(.85)
	for point in close:
		if point.y > .4 * near.get_aabb().size.y:
			_check(padded.has_point(point), label + " lost its silhouette")


## The unquantized per-card variation and height bend identify a source
## corner even after Godot quantizes its colour and normal for the GPU.
func _identity(surface: Array, i: int) -> Vector2:
	return surface[Mesh.ARRAY_TEX_UV2][i]


func _check(ok: bool, message: String) -> void:
	if not ok and not _failed:
		_failed = true
		push_error(message)
