extends Node
## Dev: drives the player in scenes/dev/player_test.tscn with simulated input,
## takes screenshots through the player camera and reports speeds and FPS.
##
##   perl -e 'alarm 120; exec @ARGV' godot --path . --position -20000,-20000 \
##       res://scenes/dev/player_test.tscn -- --autotest [--out=/tmp/fw_player_test]
##
## Without --autotest the scene is simply playable.

@export var player_path: NodePath

var _player: CharacterBody3D
var _out := "/tmp/fw_player_test"
var _frame_times: Array[float] = []


func _ready() -> void:
	_player = get_node(player_path)
	_player.global_position = Vector3(0.0, WorldGen.get_height(0.0, 0.0) + 0.5, 0.0)
	var arguments := OS.get_cmdline_user_args()
	if not arguments.has("--autotest"):
		return
	for argument in arguments:
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
	get_window().size = Vector2i(1280, 720)
	_run.call_deferred()


func _process(delta: float) -> void:
	_frame_times.append(delta)


func _run() -> void:
	await _wait(1.5)
	await _shot("idle")
	_report("idle")

	# Run forward (away from the camera) for 3 s.
	var start := _player.global_position
	Input.action_press("move_forward")
	await _wait(1.5)
	await _shot("run")
	await _wait(1.5)
	_report_speed("run", start, 3.0)

	Input.action_press("sprint")
	start = _player.global_position
	await _wait(2.0)
	await _shot("sprint")
	_report_speed("sprint (incl. accel)", start, 2.0)
	Input.action_release("sprint")

	_tap("walk_toggle")
	await _wait(1.0)
	start = _player.global_position
	await _wait(1.5)
	await _shot("walk")
	_report_speed("walk", start, 1.5)
	_tap("walk_toggle")

	_tap("sneak")
	await _wait(1.0)
	start = _player.global_position
	await _wait(1.5)
	await _shot("sneak_walk")
	_report_speed("sneak", start, 1.5)
	Input.action_release("move_forward")
	await _wait(1.2)
	await _shot("sneak_idle")
	_tap("sneak")
	await _wait(0.5)
	print("after unsneak: sneaking=", _player.get("is_sneaking"))

	# Turn the camera 90 degrees and run to the right of the screen, then jump.
	_player.call("rotate_camera", deg_to_rad(90.0), 0.0)
	Input.action_press("move_right")
	await _wait(1.0)
	await _shot("run_right_turning")
	_tap("jump")
	await _wait(0.3)
	await _shot("jump")
	await _wait(1.0)
	Input.action_release("move_right")
	await _wait(1.0)

	# Side view of the character running in a circle for a gait check.
	_player.call("set_zoom", 5.5)
	_player.call("rotate_camera", deg_to_rad(-90.0), deg_to_rad(8.0))
	Input.action_press("move_left")
	await _wait(1.5)
	await _shot("run_side")
	Input.action_release("move_left")
	await _wait(1.0)
	await _shot("zoomed_out_idle")

	# Ceiling test: sneak under the low slab at (-12, -12), try to stand, walk out, stand.
	_tap("sneak")
	await _wait(0.3)
	_player.global_position = Vector3(-12.0, WorldGen.get_height(-12.0, -12.0) + 0.2, -12.0)
	await _wait(0.5)
	_tap("sneak")
	await _wait(0.3)
	print("under ceiling after stand attempt: sneaking=", _player.get("is_sneaking"))
	_player.global_position = Vector3(-12.0, WorldGen.get_height(-12.0, -6.0) + 0.2, -6.0)
	await _wait(0.5)
	_tap("sneak")
	await _wait(0.3)
	print("in the open after stand attempt: sneaking=", _player.get("is_sneaking"))

	# Step test: run at the 0.25 m box at (4, 6) and the 0.6 m box at (-4, 6).
	for box_x in [4.0, -4.0]:
		_player.global_position = Vector3(box_x, WorldGen.get_height(box_x, 3.0) + 0.1, 3.0)
		_player.set("_camera_yaw", PI)
		_player.velocity = Vector3.ZERO
		await _wait(0.4)
		var ground_at_box := WorldGen.get_height(box_x, 6.0)
		Input.action_press("move_forward")
		await _wait(0.9)
		Input.action_release("move_forward")
		print("box at x=%.0f: player z=%.2f, height above ground there %.2f" % [box_x, _player.global_position.z, _player.global_position.y - ground_at_box])
	await _shot("step")

	var total := 0.0
	for frame_time in _frame_times:
		total += frame_time
	print("AVERAGE FPS: %.1f over %d frames (Engine fps now %d)" % [_frame_times.size() / total, _frame_times.size(), Engine.get_frames_per_second()])
	get_tree().quit()


func _tap(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)


## Waits in simulated (physics) time so results don't depend on the frame rate.
func _wait(seconds: float) -> void:
	var ticks := int(round(seconds * Engine.physics_ticks_per_second))
	for i in ticks:
		await get_tree().physics_frame


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s_%s.png" % [_out, label]
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path, "  pos=", _player.global_position.snapped(Vector3.ONE * 0.01))


func _report(label: String) -> void:
	print("%s: on_floor=%s pos=%s" % [label, _player.is_on_floor(), _player.global_position.snapped(Vector3.ONE * 0.01)])


func _report_speed(label: String, start: Vector3, seconds: float) -> void:
	var travelled := (_player.global_position - start) * Vector3(1, 0, 1)
	var velocity := _player.get_real_velocity() * Vector3(1, 0, 1)
	print("%s: %.2f m/s average, %.2f m/s now" % [label, travelled.length() / seconds, velocity.length()])
