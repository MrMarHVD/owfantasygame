class_name FellingAxe
extends Node3D
## Shared forged wedge, elliptical ash haft and leather overstrike binding.
## The two grip stations match the closed-hand IK used by the longsword.

const HEEL := Vector3(-0.175, 0.60, 0)
const TOE := Vector3(-0.17, 0.796, 0)
static var _mesh: ArrayMesh
var _blade := MeshInstance3D.new()
var _blood := ShaderMaterial.new()
var _remaining := 0.0


func _ready() -> void:
	if not _mesh:
		_mesh = _forge()
	_blade.mesh = _mesh
	add_child(_blade)
	set_physics_process(false)


func stain() -> void:
	_blood.shader = preload("res://assets/shaders/blade_stains.gdshader")
	_blood.set_shader_parameter("coverage", 0.63)
	_blade.set_surface_override_material(2, _mesh.surface_get_material(2).duplicate())
	_blade.get_surface_override_material(2).next_pass = _blood
	_remaining = 600.0
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_remaining -= delta
	if _remaining <= 0:
		_blade.set_surface_override_material(2, null)
		set_physics_process(false)


static func _surface(color: Color, metal: float) -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.vertex_color_use_as_albedo = true
	mat.metallic = metal
	mat.roughness = 0.67 - metal * 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(mat)
	return tool


static func _strip(tool: SurfaceTool, a: Array, b: Array) -> void:
	for i in a.size():
		var j := (i + 1) % a.size()
		var value := 0.84 + 0.16 * sin(i * 42.24)
		if b[i].x < -.17:
			value = 1.65
		tool.set_color(Color(value, value, value))
		for p in [a[i], b[i], b[j], a[i], b[j], a[j]]:
			tool.add_vertex(p)


static func _forge() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var tool := _surface(Color("a77040"), 0)
	var previous := []
	for station in [[-.24,0,.022],[-.23,.003,.031],[-.20,.003,.03],[-.17,0,.021],
			[.04,0,.019],[.28,.012,.02],[.49,.009,.023],[.68,0,.026],[.776,0,.022],[.778,0,0]]:
		var ring := []
		for i in 32:
			var a := TAU * i / 32.0
			ring.append(Vector3(station[1] + station[2] * cos(a), station[0], station[2] * sin(a) * .78))
		if previous:
			_strip(tool, previous, ring)
		previous = ring
	tool.generate_normals()
	tool.commit(mesh)
	tool = _surface(Color("482b1d"), 0)
	for i in 9:
		var low := []
		var high := []
		for j in 18:
			var a := TAU * j / 18.0
			var p := Vector3(.006 + cos(a)*.026, .517 + .012*i + .004*cos(a), sin(a)*.021)
			low.append(p)
			high.append(p + Vector3.UP*.011)
		_strip(tool, low, high)
	tool.generate_normals()
	tool.commit(mesh)
	# Forged poll, cheeks and a bright honed bevel with a bowed edge.
	tool = _surface(Color("596068"), .78)
	previous = []
	for section in [[.084,.657,.75,0],[.083,.652,.756,.025],[.062,.646,.764,.032],
			[.0,.625,.77,.038],[-.049,.65,.768,.024],[-.103,.642,.773,.013],
			[-.151,.613,.785,.007],[-.175,.60,.796,.0006]]:
		var ring := []
		for side in [-1,1]:
			for i in 9:
				var t := (i if side == -1 else 8-i) / 8.0
				var x: float = section[0]
				if x < -.14:
					x += .005*t - .009*sin(PI*t)
				ring.append(Vector3(x, lerpf(section[1],section[2],t), side * section[3]))
		if previous:
			_strip(tool, previous, ring)
		previous = ring
	tool.generate_normals()
	tool.commit(mesh)
	return mesh
