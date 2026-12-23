extends SceneTree
## Exercise the actual mixer, seeded bodies and a moving entry into cover.
## godot --headless --fixed-fps 60 -s res://tests/villager_cower.gd

const VILLAGER := preload("res://scenes/characters/villager.tscn")
const STEP := 1.0 / 60.0
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok and not _failed:
		_failed = true
		push_error(message)


func _run() -> void:
	for key in [9402, 515]:
		_check_pose(key)
	print("Villager cower ", "FAILED" if _failed else "passed")
	quit(int(_failed))


func _check_pose(key: int) -> void:
	var actor := VILLAGER.instantiate() as Villager
	actor.appearance_seed = key
	root.add_child(actor)
	actor.set_physics_process(false)
	var anim := actor.animator
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var rig := actor.model.skeleton
	var previous := {}
	var speed := 4.0
	for frame in range(-46, 135):
		var cower := frame >= 0 and frame < 68
		speed = move_toward(speed, 0.0 if cower else 4.0, 14.0 * STEP)
		anim.update_state(STEP, speed, cower, false, 0.0)
		actor._pose.update(STEP, cower)
		anim.advance(STEP)
		var head := rig.get_bone_global_pose(rig.find_bone("Head"))
		for side in ["Left", "Right"]:
			var hand := rig.get_bone_global_pose(rig.find_bone(side + "Hand"))
			if frame >= 0 and frame <= 100:
				var last: Transform3D = previous[side]
				_check(hand.origin.distance_to(last.origin) < .15, "Wrist jumped during transition")
				var rotation := hand.basis.get_rotation_quaternion()
				_check(rotation.angle_to(last.basis.get_rotation_quaternion()) < .65, "Wrist flipped")
			if frame >= 35 and cower:
				var local := head.affine_inverse() * hand.origin
				var lateral := local.x if side == "Left" else -local.x
				_check(head.basis.z.y < -.65 and head.origin.y < 1.34, "Head should be tucked down")
				_check(lateral > .09 and lateral < .15 and local.y > .08 and local.y < .15
						and absf(local.z) < .08, "Wrist must track the temple")
			if frame > 120:
				_check(hand.origin.y < head.origin.y - .25, "Hands should leave the head")
			previous[side] = hand
	actor._pose.update(STEP, true)
	actor._pose.cancel()
	_check(not anim.mixer_applied.is_connected(actor._pose._cover), "Death should release the overlay")
	actor.free()
