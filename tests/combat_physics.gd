extends SceneTree
## Standalone Jolt integration test. Run with godot --headless -s tests/combat_physics.gd.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _fighter(layer: int, z: float) -> Combatant:
	var body := CharacterBody3D.new()
	body.position.z = z
	body.collision_layer = layer
	var shape := CollisionShape3D.new()
	shape.position.y = 0.9
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.3
	body.add_child(shape)
	var model := Node3D.new()
	model.name = "Model"
	body.add_child(model)
	var sheet := CharacterSheet.new()
	body.add_child(sheet)
	var fighter := Combatant.new()
	fighter.name = "Combatant"
	body.add_child(fighter)
	root.add_child(body)
	fighter.setup(sheet)
	return fighter


func _check(fighter: Combatant, expected: float, context: String) -> void:
	var hp := fighter.sheet.get_stat(&"hp")
	if not is_equal_approx(hp, expected):
		push_error("%s expected %s HP, got %s" % [context, expected, hp])
		_failed = true


func _run() -> void:
	var attacker := _fighter(4, 0)
	var defender := _fighter(8, 1.5)
	var base := Vector3(0, 1, 0.4)
	var left := PackedVector3Array([base, Vector3(-1, 1, 1)])
	var right := PackedVector3Array([base, Vector3(1, 1, 1)])
	var straight := PackedVector3Array([base, Vector3(0, 1, 1.55)])
	await physics_frame
	attacker.request_attack()
	attacker.advance(0.25)
	attacker.sample_blade(straight)
	_check(defender, 1000, "Wind-up")
	attacker.advance(0.05)
	attacker.sample_blade(left)
	attacker.advance(0.04)
	attacker.sample_blade(right)
	_check(defender, 750, "Fast arc")
	attacker.advance(0.04)
	attacker.sample_blade(straight)
	_check(defender, 750, "One hit per attack")
	var wall := StaticBody3D.new()
	wall.position = Vector3(0, 1, 0.8)
	wall.collision_layer = 2
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(2, 2, 0.1)
	wall.add_child(shape)
	root.add_child(wall)
	await physics_frame
	attacker.advance(0.5)
	attacker.request_attack()
	attacker.advance(0.3)
	attacker.sample_blade(straight)
	_check(defender, 750, "Blocked by wall")
	wall.queue_free()
	await process_frame
	await physics_frame
	attacker.advance(0.5)
	attacker.request_attack()
	attacker.advance(0.36)
	attacker.sample_blade(PackedVector3Array([base, Vector3(0, 1, 1.1)]))
	_check(defender, 750, "Short reach")
	attacker.advance(0.04)
	attacker.sample_blade(straight)
	_check(defender, 450, "Thrust tip")
	print("Blade sweep checks ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
