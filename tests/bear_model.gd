extends SceneTree
## godot --headless --path . -s res://tests/bear_model.gd

const BEAR := preload("res://scenes/characters/bear_model.tscn")
const DT := 1.0 / 60
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _run() -> void:
	var bear := BEAR.instantiate() as AnimalModel
	root.add_child(bear)
	for seed_value in [7, 15, 37]:
		bear.set_coat(seed_value)
		var groom: ShaderMaterial = bear._rig.get_node("Groom").material_override
		for uniform in bear._coat.shader.get_shader_uniform_list():
			_check(groom.get_shader_parameter(uniform.name) == bear._coat.get_shader_parameter(uniform.name), "Mismatched fur")
		_stride(bear, 1.1)
		_stride(bear, 5.8)
		_pivot(bear)
		_feed(bear)
	bear.update_pose(&"hit", DT, 0)
	bear.begin_fall(Vector3.ZERO)
	bear.strike(bear.head_position(), Vector3.LEFT)
	for frame in 120:
		bear.update_pose(&"death", DT, 0)
	_check(bear.head_position().y > .05 and bear.head_position().y < .45, "Head should settle against the ground")
	bear.free()
	quit(1 if failed else 0)


func _stride(bear: AnimalModel, speed: float) -> void:
	bear.transform = Transform3D.IDENTITY
	var rig := bear._rig
	for frame in 60:
		bear.update_pose(&"walk", DT, speed)
	var min_contacts := 1000
	var worst_slip := 0.0
	for name in ["HockL", "WristL", "HockR", "WristR"]:
		var foot := rig.find_bone(name)
		var rest := rig.get_bone_global_rest(foot).origin
		var previous := Vector3.INF
		var contacts := 0
		var clearance := 0.0
		var claw_floor := INF
		var curl := 0.0
		for frame in 180:
			bear.position.z += speed * DT
			bear.update_pose(&"walk" if speed < 2 else &"flee", DT, speed)
			var pose := rig.get_bone_global_pose(foot)
			var pad := pose.origin
			if name.begins_with("Wrist"):
				# The middle foreclaw reaches furthest beyond the toes.
				var tip := pose * Vector3(0, -.171, .273)
				claw_floor = minf(claw_floor, tip.y)
				curl = maxf(curl, -pose.basis.z.y)
			var height := pad.y - rest.y
			clearance = maxf(height, clearance)
			if absf(height) < .0001:
				var world := bear.to_global(pad)
				if previous.is_finite():
					worst_slip = maxf(worst_slip, world.distance_to(previous))
				contacts += 1
				previous = world
			else:
				previous = Vector3.INF
		_check(clearance > .09, name + " never lifted")
		if name.begins_with("Wrist"):
			_check(claw_floor >= 0, name + " dragged a claw through the ground")
			_check(curl > .5, name + " did not fold during swing")
		min_contacts = mini(min_contacts, contacts)
	print("Contacts ", min_contacts, ", slip ", worst_slip)
	_check(min_contacts > 40 and worst_slip < .001, "Paw slip or insufficient contact")


## Turn in place on uneven ground. Feet need to step around each other.
func _pivot(bear: AnimalModel) -> void:
	var rig := bear._rig
	bear.height_query = func(x: float, _z: float) -> float: return x * .1
	var gap := INF
	for frame in 180:
		bear.rotate_y(1.65 * DT)
		bear.update_pose(&"alert", DT, 0)
		for pair in [["HockL", "HockR"], ["WristL", "WristR"]]:
			var a := rig.get_bone_global_pose(rig.find_bone(pair[0])).origin
			var b := rig.get_bone_global_pose(rig.find_bone(pair[1])).origin
			gap = minf(gap, a.distance_to(b))
	bear.height_query = Callable()
	_check(gap > .27, "Paws crossed while turning")


func _feed(bear: AnimalModel) -> void:
	for state in [&"alert", &"sniff", &"eat"]:
		var low := INF
		var high := -INF
		var reach := 0.0
		for frame in 180:
			bear.update_pose(state, DT, 0)
			if frame > 60:
				var nose: Vector3 = bear.muzzle_position()
				low = minf(low, nose.y)
				high = maxf(high, nose.y)
				reach = maxf(reach, nose.z)
		print(state, " height ", low, " to ", high, " reach ", reach)
		match state:
			&"alert": _check(low > 1, "Should raise head on alert")
			&"sniff": _check(low > .07 and low < .24, "Scenting too far from ground")
			&"eat": _check(low < .65 and high > .65 and reach > 1.26, "Cannot reach berry cluster")
