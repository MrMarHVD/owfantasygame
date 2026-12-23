extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/blast_debris.gd

const Debris := preload("res://scripts/world/blast_debris.gd")
var _errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		_errors += 1
		push_error(detail)


func _run() -> void:
	var host := Node3D.new()
	host.transform = Transform3D(Basis(Vector3.UP, 1.4), Vector3(32, 40, -27))
	root.add_child(host)
	_paints(host)
	var tint := Color("6083c5")
	var center := Vector3(6, 2, 1)
	var slow: RigidBody3D
	var fast: RigidBody3D
	await physics_frame
	for kind: StringName in Debris.PROFILES:
		Debris.erupt(host, center, Vector3.UP, 3.4, kind, tint, 3)
		var pieces := get_nodes_in_group(Debris.SURFACE)
		for i in range(-3, 0):
			var chip := pieces[i] as RigidBody3D
			_check(chip.linear_velocity.y > 0 and chip.angular_velocity.length() > 0, "Launch %s" % kind)
			_check(chip.global_position.distance_to(center) < 1.5, "World coordinates %s" % kind)
			var model := chip.get_child(1) as MeshInstance3D
			var mean: Color = Debris.Fragments.MEANS.get(kind, Color.WHITE)
			var base: Color = model.material_override.albedo_color
			var painted := (base.srgb_to_linear() * mean.srgb_to_linear()).linear_to_srgb()
			_check(painted.is_equal_approx(tint), "Colour %s" % kind)
			_check(chip.get_child(0).shape is ConvexPolygonShape3D, "Hull %s" % kind)
			if kind == &"foliage":
				slow = chip
			elif kind == &"stone":
				fast = chip
	_check(slow.gravity_scale < fast.gravity_scale and slow.linear_damp > fast.linear_damp,
			"Leaves need more drag and slower descent than stones")
	var prior: Color = fast.get_child(1).material_override.albedo_color
	Debris.erupt(host, center, Vector3.UP, 3.4, &"stone", Color.RED, 3)
	_check(fast.get_child(1).material_override.albedo_color.is_equal_approx(prior), "New tint recoloured existing chips")
	var shape := BoxMesh.new()
	var pose := Transform3D(Basis.IDENTITY, center)
	Debris.drop_piece(host, shape, pose, &"stone")
	var rubble := get_first_node_in_group(Debris.HOUSE) as RigidBody3D
	_check(rubble.linear_velocity.is_zero_approx() and rubble.angular_velocity.is_zero_approx(),
			"Failing supports must not give collapse a blast impulse")
	var count := get_node_count_in_group(&"blast_debris")
	for i in 12:
		Debris.erupt(host, center, Vector3.UP, 3.4, &"water")
	_check(get_node_count_in_group(&"blast_debris") == count, "Water ejected solids")
	_check(get_node_count_in_group(Debris.SPRAY) == Debris.SPRAY_LIMIT, "Spray budget")
	for i in 6:
		Debris.erupt(host, center, Vector3.UP, 3.4, &"earth")
	_check(get_node_count_in_group(Debris.SURFACE) == Debris.SURFACE_LIMIT, "Fragment budget")
	for i in 30:
		await physics_frame
	_check(rubble.global_position.y < center.y - 0.75, "Rubble did not fall freely")
	for i in 350:
		await physics_frame
	_check(get_node_count_in_group(&"blast_debris") == 0 and get_node_count_in_group(Debris.SPRAY) == 0,
			"Loose debris did not expire")
	host.free()
	print("Blast debris failures: ", _errors)
	quit(1 if _errors else 0)


func _paints(host: Node3D) -> void:
	var m := MeshInstance3D.new()
	host.add_child(m)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.BACK])
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color(1, 0, 0, 0), Color.GREEN, Color.BLUE])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.mesh = mesh
	_check(Debris.sample_color(m, m.to_global(Vector3.RIGHT)) == Color.GREEN, "Neighbouring face tint")
	_check(Debris.sample_color(m, m.global_position) == Color.RED, "City material index zero")
	var shader := ShaderMaterial.new()
	shader.shader = preload("res://assets/shaders/crown_finish.gdshader")
	shader.set_shader_parameter(&"tint", Color("bc8636"))
	m.material_override = shader
	_check(Debris.sample_color(m, m.global_position) == Color("bc8636"), "Arena shader tint")
