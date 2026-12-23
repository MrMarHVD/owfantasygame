class_name AptyneActivity
extends RefCounted
## Seated work is anchored to the chair in actor space. The hand targets
## stay on the page and in the bowl while the upper body breathes and leans.

const HIP := Vector3(0, 1.055, 0)
const SEATED := Vector3(0, 0.565, 0)
const PAPER := Vector3(0, 0.792, 0.54)
const BOWL := Vector3(0, 0.914, 0.57)

var weight := 0.0
var kind: StringName
var lean := 0.0
var gaze := Vector2.ZERO
var _phase := 0.0
var _time := 0.0
var _tip := Vector3.ZERO
var _axis := Vector3.UP
var _tool: Node3D
var _pose := Transform3D.IDENTITY


func advance(model: Node3D, activity: StringName, delta: float) -> void:
	if _phase == 0.0 and activity != kind:
		kind = activity
		_time = 0.0
		if _tool:
			_tool.queue_free()
			_tool = null
		if kind in [&"write", &"alchemy"]:
			_tool = _implement(kind == &"write")
			model.get_parent().add_child(_tool)
	var sitting := kind != &"" and activity == kind
	_phase = move_toward(_phase, 1.0 if sitting else 0.0, delta * (0.94 if sitting else 1.65))
	weight = smoothstep(0.0, 1.0, _phase)
	if _tool:
		_tool.visible = _phase > 0.84
	if weight == 0.0:
		return

	_time += delta
	var breath := sin(_time * 1.84)
	lean = 0.026 + 0.026 * breath
	gaze = Vector2(0.18 * sin(_time * 0.98), 0.055 + 0.04 * breath)
	if kind == &"alchemy":
		# Stir slowly, then lift the pestle to inspect the distillate.
		var stir := 3.35 * _time + 0.45 * sin(2.17 * _time)
		var lift := smoothstep(0.62, 1.0, cos(1.09 * _time))
		var radius := 0.061 * (1.0 - lift)
		_tip = BOWL + Vector3(radius * sin(stir), -0.031 + 0.12 * lift, radius * cos(stir))
		_axis = Vector3(-0.34 + 0.15 * sin(stir), 1.0, -0.27 + 0.19 * cos(stir)).normalized()
		lean += 0.169 - 0.055 * lift
		gaze += Vector2(0.10 * sin(stir - 0.42), 0.29 - 0.11 * lift)
	elif kind == &"write":
		# Traverse one line, lift the nib, return and offset to the next.
		var line := _time * 0.41
		var u := fmod(line, 1.0)
		var lift := smoothstep(0.78, 0.87, u) - smoothstep(0.91, 1.0, u)
		var across := smoothstep(0.0, 0.8, u) - smoothstep(0.82, 0.98, u)
		var row := floorf(line)
		var depth := lerpf(fmod(row, 5.0), fmod(row + 1.0, 5.0), smoothstep(0.82, 0.98, u))
		var stroke := _time * 32.0
		_tip = PAPER + Vector3(0.071 - 0.155 * across + 0.004 * sin(stroke), 0.037 * lift,
				0.042 - depth * 0.021 + 0.007 * cos(stroke))
		_axis = Vector3(-0.58 + 0.09 * sin(stroke), 1.0, -0.49 + 0.07 * cos(stroke)).normalized()
		lean += 0.21 - 0.031 * lift
		gaze = Vector2(_tip.x * 1.9, 0.36 + 0.023 * breath - 0.04 * lift)

	_pose.basis = Basis(Vector3.RIGHT, lean)
	_pose.origin = SEATED - _pose.basis * HIP
	model.transform = model.transform.interpolate_with(_pose, weight)


func hand_target(side: float) -> Vector3:
	var point: Vector3
	if kind == &"sit":
		point = Vector3(0.13 * side, 0.694 + 0.007 * sin(1.88 * _time + side), 0.316)
	elif side > 0:
		# The free hand steadies the page or reaches for reagents.
		point = Vector3(0.17, 0.846, 0.457)
		if kind == &"alchemy":
			var reach := smoothstep(0.47, 1.0, sin(1.09 * _time))
			point += Vector3(0.069, 0.106, 0.096) * reach
	else:
		point = _tip + _axis * _grip_height()
	return _pose.inverse() * point


func hand_direction(side: float) -> Vector3:
	var down := -0.20 if kind == &"sit" or side > 0 else 0.05
	return _pose.basis.transposed() * Vector3(-0.53 * side, down, 1.0).normalized()


func _grip_height() -> float:
	return 0.110 if kind == &"write" else 0.17


func hold_tool(palm: Node3D) -> void:
	if not _tool or not _tool.visible:
		return
	var reach := smoothstep(0.84, 1.0, _phase)
	var hand := _tool.get_parent_node_3d().to_local(palm.global_position)
	_tool.position = hand - _axis * _grip_height() * reach
	_tool.basis = Basis(Quaternion(Vector3.UP, _axis)).scaled(Vector3.ONE * maxf(0.001, reach))


static func _implement(quill: bool) -> Node3D:
	var tool := Node3D.new()
	tool.name = "Quill" if quill else "Pestle"
	var brass := Color("c99b53")
	if quill:
		_shaft(tool, 0.0, 0.036, 0.0007, 0.004, brass)
		_shaft(tool, 0.036, 0.34, 0.004, 0.001, Color("ebe0ca"))
		_shaft(tool, 0.046, 0.060, 0.005, 0.005, brass)
		_feather(tool)
	else:
		_shaft(tool, 0.0, 0.043, 0.017, 0.012, Color("625c67"))
		_shaft(tool, 0.043, 0.247, 0.012, 0.009, Color("473846"))
		for height: float in [0.053, 0.21, 0.231]:
			_shaft(tool, height, height + 0.009, 0.013, 0.013, brass)
	return tool


static func _shaft(tool: Node3D, bottom: float, top: float, r0: float, r1: float, dye: Color) -> void:
	var shaft := CylinderMesh.new()
	shaft.radial_segments = 9
	shaft.rings = 1
	shaft.height = top - bottom
	shaft.bottom_radius = r0
	shaft.top_radius = r1
	var surface := StandardMaterial3D.new()
	surface.albedo_color = dye
	surface.metallic = 0.58
	shaft.material = surface
	var piece := MeshInstance3D.new()
	piece.position.y = (bottom + top) * 0.5
	piece.mesh = shaft
	tool.add_child(piece)


static func _feather(tool: Node3D) -> void:
	var fan := SurfaceTool.new()
	fan.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		for i in 22:
			var h := i / 22.0
			var width := (0.021 + 0.005 * side) * sin(PI * (0.13 + 0.87 * h))
			var start := Vector3(0, 0.155 + h * 0.174, 0)
			var end := start + Vector3(width * side, 0.016 + 0.014 * h, 0.006)
			var step := Vector3.UP * 0.0085
			for point: Vector3 in [start, end, end + step * 0.87, end + step * 0.87, start + step, start]:
				fan.add_vertex(point)
	fan.generate_normals()
	var surface := StandardMaterial3D.new()
	surface.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.albedo_color = Color("aa97ce")
	surface.roughness = 0.63
	fan.set_material(surface)
	var vane := MeshInstance3D.new()
	vane.mesh = fan.commit()
	tool.add_child(vane)
