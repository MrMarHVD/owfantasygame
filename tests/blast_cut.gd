extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/blast_cut.gd
const Cut := preload("res://scripts/world/blast_cut.gd")
const Collision := preload("res://scripts/world/blast_collision.gd")

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _sheet(mesh: ArrayMesh, height: float, color: Color, indexed: bool) -> void:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = PackedVector3Array([
			Vector3(-30, height, -12), Vector3(30, height, -12), Vector3(0, height, 55)])
	if indexed:
		data[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	data[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
	data[Mesh.ARRAY_COLOR] = PackedColorArray([color, color, color])
	data[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1,0,0,1, 1,0,0,1, 1,0,0,1])
	data[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	data[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2.ONE, Vector2.ONE, Vector2.ONE])
	data[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array([0,1,1,0,0,0])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], {},
			Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(mesh.get_surface_count() - 1, StandardMaterial3D.new())


func _run() -> void:
	var mesh := ArrayMesh.new()
	_sheet(mesh, 0, Color(.66, .4, .27, 9.0 / 255.0), true)
	_sheet(mesh, .2, Color(.44, .49, .68, 13.0 / 255.0), false)
	_sheet(mesh, 18.0, Color.WHITE, true)
	var wall := MeshInstance3D.new()
	wall.mesh = mesh
	var paint := StandardMaterial3D.new()
	wall.set_surface_override_material(0, paint)
	root.add_child(wall)
	wall.transform = Transform3D(Basis.from_euler(Vector3(.7, .2, .8)).scaled_local(Vector3(2, 1, .4)),
			Vector3(77, 12, -349))
	var center := wall.global_position
	var radius := 3.25
	_check(not Cut.cut(wall, center + Vector3.UP * 1000, radius) and wall.mesh == mesh, "Miss mutated source")
	var samples := []
	var edges := []
	_check(Cut.cut(wall, center, radius, samples, edges), "No cut through a triangle enclosing the blast")
	_check(not edges.is_empty(), "No fracture edges reported")
	for edge in edges:
		_check(edge.a.distance_to(center) < radius * 1.05 and edge.b.distance_to(center) < radius * 1.05,
				"Edge endpoints not in world space")
		_check(roundi(edge.color.a * 255) in [9, 13], "Edge lost material swatch")
	_check(mesh.get_faces().size() == 9 and wall.mesh != mesh, "Shared mesh changed")
	_check(wall.mesh.get_surface_count() == 3 and wall.get_surface_override_material(0) == paint,
			"Lost a surface or material override")
	_check(samples.size() == 2 and samples[0].surface == 0 and samples[1].surface == 1, "Material samples")
	var faces := Collision.planes(center, radius)
	var bad := 0
	var world := wall.global_transform * wall.mesh.get_faces()
	for i in range(0, world.size(), 3):
		var separated := false
		for plane in faces:
			if plane.distance_to(world[i]) >= -.0002 and plane.distance_to(world[i+1]) >= -.0002 \
					and plane.distance_to(world[i+2]) >= -.0002:
				separated = true
				break
		if not separated:
			bad += 1
	_check(bad == 0, "%d triangles remained inside the cavity" % bad)
	var rim := 0
	for i in 3:
		var data := wall.mesh.surface_get_arrays(i)
		_check(wall.mesh.surface_get_material(i) == mesh.surface_get_material(i), "Lost surface finish")
		var count: int = data[Mesh.ARRAY_VERTEX].size()
		_check(data[Mesh.ARRAY_TANGENT].size() == count * 4 and data[Mesh.ARRAY_TEX_UV].size() == count \
				and data[Mesh.ARRAY_TEX_UV2].size() == count and data[Mesh.ARRAY_CUSTOM0].size() == count * 2, "Inconsistent attribute counts")
		for j in count:
			var n: Vector3 = data[Mesh.ARRAY_NORMAL][j]
			if n.y < .75:
				rim += 1
			_check(n.is_finite() and absf(n.length() - 1) < .01, "Invalid normal")
			_check(roundi(data[Mesh.ARRAY_COLOR][j].a * 255) == [9, 13, 255][i], "Lost paint ID")
	_check(rim > 0, "Missing fracture depth")
	_check(not Cut.cut(wall, center, radius), "Identical impact recut the fracture")
	_check(Cut.cut(wall, center + wall.basis.x.normalized() * 2, radius), "Overlapping cut failed")
	_check(not Cut.cut(wall, center, radius), "Intersecting rims filled in the prior cut")
	_check(Cut.cut(wall, center, 160.0) and wall.mesh == null, "Complete removal failed")
	wall.free()
	print("Blast subtraction ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
