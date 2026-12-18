extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/second_sight.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _body(where: Vector3) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.position = where
	var sheet := CharacterSheet.new()
	sheet.name = "CharacterSheet"
	body.add_child(sheet)
	root.add_child(body)
	return body


func _solid(where: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = where
	body.collision_layer = layer
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	root.add_child(body)
	return body


func _sample() -> void:
	for i in 14:
		await physics_frame


func _run() -> void:
	var definition := GameDatabase.get_default().get_spell(&"second_sight")
	_check(definition.chakra_id == &"brow" and definition.tier_index == 1, "Brow tier I")
	_check(definition.costs[&"mana"] == 18 and definition.cast_range == 24, "Cost and range")
	_check(not SecondSightSpell.EYE.get_shader_uniform_list().is_empty(), "Iris shader")
	_check(not SecondSightSpell.MARK.get_shader_uniform_list().is_empty(), "Marker shader")
	_check(not SecondSightSpell.TRACK.get_shader_uniform_list().is_empty(), "Footprints shader")
	var caster := _body(Vector3(10, 0, 0))
	var npc := _body(Vector3(10, 0, -9))
	var distant := _body(Vector3(10, 0, 24.2))
	var dead := _body(Vector3(10, 0, -6))
	dead.get_node("CharacterSheet").stats.set_base_value(&"hp", 0)
	_solid(Vector3(10, -0.1, 0), Vector3(60, 0.2, 60), 1)
	var hand := SecondSightSpell.hand()
	var other := SecondSightSpell.hand()
	caster.add_child(hand)
	caster.add_child(other)
	await _sample()
	var sight := caster.get_node("SecondSight") as SecondSightSpell
	_check(sight._hands == 2 and sight._trails.size() == 1, "Shared tracker, no self, dead or out-of-range")
	npc.position.x += 0.72
	await _sample()
	_check(sight._prints.size() == 1 and not sight._tracks, "Collect only while equipped, hidden before cast")
	SecondSightSpell.launch(caster, definition, caster.global_position, Vector3.ZERO)
	await _sample()
	var mark: MeshInstance3D = sight._trails[npc.get_instance_id()].eye
	_check(mark.visible and mark.global_position.x == npc.position.x, "Marker follows position")
	_check(sight._tracks.multimesh.visible_instance_count == 1, "Reveals existing step")
	_check(sight._prints[0].basis.y.dot(Vector3.RIGHT) > 0.99 and absf(sight._prints[0].origin.y - 0.08) < 0.02, "Grounded step along motion")
	npc.position.x += 0.7
	await _sample()
	_check(sight._prints.size() == 2 and (sight._prints[0].origin.z + 9.0) * (sight._prints[1].origin.z + 9.0) < 0.0, "Alternating footfalls")
	var wall := _solid(Vector3(10, 1, -4), Vector3(5, 3, 1), 2)
	await _sample()
	_check(not mark.visible, "Rock blocks detection")
	wall.queue_free()
	hand.queue_free()
	other.queue_free()
	await _sample()
	_check(sight._hands == 0 and mark.visible, "Persists after swapping weapons")
	var time := sight._clock
	paused = true
	for i in 8:
		await process_frame
	_check(time == sight._clock, "Pause freezes spell duration")
	paused = false
	npc.queue_free()
	distant.position.z = 22
	await _sample()
	_check(not is_instance_valid(mark) and sight._trails.has(distant.get_instance_id()), "Streamed-out cleanup and new targets")
	for i in 300:
		await physics_frame
	_check(sight._tracks.multimesh.visible_instance_count == 0, "Old prints fade")
	for i in 190:
		await physics_frame
	_check(not is_instance_valid(sight), "Release all resources")
	print("Second Sight ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
