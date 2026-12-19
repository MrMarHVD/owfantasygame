extends SceneTree
## godot --headless --path . -s res://tests/inventory_ui.gd

var _failed := false
var _moves := []
var _panel: Control
var _bag := PlayerInventory.new()
var _closed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _focus(index: int) -> void:
	_panel.render(_bag.snapshot(""), index, true, 28, "")


func _move(source: int, target: int) -> void:
	_moves.append([source, target])
	_check(_bag.move(source, target), "Valid drag destination")
	_focus(target)


func _button(at: Vector2, pressed: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = _panel._offset() + at * _panel._scale_factor()
	event.button_index = button
	event.pressed = pressed
	_panel._gui_input(event)


func _drag(source: int, target: Vector2) -> void:
	_button(_panel._slot_rect(source).get_center(), true)
	var motion := InputEventMouseMotion.new()
	motion.position = _panel._offset() + target * _panel._scale_factor()
	_panel._gui_input(motion)
	_button(target, false)


func _check_navigation() -> void:
	var reached := [0]
	var n := 0
	while n < reached.size():
		_focus(reached[n])
		for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN]:
			var next: int = _panel.neighbor(reached[n], direction)
			_check(next >= 0 and next < 38, "Invalid destination")
			if not reached.has(next):
				reached.append(next)
		n += 1
	_check(reached.size() == 38, "All slots reachable by keyboard")


func _check_geometry(viewport: Vector2) -> void:
	_panel.size = viewport
	for i in 38:
		_focus(i)
		var rect: Rect2 = _panel._slot_rect(i)
		_check(rect.has_area() and _panel._hit(rect.get_center()) == i, "Slot hit test %d" % i)
		_check(Rect2(Vector2.ZERO, viewport).encloses(Rect2(
			_panel._offset() + rect.position * _panel._scale_factor(), rect.size * _panel._scale_factor())), "Clipped slot")
	_focus(0)
	_drag(0, _panel._slot_rect(37).get_center())


func _check_tabs() -> void:
	var last: int = _panel._rows.back()
	_check(not _panel._slot_rect(last).has_area(), "Scrolled-off rows must not intercept input")
	for i in PlayerInventory.PACK:
		_button(Vector2(150, 400), true, MOUSE_BUTTON_WHEEL_DOWN)
	_check(_panel._slot_rect(last).has_area() and not _panel._slot_rect(0).has_area(), "Scroll to last item")
	var armour_tab: Vector2 = _panel._inventory_tab_rect(1).get_center()
	var pack_tab: Vector2 = _panel._inventory_tab_rect(0).get_center()
	var destination: int = _panel._slots[last].slot
	_drag(last, armour_tab)
	_check(_panel._tab == 1 and _bag.item(destination) != "", "Drop onto Armour tab")
	_check(not _panel._slot_rect(last).has_area(), "Pack hidden under Armour")
	_drag(destination, pack_tab)
	_check(_panel._tab == 0 and _bag.item(destination) == "", "Drop onto Pack tab")
	_button(armour_tab, true)
	_button(armour_tab, false)
	_check(_panel._tab == 1, "Click Armour tab")
	_button(pack_tab, true)
	_button(pack_tab, false)
	_check(_panel._tab == 0, "Click Pack tab")
	var close: Vector2 = _panel.INVENTORY_CLOSE_RECT.get_center()
	_button(close, true)
	_button(pack_tab, false)
	_check(not _closed, "Cancelled click must not close inventory")
	_button(close, true)
	_button(close, false)
	_check(_closed, "Click close")


func _run() -> void:
	_panel = preload("res://scenes/ui/inventory/inventory.tscn").instantiate()
	root.add_child(_panel)
	_bag.stock()
	for id in ["knight_helm", "knight_cuirass", "knight_greaves", "knight_boots", "rust_helm", "rust_boots"]:
		_check(_bag.add(id), "Fill pack")
	_panel.focused.connect(_focus)
	_panel.moved.connect(_move)
	_panel.close_requested.connect(func(): _closed = true)
	_focus(0)
	await process_frame
	_check(_panel.mouse_filter == Control.MOUSE_FILTER_STOP, "Inventory must intercept mouse input")
	_check_navigation()
	for viewport in [Vector2(960, 540), Vector2(1024, 768), Vector2(2560, 1080)]:
		_check_geometry(viewport)
	_check(_moves == [[0, 37], [0, 37], [0, 37]], "Drag should work across aspect ratios")
	_focus(0)
	_check_tabs()
	_focus(24)
	await process_frame
	_bag.toggle_armour(_panel._rows.back())
	_focus(0)
	_check(not _panel._slot_rect(_panel._rows.back()).has_area(), "Hide overflow after equipping")
	_button(_panel._slot_rect(0).get_center(), true)
	var motion := InputEventMouseMotion.new()
	motion.position = _panel._offset() + Vector2(160, 400) * _panel._scale_factor()
	_panel._gui_input(motion)
	for i in PlayerInventory.PACK:
		_button(Vector2(160, 400), true, MOUSE_BUTTON_WHEEL_DOWN)
	var empty: int = _panel._rows.back()
	_check(_bag.item(empty) == "" and _panel._slot_rect(empty).has_area(), "Reveal empty targets during drag")
	_button(_panel._slot_rect(empty).get_center(), false)
	_check(_bag.item(empty) == "longsword", "Scroll while dragging into an empty row")
	_panel.render(_bag.snapshot(""), 0, false, 28, "Equipped")
	await process_frame
	_check(_panel.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Gameplay mouse input must pass through")
	var base: float = _panel._slot_rect(28).end.y
	_panel.set_bottom_inset(60)
	_check(is_equal_approx(base - _panel._slot_rect(28).end.y, 60), "Duel hint clearance")
	print("Inventory UI ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
