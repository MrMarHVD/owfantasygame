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

	var ground_hit := FireballFX.burst(Vector3.ZERO, 2.2) as FireballFX
	ground_hit.position = Vector3.UP * 1.3
	root.add_child(ground_hit)
	var air_hit := FireballFX.burst(Vector3.ZERO, 2.2)
	air_hit.position = Vector3.UP * 7.0
	root.add_child(air_hit)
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
	_check(not air_hit.has_node("SurfaceFire"), "Aerial hits leave no floating fires")
	var patch := ground_hit.get_node("SurfaceFire") as FireballFX
	_check(patch.global_position.length() < .01, "Surface fire stays on the floor beneath a victim")
	var jets := patch.get_child(0) as CPUParticles3D
	_check(jets.emission_points.size() >= 10, "Spread flames on solid ground")
	for anchor in jets.emission_points:
		_check(anchor.y > 0 and anchor.y < .1, "All fire sources touch ground")
	ball.queue_free()
	paused = true
	var frozen := hand._time
	var heat_age := patch._surface_age
	for i in 5:
		await process_frame
	_check(hand._time == frozen, "Inventory pause should freeze the palm effect")
	_check(heat_age == patch._surface_age, "Inventory pause should freeze surface burn")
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
	var burn := body.get_node("Burning")
	var tongues := burn.get_child(0) as CPUParticles3D
	var haze := burn.get_child(1) as CPUParticles3D
	_check(tongues.local_coords and not haze.local_coords, "Moving victim trails smoke without shedding flames")
	sheet.tags.remove_tag(&"burning")
	for i in 2:
		await process_frame
	_check(not body.has_node("Burning"), "Extinguish on effect expiry")
	_check(not tongues.emitting and not haze.emitting, "Existing smoke dissipates after extinguishing")
	sheet.tags.add_tag(&"burning")
	FireballFX.burn(target)
	sheet.stats.set_base_value(&"hp", 0)
	for i in 2:
		await process_frame
	_check(not body.has_node("Burning"), "Extinguish on death")

	await create_timer(3.0).timeout
	_check(not is_instance_valid(air_hit), "Aerial burst releases its effects")
	_check(not is_instance_valid(burn), "Body smoke dissipates")
	_check(jets.emitting and patch._light.light_energy > 0, "Surface flames outlive the impact flash")
	var fresh_heat := ground_hit._scorch.emission_energy
	await create_timer(5.0).timeout
	_check(not jets.emitting and patch._light.light_energy == 0, "Fire burns down to drifting smoke")
	_check(ground_hit._scorch.emission_energy < fresh_heat, "Coals gradually cool")
	var repeat := FireballFX.burst(Vector3.UP, 2.2)
	repeat.position.x = .25
	root.add_child(repeat)
	for i in 3:
		await physics_frame
	_check(get_nodes_in_group(FireballFX.PATCHES).size() == 2, "Nearby repeated impact merges with existing fire")
	_check(jets.emitting and patch._surface_age < .1, "Repeated breath reignites smouldering fuel")
	await create_timer(10.0).timeout
	_check(ground_hit.get_child_count() == 1 and ground_hit.get_child(0) is Decal, "Only the scorch should remain")
	_check(not is_instance_valid(repeat), "Spent flash leaked")
	await create_timer(11.3).timeout
	_check(not is_instance_valid(ground_hit) and not is_instance_valid(wall_hit), "Spent impact leaked")
	_check(is_instance_valid(hand), "Palm flame must remain until unequipped")

	var arena := Node3D.new()
	root.add_child(arena)
	for i in FireballFX.PATCH_LIMIT + 5:
		var strike := FireballFX.burst(Vector3.UP, 1.25)
		strike.position.x = 2.0 * i
		arena.add_child(strike)
	for i in 3:
		await physics_frame
	_check(get_nodes_in_group(FireballFX.PATCHES).size() == FireballFX.PATCH_LIMIT, "Limit simultaneous patches")
	arena.free()
	_check(get_nodes_in_group(FireballFX.PATCHES).is_empty(), "No lingering fire after arena exit")
	print("Fireball effects ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
