extends SceneTree
## Headless Jolt checks for piercing, occlusion and the visual tail.

const LANCE := preload("res://data/spells/spark_lance.tres")
var _world := Node3D.new()
var _caster: CharacterBody3D
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)


func _body(z: float, x := 0.0) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.position = Vector3(x, 0, z)
	body.collision_layer = 8
	for y in [1.15, 1.35]:
		var part := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.3
		part.position.y = y
		part.shape = sphere
		body.add_child(part)
	var sheet := CharacterSheet.new()
	sheet.name = "CharacterSheet"
	body.add_child(sheet)
	var fighter := Combatant.new()
	fighter.name = "Combatant"
	body.add_child(fighter)
	_world.add_child(body)
	fighter.setup(sheet)
	return body


func _wall(z: float, layer: int) -> void:
	var solid := StaticBody3D.new()
	solid.collision_layer = layer
	solid.position = Vector3(0, 1.2, z)
	var part := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2, 3, 0.025)
	part.shape = box
	solid.add_child(part)
	_world.add_child(solid)


func _cast() -> void:
	var start := _caster.global_position + Vector3(0, 1.25, 0.45)
	SparkLanceSpell.launch(_caster, LANCE, start, start + Vector3.BACK * 2.6)


func _expect(body: CharacterBody3D, hp: float) -> void:
	var actual: float = body.get_node("CharacterSheet").get_stat(&"hp")
	_check(is_equal_approx(actual, hp), "%s should have %s hp, received %s" % [body.position, hp, actual])


func _run() -> void:
	_world.position = Vector3(1, -2, 3)
	root.add_child(_world)
	_caster = _body(0)
	_caster.collision_layer = 4
	var palm := SparkLanceSpell.hand()
	_caster.add_child(palm)
	var friend := _body(1.6)
	friend.add_to_group("player_allies")
	var first := _body(2.8)
	var second := _body(2.9)
	var distant := _body(28.3)
	var beyond := _body(28.9)
	var aside := _body(7.0, 0.5)
	await physics_frame
	await physics_frame
	_check(LANCE.cast_range == 28.0 and LANCE.costs[&"mana"] == 24.0, "Lance tuning")
	_check(palm._material.shader.get_shader_uniform_list().size() >= 2, "Lance shader")
	_cast()
	_expect(_caster, 1000)
	_expect(first, 700)
	_expect(second, 700)
	_expect(distant, 700)
	_expect(beyond, 1000)
	_expect(aside, 1000)
	_expect(friend, 1000)
	_check(first.get_node("Combatant").action == &"hit", "Lance interrupts on impact")
	var bolt := _world.get_node("SparkLance") as SparkLanceFX
	_check(bolt != null and bolt._arcs.mesh.get_aabb().size.z >= 28.0, "Beam reaches maximum range")
	for frame in 48:
		await physics_frame
	_check(not is_instance_valid(bolt) and is_instance_valid(palm), "Only the hand glow persists")
	_wall(9.0, 2)
	await physics_frame
	_cast()
	_expect(first, 400)
	_expect(distant, 700)
	bolt = _world.get_node("SparkLance")
	_check(bolt._arcs.mesh.get_aabb().size.z < 9.0, "Discharge stops at cover")
	_check(not bolt.find_children("*", "CPUParticles3D", true, false).is_empty(),
			"Contact sparks on barrier")
	_wall(0.2, 1)
	await physics_frame
	_cast()
	_expect(first, 400)
	_expect(_caster, 1000)
	_world.free()
	print("Spark Lance ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
