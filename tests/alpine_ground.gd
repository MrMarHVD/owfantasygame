extends SceneTree
## godot --headless --path . -s res://tests/alpine_ground.gd
## Each render patch must meet its neighbours exactly and follow the
## same diagonal and winding as the continuous, welded walking surface.

const Ground := preload("res://scripts/world/alpine/ground.gd")
const Valley := preload("res://scripts/world/alpine/valley.gd")


func _initialize() -> void:
	var ground := Ground.new()
	var patches := Node3D.new()
	ground.build(patches, Valley.new())
	var ok := _verify(patches, ground)
	patches.free()
	if not ok:
		push_error("Alpine render patches disagree at an edge or diverge from collision")
	quit(0 if ok else 1)


func _verify(patches: Node3D, ground: Ground) -> bool:
	var faces := ground.walking_surface().get_faces()
	var cols := ground._columns
	var rows := ground._home.size() / cols
	var edges := {}
	var triangles := 0
	var distant := 0
	var patch := 0
	for z in range(0, rows - 1, Ground.PATCH_CELLS):
		for x in range(0, cols - 1, Ground.PATCH_CELLS):
			var width := mini(Ground.PATCH_CELLS + 1, cols - x)
			var depth := mini(Ground.PATCH_CELLS + 1, rows - z)
			var surface := patches.get_child(patch) as MeshInstance3D
			patch += 1
			var data := surface.mesh.surface_get_arrays(0)
			var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
			if points.size() != width * depth or indices.size() != (width - 1) * (depth - 1) * 6:
				return false
			var far := Ground._distant(Vector2i(width, depth), data)
			if far.size() < indices.size() * (1.0 - Ground.MIN_SAVING):
				if not _stitched(far, width, depth):
					return false
				distant += far.size() / 3
			else:
				distant += indices.size() / 3
			for i in points.size():
				var u := i % width
				var v := i / width
				if u != 0 and v != 0 and u != width - 1 and v != depth - 1:
					continue
				var key := Vector2i(x + u, z + v)
				var sample := [points[i], data[Mesh.ARRAY_NORMAL][i], data[Mesh.ARRAY_COLOR][i],
						data[Mesh.ARRAY_TEX_UV][i], data[Mesh.ARRAY_TEX_UV2][i]]
				if edges.has(key) and edges[key] != sample:
					return false
				edges[key] = sample
			for i in indices.size():
				var cell := i / 6
				var global_cell := (z + cell / (width - 1)) * (cols - 1) + x + cell % (width - 1)
				if points[indices[i]].snapped(Vector3.ONE * .0001) != faces[global_cell * 6 + i % 6]:
					return false
			triangles += indices.size() / 3
	print("Alpine ground ", patch, " patches, ", triangles, " triangles, ", distant, " at distance")
	return distant < triangles and patch > 1 and patch == patches.get_child_count() and triangles * 3 == faces.size()


## Every interior edge must have exactly one reversed partner. The remaining
## edges must follow every sample on the original, unsimplified perimeter.
func _stitched(indices: PackedInt32Array, width: int, depth: int) -> bool:
	var edges := {}
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var x := Vector2i(b % width - a % width, b / width - a / width)
		var z := Vector2i(c % width - a % width, c / width - a / width)
		if x.x * z.y <= x.y * z.x:
			return false
		for edge: Vector2i in [Vector2i(a, b), Vector2i(b, c), Vector2i(c, a)]:
			if edges.has(edge):
				return false
			if not edges.erase(Vector2i(edge.y, edge.x)):
				edges[edge] = true
	for i in width - 1:
		var end := (depth - 1) * width + i
		if not edges.erase(Vector2i(i, i + 1)) or not edges.erase(Vector2i(end + 1, end)):
			return false
	for i in depth - 1:
		var left := i * width
		var right := left + width - 1
		if not edges.erase(Vector2i(left + width, left)) or not edges.erase(Vector2i(right, right + width)):
			return false
	return edges.is_empty()
