extends TestCase
## Geometry checks for procedurally grown trees and bushes.


## Godot treats clockwise triangles as front faces. Counts bark triangles whose
## front face points the same way as their vertex normals (outward).
func _count_outward_bark_triangles(bark_arrays: Array) -> Vector2i:
	var vertices: PackedVector3Array = bark_arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = bark_arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = bark_arrays[Mesh.ARRAY_INDEX]
	var outward := 0
	var inward := 0
	for triangle in range(0, indices.size(), 3):
		var a := vertices[indices[triangle]]
		var b := vertices[indices[triangle + 1]]
		var c := vertices[indices[triangle + 2]]
		var front_normal := (c - a).cross(b - a)
		if front_normal.length_squared() < 1e-14:
			continue
		var vertex_normal := normals[indices[triangle]] + normals[indices[triangle + 1]] + normals[indices[triangle + 2]]
		if front_normal.dot(vertex_normal) > 0.0:
			outward += 1
		else:
			inward += 1
	return Vector2i(outward, inward)


func test_godot_front_face_convention_matches_check() -> void:
	var counts := _count_outward_bark_triangles(CylinderMesh.new().get_mesh_arrays())
	assert_true(counts.x > 0 and counts.y == 0, "built-in cylinder should be all outward, got %s" % counts)


func test_bark_faces_outward_for_every_variant_and_lod() -> void:
	var variants: Array = TreeSpecies.TREE_VARIANTS + TreeSpecies.BUSH_VARIANTS
	for variant: Dictionary in variants:
		for lod in [TreeGenerator.Lod.NEAR, TreeGenerator.Lod.FAR]:
			var data := TreeGenerator.new().generate(variant["species"], variant["seed"], lod)
			var counts := _count_outward_bark_triangles(data["bark"])
			assert_eq(counts.y, 0, "%s lod %d inward bark triangles" % [variant["name"], lod])
