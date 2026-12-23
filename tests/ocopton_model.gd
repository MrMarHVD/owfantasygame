extends SceneTree
## godot --headless --path . -s res://tests/ocopton_model.gd

const Model := preload("res://scripts/characters/ocopton_model.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		_failed = true


func _run() -> void:
	var actor := CharacterBody3D.new()
	root.add_child(actor)
	actor.position = Vector3(-4, 2, -9)
	actor.rotation.y = 1.8
	var model := Model.new()
	actor.add_child(model)
	model.setup()
	for side in ["L", "R"]:
		var rig := model.get_node("Arm_" + side) as Skeleton3D
		for prefix in ["Hand_", "Nails_", "Sleeve_"]:
			var part := rig.get_node(prefix + side) as MeshInstance3D
			_check(part.skin.get_bind_count() == rig.get_bone_count(), "Incorrect binding on " + part.name)
			for i in part.mesh.get_surface_count():
				var arrays := part.mesh.surface_get_arrays(i)
				var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
				_check(weights.size() == 4 * arrays[Mesh.ARRAY_VERTEX].size(), "Each vertex needs skin weights")
				for j in range(0, weights.size(), 4):
					if absf(weights[j] + weights[j+1] + weights[j+2] + weights[j+3] - 1.0) > .0001:
						_check(false, "Unnormalised weights on " + part.name)
						break

	var body := model.get_node("Character")
	var core := body.get_node(NodePath(Model.TENDRILS)) as MeshInstance3D
	var mist := body.get_node(NodePath(Model.SHROUD)) as MeshInstance3D
	_check(core.get_active_material(0).get_shader_parameter(&"spine") == true, "Missing tendril deformation")
	_check(mist.get_active_material(0).get_shader_parameter(&"vapour") != null, "Missing veil texture")
	var cloud := core.get_node("Drifting ink") as MultiMeshInstance3D
	_check(cloud.multimesh.instance_count > 0, "Missing drifting ink")
	var airflow: Vector4 = core.get_instance_shader_parameter(&"air")
	var start := model.to_local(model.palm(true))
	for i in 36:
		model.pose(1.0/60.0, &"mass_wither", (i+1)/36., &"ocopton_chain", (i+1)/36., 0., 0.)
	var left := model.to_local(model.palm(true))
	var right := model.to_local(model.palm(false))
	_check(left.x > .22 and left.y > 1.55 and left.z > .49, "Left hand did not lift the field")
	_check(right.x < -.08 and right.y > 1.45 and right.z > .54, "Right palm did not project the chain")
	_check(airflow != core.get_instance_shader_parameter(&"air"), "Static tendrils")
	_check(core.get_instance_shader_parameter(&"air") == mist.get_instance_shader_parameter(&"air"),
			"Veil separated from tendrils")
	_check(core.get_instance_shader_parameter(&"air") == cloud.get_instance_shader_parameter(&"air"),
			"Drifting ink is not tracking the tendrils")

	for i in 30:
		model.pose(1.0/60.0, &"", 0., &"ocopton_chain", 1., 0., 0.)
	_check(model.to_local(model.palm(true)).distance_to(start) < .31 and not model._halo.visible,
			"Left arm did not recover after breaking concentration")
	_check(model.to_local(model.palm(false)).distance_to(right) < .1, "Left interrupt disturbed the right cast")
	for hz: int in [30, 120]:
		# Cross the heading wrap in both directions. The train lags the
		# shoulders, and every layer uses the same physical turn.
		var direction := 1.0 if hz == 30 else -1.0
		var step := 1.0 / hz
		var rate := direction * 4.0
		for i in int(hz * .5):
			actor.rotation.y += rate * step
			model.pose(step, &"", 0., &"", 0., 0., 0., &"", Vector2.ZERO, rate)
		var lag: Vector4 = core.get_instance_shader_parameter(&"inertia")
		var hair := body.get_node(NodePath(Model.HAIR)) as MeshInstance3D
		_check(lag == hair.get_instance_shader_parameter(&"inertia") and lag == cloud.get_instance_shader_parameter(&"inertia"),
				"Hair, smoke and tendrils share the same turn")
		_check(absf(lag.x * direction + .31) < .03 and absf(lag.y * direction + .63) < .05,
				"Angular lag on a steady turn at %d Hz" % hz)
		_check(lag.w * direction > .1, "Gaze leads the shoulders")
		for i in hz:
			model.pose(step, &"", 0., &"", 0., 0., 0.)
		var settled: Vector4 = core.get_instance_shader_parameter(&"inertia")
		_check(Vector3(settled.x, settled.y, settled.z).length() < .01, "Turn motion settles at rest")
	model.pose(.2, &"", 0., &"", 0., 0., 1.)
	_check(model._iris.emission_energy_multiplier == 0.0, "Eye emission outlived the boss")
	actor.free()
	print("Ocopton model ", "FAILED" if _failed else "passed")
	quit(int(_failed))
