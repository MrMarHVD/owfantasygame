extends SceneTree
## godot --headless --path . -s res://tests/inventory_ui.gd

var _failed := false
var _moves := []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _run() -> void:
	var panel := preload("res://scenes/ui/inventory/inventory.tscn").instantiate()
	root.add_child(panel)
	var slots := []
	for i in 38:
		slots.append({} if i >= 10 else {"id": panel.ICONS[i], "name": "Longsword", "count": 3,
			"description": "A sword for sweeping cuts.", "category": "Weapon", "equipped": false})
	panel.render(slots, 0, true, 28, "")
	await process_frame
	_check(panel.mouse_filter == Control.MOUSE_FILTER_STOP, "Inventory must intercept mouse input")
	var reached := [0]
	var n := 0
	while n < reached.size():
		for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN]:
			var next: int = panel.neighbor(reached[n], direction)
			_check(next >= 0 and next < 38, "Invalid destination")
			if not reached.has(next):
				reached.append(next)
		n += 1
	_check(reached.size() == 38, "All slots reachable by keyboard")
	panel.moved.connect(func(a, b): _moves.append([a, b]))
	for viewport in [Vector2(960, 540), Vector2(1024, 768), Vector2(2560, 1080)]:
		panel.size = viewport
		for i in 38:
			var rect: Rect2 = panel._slot_rect(i)
			_check(panel._hit(rect.get_center()) == i, "Slot hit test")
			_check(Rect2(Vector2.ZERO, viewport).encloses(Rect2(
				panel._offset() + rect.position * panel._scale_factor(), rect.size * panel._scale_factor())), "Clipped slot")
		var press := InputEventMouseButton.new()
		press.pressed = true
		press.button_index = MOUSE_BUTTON_LEFT
		press.position = panel._offset() + panel._slot_rect(0).get_center() * panel._scale_factor()
		panel._gui_input(press)
		var motion := InputEventMouseMotion.new()
		motion.position = panel._offset() + panel._slot_rect(37).get_center() * panel._scale_factor()
		panel._gui_input(motion)
		press.pressed = false
		press.position = motion.position
		panel._gui_input(press)
	_check(_moves == [[0, 37], [0, 37], [0, 37]], "Drag should work across aspect ratios")
	panel.render(slots, 0, false, 28, "Equipped")
	await process_frame
	_check(panel.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Gameplay mouse input must pass through")
	var base: float = panel._slot_rect(28).end.y
	panel.set_bottom_inset(60)
	_check(is_equal_approx(base - panel._slot_rect(28).end.y, 60), "Duel hint clearance")
	print("Inventory UI ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
