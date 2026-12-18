extends SceneTree
## godot --headless -s res://tests/forest_ivy.gd

class BareTree extends TreeGenerator:
	func _emit_ivy(_bark: SurfaceArrays, _leaves: SurfaceArrays, _radius: float) -> void:
		pass


var _failed := false


func _initialize() -> void:
	var added := 0
	var colonised := []
	for variant: Dictionary in TreeSpecies.TREE_VARIANTS:
		for lod in [TreeGenerator.Lod.NEAR, TreeGenerator.Lod.FAR]:
			var bare := BareTree.new().generate(variant.species, variant.seed, lod, true)
			var tree := TreeGenerator.new().generate(variant.species, variant.seed, lod, true)
			var extra := _compare(variant.name, bare, tree)
			if tree.has("woods"):
				_check(_compare(variant.name, bare.woods, tree.woods) == extra, "Mismatched woodland climbers")
			if extra > 0:
				_check(lod == TreeGenerator.Lod.NEAR, "Climber added to shadow proxy or far mesh")
				_check(variant.species.leaf in ["oak", "ash"], "Unexpected host")
				colonised.append(variant.name)
				added += extra
	_check(colonised.size() >= 2 and added < 1000, "Missing climbers or geometry budget exceeded")
	print("Trunk ivy on ", colonised, " adds ", added, " near triangles per variant set")
	quit(int(_failed))


func _compare(label: String, bare: Dictionary, tree: Dictionary) -> int:
	var triangles := 0
	for surface in ["bark", "leaves"]:
		var a: Array = bare[surface]
		var b: Array = tree[surface]
		for attr in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
			_check(a[attr] == b[attr].slice(0, a[attr].size()), label + " changed host tree")
		triangles += (b[Mesh.ARRAY_INDEX].size() - a[Mesh.ARRAY_INDEX].size()) / 3
	return triangles


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true
