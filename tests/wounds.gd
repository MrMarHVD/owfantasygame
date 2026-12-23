extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/wounds.gd

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)


func _run() -> void:
	var attacker := Combatant.new()
	# A successful guard puts the attacker into rebound, including its
	# stamina regeneration rules. Use the same setup as a live fighter.
	var sheet := CharacterSheet.new()
	attacker.add_child(sheet)
	root.add_child(attacker)
	attacker.setup(sheet)
	for scene in ["characters/wild_horse", "characters/wild_sheep", "characters/wild_cattle", "characters/wild_wolf", "player/player", "characters/sparring_partner"]:
		var body = load("res://scenes/" + scene + ".tscn").instantiate()
		root.add_child(body)
		body.set_physics_process(false)
		body.position = Vector3(14, 0, 27)
		body.rotation.y = 1.1
		var point := Vector3(.28, 1.2, 0)
		if body is HerdAnimal:
			body.start(body.position, 15, body)
			body.model.update_pose(&"walk", .2, 1.0)
			point.y = body.strike_height
		point = body.model.to_global(point)
		var fighter: Combatant = body.combatant
		var offset: Vector3 = body.model.global_basis.z
		var move := Combatant.MOVES[0]
		fighter.set_guard(true)
		fighter.receive_strike(attacker, move, offset, point)
		fighter.set_guard(false)
		fighter.advance(1)
		fighter.request_dodge(Vector3.LEFT)
		fighter.advance(.15)
		fighter.receive_strike(attacker, move, offset, point)
		fighter.advance(1)
		fighter.receive_strike(attacker, MoveDef.new(), offset, point)
		fighter.armored = true
		fighter.receive_strike(attacker, move, offset, point)
		fighter.armored = false
		fighter.has_blood = false
		fighter.receive_strike(attacker, move, offset, point)
		fighter.has_blood = true
		_check(_wounds(body).is_empty(), scene + " spawned wounds on protected contacts")
		var before := Time.get_ticks_usec()
		fighter.receive_strike(attacker, move, offset, point, Vector3.UP)
		var capture := Time.get_ticks_usec() - before
		var wound := await _await_wound(body, 1)
		if wound:
			print(scene, " capture us ", capture, " ready us ", Time.get_ticks_usec()-before, " surface ", wound.get_parent().name)
			_check(wound.get_parent().skin == wound.skin and wound.get_node(wound.skeleton) is Skeleton3D, scene + " detached wound")
			var center := _center(wound)
			print(" contact distance ", center.distance_to(point))
			_check(center.distance_to(point) < .24, scene + " distant wound")
			fighter.receive_strike(attacker, Combatant.MOVES[2], offset, point + Vector3.UP*.1)
			var second := await _await_wound(body, 2)
			_check(second != null and fighter.action == &"death", scene + " missing lethal mark")
			body.position += Vector3.RIGHT
			if body is HerdAnimal:
				body.model.update_pose(&"death", 1.1, 0.0)
				_check(_center(wound).distance_to(center + Vector3.RIGHT) > .1, scene + " wound failed to follow collapse")
		body.free()
	attacker.free()
	quit(1 if failed else 0)


func _wounds(body: Node) -> Array:
	return body.find_children("*", "MeshInstance3D", true, false).filter(func(n): return n is Wound)


func _await_wound(body: Node, count: int) -> Wound:
	var limit := Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < limit:
		await process_frame
		var wounds := _wounds(body)
		if wounds.size() == count and wounds.all(func(w): return w.mesh != null):
			return wounds.back()
	_check(false, "Timed out waiting for wound")
	return null


func _center(wound: Wound) -> Vector3:
	var rig := wound.get_node(wound.skeleton) as Skeleton3D
	var arrays := wound.mesh.surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var depth: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var closest := 0
	var best := INF
	for i in uvs.size():
		var d := uvs[i].length_squared() + depth[i].x * depth[i].x
		if d < best:
			best = d
			closest = i
	var result := Vector3.ZERO
	for b in 4:
		var bind: int = arrays[Mesh.ARRAY_BONES][closest * 4 + b]
		var bone := rig.find_bone(wound.skin.get_bind_name(bind))
		var pose := rig.get_bone_global_pose(bone) * wound.skin.get_bind_pose(bind)
		result += (pose * arrays[Mesh.ARRAY_VERTEX][closest]) * arrays[Mesh.ARRAY_WEIGHTS][closest * 4 + b]
	return rig.to_global(result)
