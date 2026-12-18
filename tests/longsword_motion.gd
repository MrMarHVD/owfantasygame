extends SceneTree
## Run with godot --headless --path . -s res://tests/longsword_motion.gd
## Skeleton3D needs to be in the live scene tree to resolve global poses.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	test_grips_remain_planted_across_armed_transitions()
	test_cut_direction_and_thrust_reach()
	quit(1 if _failed else 0)


func assert_true(condition: bool, message := "Expected true") -> void:
	if not condition:
		push_error(message)
		_failed = true


func test_grips_remain_planted_across_armed_transitions() -> void:
	var model: Node3D = load("res://scenes/player/player_model.tscn").instantiate()
	root.add_child(model)
	var rig := model.get_node("Skeleton3D") as Skeleton3D
	var pose := LongswordPose.new(rig)
	var worst_slip := 0.0
	var worst_stretch := 0.0
	for action in [&"ready", &"cut_left", &"hit", &"cut_right", &"thrust", &"dodge",
			&"guard", &"block", &"parry", &"recoil", &"guard_break", &"death"]:
		for frame in 61:
			var velocity := Vector3.RIGHT * 4 if action == &"dodge" else Vector3.ZERO
			pose.update(action, frame / 60.0, velocity, true, 1.0 / 60.0)
			var grips := PackedVector3Array()
			for side in ["Left", "Right"]:
				var hand := rig.find_bone(side + "Hand")
				var wrist := rig.get_bone_global_pose(hand)
				var hilt := wrist * pose.wrist_in_sword(side == "Left").affine_inverse()
				grips.append(hilt.origin)
				grips.append(hilt * Vector3.UP)
				var local := rig.get_bone_pose(hand).origin
				worst_stretch = maxf(worst_stretch, local.distance_to(rig.get_bone_rest(hand).origin))
			for i in 2:
				worst_slip = maxf(worst_slip, grips[i].distance_to(grips[i + 2]))
	model.free()
	print("Maximum grip slip ", worst_slip, " m, wrist stretch ", worst_stretch, " m")
	assert_true(worst_slip < 0.001, "Hands separated from the sword")
	assert_true(worst_stretch < 0.001, "Wrist stretched beyond arm reach")


func test_cut_direction_and_thrust_reach() -> void:
	var model: Node3D = load("res://scenes/player/player_model.tscn").instantiate() as Node3D
	root.add_child(model)
	var rig := model.get_node("Skeleton3D") as Skeleton3D
	var pose := LongswordPose.new(rig)
	var attachment := rig.get_node("SwordHand/Longsword") as Node3D
	var tip := attachment.get_node("BladeTip") as Marker3D
	var reach := 0.0
	for action in [&"cut_left", &"cut_right", &"thrust"]:
		var left: bool = action == &"cut_left"
		var center := 0.38 if left else 0.36
		if action == &"thrust":
			center = 0.46
		for offset in [-0.06, 0.0, 0.06]:
			pose.update(action, center + offset, Vector3.ZERO, true, 0.1)
			var p := rig.get_bone_global_pose(rig.find_bone("RightHand")) * attachment.transform * tip.position
			if offset == 0.0:
				assert_true(absf(p.x) < 0.10 and p.y > 1 and p.y < 1.6, "Missed centreline")
				if action == &"thrust":
					assert_true(p.z > reach + 0.08, "Thrust should out-range cuts")
				else:
					assert_true(p.z > 1.45)
					reach = maxf(reach, p.z)
			elif action != &"thrust":
				assert_true(absf(p.x) > 0.6 and (p.x * offset < 0) == left, "Incorrect cut arc")
	model.free()
