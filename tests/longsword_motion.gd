extends SceneTree
## Run with godot --headless --path . -s res://tests/longsword_motion.gd
## Skeleton3D needs to be in the live scene tree to resolve global poses.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	test_grips_remain_planted_across_armed_transitions()
	test_cut_direction_and_thrust_reach()
	test_guard_clearance()
	test_readability_and_flow()
	test_sloped_approaches()
	test_sword_reactions()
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
			&"guard", &"block", &"deflected", &"parry", &"recoil", &"guard_break", &"death"]:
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


## Approximate the clothed torso and sleeves with capsules along the bone axes.
func test_guard_clearance() -> void:
	var model := load("res://scenes/player/player_model.tscn").instantiate() as Node3D
	root.add_child(model)
	var rig := model.get_node("Skeleton3D") as Skeleton3D
	var pose := LongswordPose.new(rig)
	var chest_clearance := INF
	var sleeve_clearance := INF
	for action in [&"ready", &"guard", &"block", &"parry", &"guard", &"guard_break"]:
		for frame in 45:
			pose.update(action, frame / 60.0, Vector3.ZERO, true, 1.0 / 60.0)
			var chest := rig.get_bone_global_pose(rig.find_bone("UpperChest")).origin
			var arms := PackedVector3Array()
			for side in ["Left", "Right"]:
				var elbow := rig.get_bone_global_pose(rig.find_bone(side + "LowerArm")).origin
				var wrist := rig.get_bone_global_pose(rig.find_bone(side + "Hand")).origin
				arms.append(elbow)
				arms.append(wrist)
				var near := Geometry3D.get_closest_points_between_segments(
					elbow, wrist, chest - Vector3.UP * 0.1, chest + Vector3.UP * 0.09)
				chest_clearance = minf(chest_clearance, near[0].distance_to(near[1]))
			var pair := Geometry3D.get_closest_points_between_segments(arms[0], arms[1], arms[2], arms[3])
			sleeve_clearance = minf(sleeve_clearance, pair[0].distance_to(pair[1]))
	model.free()
	assert_true(chest_clearance >= 0.18, "Forearm entered the chest during defence")
	assert_true(sleeve_clearance >= 0.10, "Forearms crossed during defence")


func test_readability_and_flow() -> void:
	var pose := LongswordMotion.new()
	pose.sample(&"cut_left", 0.05)
	var anticipation: float = pose.yaw - LongswordMotion.READY[2]
	print("Left cut wind-up after 50 ms ", anticipation, " degrees")
	assert_true(anticipation > 16.0 and anticipation < 45.0, "Opening cue outside intended range")
	var peak_change := 0.0
	for key in LongswordMotion.CLIPS[&"cut_left"]:
		if key[0] == 0:
			continue
		var h := 0.0001
		pose.sample(&"cut_left", key[0] - h)
		var before := pose.yaw
		pose.sample(&"cut_left", key[0])
		var at := pose.yaw
		pose.sample(&"cut_left", key[0] + h)
		peak_change = maxf(peak_change, absf(pose.yaw + before - 2.0 * at) / h)
	print("Largest cut key speed discontinuity ", peak_change, " degrees/s at 100 us")
	assert_true(peak_change < 10, "Blade velocity jerk at a cut key")


func test_sloped_approaches() -> void:
	var model := load("res://scenes/player/player_model.tscn").instantiate() as Node3D
	root.add_child(model)
	var rig := model.get_node("Skeleton3D") as Skeleton3D
	var pose := LongswordPose.new(rig)
	var opponent := Node3D.new()
	root.add_child(opponent)
	var worst := 0.0
	for height in [-0.8, 0.8]:
		opponent.position = Vector3(0, height, 1.50)
		for move in Combatant.MOVES:
			for frame in range(1, ceili(move.duration() * 60) + 1):
				var t := frame / 60.0
				pose.update(move.clip, t, Vector3.ZERO, true, 1.0 / 60.0, &"", opponent)
				for side in ["Left", "Right"]:
					var hand := rig.find_bone(side + "Hand")
					var wrist := rig.get_bone_pose(hand).origin
					worst = maxf(worst, wrist.distance_to(rig.get_bone_rest(hand).origin))
	model.free()
	opponent.free()
	print("Maximum wrist stretch across slopes ", worst, " m")
	assert_true(worst < 0.001, "Slope aiming exceeds arm reach")


## Use the incoming world sweep with a rotated defender and keep both grips
## on the same hilt through the stagger and its return to the ready stance.
func test_sword_reactions() -> void:
	var body := load("res://scenes/characters/sparring_partner.tscn").instantiate() as CharacterBody3D
	root.add_child(body)
	body.set_physics_process(false)
	body.model.rotation.y = 1.7
	var fighter: Combatant = body.combatant
	fighter.has_blood = false
	var attacker := Combatant.new()
	var pose: LongswordPose = body.animator._longsword
	var rig := body.get_node("Model/Skeleton3D") as Skeleton3D
	var rest := rig.get_bone_global_pose(rig.find_bone("Head")).origin
	var offsets := PackedVector3Array()
	var stretch := 0.0
	var directions := [Vector3.LEFT, Vector3.RIGHT, Vector3.DOWN, Vector3.FORWARD, Vector3.ZERO,
			Vector3.LEFT, Vector3.RIGHT]
	for i in directions.size():
		var direction: Vector3 = directions[i]
		pose.first_person = i == 5
		attacker.using_axe = i == 6
		fighter.sheet.stats.refill_resource_pools()
		if direction == Vector3.ZERO:
			fighter.react_to_blast()
		else:
			fighter.receive_strike(attacker, Combatant.MOVES[0], Vector3.BACK,
					Vector3.ZERO, rig.global_basis * direction)
		for frame in range(1, 19):
			pose.update(&"hit", frame / 60.0, Vector3.ZERO, true, 1.0 / 60)
			var head := rig.get_bone_global_pose(rig.find_bone("Head")).origin
			if frame == 6:
				offsets.append(head - rest)
			for left in [true, false]:
				var hand := rig.find_bone("LeftHand" if left else "RightHand")
				var wrist := rig.get_bone_global_pose(hand)
				var hilt := wrist * pose.wrist_in_sword(left).affine_inverse()
				assert_true(hilt.origin.distance_to(pose._sword.origin) < .001, "Grip slip in hit reaction")
				stretch = maxf(stretch, rig.get_bone_pose(hand).origin.distance_to(rig.get_bone_rest(hand).origin))
		assert_true(rig.get_bone_global_pose(rig.find_bone("Head")).origin.distance_to(rest) < .01, "Unsettled head")
		fighter.advance(.3)
		assert_true(fighter.action == &"ready" and fighter.hit_sweep.is_zero_approx(), "Stale impulse")
	print("Head offsets in reaction ", offsets, ", wrist stretch ", stretch)
	assert_true(stretch < .001, "Overextended arms on impact")
	assert_true(offsets[0].x < -.08 and offsets[1].x > .08, "Head must follow the cut")
	assert_true(offsets[2].y < -.18, "Overhead must compress the stance")
	assert_true(offsets[3].z < -.18, "Thrust must drive the shoulders back")
	assert_true(absf(offsets[4].z) < .15, "A spell must clear the previous sword impulse")
	assert_true(offsets[5].distance_to(offsets[4]) < .01, "First-person reaction changed")
	assert_true(offsets[6].distance_to(offsets[4]) < .01, "Axe reaction changed")
	attacker.free()
	body.free()
