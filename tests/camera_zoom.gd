extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/camera_zoom.gd

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _key(code: Key, pressed: bool, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	event.shift_pressed = shift
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _run() -> void:
	for path in ["main", "dev/longsword_duel", "dev/horse_herd", "dev/wolf_pack"]:
		change_scene_to_file("res://scenes/" + path + ".tscn")
		await scene_changed
		await process_frame
		var player := current_scene.get_node("Player")
		for code in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
			_key(code, true, code == KEY_EQUAL)
			_key(code, false, code == KEY_EQUAL)
			_check(is_equal_approx(player._target_zoom, 3.0), "Closer tap " + str(code))
			_key(KEY_MINUS, true)
			_key(KEY_MINUS, false)
			_check(is_equal_approx(player._target_zoom, 3.4), "Farther tap")
		_key(KEY_EQUAL, true)
		for i in 75:
			await process_frame
		_key(KEY_EQUAL, false)
		_check(absf(player.spring_arm.spring_length - player.ZOOM_MIN) < 0.01, "Near limit " + path)
		_key(KEY_KP_SUBTRACT, true)
		for i in 135:
			await process_frame
		_key(KEY_KP_SUBTRACT, false)
		_check(absf(player.spring_arm.spring_length - player.ZOOM_MAX) < 0.01, "Far limit " + path)
		print(path, " camera zoom tested")
	quit(1 if failed else 0)
