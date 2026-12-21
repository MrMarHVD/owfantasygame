extends SceneTree
## godot --headless --path . -s res://tests/grove_geometry.gd
## Check that the compact raceme meshes still have one petal per part
## and the smaller rock batches keep the original collision placements.

const Crown := preload("res://scripts/world/groves/giants_crown.gd")
const Blooms := preload("res://scripts/world/groves/wisteria_blooms.gd")
const Debris := preload("res://scripts/world/groves/debris.gd")
const Land := preload("res://scripts/world/groves/land.gd")

var _failed := false


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _initialize() -> void:
	var crown := Crown.new()
	for i in 4:
		var live := crown.grow(i)
		var shadow := crown.grow(i, true)
		_check(live.bark[Mesh.ARRAY_VERTEX] == shadow.bark[Mesh.ARRAY_VERTEX], "Detached shadow boughs")
		var sprays: PackedVector3Array = live.leaves[Mesh.ARRAY_VERTEX]
		var casters: PackedVector3Array = shadow.leaves[Mesh.ARRAY_VERTEX]
		_check(casters.size() < sprays.size() and not casters.is_empty(), "Missing simplified crown")
		var bounds := AABB(casters[0], Vector3.ZERO)
		for point in casters:
			bounds = bounds.expand(point)
		# The shadow silhouette should match the canopy within one spray.
		var padded := bounds.grow(6.)
		for point in sprays:
			_check(padded.has_point(point), "Crown shadow lost a tier")
	var blooms := Blooms.new()
	var material := StandardMaterial3D.new()
	for i in Blooms.VARIANTS:
		blooms._rng.seed = 840 + i
		var flower := blooms._raceme(Color.WHITE, material)
		var arrays := flower.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var far := blooms._distant
		_check(3 * blooms._middle.size() == indices.size(), "Missing intermediate petals")
		_check(far.size() * 6 < indices.size(), "Distant flower did not simplify")
		var petals := 0
		# Every folded petal uses seven vertices, the stem segments use six.
		for uv: Vector2 in arrays[Mesh.ARRAY_TEX_UV]:
			if uv == Vector2(0, 1):
				petals += 1
		_check(petals > 0 and petals * 3 == far.size(), "Missing distant petals")
		for j in range(0, far.size(), 3):
			var a := points[far[j]]
			var b := points[far[j + 1]]
			var c := points[far[j + 2]]
			_check((b - a).cross(c - a).length_squared() > 0.0, "Collapsed distant petal")
	for magic in [true, false]:
		var root_node := Node3D.new()
		var debris := Debris.new()
		var terrain := Land.new(magic)
		debris.build(root_node, terrain)
		_check(debris._body.get_child_count() == terrain.rock_feet.size(), "Lost rock collisions")
		for kind: String in Debris.STONES:
			var count := 0
			for patch in root_node.get_children():
				if patch is MultiMeshInstance3D and patch.multimesh.mesh == debris._library.rocks[kind].mesh:
					count += patch.multimesh.instance_count
					_check(patch.multimesh.instance_count < debris._batches[kind].size(), "Unsplit valley batch")
			_check(count == debris._batches[kind].size(), "Lost rocks")
		root_node.free()
	if not _failed:
		print("Four crowns, six raceme meshes and both debris fields passed")
	quit(1 if _failed else 0)
