extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/highroad_catacomb.gd
## Approach on foot, probe every generated doorway, and take the stair
## back to daylight without resetting the resident population.

var player: CharacterBody3D
var cat: Catacomb
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _run() -> void:
	var scene := preload("res://scenes/dev/highroad.tscn").instantiate()
	root.add_child(scene)
	player = scene.player
	cat = scene.catacomb
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_F3
	key.shift_pressed = true
	scene._unhandled_key_input(key)
	var z := cat.position.z
	_check(player.position.is_equal_approx(scene._position_at(z)), "Shift+F3 approach")
	for frame in 20:
		await physics_frame
	_check(not cat.visible and not scene._chart._below, "The pass starts above ground")
	if not await _walk_to(cat.to_global(CatacombPlan.ENTRY)):
		quit(1)
		return
	_check(cat.visible and scene._chart._below and not scene.light.sun.visible, "Depth transition")
	_check(scene.light.environment.volumetric_fog_enabled, "Dust scattering disabled")
	_check(cat.find_children("Daybreak", "SpotLight3D", true, false).size() == 4, "Roof fissures")
	_check(cat.chambers.size() == 23, "Incomplete floor")
	var casters := 0
	var guards := 0
	for actor in cat.garrison.get_children():
		if actor is AptyneCaster:
			casters += 1
		if actor is CatacombSleeper:
			guards += 1
			_check(actor.phase == CatacombSleeper.Phase.ASLEEP, "Idle skeleton should sleep")
	_check(casters == 4 and guards == 8, "Expected four Aptynes and eight sleeping guards")
	_check(cat.find_children("GraveGoods", "", true, false).size() == 2, "Treasure vaults")
	_check_weathering()
	_check_passages()
	var first := cat.plan.rooms[Vector2i.UP]
	_check(first.kind == &"crypt", "Highroad's first crypt")
	await _walk_to(cat.to_global(first.center))
	var party := cat.garrison.get_child_count()
	await _walk_to(cat.to_global(CatacombPlan.ENTRY))
	await _walk_to(scene._position_at(z))
	_check(not cat.visible and not scene._chart._below and scene.light.sun.visible, "Return to daylight")
	_check(cat.garrison.get_child_count() == party, "Garrison persisted")
	print("Round trip: ", player.position, ", ", casters, " Aptynes and ", guards, " tomb guards")
	quit(1 if failed else 0)


func _walk_to(goal: Vector3) -> bool:
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for frame in 1050:
		var offset := (goal - player.position).slide(Vector3.UP)
		if offset.length() < .23:
			break
		var yaw := atan2(-offset.x, -offset.z)
		player.rotate_camera(angle_difference(player._camera_yaw, yaw), 0.0)
		await physics_frame
	Input.action_release("move_forward")
	Input.action_release("sprint")
	for frame in 12:
		await physics_frame
	var reached := player.position.distance_to(goal) < 1.1 and player.is_on_floor()
	_check(reached, "Walk to %s stopped at %s" % [goal, player.position])
	print("Player at ", player.position)
	return reached


## Verify the actual streamed rooms, including material overrides and
## the handoff from the flagstone mesh to the plant scatter.
func _check_weathering() -> void:
	var leaf := CityPaint.COLORS.keys().find(&"leaf_dark")
	var finish := CatacombVault.material()
	for slot in [&"fracture", &"rock", &"sandstone", &"grit", &"cut", &"noise_field"]:
		var texture := finish.get_shader_parameter(slot) as Texture2D
		_check(texture != null and texture == CatacombBurials.material().get_shader_parameter(slot),
				"Stone detail missing from masonry or burial slabs: " + slot)
	for cell in cat.chambers:
		var room := cat.chambers[cell]
		var info := cat.plan.rooms[cell]
		var vault := room.get_node("Vault") as MeshInstance3D
		_check(vault.get_instance_shader_parameter(&"passages") == info.doors, "Recess shading")
		_check(room.get_node("Bedrock").material_override == finish, "Bedrock material")
		var wet := CatacombSeep.basin(info.seed_value, info.kind, info.doors) != Vector4.ZERO
		_check(room.has_node("Seep") == wet, "Pool placement in " + room.name)
		_check(not room.has_meta(&"floor_seams"), "Temporary planting data retained")
		var debris := room.get_node("Rootfall") as MeshInstance3D
		var colours: PackedColorArray = debris.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var planted := false
		for colour in colours:
			if roundi(colour.a * 255.0) == leaf:
				planted = true
				break
		_check(planted == (wet or room.has_node("Daybreak")), "Ground cover in " + room.name)


func _check_passages() -> void:
	var space := cat.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.86
	capsule.radius = .38
	var beam := PhysicsShapeQueryParameters3D.new()
	beam.shape = capsule
	beam.collision_mask = 2
	var checked := 0
	for room in cat.plan.rooms.values():
		for i in 2:
			if not room.doors & (1 << i):
				continue
			var step: Vector2i = CatacombPlan.DIRECTIONS[i]
			var next := cat.plan.rooms[room.cell + step]
			var start := cat.to_global(room.center)
			var end := cat.to_global(next.center)
			beam.transform = Transform3D(Basis.IDENTITY, start + Vector3.UP * .97)
			beam.motion = end - start
			_check(space.cast_motion(beam)[0] == 1.0, "Blocked passage from %s to %s" % [start, end])
			for j in 34:
				var p := start.lerp(end, (j + .5) / 34.0)
				var query := PhysicsRayQueryParameters3D.create(p + Vector3.UP * .12, p - Vector3.UP * .12, 1)
				_check(not space.intersect_ray(query).is_empty(), "Missing floor at %s" % p)
			checked += 1
	print("Checked ", checked, " passages")
