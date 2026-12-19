extends SceneTree
## Exercise the shared map, inventory and spellbook through mapped input.
## godot --headless --fixed-fps 60 -s res://tests/map_ui.gd

const Atlas := preload("res://scripts/ui/map/map_atlas.gd")
const Chart := preload("res://scripts/ui/map/world_map.gd")

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _key(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		_send(event)


func _mouse(where: Vector2, down: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = where
	event.button_index = button
	event.pressed = down
	_send(event)


func _click(where: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	_mouse(where, true, button)
	_mouse(where, false, button)


func _check_landmarks() -> void:
	var seed := WorldGen.world_seed
	WorldGen.world_seed = 1337
	var atlas := Atlas.new()
	root.add_child(atlas)
	var mouth := Vector2(429, -339)
	atlas.request(mouth, Vector2(130, 130), 1.0)
	var deadline := Time.get_ticks_msec() + 10000
	while atlas.has_pending() and Time.get_ticks_msec() < deadline:
		await process_frame
		OS.delay_msec(1)
	var found := false
	for mark in atlas.visible_sites():
		if mark.position == mouth:
			found = true
			_check(mark.kind == &"den" and mark.label == "Oreic Den", "Show a den before visiting it")
	_check(found and &"den" in atlas.legend_kinds(), "Den and key visible on first survey")
	WorldGen.world_seed += 1
	atlas.request(mouth, Vector2(130, 130), 1.0)
	_check(atlas.visible_sites().is_empty(), "No stale sites after seed change")
	atlas.free()
	WorldGen.world_seed = seed
	var cells: Dictionary[Vector2i, Vector2] = {}
	_check(Chart._reserve_mark(Vector2(39, 80), 40, cells), "First icon")
	_check(not Chart._reserve_mark(Vector2(41, 80), 40, cells), "Adjacent cells cannot overlap")
	_check(Chart._reserve_mark(Vector2(81, 80), 40, cells), "Separated icons fit")
	for anchor in [Vector2(12, 5), Vector2(600, 700)]:
		var point := Chart._place_mark(anchor, 32, cells, Chart.CHART, Chart.CHART.get_center(), true)
		_check(point.y > 126 and point.y < 550, "Edge sites clear the heading and key")
	for full in [true, false]:
		cells.clear()
		var frame := Chart.CHART if full else Rect2(0, 0, Chart.MINI_SIZE, Chart.MINI_SIZE)
		var point: Vector2 = frame.get_center()
		for i in 3:
			var placed := Chart._place_mark(point, 24, cells, frame, point, full)
			_check(placed != point and cells.size() == i + 1, "Separate coincident sites from player")


func _run() -> void:
	await _check_landmarks()
	for path in ["main", "dev/longsword_duel"]:
		change_scene_to_file("res://scenes/" + path + ".tscn")
		await scene_changed
		for i in 5:
			await process_frame
		var player := current_scene.get_node("Player")
		var ui := player.get_node("Inventory")
		var map := ui.get_node("Map")
		for size in [Vector2i(1024, 768), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
			root.size = size
			player.set_first_person(size.y == 768)
			await process_frame
			await process_frame
			var scale: float = map._scale_factor()
			var mini: Rect2 = map._mini_rect()
			var view := Vector2(size) / scale
			var belt: Rect2 = ui.panel._slot_rect(37)
			_check(is_equal_approx(mini.end.x, view.x - map.MINI_MARGIN.x), "Mini anchors at right edge")
			_check(is_equal_approx(mini.end.y, view.y - map.MINI_MARGIN.y), "Bottom margin")
			_check(mini.position.x > belt.end.x + map._offset().x / scale, "Clear belt")
			if player.opponent:
				_check(mini.position.x >= view.x - 180, "Clear combat controls")
			var here := Vector2(player.position.x, player.position.z)
			_check(map._center.distance_to(here) <= 0.26, "Map follows player")
			_check(map._bearing.is_normalized() and map._aim.is_normalized(), "Direction marks")
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			_check(not map._has_point((mini.position + Vector2.ONE) * scale), "Corners pass through circular map")
			_check(map._has_point((mini.get_center() + Vector2(0, 85)) * scale), "Minimap key opens map")
			_click(mini.get_center() * scale)
			await process_frame
			_check(paused and map.expanded and not ui.panel.visible and not player.can_process(), "Open via minimap")
			var offset: Vector2 = map._offset()
			_check(map._frame().size.is_equal_approx(view), "Chart fills viewport")
			var mid: Vector2 = offset + map.CHART.get_center() * scale
			var old_center: Vector2 = map._center
			var drag := Vector2(31, 54)
			_mouse(mid, true)
			var event := InputEventMouseMotion.new()
			event.position = mid + drag * scale
			event.button_mask = MOUSE_BUTTON_MASK_LEFT
			_send(event)
			_mouse(event.position, false)
			_check(map._center.distance_to(old_center - drag * map._units()) < 0.01, "Drag map")
			var anchor: Vector2 = map._center + drag * map._units()
			var units: float = map._units()
			_click(event.position, MOUSE_BUTTON_WHEEL_DOWN)
			_check(units * 2 == map._units(), "Mouse wheel zooms")
			_check(anchor.distance_to(map._center + drag * map._units()) < 0.01, "Zoom holds cursor")
			_key(KEY_EQUAL)
			_check(units == map._units(), "Keyboard zoom")
			_click(offset + map.MINUS.get_center() * scale)
			_check(units * 2 == map._units(), "Minus button")
			_click(offset + map.PLUS.get_center() * scale)
			_check(units == map._units(), "Plus button")
			_key(KEY_HOME)
			_check(map._center.distance_to(here) < 0.01, "Find player")
			Input.action_press("move_left")
			for i in 4:
				await process_frame
			Input.action_release("move_left")
			_check(map._center.x < here.x, "Continuous pan")
			_check(Vector2(player.position.x, player.position.z) == here, "Map leaves player still")
			_click(offset + map.HOME.get_center() * scale)
			_check(map._center.distance_to(here) < 0.01, "Recenter button")
			_click(offset + map.CLOSE.get_center() * scale)
			_check(not map.expanded and not paused and ui.panel.visible, "Close map")
			_key(KEY_M)
			_check(map.expanded and paused, "M opens full map")
			_key(KEY_I)
			_check(paused and not map.visible and ui.panel.visible, "Inventory replaces map")
			_key(KEY_M)
			_key(KEY_B)
			_check(paused and not map.visible and ui.book.visible, "Spellbook replaces map")
			_key(KEY_M)
			_key(KEY_ESCAPE)
			_check(not paused and map.visible and not map.expanded, "Menu state restored")
			_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Restore original cursor")
	print("Map UI ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
