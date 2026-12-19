extends SceneTree
## godot --headless -s res://tests/catacomb_burials.gd
## Aisles must stay navigable even with rotated tombs and displaced lids.


func _clear(p: Vector3, kind: StringName) -> bool:
	if minf(absf(p.x), absf(p.z)) < 1.85 or maxf(absf(p.x), absf(p.z)) > 5.28:
		return false
	if kind == &"crypt" and p.x < 0.0:
		return false
	return not (kind == &"treasury" and p.x > 0.0 and p.z < 0.0)


func _check_room(room: Node3D, kind: StringName, generator: CatacombBurials) -> bool:
	var art := room.get_node("Burials") as MeshInstance3D
	var finish := art.material_override as ShaderMaterial
	if finish.shader.get_shader_uniform_list().size() < 2:
		return false
	for p: Vector3 in art.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if not _clear(p, kind):
			return false
	var skulls := art.get_node_or_null("Skulls") as MultiMeshInstance3D
	if generator._skulls.is_empty() != (skulls == null):
		return false
	# Dummy rendering does not retain GPU instance transforms. Inspect
	# the source transforms before the room generator is released.
	for pose in generator._skulls:
		for j in 8:
			if not _clear(pose * CatacombBurials.SKULL.get_aabb().get_endpoint(j), kind):
				return false
	var solids := art.find_children("*", "CollisionShape3D", true, false)
	for shape: CollisionShape3D in solids:
		var size: Vector3 = shape.shape.size
		var box := AABB(-size * .5, size)
		for j in 8:
			if not _clear(shape.transform * box.get_endpoint(j), kind):
				return false
	return not solids.is_empty() or kind == &"vestibule"


func _initialize() -> void:
	for kind: StringName in CatacombBurials.TYPES:
		for i in 10:
			var room := Node3D.new()
			var generator := CatacombBurials.new()
			generator._rng.seed = i * 111
			generator._arrange(room, kind)
			var valid := _check_room(room, kind, generator)
			room.free()
			if not valid:
				push_error("Invalid burial layout in %s for seed %d" % [kind, i * 111])
				quit(1)
				return
	print("Catacomb burial clearance passed")
	quit()
