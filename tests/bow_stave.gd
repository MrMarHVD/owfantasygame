extends SceneTree
## godot --headless -s res://tests/bow_stave.gd

const BOW := preload("res://scenes/weapons/bow.tscn")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, reason: String) -> void:
	if not condition:
		push_error(reason)
		_failed = true


func _run() -> void:
	var bow := BOW.instantiate()
	var spare := BOW.instantiate()
	root.add_child(bow)
	root.add_child(spare)
	var limbs := bow.get_node("Stave/limbs") as MeshInstance3D
	var finish := limbs.get_active_material(0) as ShaderMaterial
	_check(finish != null and not finish.shader.get_shader_uniform_list().is_empty(), "Stave shader invalid")
	var rest: Transform3D = spare.get_node("UpperCord").transform
	var last_height := 0.748
	for i in 61:
		var nock := Vector3(0, 0, -0.16 - 0.53 * i / 60.0)
		bow.set_draw(nock)
		var bend: float = limbs.get_instance_shader_parameter(&"bend")
		var pivot := Vector2(0.29, 0.012)
		var tip := pivot + (Vector2(0.747, -0.16) - pivot).rotated(-bend)
		_check(tip.x < last_height, "Draw should bend limbs inward")
		last_height = tip.x
		for side in [1, -1]:
			var cord := bow.get_node("UpperCord" if side > 0 else "LowerCord") as MeshInstance3D
			_check((cord.transform * (Vector3.DOWN * 0.5)).is_equal_approx(nock), "String lost the nock")
			_check((cord.transform * (Vector3.UP * 0.5)).is_equal_approx(Vector3(0, side*tip.x, tip.y)),
					"String lost the tip")
			_check(is_equal_approx(cord.basis.y.length(), 0.747), "String stretched")
	_check(last_height < 0.66 and last_height > 0.63, "Unexpected limb flex at full draw")
	_check(spare.get_node("UpperCord").transform == rest, "Other actor bent their bow")
	var shelf := Vector3(0.02, 0.06, -0.69)
	bow.set_draw(shelf)
	var upper := bow.get_node("UpperCord") as MeshInstance3D
	var lower := bow.get_node("LowerCord") as MeshInstance3D
	_check(absf(upper.basis.y.length() + lower.basis.y.length() - 1.494) < 0.002,
			"Offset shelf introduces excessive string stretch")
	bow.set_draw(Vector3(0, 0, -0.16))
	_check(bow.get_node("UpperCord").transform == rest, "Release failed to restore rest geometry")
	var arrow := preload("res://scenes/weapons/arrow.tscn").instantiate()
	var head := arrow.get_node("point") as MeshInstance3D
	_check(is_equal_approx(head.get_aabb().end.z, 0.78), "Arrow head and collision tip differ")
	var quiver := preload("res://scenes/weapons/quiver.tscn").instantiate()
	_check(quiver.get_node("staves").get_aabb().end.y > 0.46, "Arrows must be within reach")
	for model in [arrow, quiver, bow, spare]:
		model.free()
	quit(int(_failed))
