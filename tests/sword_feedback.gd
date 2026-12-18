extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/sword_feedback.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	change_scene_to_file("res://scenes/dev/longsword_duel.tscn")
	await scene_changed
	await _frames(12)
	var player := current_scene.get_node("Player") as CharacterBody3D
	var rival := current_scene.get_node("Partner") as CharacterBody3D
	var attacker := player.get_node("Combatant") as Combatant
	var defender := rival.get_node("Combatant") as Combatant
	var swing := player.get_node("BladeAudio") as BladeAudio
	var hit := swing.get_node("Contact") as AudioStreamPlayer3D
	var clash := rival.get_node("BladeAudio/Contact") as AudioStreamPlayer3D
	var trace := swing.get_node("BladeTrace") as MeshInstance3D
	var guard := rival.get_node("BladeAudio/BladeTrace") as MeshInstance3D
	rival.set_physics_process(false)
	rival.global_position = player.global_position + Vector3.BACK * 1.65
	_check(attacker.request_attack(), "Commit cut")
	await _frames(15)
	_check(trace.mesh.get_surface_count() == 0, "Wind-up leaves no trail")
	await _frames(8)
	_check(trace.mesh.get_surface_count() == 1, "Cut paints one short ribbon")
	_check(trace.global_transform.is_equal_approx(Transform3D.IDENTITY), "Trace uses world-space vertices")
	_check(swing.stream != null and hit.stream != null and clash.stream == null, "Cut connects with body only")
	var cut := swing.stream
	var body := hit.stream
	await _frames(28)
	_check(not trace.is_physics_processing() and trace.mesh.get_surface_count() == 0, "Trace expires in recovery")

	defender.advance(1.0)
	defender.set_guard(true)
	_check(attacker.request_attack(&"heavy"), "Commit overhead")
	await _frames(42)
	_check(swing.stream != cut and hit.stream == body and clash.stream != null, "Distinct heavy and block, no damage sound")
	var sparks := guard.get_node_or_null("SteelSparks") as CPUParticles3D
	_check(sparks != null, "Blocked steel sparks")
	if sparks:
		var blade: PackedVector3Array = rival.animator.blade_segment()
		var nearest := Geometry3D.get_closest_point_to_segment(sparks.global_position, blade[0], blade[1])
		_check(sparks.global_position.distance_to(nearest) < 0.001, "Sparks originate on the guard")
	await _frames(35)
	_check(guard.get_child_count() == 0, "One-shot sparks free themselves")
	var block := clash.stream
	defender.advance(1.0)
	defender.request_parry()
	defender.advance(0.1)
	defender.receive_strike(attacker, Combatant.MOVES[0], Vector3.FORWARD, rival.global_position)
	_check(clash.stream != block and clash.stream.get_length() > block.get_length(), "Parry rings longer than block")

	await _frames(42)
	player.set_first_person(true)
	attacker.swing.emit(&"cut_left")
	attacker.landed.emit(&"heavy")
	_check(hit.stream == body and swing.stream != cut and not trace.is_physics_processing(), "First person retains original cues")
	var original := swing.stream
	await _frames(4)
	player.set_first_person(false)
	attacker.using_axe = true
	attacker.swing.emit(&"chop")
	attacker.landed.emit(&"chop")
	_check(hit.stream == body and swing.stream == original and not trace.is_physics_processing(), "Axe retains original cues")
	attacker.impact.emit(&"death")
	var result: String = current_scene.hud._result
	defender.impact.emit(&"death")
	_check(current_scene.finished and result == current_scene.hud._result, "Late damage cannot overwrite defeat")
	print("Sword feedback ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
