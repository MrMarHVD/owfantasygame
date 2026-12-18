extends SceneTree
## Keep raised buttresses attached to the stump after promotion and felling.
## godot --headless -s res://tests/forest_roots.gd

var _failed := false


func _initialize() -> void:
	var library := VegetationLibrary.new()
	library.generate_now()
	var total := 0
	for key in library.trees:
		var tree: Dictionary = library.trees[key]
		var span: Vector4i = tree.near.get_meta("root_span", Vector4i.ZERO)
		_check(not tree.far.has_meta("root_span") and not tree.woods_far.has_meta("root_span"), "Distant roots")
		if span == Vector4i.ZERO:
			continue
		var cut := CutTrunk.new(tree)
		var source: PackedVector3Array = tree.near.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var count := span.z - span.x
		var roots := source.slice(span.x, span.z)
		var woods: Vector4i = tree.woods_near.get_meta("root_span")
		_check(roots == tree.woods_near.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].slice(woods.x, woods.z),
				"Woodland and meadow root mismatch")
		for point in roots:
			_check(point.y < 0.52 / 1.6, "Root reaches minimum cut")
		for index in cut.crown.surface_get_arrays(0)[Mesh.ARRAY_INDEX]:
			_check(index < span.x or index >= span.z, "Root on falling log")
		var stump := cut.section(0.52, [], false)
		var bark: PackedVector3Array = stump.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_check(roots == bark.slice(bark.size() - count), "Roots detached from stump")
		total += (span.w - span.y) / 3
	_check(total > 0 and total < 750, "Roots absent or too costly")
	print("Raised roots added ", total, " triangles per near variant set")
	quit(int(_failed))


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_failed = true
		push_error(reason)
