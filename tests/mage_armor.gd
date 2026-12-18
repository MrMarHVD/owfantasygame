extends SceneTree
## godot --headless -s res://tests/mage_armor.gd
## Validate the cloth on the actual skeleton and check the aperture in rest pose.

const Slot := PlayerAppearance.Slot
const FIT := {
	Slot.HELMET: ["Head"],
	Slot.CHEST: ["Hips", "Spine", "Chest", "UpperChest", "LeftUpperArm",
			"RightUpperArm", "LeftLowerArm", "RightLowerArm"],
	Slot.LEGS: ["Hips", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg"],
	Slot.FEET: ["LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot"],
}
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, reason: String) -> void:
	if not condition:
		push_error(reason)
		_failed = true


func _run() -> void:
	var model := preload("res://scenes/player/player_model.tscn").instantiate() as PlayerAppearance
	root.add_child(model)
	SkeletonBody.apply(model)
	var triangles := 0
	for slot: PlayerAppearance.Slot in FIT:
		var piece := MageArmor.make_piece(slot)
		var duplicate := MageArmor.make_piece(slot)
		_check(piece != duplicate and piece.mesh == duplicate.mesh, "Reuse baked resources")
		duplicate.free()
		model.equip(slot, piece)
		_check(piece.get_node(piece.skeleton) == model.skeleton, "Missing skeleton")
		_check(piece.mesh.get_surface_count() == 1, "Keep one surface per slot")
		var material := piece.mesh.surface_get_material(0) as ShaderMaterial
		_check(not material.shader.get_shader_uniform_list().is_empty(), "Invalid mage shader")
		var arrays := piece.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var used := {}
		triangles += index.size() / 3
		for i in vertices.size():
			var total := 0.0
			for j in 4:
				var k := i*4+j
				if weights[k] > 0:
					total += weights[k]
					used[piece.skin.get_bind_name(bones[k])] = true
			_check(vertices[i].is_finite() and absf(total-1.0) < 0.00004, piece.name + " invalid skin")
		for bone: String in FIT[slot]:
			_check(used.has(bone), piece.name + " missing " + bone)
		if slot == Slot.HELMET:
			_check_eyes(vertices, index)
		model.unequip(slot)
		_check(not piece.visible and model.skeleton.get_node("Bones").visible,
				"Changing robes must leave bones visible")
	_check(triangles < 45000, "Mage vestments exceed triangle budget")
	print("Mage vestments ", triangles, " triangles")
	model.free()
	quit(int(_failed))


func _check_eyes(points: PackedVector3Array, index: PackedInt32Array) -> void:
	for side in [-1, 1]:
		var eye := Vector3(0.032*side, 1.688, 0.13)
		for i in range(0, index.size(), 3):
			var hit: Variant = Geometry3D.ray_intersects_triangle(eye, Vector3.BACK,
					points[index[i]], points[index[i+1]], points[index[i+2]])
			_check(hit == null, "Hood blocks the eye sockets")
