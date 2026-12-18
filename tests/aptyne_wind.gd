extends SceneTree
## godot --headless -s tests/aptyne_wind.gd
## Read the actual parameters sent to the gown, boots and gold embroidery.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, reason: String) -> void:
	if not condition:
		_failed = true
		push_error(reason)


func _run() -> void:
	var original_direction := GarmentWind.direction
	var original_strength := GarmentWind.strength
	var original_speed := GarmentWind.speed
	var reference := _sample(60)
	for rate in [30, 120, 144]:
		var sample := _sample(rate)
		for i in reference.size():
			_check(reference[i].distance_to(sample[i]) < 0.014, "Frame-dependent cloth response")
	GarmentWind.set_wind(original_direction, original_strength, original_speed)
	if not _failed:
		print("Aptyne wind, inertia and cloth registration passed")
	quit(int(_failed))


func _sample(rate: int) -> Array[Vector4]:
	GarmentWind.set_wind(Vector2.RIGHT, 0.6, 0.0)
	var actor := Aptyne.new()
	root.add_child(actor)
	var robe := actor.model.get_node("Robe/Eclipse vestments") as MeshInstance3D
	var gold := actor.model.get_node("Robe/Couched thread") as MeshInstance3D
	var feet := actor.model.get_node("Character/Skin") as MeshInstance3D
	var dt := 1.0 / rate
	var keyframes: Array[Vector4] = []
	for i in 3 * rate:
		if i == rate:
			actor.rotation.y = PI * 0.5
		if i == rate * 2:
			GarmentWind.set_wind(Vector2.RIGHT, 0.0)
		actor._process(dt)
		var air: Vector4 = robe.get_instance_shader_parameter(&"cloth_gust")
		if i == 0:
			_check(air.x > air.z, "Slow hem should react after the knees")
		if i == rate - 1:
			_check(air.z > 0.12 and absf(air.w) < 0.001, "Idle cloth must catch the breeze")
		if i == rate:
			_check(air.w > 0.12 and absf(air.z) < 0.001, "Wind should remain world aligned")
		if i == rate * 2:
			_check(air.w > 0.12 and air.y < air.w, "Hem should coast when the wind drops")
		if i + 1 == rate * 3:
			_check(air.length() < 0.005, "Cloth failed to settle")
		if (i + 1) * 6 % rate == 0:
			_check(gold.get_instance_shader_parameter(&"cloth_gust") == air, "Detached stitching")
			_check(feet.get_instance_shader_parameter(&"cloth_gust") == air, "Detached boots")
			keyframes.append(air)
	actor.free()
	return keyframes
