extends SceneTree
## godot --headless -s res://tests/dragon_pose.gd
## Check bone motion in rig space so root movement cannot hide a frozen pose.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _run() -> void:
	var actor := CharacterBody3D.new()
	root.add_child(actor)
	actor.position = Vector3(18, 17, -34)
	actor.rotation.y = 0.74
	var pose := DragonPose.new()
	pose.attach(actor)
	var rig := pose.skeleton
	var wrist := rig.find_bone("WingRay02_R")
	var tail := rig.find_bone("Tail18")
	var foot := rig.find_bone("HindRFoot")
	var previous: Dictionary[int, Vector3] = {}
	var peak_step := 0.0
	var miss := 0.0
	var first_beat := Vector3.ZERO
	var elapsed := 0.0
	const DT := 1.0 / 60.0
	for section in [[&"takeoff", 3], [&"flight", 6], [&"air_breath", 4], [&"flight", 6], [&"landing", 3]]:
		var clip: StringName = section[0]
		pose.play(clip)
		for frame in range(1, 60 * section[1] + 1):
			elapsed += DT
			var t := frame * DT
			var aim := actor.to_global(Vector3(6 * sin(t), -9.5, 92))
			var weight := 0.0
			if clip == &"air_breath":
				weight = smoothstep(0.3, 0.97, t) * (1.0 - smoothstep(2.95, 3.6, t))
			pose.advance(DT, 0.09 * sin(1.6 * elapsed), 0.42 * sin(1.2 * elapsed), aim, weight)
			if weight == 1.0 and t > 1.0:
				var offset := aim - pose.mouth
				_check(offset.dot(pose.direction) > 0, "Dragon aimed behind the strike")
				miss = maxf(miss, offset.cross(pose.direction).length())
			for bone: int in [wrist, tail, foot, rig.find_bone("Muzzle")]:
				var point := rig.get_bone_global_pose(bone).origin
				if previous.has(bone):
					peak_step = maxf(peak_step, point.distance_to(previous[bone]))
				previous[bone] = point
			if clip == &"flight" and frame == 60:
				first_beat = previous[wrist]
			if clip == &"flight" and frame == 300:
				_check(first_beat.distance_to(previous[wrist]) > 0.3, "Wing ignored the changing bank")
	_check(peak_step < 0.8, "Bone popped at a flight transition")
	_check(miss < 0.05, "Fire diverged from its target while banking")
	print("Peak joint step ", peak_step, " m, maximum aim error ", miss, " m")
	actor.free()
	quit(int(_failed))
