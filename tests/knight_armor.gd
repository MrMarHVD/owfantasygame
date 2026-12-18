extends SceneTree
## godot --headless --path . -s res://tests/knight_armor.gd
## Exercise each plate against the actual player skin and regional clothing cuts.

const Slot := PlayerAppearance.Slot
const REQUIRED_BONES := {
	Slot.HELMET: ["Head"],
	Slot.CHEST: ["Hips", "UpperChest", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm"],
	Slot.LEGS: ["Hips", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg"],
	Slot.FEET: ["LeftFoot", "RightFoot", "LeftLowerLeg", "RightLowerLeg"],
}
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		failed = true


func _run() -> void:
	var model: PlayerAppearance = load("res://scenes/player/player_model.tscn").instantiate()
	root.add_child(model)
	model.unequip(Slot.CLOAK)
	var triangles := 0
	for slot: PlayerAppearance.Slot in REQUIRED_BONES:
		var plate := KnightArmor.make_piece(slot)
		var spare := KnightArmor.make_piece(slot)
		_check(plate != spare and plate.mesh == spare.mesh, "Share mesh resources across wearers")
		spare.free()
		model.equip(slot, plate)
		_check(plate.get_node(plate.skeleton) == model.skeleton, "Missing wearer rig")
		_check(plate.mesh.get_surface_count() == 1, "Expect one draw per piece")
		var material := plate.mesh.surface_get_material(0) as ShaderMaterial
		_check(not material.shader.get_shader_uniform_list().is_empty(), "Knight shader failed to compile")
		var data := plate.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
		triangles += data[Mesh.ARRAY_INDEX].size() / 3
		var used := {}
		for i in points.size():
			var sum := 0.0
			for j in 4:
				var index := 4 * i + j
				if weights[index] > 0.0:
					used[plate.skin.get_bind_name(bones[index])] = true
					sum += weights[index]
			if not points[i].is_finite() or absf(sum - 1.0) > 0.0001:
				_check(false, "Invalid vertex or skin weights in " + plate.name)
				break
		for bone in REQUIRED_BONES[slot]:
			_check(used.has(StringName(bone)), plate.name + " does not follow " + bone)
		_check(model.skeleton.get_node("Head").visible and model.skeleton.get_node("Hands").visible,
				"Retain face and working hands")
	_check(triangles <= 55000, "Knight exceeds 55k triangle equipment budget")
	for slot: PlayerAppearance.Slot in REQUIRED_BONES:
		var plate := model.get_equipped(slot)
		model.unequip(slot)
		_check(not plate.visible, "Removed plate remains visible")
		for part in PlayerAppearance.BODY_HIDDEN_BY_SLOT[slot]:
			_check(model.skeleton.get_node(part).visible, "Hidden after unequip " + part)
	model.free()
	print("Knight armor: ", triangles, " triangles across four removable pieces")
	quit(1 if failed else 0)
