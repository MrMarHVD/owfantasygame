extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/burning_ground.gd

const Fire := preload("res://scripts/world/burning_ground.gd")
var _stage := Node3D.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame


func _solid(point: Vector3, size: Vector3, layer := 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = point
	body.collision_layer = layer
	var part := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	part.shape = box
	body.add_child(part)
	_stage.add_child(body)
	return body


func _actor(point: Vector3, layer := 8) -> Combatant:
	var body := CharacterBody3D.new()
	body.collision_layer = layer
	body.position = point
	for y in [.65, 1.3]:
		var part := CollisionShape3D.new()
		part.position.y = y
		part.shape = SphereShape3D.new()
		body.add_child(part)
	var sheet := CharacterSheet.new()
	sheet.name = "CharacterSheet"
	var target := Combatant.new()
	target.name = "Combatant"
	body.add_child(sheet)
	body.add_child(target)
	_stage.add_child(body)
	target.setup(sheet)
	return target


func _run() -> void:
	root.add_child(_stage)
	_stage.position = Vector3(-37, 11, 61)
	_solid(Vector3(0, -.1, 0), Vector3(120, .2, 8))
	_solid(Vector3(-.8, 1.2, 0), Vector3(.05, 2.4, 5), 2)
	_solid(Vector3(0, 1.9, 0), Vector3(5, .2, 5), 2)
	var walker := _actor(Vector3(3.5, 0, 0), 4)
	var exposed := _actor(Vector3(.5, 0, 0))
	var behind := _actor(Vector3(-1.5, 0, 0))
	var above := _actor(Vector3(0, 2, 0))
	var jumper := _actor(Vector3(0, .95, 1))
	await _wait(2)
	var point := _stage.global_position
	Fire.ignite(_stage, point + Vector3.UP, 2.6, 4.0)
	_check(get_node_count_in_group(Fire.GROUP) == 0, "Fire needs a surface")
	Fire.ignite(_stage, point, 2.6, 1.0)
	Fire.ignite(_stage, point, 2.6, 5.0)
	_check(get_node_count_in_group(Fire.GROUP) == 1, "Reheat a single field")
	var fire := get_first_node_in_group(Fire.GROUP) as Fire
	var jets := fire._flames.get_child(0) as CPUParticles3D
	_check(jets.emission_points.size() > 16 and fire._marks.size() > 2, "Flames and carbon cover the ground")
	for anchor in jets.emission_points:
		_check(anchor.x > -.8 and anchor.y < .1, "Flames stay on the exposed floor")
	Fire.extinguish(_stage, point + Vector3.LEFT * 1.5, 3.0)
	await _wait(38)
	_check(exposed.sheet.get_stat(&"hp") == 965 and exposed.get_parent().has_node("Burning"),
			"First contact damages once and sets the victim alight")
	walker.get_parent().position.x = 1.6
	await _wait(32)
	_check(exposed.sheet.get_stat(&"hp") == 930, "Standing in flames takes another hit")
	_check(walker.sheet.get_stat(&"hp") == 965, "Player steps into established fire")
	for safe in [behind, above, jumper]:
		_check(safe.sheet.get_stat(&"hp") == 1000, "Walls, upper floors and air prevent contact")
	walker.get_parent().position.x = 3.5
	await _wait(36)
	_check(walker.sheet.get_stat(&"hp") == 965 and not walker.get_parent().has_node("Burning"),
			"No lingering damage after walking out")
	Fire.extinguish(_stage, point, 3.0)
	var hp := exposed.sheet.get_stat(&"hp")
	await _wait(38)
	_check(not jets.emitting and exposed.sheet.get_stat(&"hp") == hp, "Ice stops flames and damage")
	Fire.ignite(_stage, point, 2.6, 1.0)
	await _wait(106)
	_check(exposed.sheet.get_stat(&"hp") == hp - 35, "Cooled field can reignite and expire naturally")

	var caster := _actor(Vector3(7, 0, 0))
	var ally := _actor(Vector3(7.5, 0, 0))
	var enemy := _actor(Vector3(8, 0, 0))
	caster.faction = &"skeleton"
	ally.faction = &"skeleton"
	enemy.faction = &"knight"
	await _wait(2)
	enemy.sheet.effects.apply_effect(Fire.BURN)
	Fire.ignite(_stage, caster.get_parent().global_position, 2.6, 6.0, caster.get_parent())
	await _wait(249)
	_check(enemy.sheet.get_stat(&"hp") == 720, "Ground and initial burning never double tick")
	_check(ally.sheet.get_stat(&"hp") == 1000, "Factions protect allied fighters")
	caster.get_parent().queue_free()
	await _wait(44)
	_check(enemy.sheet.get_stat(&"hp") < 720 and ally.sheet.get_stat(&"hp") == 1000,
			"Ground fire outlasts the source and retains faction rules")

	var slope := _solid(Vector3(-9, 2.8, 0), Vector3(6, .4, 6))
	slope.rotation.x = .37
	await _wait(2)
	Fire.ignite(_stage, slope.to_global(Vector3.UP * .2), 2.6, 2.0)
	var hill := get_nodes_in_group(Fire.GROUP).back() as Fire
	var flames := hill._flames.get_child(0) as CPUParticles3D
	for anchor in flames.emission_points:
		_check(absf(anchor.dot(slope.global_basis.y) - .055) < .01, "Flames track terrain slope")
	var wet := func(_host: Node3D, at: Vector3) -> bool: return at.z < _stage.global_position.z - .5
	var old_height := hill.global_position.y
	slope.position.y -= .8
	await _wait(2)
	Fire.settle(_stage, hill.global_position, 4.0, wet)
	_check(is_equal_approx(hill.global_position.y, old_height - .8), "Flames follow a second excavation")
	for anchor in flames.emission_points:
		_check(anchor.z > -.55, "Avoid newly submerged ground")
	slope.queue_free()
	await _wait(42)
	_check(not is_instance_valid(hill), "Fire retires when terrain unloads")
	var dry := _actor(Vector3(-15, 0, .5))
	var damp := _actor(Vector3(-15, 0, -.8))
	await _wait(2)
	Fire.ignite(_stage, point + Vector3.LEFT * 15, 2.2, 2.0, null, wet)
	await _wait(42)
	_check(dry.sheet.get_stat(&"hp") == 965 and damp.sheet.get_stat(&"hp") == 1000, "Shoreline stops fire")
	for i in Fire.LIMIT + 2:
		Fire.ignite(_stage, point + Vector3.RIGHT * (15 + 2 * i), 1.0, 2.0)
	await _wait(3)
	_check(get_node_count_in_group(Fire.GROUP) == Fire.LIMIT, "Repeated strikes respect field budget")
	await _wait(920)
	_check(get_node_count_in_group(Fire.GROUP) == 0, "Final smoke and ashes fade")
	_stage.free()
	print("Burning ground ", "FAILED" if _failed else "passed")
	quit(int(_failed))
