extends RefCounted
## Continuous outwash terrain, with denser sampling along the stream banks.

const SCANS := preload("res://assets/shaders/terrain_material.tres")
const SHADER := preload("res://assets/frostfall/ground.gdshader")
const Ground := preload("res://scripts/world/study_ground.gd")


func build(root: Node3D, land: RefCounted) -> void:
	var material := _material()
	var across := _axis(16.0, 96, 44.0, 96, 64)
	var along := _axis(50.0, 160, 86.0, 48, 48)
	var width := across.size()
	# Match Godot collision welding so Jolt sees shared patch edges identically.
	var weld := Vector3.ONE * 0.0001
	var vertices := PackedVector3Array()
	var detail := PackedVector2Array()
	vertices.resize(width * along.size())
	detail.resize(vertices.size())
	for j in along.size():
		var z := along[j] + 0.0625
		for i in width:
			var x := across[i]
			var sample: Vector2 = land.surface(x, z)
			var k := j * width + i
			vertices[k] = Vector3(x, sample.x, z).snapped(weld)
			detail[k] = Vector2(sample.y, sample.x - land.level(z))

	var body := Ground.new()
	body.name = "Moraine"
	root.add_child(body)
	body.build(width, vertices, detail, material, &"stone")


func _axis(near: float, inner: int, mid: float, middle: int, outer: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var total := inner + middle + outer
	for i in range(-total, total + 1):
		var j := absi(i)
		var distance := near * j / inner
		if j > inner + middle:
			distance = lerpf(mid, 181.0, float(j - inner - middle) / outer)
		elif j > inner:
			distance = lerpf(near, mid, float(j - inner) / middle)
		out.append(signi(i) * distance)
	return out


func _material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	for key in ["rock_albedo", "rock_normal", "macro_noise"]:
		material.set_shader_parameter(key, SCANS.get_shader_parameter(key))
	material.set_shader_parameter("trail", preload("res://assets/textures/highroad_lane/rocky_trail_02_diff_2k.jpg"))
	material.set_shader_parameter("trail_normal", preload("res://assets/textures/highroad_lane/rocky_trail_02_nor_gl_2k.jpg"))
	material.set_shader_parameter("trail_arm", preload("res://assets/textures/highroad_lane/rocky_trail_02_arm_1k.jpg"))
	return material
