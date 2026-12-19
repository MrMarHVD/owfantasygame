extends SceneTree
## godot --headless --path . -s res://tests/city_timber.gd

const Joinery := preload("res://scripts/city/city_joinery.gd")
var _failed := false


func _initialize() -> void:
	for material in [CityPaint.material(), HighroadTown.create_finish()]:
		for channel in [&"timber", &"timber_normal", &"timber_rough"]:
			_check(material.get_shader_parameter(channel) is Texture2D, "Missing " + str(channel))
	for mirror in [false, true]:
		var m := CityMesh.new()
		m.frame.basis = Basis(Vector3.UP, .71)
		if mirror:
			m.frame.basis.x *= -1
		var tilt := Basis(Vector3.BACK, -.38)
		m.box(Vector3.ZERO, Vector3(1, .16, .13), &"wood", tilt)
		m.box(Vector3.UP, Vector3.ONE, &"iron")
		Joinery.board(m, Vector3.BACK, Vector3(.18, .063, 1.5), &"oak")
		m.box(Vector3.DOWN, Vector3.ONE, &"linen")
		var parent := Node3D.new()
		var batch := m.instantiate(parent, "Stock", CityPaint.material())
		var cuts: PackedVector2Array = batch.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		_check(cuts.size() == m.vertices.size(), "Incomplete stock data")
		_check(cuts[24] == Vector2.ZERO and cuts[-1] == Vector2.ZERO, "Timber data on other surfaces")
		_check(cuts[0] == cuts[23] and cuts[0] != cuts[48], "Cuts must follow the board")
		_check(absf(_axis(cuts[0]).dot(m.frame.basis * tilt.x)) > .999, "Sloping rail grain")
		_check(absf(_axis(cuts[48]).dot(m.frame.basis.z)) > .999, "Turned tabletop grain")
		parent.free()
	if not _failed:
		print("City timber materials and grain directions passed")
	quit(int(_failed))


func _axis(data: Vector2) -> Vector3:
	var x := data.x - roundf(data.x * .25) * 4.0
	return Vector3(x, maxf(0, 1 - absf(x) - absf(data.y)), data.y).normalized()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true
