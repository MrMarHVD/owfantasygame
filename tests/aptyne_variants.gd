extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/aptyne_variants.gd

const ACTOR := preload("res://scripts/characters/aptyne.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _actor(seed_value: int) -> ACTOR:
	var actor := ACTOR.new()
	actor.appearance_seed = seed_value
	root.add_child(actor)
	return actor


func _run() -> void:
	var original := _actor(3401)
	var other := _actor(992)
	var repeat := _actor(3401)
	var face := original.model.get_node("Character/Face") as MeshInstance3D
	var alternate := other.model.get_node("Character/Face") as MeshInstance3D
	var same := repeat.model.get_node("Character/Face") as MeshInstance3D
	_check(face.mesh == alternate.mesh and face.get_active_material(0) == alternate.get_active_material(0),
			"Variants must share face geometry and materials")
	for name in [&"contour", &"pigment", &"strand_tint"]:
		var value: Variant = face.get_instance_shader_parameter(name)
		_check(value == same.get_instance_shader_parameter(name), "Unstable seeded " + name)
		_check(value != alternate.get_instance_shader_parameter(name), "Unvaried " + name)
		for part in original.model.get_node("Character").get_children():
			if part is MeshInstance3D:
				_check(value == part.get_instance_shader_parameter(name), "Disconnected part " + part.name)
	_check(original.model.find_children("Base_*", "", true, false).is_empty(), "Covered layers visible")
	for part in [face, original.model.get_node("Arm_R/Hand_R")]:
		var mat := part.get_active_material(0) as ShaderMaterial
		_check(mat.get_shader_parameter(&"is_skin") and mat.get_shader_parameter(&"grain_map") != null,
				"Textured skin and dye missing")
	var hair := original.model.get_node("Character/Hair") as MeshInstance3D
	_check(hair.get_active_material(0).get_shader_parameter(&"is_hair"), "Missing hair pigment")
	var eye := original.model.get_node("Character/Noctilucent iris") as MeshInstance3D
	var iris := eye.get_active_material(0) as ShaderMaterial
	_check(iris.get_shader_parameter(&"light_map") != null and iris.get_shader_parameter(&"radiance").x > 1,
			"Missing blue iris texture or emission")
	original.cast_release = 0.74
	original._process(0.016)
	for side in ["L", "R"]:
		var arm := original.model.get_node("Arm_" + side)
		_check(arm.has_node("Sleeve_" + side), "Sleeve must follow hand")
		_check(arm.get_node("Palm").global_position.z > 0.5, "Casting gesture did not extend")
	original.death_progress = 1.0
	original._process(0.016)
	_check(face.transparency == 1.0 and eye.transparency == 1.0 and alternate.transparency == 0.0,
			"Death fade should affect only the dying Aptyne")
	if not _failed:
		print("Aptyne appearance and casting passed")
	quit(1 if _failed else 0)
