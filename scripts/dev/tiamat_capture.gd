extends Node
## Launch with ./run --tiamat --position -20000,-20000 --fixed-fps 30 -- --capture-tiamat.
## Use the game rig, action clock and shaders. Only the shot order and view are scripted.

const OUT := "res://screenshots/tiamat/"
const HEADS := [&"red", &"black", &"white", &"green", &"blue"]
var _queen: Tiamat
var _player: CharacterBody3D
var _camera := Camera3D.new()
var _failed := false


func start(queen: Tiamat, player: CharacterBody3D) -> void:
	_queen = queen
	_player = player
	_player.hide()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	add_child(_camera)
	_camera.make_current()
	_camera.far = 2000.0
	_camera.fov = 48.0
	_frame(Vector3(0, 3.5, 31), Vector3(0, 5, 6))
	await get_tree().create_timer(1.0).timeout
	_save("eye", player.global_position + Vector3.UP * 1.62, _queen.to_global(Vector3(0, 5, 6)))
	_frame(Vector3(29, 8, 22), Vector3(0, 4.2, -5))
	await get_tree().create_timer(0.3).timeout
	_save("wide")
	_frame(Vector3(1.8, 6, 23), Vector3(0, 6.4, 8))
	await get_tree().create_timer(0.3).timeout
	_save("close")
	# Keep a visible target through every attack, including repeated hits.
	_player.show()
	_player.creative_mode = false
	_player.combatant.sheet.stats.set_base_value(&"max_hp", 20000.0)
	_player.combatant.sheet.stats.set_base_value(&"hp", 20000.0)
	for head: StringName in HEADS:
		await _attack(&"breath", head, Vector3(0, 1, 28))
	for action: StringName in [&"presence", &"word", &"bite", &"claw_left", &"claw_right", &"tail"]:
		var aim := Vector3(0, 1, 9)
		match action:
			&"claw_left": aim = Vector3(-1, 1, 3)
			&"claw_right": aim = Vector3(1, 1, 3)
			&"tail": aim = Vector3(3, 1, -14)
		await _attack(action, &"red", aim)
	get_tree().quit(int(_failed))


func _attack(action: StringName, head: StringName, aim: Vector3) -> void:
	var label := String(action) + ("_" + String(head) if action == &"breath" else "")
	match action:
		&"breath": _frame(Vector3(25, 5, 25), Vector3(0, 4.2, 14))
		&"tail": _frame(Vector3(24, 8, -16), Vector3(0, 2, -11))
		&"presence", &"word": _frame(Vector3(-10, 2, 29), Vector3(0, 5, 7))
		_: _frame(Vector3(11, 2.2, 14), Vector3(0, 2.5, 5))
	var spot := _queen.to_global(aim)
	spot.y = WorldGen.get_height(spot.x, spot.z) + 0.08
	_player.global_position = spot
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	_queen._begin(action, head, spot + Vector3.UP)
	var elapsed := 0.0
	var saved := false
	while _queen.attack == action and elapsed < 5.0:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
		if not saved and _queen.phase >= 0.56:
			_save(label)
			saved = true
	if not saved:
		push_error("Missed Tiamat action " + label)
		_failed = true


func _frame(eye: Vector3, focus: Vector3) -> void:
	var position := _queen.to_global(eye)
	position.y = maxf(position.y, WorldGen.get_height(position.x, position.z) + 1.6)
	_camera.look_at_from_position(position, _queen.to_global(focus))
	_camera.reset_physics_interpolation()


func _save(label: String, eye := Vector3.INF, focus := Vector3.INF) -> void:
	if eye.is_finite():
		_camera.look_at_from_position(eye, focus)
		_camera.reset_physics_interpolation()
	_camera.force_update_transform()
	RenderingServer.force_draw(false, 1.0 / 60.0)
	var path := OUT + label + ".png"
	var err := get_viewport().get_texture().get_image().save_png(path)
	if err:
		push_error(error_string(err))
		_failed = true
	else:
		print("Captured ", path)
