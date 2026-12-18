extends SceneTree
## ./run --creative --headless --fixed-fps 60 -s res://tests/creative_flight.gd
## Also run without --creative to check that normal mode stays grounded.

var player: CharacterBody3D
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failed = true


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _key(key: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(key: Key) -> void:
	_key(key, true)
	_key(key, false)


func _box(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.position = center
	body.add_child(collision)
	root.add_child(body)


func _run() -> void:
	_box(Vector3(0, -0.5, 0), Vector3(60, 1, 60))
	_box(Vector3(0, 6, 9), Vector3(20, 12, 1))
	_box(Vector3(0, 10, 0), Vector3(20, 1, 20))
	player = preload("res://scenes/player/player.tscn").instantiate()
	root.add_child(player)
	await _frames(4)
	var creative := "--creative" in OS.get_cmdline_user_args()
	_check(player.creative_mode == creative, "Creative flag")
	player.creative_mode = false
	_tap(KEY_SPACE)
	await _frames(6)
	_check(player.velocity.y > 0.0 and not player.flying, "Single jump")
	_tap(KEY_SPACE)
	await _frames(62)
	_check(not player.flying and player.is_on_floor(), "No double jump in exploration")

	player.creative_mode = true
	_key(KEY_SPACE, true)
	await _frames(3)
	_key(KEY_SPACE, true, true)
	await _frames(24)
	_key(KEY_SPACE, false)
	_tap(KEY_SPACE)
	await _frames(42)
	_check(player.is_on_floor() and not player.flying, "Ignore repeat and late jump")
	_tap(KEY_SPACE)
	await _frames(3)
	_tap(KEY_I)
	_check(paused, "Open inventory")
	_tap(KEY_SPACE)
	_tap(KEY_I)
	_tap(KEY_SPACE)
	await _frames(65)
	_check(not paused and not player.flying, "Pause clears partial double-tap")

	_tap(KEY_SPACE)
	await _frames(5)
	_key(KEY_SPACE, true)
	await _frames(36)
	_key(KEY_SPACE, false)
	await _frames(15)
	var hover := player.position
	_check(player.flying and hover.y > 3.5 and player.velocity.is_zero_approx(), "Take off and hover")
	_tap(KEY_V)
	player.rotate_camera(0, -1)
	_key(KEY_W, true)
	await _frames(16)
	_check(player.first_person and player.velocity.z > 8.0, "Fly level in eye camera")
	_key(KEY_SHIFT, true)
	await _frames(12)
	_check(player.velocity.z > 20.0, "Boost")
	await _frames(12)
	_key(KEY_SHIFT, false)
	_key(KEY_W, false)
	await _frames(12)
	_check(absf(player.position.y - hover.y) < 0.01, "Keep altitude while aiming down")
	_check(absf(player.position.z - 8.2) < 0.05 and player.flying, "Stop at wall")
	_key(KEY_SPACE, true)
	await _frames(54)
	_key(KEY_SPACE, false)
	_check(absf(player.position.y - 7.7) < 0.05 and player.flying, "Stop at ceiling")
	_key(KEY_CTRL, true)
	await _frames(20)
	_key(KEY_CTRL, false)
	_check(not player.is_sneaking and player.velocity.y < -5.0, "Descend")
	_tap(KEY_SPACE)
	await _frames(5)
	_tap(KEY_SPACE)
	await _frames(90)
	_check(not player.flying and player.is_on_floor() and player.floor_snap_length > 0, "Toggle off")
	_tap(KEY_V)
	player.equip_weapon(&"sword")
	_tap(KEY_SPACE)
	await _frames(6)
	_tap(KEY_SPACE)
	await _frames(12)
	_check(player.flying and player.sword_drawn, "Fly armed")
	_key(KEY_C, true)
	await _frames(36)
	_key(KEY_C, false)
	_check(player.is_on_floor() and not player.flying and not player.is_sneaking, "Land automatically")
	await _water()
	print("Creative flight ", "FAILED" if failed else "passed", " (launch creative=", creative, ")")
	quit(1 if failed else 0)


func _water() -> void:
	player.equip_spell(&"fireball", true)
	var lake: Dictionary = WorldGen.lakes_in_rect(Rect2(-1000, -1000, 2000, 2000))[0]
	player.global_position = Vector3(lake.center.x, lake.level - SwimMotion.WATERLINE, lake.center.y)
	await _frames(12)
	_check(player.is_swimming and not player.spells.equipped(), "Spells stowed")
	_tap(KEY_SPACE)
	await _frames(5)
	_key(KEY_SPACE, true)
	await _frames(42)
	_key(KEY_SPACE, false)
	_check(player.flying and not player.is_swimming and player.position.y > lake.level, "Launch from water")
	_check(player.spells.spell(true) == &"fireball", "Spell recovered")
	_key(KEY_CTRL, true)
	await _frames(86)
	_key(KEY_CTRL, false)
	_check(not player.flying and player.is_swimming and not player.spells.equipped(), "Resume swimming")
