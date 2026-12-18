extends SceneTree
## Sample the solved sword rather than just the authored key curves.
## godot --headless --fixed-fps 60 -s res://tests/sword_dynamics.gd
var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func run() -> void:
	var model := load("res://scenes/player/player_model.tscn").instantiate() as Node3D
	root.add_child(model)
	var rig := model.get_node("Skeleton3D") as Skeleton3D
	var pose := LongswordPose.new(rig)
	for clip in [&"cut_left", &"cut_right", &"thrust"]:
		var shift := 2 if clip == &"cut_right" else 0
		var tips := PackedVector3Array()
		for i in 73:
			pose.update(clip, i / 120.0, Vector3.ZERO, true, 1.0 / 120)
			tips.append(pose.blade_segment()[1])
		var thrust: bool = clip == &"thrust"
		var load_speed := speed(tips, 31, 39) if thrust else speed(tips, 24 - shift, 31 - shift)
		var release := speed(tips, 46, 53) if thrust else speed(tips, 43 - shift, 48 - shift)
		var brake := speed(tips, 54, 60) if thrust else speed(tips, 56 - shift, 60 - shift)
		check(release > load_speed * 4.0 and release > brake * 2.5, "Weak acceleration or braking")
		print(clip, " tip m/s load, release, brake ", Vector3(load_speed, release, brake))
	var means := PackedVector3Array()
	var elapsed := 0.0
	for velocity in [Vector3.ZERO, Vector3.BACK * 1.4, Vector3.BACK * 3.8, Vector3.BACK * 6.5,
			Vector3.RIGHT * 3.8, Vector3.LEFT * 3.8, Vector3.ZERO]:
		var mean := Vector3.ZERO
		var extent := AABB()
		for i in 150:
			elapsed += 1.0 / 60
			pose.update(&"ready", elapsed, velocity, true, 1.0 / 60)
			if i >= 30:
				var tip := pose.blade_segment()[1]
				mean += tip / 120
				extent = AABB(tip, Vector3.ZERO) if i == 30 else extent.expand(tip)
		check(extent.size.x > 0.045 and extent.size.y > 0.035, "Carry should move laterally and vertically")
		means.append(mean)
		print(velocity, " avg tip ", mean, " variation ", extent.size)
	check(means[0].y > means[1].y and means[1].y > means[2].y and means[2].y > means[3].y,
			"Sword must lower at each gait")
	check(means[4].x > means[5].x + 0.18, "Cross-step must influence carry")
	check(means[6].distance_to(means[0]) < 0.05, "Failed to settle after braking")
	model.free()
	var first := transitions()
	check(first == transitions(), "Identical motion inputs should produce identical trajectories")
	quit(1 if failed else 0)


func speed(points: PackedVector3Array, a: int, b: int) -> float:
	var path := 0.0
	for i in range(a, b):
		path += points[i].distance_to(points[i + 1])
	return path * 120 / (b - a)


func transitions() -> PackedVector3Array:
	var model := load("res://scenes/player/player_model.tscn").instantiate() as Node3D
	root.add_child(model)
	var rig := model.get_node("Skeleton3D") as Skeleton3D
	var pose := LongswordPose.new(rig)
	var trace := PackedVector3Array()
	var stretch := 0.0
	var peak_step := 0.0
	var previous := pose.blade_segment()[1]
	for i in 240:
		var action := &"ready"
		var velocity := Vector3.ZERO
		var clock := i
		if i >= 20 and i < 50:
			model.rotation.y += 0.06
		elif i >= 50 and i < 80:
			model.rotation.y -= 0.06
		elif i >= 80 and i < 115:
			velocity = Vector3.BACK * 6.5
		elif i >= 115 and i < 135:
			action = &"guard"
			clock -= 115
		elif i >= 135 and i < 180:
			velocity = Vector3.BACK * 6.5
		elif i >= 180 and i < 218:
			action = &"cut_left"
			clock -= 180
		pose.update(action, clock / 60.0, velocity, true, 1.0 / 60)
		var tip := model.to_local(pose.blade_segment()[1])
		trace.append(tip)
		if i < 180:
			peak_step = maxf(peak_step, previous.distance_to(tip))
		previous = tip
		for side in ["Left", "Right"]:
			var hand := rig.find_bone(side + "Hand")
			var wrist := rig.get_bone_pose(hand).origin
			stretch = maxf(stretch, wrist.distance_to(rig.get_bone_rest(hand).origin))
	model.free()
	print("Turn reversal X difference ", trace[75].x - trace[45].x, " max carry/guard step ", peak_step, " stretch ", stretch)
	check(trace[75].x > trace[45].x + 0.24, "No turn lag at rest")
	check(stretch < 0.001, "Wrist separated during transition")
	check(peak_step < 0.38, "Discontinuous guard or carry transition")
	return trace
