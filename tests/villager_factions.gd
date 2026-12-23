extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/villager_factions.gd
## Use real Creative spawns so targeting, hit rules and the civilian reaction
## all run together. No scripted targets or forced damage from the enemy.

class Observer extends CharacterBody3D:
	var creative_mode := true

var _failed := false
var _observer := Observer.new()
var _host: FighterSpawner


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	arena.add_child(ground)
	arena.add_child(_observer)
	var camera := Camera3D.new()
	camera.position.y = 1.6
	_observer.add_child(camera)
	_host = FighterSpawner.for_player(_observer)
	_host._kit_salt = 42
	await physics_frame
	await physics_frame
	for kind: StringName in [&"knight", &"soldier", &"knight_archer", &"skeleton", &"skeleton_archer", &"mage", &"aptyne"]:
		await _encounter(kind)
		FighterSpawner.clear(_observer)
		await process_frame
	arena.free()
	print("Villager factions ", "FAILED" if _failed else "passed")
	quit(int(_failed))


func _spawn(kind: StringName, z: float) -> CharacterBody3D:
	# Level aim puts the spawn seven metres ahead, facing back towards +Z.
	_observer.position.z = z + 7.0
	var before := _host.get_child_count()
	var result := FighterSpawner.spawn(_observer, kind)
	if _host.get_child_count() <= before:
		_check(false, "Failed to place %s: %s" % [kind, result])
		return null
	return _host.get_child(before) as CharacterBody3D


func _encounter(kind: StringName) -> void:
	var villager := _spawn(&"villager", 0.0) as Villager
	var actor := _spawn(kind, -8.0)
	if not villager or not actor:
		return
	# Face the arrival across open ground, well outside melee range.
	villager.model.rotation.y = PI
	var start := villager.global_position
	var civilian := villager.combatant
	var fighter: Combatant = actor.combatant
	var hp := civilian.sheet.get_stat(&"hp")
	_check(villager.faction == &"knight" and civilian.faction == villager.faction, "Villager should be a knight ally")
	_check(not civilian.can_harm(fighter), "Villager could harm " + kind)
	var friendly := kind in [&"knight", &"soldier", &"knight_archer"]
	_check(fighter.can_harm(civilian) == (not friendly), "Incorrect hit rule for " + kind)
	for frame in 30:
		await physics_frame
	if friendly:
		_check(not actor.target, "%s targeted an ally" % kind)
		var hit := civilian.receive_arrow(fighter, villager.global_position + Vector3.UP, Vector3.BACK, 50)
		_check(not hit and civilian.sheet.get_stat(&"hp") == hp and villager.fear.state == Villager.Fear.State.CALM,
				"Friendly fire hurt or alarmed the villager: " + kind)
		return
	_check(actor.target == villager, "Oreum did not spot the villager: " + kind)
	_check(villager.fear.state == Villager.Fear.State.RUN and civilian.sheet.get_stat(&"hp") == hp,
			"Villager should flee on sight before taking damage from " + kind)
	for frame in 30:
		await physics_frame
	_check(villager.global_position.z > start.z + .3 and not civilian.request_attack(),
			"Villager should turn and run away from " + kind)
