extends "res://scripts/ui/components/surface.gd"
## North is -Z. World space and the north-up map therefore share the same
## horizontal axes. The compass needle shows facing, the fan shows the view.
signal open_requested()
signal close_requested()

const Atlas := preload("res://scripts/ui/map/map_atlas.gd")
const MINI_SIZE := 164.0
const CHART := Rect2(96, 118, 1088, 448)
const CLOSE := Rect2(1028, 60, 156, 38)
const HOME := Rect2(742, 60, 166, 38)
const MINUS := Rect2(925, 60, 38, 38)
const PLUS := Rect2(973, 60, 38, 38)
const SCALES := [0.5, 1.0, 2.0, 4.0, 8.0, 16.0]
const LEGEND := {
	"Meadow": Atlas.MEADOW, "Forest": Atlas.FOREST, "Highland": Atlas.HIGHLAND,
	"Beach": Atlas.BEACH, "Lake": Atlas.LAKE, "Ocean": Atlas.OCEAN,
}

@onready var _player: CharacterBody3D = get_parent().get_parent()
var expanded := false
var _atlas: Atlas
var _title := "World map"
var _legend := LEGEND
var _scales := SCALES
var _mini_units := 1.0
var _center := Vector2.INF
var _zoom := 1
var _heading := Vector2.UP
var _aim := Vector2.UP
var _seed := -1
var _dragging := false
var _grab := Vector2.ZERO
var _hover := Rect2()


## A standalone scene can supply its own chart before the player enters the tree.
func configure(atlas: Atlas, title: String, legend: Dictionary, scales: Array, mini_units: float) -> void:
	_atlas = atlas
	_title = title
	_legend = legend
	_scales = scales
	_mini_units = mini_units


func _ready() -> void:
	if not _atlas:
		_atlas = Atlas.new()
	add_child(_atlas)
	_atlas.changed.connect(queue_redraw)
	set_process_input(false)
	mouse_exited.connect(_clear_hover)


func _player_point() -> Vector2:
	var pos := _player.global_position
	return Vector2(pos.x, pos.z)


func _mini_rect() -> Rect2:
	var view := size / _scale_factor()
	var inset := HINT_INSET if _player.opponent else 0
	return Rect2(view - Vector2(MARGIN + MINI_SIZE, MARGIN + MINI_SIZE + inset), Vector2.ONE * MINI_SIZE)


func _has_point(point: Vector2) -> bool:
	return expanded or (Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and _mini_rect().has_point(point / _scale_factor()))


func set_expanded(value: bool) -> void:
	expanded = value
	_dragging = false
	set_process_input(expanded)
	_clear_hover()
	_show_at(_player_point())


func _units() -> float:
	return _scales[_zoom] if expanded else _mini_units


func _show_at(point: Vector2) -> void:
	_center = point
	_seed = WorldGen.world_seed
	var span := (CHART.size if expanded else Vector2.ONE * MINI_SIZE) * _units()
	_atlas.request(_center, span, maxf(1.0, _units()))
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if expanded:
		var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if not _dragging and not move.is_zero_approx():
			_show_at(_center + move * (420.0 * delta * _units()))
		return
	var here := _player_point()
	if _seed != WorldGen.world_seed or here.distance_squared_to(_center) > 0.0625:
		_show_at(here)
	var forward: Vector3 = -_player.camera_rig.global_basis.z
	var body: Vector3 = _player.model.global_basis.z
	var aim := Vector2(forward.x, forward.z).normalized()
	var heading := aim if _player.first_person else Vector2(body.x, body.z).normalized()
	if aim.distance_squared_to(_aim) > 0.0001 or heading.distance_squared_to(_heading) > 0.0001:
		_aim = aim
		_heading = heading
		queue_redraw()


## Zoom around the point under the pointer. Keyboard zoom holds the centre.
func _zoom_by(step: int, point := CHART.get_center()) -> void:
	var next := clampi(_zoom + step, 0, _scales.size() - 1)
	if next == _zoom:
		return
	var old_scale := _units()
	_zoom = next
	_show_at(_center + (point - CHART.get_center()) * (old_scale - _units()))


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	if event.is_action_pressed("zoom_in"):
		_zoom_by(-1)
	elif event.is_action_pressed("zoom_out"):
		_zoom_by(1)
	elif event.keycode == KEY_HOME:
		_show_at(_player_point())
	else:
		return
	get_viewport().set_input_as_handled()


func _clear_hover() -> void:
	_hover = Rect2()
	mouse_default_cursor_shape = CURSOR_ARROW
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var left: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	if not expanded:
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		if left and event.pressed:
			accept_event()
			open_requested.emit()
		return
	var point: Vector2 = (event.position - _offset()) / _scale_factor()
	if left and not event.pressed:
		_dragging = false
	if _dragging and event is InputEventMouseMotion:
		_show_at(_grab - point * _units())
		return
	var hovered := Rect2()
	for rect: Rect2 in [HOME, MINUS, PLUS, CLOSE]:
		if rect.has_point(point):
			hovered = rect
	if _hover != hovered:
		_hover = hovered
		queue_redraw()
	var on_map := CHART.has_point(point)
	mouse_default_cursor_shape = CURSOR_DRAG if on_map else (CURSOR_POINTING_HAND if _hover.has_area() else CURSOR_ARROW)
	if not event is InputEventMouseButton or not event.pressed:
		return
	accept_event()
	if left:
		if on_map:
			_dragging = true
			_grab = _center + point * _units()
		elif _hover == CLOSE:
			close_requested.emit()
		elif _hover == HOME:
			_show_at(_player_point())
		elif _hover == MINUS or _hover == PLUS:
			_zoom_by(1 if _hover == MINUS else -1)
	elif on_map and not _dragging:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(-1, point)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(1, point)


