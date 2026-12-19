extends SceneTree
## Check both winding conventions used by CityInterior and the market counters.

const Pottery := preload("res://scripts/city/city_pottery.gd")
var _failed := false


func _initialize() -> void:
	for finish in [CityPaint.material(), HighroadTown.create_finish()]:
		_check(not finish.shader.get_shader_uniform_list().is_empty(), "Town shader failed to compile")
	for mirror in [false, true]:
		var m := CityMesh.new()
		if mirror:
			m.frame.basis.x *= -1
		for style in 4:
			Pottery.vase(m, Vector3.RIGHT * style, .545, &"blue", style)
		for v in m.vertices:
			_check(absf(v.z) <= .18 and v.y >= 0 and v.y <= .546, "Vase exceeds market slot")
		Pottery.pitcher(m, Vector3.ZERO, .37, &"blue")
		Pottery.jar(m, Vector3.ZERO, .44, &"navy")
		Pottery.jar(m, Vector3.ZERO, .18, &"terracotta", false)
		Pottery.planter(m, Vector3.ZERO, .58, false)
		Pottery.dish(m, Vector3.ZERO, .04, .054, .114, .093, &"terracotta", &"walnut")
		Pottery.dish(m, Vector3.ZERO, .084, .146, .103, .02, &"blue", &"linen")
		if mirror:
			m.reverse_winding()
		_check_mesh(m)
		print("Pottery mirrored=", mirror, " triangles=", m.indices.size() / 3)
	quit(int(_failed))


func _check_mesh(m: CityMesh) -> void:
	_check(m.indices.size() < 15000 * 3, "Pottery mesh budget")
	for n in m.normals:
		_check(n.is_normalized(), "Invalid turned normal")
	for i in range(0, m.indices.size(), 3):
		var a := m.indices[i]
		var b := m.indices[i + 1]
		var c := m.indices[i + 2]
		var face := (m.vertices[c] - m.vertices[a]).cross(m.vertices[b] - m.vertices[a])
		_check(face.dot(m.normals[a] + m.normals[b] + m.normals[c]) > 0, "Reversed or degenerate face")
		_check(m.colors[a] == m.colors[b] and m.colors[a] == m.colors[c], "Glaze crosses a material boundary")


func _check(ok: bool, message: String) -> void:
	if not ok and not _failed:
		push_error(message)
		_failed = true
