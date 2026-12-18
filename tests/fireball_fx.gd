extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/fireball_fx.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _run() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, .2, 6)
	shape.shape = box
	shape.position.y = -.1
	floor_body.add_child(shape)
	root.add_child(floor_body)
	await physics_frame

	var ground_hit := FireballFX.burst(Vector3.ZERO, 2.2)
	ground_hit.position = Vector3.UP * 1.3
	root.add_child(ground_hit)
	var normal := Vector3(.9, .3, -.2).normalized()
	var wall_hit := FireballFX.burst(normal, 2.2)
	wall_hit.position = Vector3(6, 1, 0)
	root.add_child(wall_hit)
	var hand := FireballFX.hand() as FireballFX
	root.add_child(hand)
	var ball := FireballFX.projectile()
	root.add_child(ball)
	_check(not FireballFX.FLAME.get_shader_uniform_list().is_empty(), "Flame shader must compile")
	for child in ball.get_children():
		if child is CPUParticles3D:
			_check(not child.local_coords, "Wake must stay behind the moving projectile")
	for i in 3:
		await physics_frame
	var marks := ground_hit.find_children("*", "Decal", false, false)
	_check(marks.size() == 1 and marks[0].global_position.length() < .01, "Body impact projects onto the floor")
	marks = wall_hit.find_children("*", "Decal", false, false)
	_check(marks.size() == 1 and marks[0].global_basis.y.is_equal_approx(normal), "Mark follows wall normal")
	ball.queue_free()
	paused = true
	var frozen := hand._time
	for i in 5:
		await process_frame
	_check(hand._time == frozen, "Inventory pause should freeze the palm effect")
	paused = false

	var body := CharacterBody3D.new()
	var sheet := CharacterSheet.new()
	body.add_child(sheet)
	var target := Combatant.new()
	body.add_child(target)
	root.add_child(body)
	target.setup(sheet)
	sheet.tags.add_tag(&"burning")
	FireballFX.burn(target)
	FireballFX.burn(target)
	_check(body.find_children("*", "FireballFX", false, false).size() == 1, "Burn refresh duplicated the emitter")
	sheet.tags.remove_tag(&"burning")
	for i in 2:
		await process_frame
	_check(not body.has_node("Burning"), "Extinguish on effect expiry")
	sheet.tags.add_tag(&"burning")
	FireballFX.burn(target)
	sheet.stats.set_base_value(&"hp", 0)
	for i in 2:
		await process_frame
	_check(not body.has_node("Burning"), "Extinguish on death")

	await create_timer(2.5).timeout
	_check(ground_hit.get_child_count() == 1 and ground_hit.get_child(0) is Decal, "Only the scorch should remain")
	await create_timer(8.7).timeout
	_check(not is_instance_valid(ground_hit) and not is_instance_valid(wall_hit), "Spent impact leaked")
	_check(is_instance_valid(hand), "Palm flame must remain until unequipped")
	print("Fireball effects ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
