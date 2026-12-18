extends SceneTree
## godot --headless -s res://tests/aptyne_motion.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, reason: String) -> void:
	if not value:
		_failed = true
		push_error(reason)


func _run() -> void:
	for fps in [30, 60, 120]:
		_sample(fps)
	if not _failed:
		print("Aptyne levitation, gliding, turning and recovery passed")
	quit(int(_failed))


func _sample(fps: int) -> void:
	var actor := Aptyne.new()
	actor.appearance_seed = 7363
	root.add_child(actor)
	var model := actor.model
	var robe := model.get_node("Robe/Eclipse vestments") as MeshInstance3D
	var feet := model.get_node("Character/Skin") as MeshInstance3D
	var palm := model.get_node("Arm_R/Palm") as Node3D
	var dt := 1.0 / fps
	var min_hand := Vector3.INF
	var max_hand := -Vector3.INF
	var low := INF
	var high := -INF
	for i in 4 * fps:
		actor._process(dt)
		min_hand = min_hand.min(palm.position)
		max_hand = max_hand.max(palm.position)
		low = minf(low, model.position.y)
		high = maxf(high, model.position.y)
	_check(low > 0.11 and high < 0.29 and high - low > 0.075, "Idle must float clear of the ground")
	_check((max_hand - min_hand).length() > 0.18, "Wrist must move independently of the body")
	_check(actor.position == Vector3.ZERO, "Levitation moved the physics body")
	# Turn through the angle wrap, then brake sharply.
	actor.velocity = Vector3.BACK * 3.0
	for i in fps:
		actor.rotation.y += 3.35 * dt
		actor._process(dt)
	var flow: Vector4 = robe.get_instance_shader_parameter(&"cloth_flow")
	_check(flow.z < -0.1 and absf(flow.y) > 0.075, "Hem must trail a turning caster")
	_check(feet.get_instance_shader_parameter(&"cloth_flow") == flow, "Feet detached from robe")
	actor.velocity = Vector3.ZERO
	actor._process(dt)
	var braking: Vector4 = robe.get_instance_shader_parameter(&"cloth_flow")
	_check(absf(braking.y - flow.y) < 0.02, "Hem snapped at stop")
	for i in fps:
		actor._process(dt)
	var rest: Vector4 = robe.get_instance_shader_parameter(&"cloth_flow")
	_check(absf(rest.y) < 0.01 and absf(rest.z) < 0.01, "Hem did not settle")
	actor.cast_spell = &"fireball"
	actor.cast_charge = 1.0
	actor._process(dt)
	var charged := palm.global_position
	actor.cast_charge = 0
	actor.cast_release = 1.0
	actor._process(dt)
	_check(charged.distance_to(palm.global_position) < 0.025, "Wrist snapped at release")
	actor.cast_release = 0.0
	actor.recoil(actor.global_basis.x, 180)
	for i in maxi(1, fps / 15):
		actor._process(dt)
	_check(model.rotation.z < -0.05, "Missing directional impact")
	for i in fps:
		actor._process(dt)
	_check(absf(model.rotation.z) < 0.025 and palm.position.y < 1.2, "Did not return to idle")
	# Hold a channel, then interrupt it. The forward reach must unwind
	# continuously even when the combat controller clears charge in one tick.
	actor.cast_spell = &"siphon"
	actor.cast_charge = 1.0
	actor._process(dt)
	actor.cast_charge = 0.0
	var previous := palm.global_position
	var peak := 0.0
	for i in fps:
		actor._process(dt)
		peak = maxf(peak, previous.distance_to(palm.global_position) / dt)
		previous = palm.global_position
	_check(peak < 6.5 and palm.position.y < 1.2, "Discontinuous interrupt recovery")
	actor.free()
