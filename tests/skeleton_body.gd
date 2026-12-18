extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/skeleton_body.gd
## Check the baked anatomy against the live sparring rig, including the
## two-handed weapon pose and transition into the Jolt death puppet.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _run() -> void:
	var actor := preload("res://scenes/characters/sparring_partner.tscn").instantiate() as CharacterBody3D
	root.add_child(actor)
	actor.set_physics_process(false)
	var model := actor.get_node("Model") as PlayerAppearance
	SkeletonBody.apply(model)
	SkeletonBody.apply(model)
	var rig := model.skeleton
	var body := rig.get_node("Bones") as MeshInstance3D
	for child in rig.get_children():
		if child is MeshInstance3D:
			_check(child.visible == (child == body), "Visible human part or missing bones: " + child.name)
	var mesh := body.mesh
	_check(mesh.get_surface_count() == 1, "Anatomy should share one draw")
	var data := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
	var counts := PackedInt32Array()
	counts.resize(PlayerRig.BONE_ORDER.size())
	for i in vertices.size():
		counts[bones[i * 4]] += 1
		if absf(weights[i * 4] + weights[i * 4 + 1] - 1.0) > .001:
			_check(false, "Incomplete bone weights")
			break
	for i in 22: # eye embers move with the skull
		_check(counts[i] > 0 and body.skin.get_bind_name(i) == PlayerRig.BONE_ORDER[i],
				"Missing skeletal joint " + PlayerRig.BONE_ORDER[i])

	# Use the same socket solve as the live blade. Check all eight angular
	# sectors for fingers close to the leather, for each hand in turn.
	var sword := rig.get_node("SwordHand/Longsword") as Node3D
	var weapon := rig.get_bone_global_pose(rig.find_bone("RightHand")) * sword.transform
	for side in ["LeftHand", "RightHand"]:
		var joint := rig.find_bone(side)
		var to_sword := weapon.affine_inverse() \
				* rig.get_bone_global_pose(joint) * body.skin.get_bind_pose(joint)
		var around := 0
		var centre := (sword.get_node("LeftGrip") as Marker3D).position.y if side == "LeftHand" else 0.0
		for i in vertices.size():
			if bones[i * 4] != joint:
				continue
			var p := to_sword * vertices[i]
			if absf(p.y - centre) < .043 and Vector2(p.x, p.z).length() < .025:
				around |= 1 << (floori((atan2(p.z, p.x) + PI) * 8.0 / TAU) % 8)
		_check(around == 0xff, side + " does not wrap the grip")

	_check(mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED, "Absolute release target expected")
	var released: PackedVector3Array = mesh.surface_get_blend_shape_arrays(0)[0][Mesh.ARRAY_VERTEX]
	var finger_travel := {9: 0.0, 13: 0.0}
	for i in vertices.size():
		var joint := bones[i * 4]
		var travel := released[i].distance_to(vertices[i])
		if joint in finger_travel:
			finger_travel[joint] = maxf(travel, finger_travel[joint])
		elif travel > .0001:
			_check(false, "Release altered the body outside the hands")
			break
	for travel in finger_travel.values():
		_check(travel > .025 and travel < .085, "Implausible release distance")
	var other := MeshInstance3D.new()
	other.mesh = mesh
	root.add_child(other)
	_check_mage(body)
	var combatant := actor.get_node("Combatant") as Combatant
	combatant.sheet.stats.set_base_value(&"hp", 0.0)
	_check(body.get_instance_shader_parameter(&"ember_strength") == 0.0, "Extinguish both eye lights")
	actor.set_physics_process(true)
	await physics_frame
	await physics_frame
	_check(sword.get_parent() is RigidBody3D, "Release the sword on death")
	_check(not rig.get_node("Hands").visible and body.visible, "Ragdoll exposed the human hands")
	for frame in 16:
		await physics_frame
	_check(body.get_blend_shape_value(0) > .99, "Fingers remained curled")
	_check(other.get_blend_shape_value(0) == 0.0, "A death relaxed another fighter’s grip")
	other.queue_free()
	actor.queue_free()
	await process_frame
	quit(int(_failed))


## Mage and warrior share the baked mesh and material, but the violet glow
## and open hands must affect only the character that equipped Fireball.
func _check_mage(warrior: MeshInstance3D) -> void:
	var mage := preload("res://scenes/characters/sparring_partner.tscn").instantiate() as CharacterBody3D
	root.add_child(mage)
	mage.set_physics_process(false)
	var model := mage.get_node("Model") as PlayerAppearance
	SkeletonBody.apply(model, true)
	var body := model.skeleton.get_node("Bones") as MeshInstance3D
	_check(body.mesh == warrior.mesh, "Mage should share the warrior's anatomy")
	var material := body.get_active_material(0) as ShaderMaterial
	_check(not material.shader.get_shader_uniform_list().is_empty(), "Bone shader failed to compile")
	_check(body.get_instance_shader_parameter(&"violet_eyes") == true, "Missing violet glow")
	_check(warrior.get_instance_shader_parameter(&"violet_eyes") != true, "Recoloured warrior eyes")
	_check(body.get_blend_shape_value(0) == 1.0, "Casting fingers remain curled")
	_check(warrior.get_blend_shape_value(0) == 0.0, "Mage loosened a warrior's grip")
	var combatant := mage.get_node("Combatant") as Combatant
	combatant.sheet.stats.set_base_value(&"hp", 0.0)
	_check(body.get_instance_shader_parameter(&"ember_strength") == 0.0, "Mage glow outlived caster")
	_check(warrior.get_instance_shader_parameter(&"ember_strength") != 0.0, "Dimmed living warrior eyes")
	mage.free()
