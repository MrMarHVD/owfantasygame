extends SceneTree
## Exercise the full 10 km range through real GUI input on a wide display.
## godot --headless --fixed-fps 60 -s res://tests/map_zoom.gd

const Chart := preload("res://scripts/ui/map/world_map.gd")
const Survey := preload("res://scripts/world/atlas/map.gd")

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _click(point: Vector2, button: MouseButton, factor := 1.0) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.factor = factor
		event.button_index = button
		event.pressed = down
		root.push_input(event, true)


func _run() -> void:
	root.size = Vector2i(2560, 1080)
	var player := CharacterBody3D.new()
	var inventory := Node.new()
	inventory.name = "Inventory"
	player.add_child(inventory)
	var chart := Chart.new()
	chart.name = "Map"
	chart.size = root.size
	inventory.add_child(chart)
	var atlas := Survey.new()
	atlas.install(player)
	root.add_child(player)
	chart.set_expanded(true)
	var start := chart._center
	var scale := chart._units()
	var point := Vector2(1033, 713)
	var delta := (point - chart.size * .5) / chart._scale_factor()
	var target := start + delta * scale
	_click(point, MOUSE_BUTTON_WHEEL_UP, .25)
	_check(chart._units() > 16 and chart._units() < scale, "Fine wheel step")
	var pinch := InputEventMagnifyGesture.new()
	pinch.position = point
	pinch.factor = 1.25
	var previous := chart._units()
	root.push_input(pinch, true)
	_check(is_equal_approx(chart._units(), previous / pinch.factor), "Pinch changes scale continuously")
	for i in 16:
		_click(point, MOUSE_BUTTON_WHEEL_UP)
		_check(target.distance_to(chart._center + delta * chart._units()) < .01, "Off-centre zoom drift")
	_check(chart._units() == Chart.MIN_UNITS, "Full magnification")
	_check(atlas.view_units == chart._units() and atlas._spacing < 0, "Submetre survey")
	_check(atlas.view_bounds.get_center().distance_to(chart._center) < .01, "Survey follows zoom")
	for i in 16:
		_click(point, MOUSE_BUTTON_WHEEL_DOWN)
	_check(chart._units() == scale and chart._center.distance_to(start) < .01, "Return to world scale")
	for button: Rect2 in [Chart.PLUS, Chart.MINUS, Chart.PLUS]:
		var edge := chart._offset() + (button.position + Vector2.ONE * 2) * chart._scale_factor()
		_click(edge, MOUSE_BUTTON_LEFT)
		_check(chart._units() == (16 if button == Chart.PLUS else scale), "Zoom button hit area")
	var reset := InputEventKey.new()
	reset.keycode = KEY_0
	reset.pressed = true
	root.push_input(reset, true)
	_check(chart._units() == scale and chart._center == start, "Reset view")
	player.free()
	print("Map zoom ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