func _draw() -> void:
	if not _center.is_finite():
		return
	if expanded:
		draw_rect(Rect2(Vector2.ZERO, size), Color("020e16ac"))
	_begin_layout(expanded)
	var rect := CHART if expanded else _mini_rect()
	if expanded:
		_draw_panel()
	else:
		_box(rect.grow(7), INK, RULE, 9)
	draw_rect(rect, EMPTY)
	_atlas.draw(self, rect, _center, rect.size * _units(), maxf(1.0, _units()))
	draw_rect(rect.grow(1), GOLD, false, 1)
	for corner in [rect.position, rect.end, Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y)]:
		_crest(corner, 5)
	var north := Vector2(rect.get_center().x, rect.position.y)
	_box(Rect2(north - Vector2(15, 5), Vector2(30, 24)), INK, RULE, 5)
	_text("N", north.x - 15, north.y + 12, 30, CAPTION, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	if expanded:
		_scale_bar()
	else:
		_box(Rect2(rect.end - Vector2(32, 22), Vector2(33, 23)), INK, RULE, 5)
		_text("M", rect.end.x - 32, rect.end.y - 5, 33, CAPTION, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	var offset := (_player_point() - _center) / _units() if expanded else Vector2.ZERO
	if offset.length() > 22:
		_crest(rect.get_center(), 6, PAPER)
	var bound := rect.size * 0.5 - Vector2.ONE * 21
	var t := maxf(absf(offset.x / bound.x), absf(offset.y / bound.y))
	if t > 1.0:
		# Indicate the way back when the player is outside the current map.
		_pointer(rect.get_center() + offset / t, offset.normalized(), GOLD)
	else:
		var pos := rect.get_center() + offset
		if not expanded:
			var fan := PackedVector2Array([pos])
			for i in 13:
				fan.append(pos + _aim.rotated((i - 6) * 0.1) * 42)
			draw_colored_polygon(fan, Color("fff7e757"))
			draw_arc(pos, 42, _aim.angle() - 0.6, _aim.angle() + 0.6, 20, PAPER, 1, true)
		_pointer(pos, _heading, PAPER)


func _pointer(pos: Vector2, direction: Vector2, colour: Color) -> void:
	# A dark medallion and pale keyline keep the bearing legible over
	# both sunlit grass and deep water. The point breaks the outer rim.
	draw_circle(pos, 18, Color("09121775"))
	draw_circle(pos, 15, INK)
	draw_arc(pos, 15, 0, TAU, 48, GOLD, 1.5, true)
	var side := direction.orthogonal() * 8
	var tail := pos - direction * 8
	var tip := pos + direction * 18
	var notch := pos - direction * 3
	var dart := PackedVector2Array([tip, tail + side, notch, tail - side])
	draw_polyline(PackedVector2Array([tail - side, tip, tail + side]), INK, 4, true)
	draw_colored_polygon(dart, colour)
	draw_colored_polygon(PackedVector2Array([tip, notch, tail - side]), GOLD if colour == PAPER else Color("d69745"))


func _button(rect: Rect2, label: String) -> void:
	_box(rect, ACTIVE if rect == _hover else TILE, GOLD if rect == _hover else RULE)
	_text(label, rect.position.x, rect.position.y + 25, rect.size.x, BODY, PAPER, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_panel() -> void:
	_box(Rect2(72, 38, 1136, 644), INK, RULE, 18)
	_crest(Vector2(112, 78), 15)
	_text(_title, 143, 90, 218, 32, PAPER)
	var coords := "X  %d     Z  %d" % [roundi(_center.x), roundi(_center.y)]
	_text(coords, 364, 85, 354, BODY, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_button(HOME, "Home    Find me")
	_button(MINUS, "−")
	_button(PLUS, "+")
	_button(CLOSE, "M / Esc    Close")
	var x := 179
	for label: String in _legend:
		_diamond(Vector2(x, 601), 8, _legend[label])
		_text(label, x + 16, 607, 124, BODY, PAPER)
		x += 164
	draw_line(Vector2(96, 625), Vector2(1184, 625), RULE)
	var hint := "Drag or WASD / arrows    Pan            Wheel or + / −    Zoom            Home    Centre on player"
	_text(hint, 96, 658, CHART.size.x, BODY, SILVER, HORIZONTAL_ALIGNMENT_CENTER)


func _scale_bar() -> void:
	var length := 100.0 * _units()
	var label := "%d m" % int(length) if length < 1000 else "%.1f km" % (length / 1000.0)
	var pos := CHART.position + Vector2(16, CHART.size.y - 17)
	_box(Rect2(pos - Vector2(10, 27), Vector2(120, 37)), INK, RULE, 5)
	_text(label, pos.x, pos.y - 10, 100, CAPTION, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	draw_line(pos, pos + Vector2.RIGHT * 100, GOLD, 2)
	for x in [0, 50, 100]:
		draw_line(pos + Vector2(x, 0), pos + Vector2(x, -6), GOLD, 2)
