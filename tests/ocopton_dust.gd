extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/ocopton_dust.gd

const Dust := preload("res://scripts/magic/wither_dust.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _run() -> void:
	var stage := Node3D.new()
	stage.position = Vector3(10, 5.25, -6)
	root.add_child(stage)
	var player := load("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
	var victim := load("res://scenes/characters/sparring_partner.tscn").instantiate() as CharacterBody3D
	victim.position = Vector3(1.2, 1.45, -2.6)
	stage.add_child(player)
	stage.add_child(victim)
	Dust.dissolve(victim)
	_check(not victim.has_node("WitherDust"), "Only a fatal hit can start dissolution")
	var foot := victim.global_position
	for actor in [player, victim]:
		actor.combatant.sheet.stats.set_base_value(&"hp", 0.0)
		Dust.dissolve(actor)
		Dust.dissolve(actor)
		_check(not actor.is_physics_processing() and actor.collision_layer == 0, "Suppress ragdoll and collision")
	_check(get_node_count_in_group(&"wither_dust") == 2, "One ash effect per victim")
	var effect := victim.get_node("WitherDust")
	_check(effect.global_position.is_equal_approx(foot), "Ash should start in world space at the captive")
	_check(effect.find_children("*", "AudioStreamPlayer3D", true, false).size() == 1, "Missing contact sound")
	var ash := effect.find_children("*", "MultiMeshInstance3D", true, false)[0] as MultiMeshInstance3D
	_check(ash.multimesh.instance_count == Dust.FLAKES, "Missing ash cloud")
	for frame in 32:
		await process_frame
	_check(effect._light.position.y > 0.25 and effect._light.position.y < 1.5, "Erosion rises through the body")
	_check(victim.model.visible and victim.global_position == foot, "Body should still be suspended")
	_check(victim.find_children("*", "RigidBody3D", true, false).is_empty(), "No physical corpse")
	for frame in 48:
		await process_frame
	_check(not victim.model.visible and not player.model.visible, "Dust should outlive the silhouette")
	for frame in 70:
		await process_frame
	_check(get_node_count_in_group(&"wither_dust") == 0 and not is_instance_valid(victim), "Ash and NPC cleanup")
	_check(is_instance_valid(player) and player.combatant.action == &"death" and player.camera.current,
			"Dead player retains rematch controller and camera")
	stage.free()
	print("Wither dust ", "FAILED" if _failed else "passed")
	quit(int(_failed))
