extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/first_person.gd

var failed := false
var player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _project(bone: String) -> Vector2:
	var rig: Skeleton3D = player.model.skeleton
	var point := rig.to_global(rig.get_bone_global_pose(rig.find_bone(bone)).origin)
	return player.camera.unproject_position(point) / root.get_visible_rect().size


func _visible(point: Vector2) -> bool:
	return Rect2(0, 0, 1, 1).has_point(point)


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	player = current_scene.get_node("Player")
	await _frames(18)
	var third: Camera3D = player.camera
	_key(KEY_V)
	await _frames(3)
	_check(player.first_person and player.camera == root.get_camera_3d(), "Toggle to eye camera")
	_check((player.camera.cull_mask & player.model.skeleton.get_node("Head").layers) == 0, "Head hidden")
	var rig := player.model.skeleton as Skeleton3D
	var tunic := player.model.get_equipped(PlayerAppearance.Slot.CHEST) as MeshInstance3D
	for part in [rig.get_node("Hands"), rig.get_node("LegsCloth"), rig.get_node("FeetCloth"), tunic]:
		_check(part.visible and (third.cull_mask & part.layers) != 0, "Orbit and shadows retain " + part.name)
		_check((player.camera.cull_mask & part.layers) == 0, "Eye camera hides " + part.name)
	player.rotate_camera(0.0, deg_to_rad(-57))
	await _frames(3)
	_check((player.camera.cull_mask & tunic.layers) == 0, "Chest hidden at 69 degrees")
	player.rotate_camera(0.0, deg_to_rad(-7))
	await _frames(3)
	_check((player.camera.cull_mask & tunic.layers) != 0 and absf(tunic.transparency - 0.5) < 0.01,
			"Smooth reveal at 76 degrees")
	_key(KEY_V)
	await _frames(3)
	_check(tunic.transparency == 0.0, "No armor fade left over in orbit")
	_key(KEY_V)
	player.rotate_camera(0.7, -1.6)
	await _frames(4)
	for part in [rig.get_node("LegsCloth"), rig.get_node("FeetCloth"), tunic]:
		_check((player.camera.cull_mask & part.layers) != 0 and part.transparency == 0.0, "Fully visible " + part.name)
	for bone in ["LeftFoot", "RightUpperLeg", "Spine"]:
		_check(_visible(_project(bone)), "Visible when looking down: " + bone)
	_check(player.model.global_basis.z.dot(-player.camera_rig.global_basis.z) > .999, "Body must face view")
	_key(KEY_C)
	await _frames(32)
	_check(_visible(_project("LeftFoot")), "Crouched feet visible")
	_check(player.is_sneaking and player.camera.global_position.y - player.position.y < 1.15, "Crouched")
	_key(KEY_C)
	player.rotate_camera(-.7, 1.34)
	await _frames(24)
	for weapon in [&"sword", &"axe"]:
		player.equip_weapon(weapon)
		await _frames(12)
		_check((player.camera.cull_mask & rig.get_node("Hands").layers) != 0, "Weapon grip visible")
		_check((player.camera.cull_mask & tunic.layers) == 0, "Weapons leave the torso hidden")
		var arms := tunic.get_node("EyeSleeves") as MeshInstance3D
		_check(arms.mesh.get_surface_count() > 0 and (player.camera.cull_mask & arms.layers) != 0, "Sleeves retained")
		_check(arms.skin == tunic.skin and arms.get_node(arms.skeleton) == rig, "Same pose as arm mesh")
		_check((third.cull_mask & arms.layers) == 0, "No duplicate sleeves in orbit")
		var blade: PackedVector3Array = player.animator.blade_segment()
		for hand in ["LeftHand", "RightHand"]:
			_check(_visible(_project(hand)), "Visible ready wrist " + hand)
		for point in blade:
			_check(player.camera.is_position_in_frustum(point), "Visible ready edge " + weapon)
		Input.action_press("guard")
		await _frames(14)
		_check(_visible(_project("RightHand")), "Guard wrist")
		Input.action_release("guard")
		await _frames(6)
		player.combatant.request_attack()
		await _frames(23)
		_check(_visible(_project("RightHand")), "Strike wrist")
		await _frames(43)
	player.equip_weapon(&"")
	player.equip_spell(&"fireball", false)
	await _frames(4)
	_check(player.spells.equipped() and (player.camera.cull_mask & rig.get_node("Hands").layers) != 0,
			"Spell hands visible")
	var armor := KnightArmor.make_piece(PlayerAppearance.Slot.CHEST)
	player.model.equip(PlayerAppearance.Slot.CHEST, armor)
	await _frames(3)
	_check((player.camera.cull_mask & armor.layers) == 0 and armor.has_node("EyeSleeves"), "Swapped chest stays hidden")
	player.model.equip(PlayerAppearance.Slot.CHEST, tunic)
	await _frames(3)
	_check(not armor.is_visible_in_tree() and tunic.visible, "Can restore tunic in eye camera")
	player.equip_spell(&"", false)
	await _frames(4)
	_check((player.camera.cull_mask & rig.get_node("Hands").layers) == 0, "Idle hands hidden")
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(25)
	_check(player.velocity.length() > 5.0, "Sprinting")
	Input.action_press("jump")
	await _frames(5)
	_check(player.velocity.y > 0.0, "Jumping")
	Input.action_release("jump")
	Input.action_release("move_forward")
	Input.action_release("sprint")
	for i in 70:
		await _frames(1)
		var eye: Vector3 = player.camera.global_position - player.global_position
		_check(Vector2(eye.x, eye.z).length() < 0.25, "No orbit lag beyond capsule")
	_key(KEY_I)
	await process_frame
	_check(paused, "Open inventory")
	_key(KEY_V)
	_check(player.first_person, "No toggle during inventory")
	_key(KEY_ESCAPE)
	await process_frame
	_key(KEY_V)
	await _frames(4)
	_check(root.get_camera_3d() == third, "Restore orbit camera")
	change_scene_to_file("res://scenes/dev/longsword_duel.tscn")
	await scene_changed
	player = current_scene.get_node("Player")
	await _frames(12)
	_key(KEY_V)
	var partner := current_scene.get_node("Partner") as CharacterBody3D
	partner.set_physics_process(false)
	partner.global_position = player.global_position + Vector3(0, 0, 1.65)
	player.target_locked = true
	player.combatant.request_attack()
	await _frames(32)
	_check(partner.combatant.sheet.get_stat(&"hp") == 750.0, "Locked first-person cut lands once")
	_check(player.camera.is_position_in_frustum(partner.global_position + Vector3.UP), "Lock keeps target visible")
	print("First person ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)
