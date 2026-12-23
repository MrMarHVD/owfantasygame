extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/ice_storm_fx.gd
## Exercise the storm against real sloping, obstructed and disappearing supports.

var _failed := false
var _world := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _solid(center: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.position = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_world.add_child(body)
	return body


func _storm(normal := Vector3.UP) -> IceStormFX:
	var field := IceStormFX.storm(normal, SpellDelivery.STORM_RADIUS, SpellDelivery.STORM_DURATION) as IceStormFX
	_world.add_child(field)
	return field


func _run() -> void:
	root.add_child(_world)
	_world.position = Vector3(230, 6, -120)
	var ground := _solid(Vector3.ZERO, Vector3(12, 1, 12), 1)
	ground.rotation.z = 0.49
	var normal := ground.basis.y
	ground.position = normal * -0.5
	await physics_frame
	await physics_frame
	var field := _storm(normal)
	_check(field._supports.size() == IceStormFX.ICICLES, "Every icicle finds the sloping surface")
	for ray in field._supports:
		var contact := (ray.from + ray.to) * 0.5
		_check(absf(ground.to_local(contact).y - 0.5) < 0.001, "Contact lies on the actual plane")
		_check(ray.to.direction_to(ray.from).dot(normal) > 0.999, "Support follows its face normal")
	await create_timer(SpellDelivery.STORM_DURATION + 1.0).timeout
	_check(not field._snow.visible and not field._light.visible, "Weather ends before the ice")
	_check(field._formation.visible and not field._supports.has(null), "Ice stays seated after damage")
	var age := field._age
	paused = true
	await process_frame
	await process_frame
	paused = false
	_check(field._age == age, "Pause suspends melting")
	await create_timer(IceStormFX.LINGER + IceStormFX.THAW).timeout
	_check(not is_instance_valid(field), "Ice and rime disappear after thawing")

	ground.rotation = Vector3.ZERO
	ground.position = Vector3.DOWN * 0.5
	_solid(Vector3(0.6, 2, 0), Vector3(0.2, 4, 12), 2)
	await physics_frame
	field = _storm()
	_check(not field._supports.is_empty() and field._supports.size() < IceStormFX.ICICLES,
			"Cover intercepts part of the storm")
	for ray in field._supports:
		_check(_world.to_local(ray.from).x < 0.6, "No ice behind cover")
	ground.queue_free()
	for i in IceStormFX.ICICLES:
		await physics_frame
	_check(field._supports.count(null) == field._supports.size(), "Removed terrain leaves no floating crystals")
	for i in IceStormFX.FIELD_LIMIT + 1:
		var empty := _storm()
		_check(empty._formation.multimesh.visible_instance_count == 0, "Misses create no ice")
	await process_frame
	await process_frame
	_check(get_node_count_in_group(IceStormFX.STORMS) == IceStormFX.FIELD_LIMIT, "Repeated casts are bounded")
	_world.free()
	print("Ice Storm contacts ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
