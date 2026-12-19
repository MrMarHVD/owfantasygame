extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/catacomb_sleeper.gd

var failed := false
const Phase := CatacombSleeper.Phase


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


## Sample real physics ticks, including the handoff to and from the combat animator.
func _trace(guard: CatacombSleeper, rising: bool) -> void:
	var rig := guard.model.get_node("Skeleton3D") as Skeleton3D
	var speed := Engine.physics_ticks_per_second
	var ankles := {}
	var previous := {}
	var progress := guard._progress
	var moving_frames := 0
	for i in roundi(3.3 * speed):
		await physics_frame
		var t := guard._progress
		if t != progress:
			_check((t > progress) == rising, "Animation maintains direction")
			moving_frames += 1
		progress = t
		for bone in ["Head", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot"]:
			var point := rig.to_global(rig.get_bone_global_pose(rig.find_bone(bone)).origin)
			if bone.ends_with("Foot"):
				if t >= .70:
					if not ankles.has(bone):
						ankles[bone] = point
					_check(ankles[bone].distance_to(point) < .015, "Planted ankle slipped")
			elif previous.has(bone):
				_check(previous[bone].distance_to(point) * speed < 2.4, "Abrupt pose change in " + bone)
			previous[bone] = point
	_check(absf(float(moving_frames) / speed - (2.55 if rising else 2.9)) < .05, "Slow vigil animation")


func _run() -> void:
	var chamber := Node3D.new()
	chamber.transform = Transform3D(Basis(Vector3.UP, PI/2), Vector3(96, -16, 140))
	root.add_child(chamber)
	var floor_mesh := CityMesh.new()
	floor_mesh.box(Vector3.DOWN, Vector3(24,2,24), &"slate")
	floor_mesh.collider(Vector3.DOWN, Vector3(24,2,24))
	floor_mesh.instantiate(chamber, "Floor", OreicFurnishings.material(), 1)
	var garrison := Node3D.new()
	root.add_child(garrison)
	garrison.add_to_group(&"oreic_defenders")
	CatacombSleeper.install(chamber, garrison, 2864)
	var first := garrison.get_child(0) as CatacombSleeper
	var second := garrison.get_child(1) as CatacombSleeper
	var start := first.global_position
	var body := first.get_node("CollisionShape3D") as CollisionShape3D
	var mesh := first.model.get_node("Skeleton3D/Bones") as MeshInstance3D
	var rig := mesh.get_parent() as Skeleton3D
	await _wait(.5)
	var head := rig.get_bone_global_pose(rig.find_bone("Head")).origin
	_check(head.y > .48 and head.y < .78 and head.z < -.58, "Skull rests on head end of bier")
	_check(mesh.get_instance_shader_parameter(&"ember_strength") == 0., "Dark eye sockets")
	_check(absf(body.global_basis.y.dot(chamber.global_basis.z)) > .999, "Horizontal hurtbox on bier")
	_check(first._sleep_left > 145. and first._sleep_left < 331., "Long sleep interval")
	first._sleep_left = .01
	await _trace(first, true)
	_check(first.phase == Phase.WATCH and first.is_on_floor(), "Periodic watch on chamber floor")
	_check(body.global_basis.y.is_equal_approx(Vector3.UP), "Upright hurtbox on watch")
	_check(first.global_position.distance_to(first._vigil.home) < .04, "Standing alongside bier")
	_check(second.phase == Phase.ASLEEP, "Watches are independent")
	_check(mesh.get_instance_shader_parameter(&"ember_strength") == 1., "Awake eyes")
	_check(first._vigil.remaining > 10. and first._vigil.remaining <= 26., "Brief watch duration")
	first._vigil.remaining = 0.
	await _trace(first, false)
	_check(first.phase == Phase.ASLEEP and first.global_position.is_equal_approx(start), "Return to own bier")
	_check(mesh.get_instance_shader_parameter(&"ember_strength") == 0., "Eyes dark again")
	var knight := FighterSpawner.make_fighter(&"knight", 17, 31) as FactionFighter
	knight.faction = &"knight"
	knight.position = chamber.to_global(Vector3(7.,0,0))
	root.add_child(knight)
	knight.set_physics_process(false)
	await _wait(.5)
	_check(first.phase == Phase.ASLEEP, "Passing the entrance is safe")
	knight.global_position = chamber.global_position
	await _wait(.5)
	_check(first.phase == Phase.RISING and second.phase == Phase.RISING, "Intruder wakes both")
	second.combatant.sheet.stats.set_base_value(&"hp", 0.)
	await _wait(1.4)
	_check(first.phase == Phase.WATCH, "Alarmed rise finishes faster than a periodic watch")
	await _wait(.5)
	_check(second.combatant.action == &"death" and not second.is_physics_processing(), "Death interrupts rise")
	_check(first.phase == Phase.WATCH and first.target == knight, "Hands combat back to faction AI")
	knight.queue_free()
	await _wait(20.)
	_check(first.phase == Phase.ASLEEP, "Return to sleep after losing quarry")
	first._sleep_left = .01
	await _wait(2.9)
	first._vigil.remaining = 0.
	await _wait(1.25)
	_check(first.phase == Phase.RECLINING, "Settling back onto the bier")
	var before := first._progress
	var intruder := FighterSpawner.make_fighter(&"knight", 11, 57) as FactionFighter
	intruder.faction = &"knight"
	intruder.position = chamber.global_position
	root.add_child(intruder)
	intruder.set_physics_process(false)
	await _wait(.26)
	_check(first.phase == Phase.RISING and absf(first._progress - before) < .18,
			"Intruder reverses the recline from its current pose")
	print("Catacomb sleepers ", "failed" if failed else "passed")
	quit(int(failed))
