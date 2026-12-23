extends "res://scripts/ui/components/surface.gd"
## North is -Z. World space and the north-up map therefore share the same
## horizontal axes. The compass needle shows facing, the fan shows the view.
signal open_requested()
signal close_requested()
signal flight_requested(point: Vector2)
signal visit_requested(point: Vector2)

const Atlas := preload("res://scripts/ui/map/map_atlas.gd")
const Icons := preload("res://scripts/ui/map/landmark_icons.gd")
const MINI_SIZE := 138.0
const MINI_MARGIN := Vector2(42, 40)
const CHART := Rect2(Vector2.ZERO, BASE)
const CLOSE := Rect2(1124, 38, 98, 40)
const HOME := Rect2(1036, 634, 185, 40)
const MINUS := Rect2(182, 630, 50, 48)
const PLUS := Rect2(232, 630, 50, 48)
const ROSE := Vector2(1144, 175)
const COMPASS_AREA := Rect2(1085, 96, 120, 140)
const TITLE_AREA := Rect2(0, 0, 480, 126)
const NIGHT := Color("060c0e")
const SCALES := [0.5, 1.0, 2.0, 4.0, 8.0, 16.0]
const MIN_UNITS := 0.02
const LEGEND := {
	"Meadow": Atlas.MEADOW, "Forest": Atlas.FOREST, "Highland": Atlas.HIGHLAND,
	"Beach": Atlas.BEACH, "Lake": Atlas.LAKE, "Ocean": Atlas.OCEAN,
}

@onready var _player: CharacterBody3D = get_parent().get_parent()
var expanded := false
var _atlas: Atlas
var _paper := Control.new()
var _lens := ShaderMaterial.new()
var _title := "World map"
var _legend := LEGEND
var _scales := _zoom_stops(SCALES)
var _mini_units := 1.0
var _center := Vector2.INF
var _map_units := 2.0
var _opening_units := 2.0
var _bearing := Vector2.UP
var _aim := Vector2.UP
var _seed := -1
var _panned := false
var _dragging := false
var _grab := Vector2.ZERO
var _hover := Rect2()


## A standalone scene can supply its own chart before the player enters the tree.
func configure(atlas: Atlas, title: String, legend: Dictionary, scales: Array, mini_units: float,
		opening_zoom := 1) -> void:
	_atlas = atlas
	_title = title
	_legend = legend
	_scales = _zoom_stops(scales)
	_mini_units = mini_units
	_opening_units = scales[opening_zoom]
	_map_units = _opening_units


func _ready() -> void:
	if not _atlas:
		_atlas = Atlas.new()
		_atlas.has_ruins = _player.get_parent().has_node("Vegetation")
		_atlas.has_caves = _player.get_parent().has_node("World/Caves")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_atlas)
	_lens.shader = preload("res://scripts/ui/map/paper.gdshader")
	_paper.material = _lens
	_paper.show_behind_parent = true
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_paper)
	_paper.draw.connect(_draw_paper)
	_atlas.changed.connect(_paper.queue_redraw)
	_atlas.changed.connect(queue_redraw)
	resized.connect(_resize_map)
	set_process_input(false)
	mouse_exited.connect(_clear_hover)


func _player_point() -> Vector2:
	var pos := _player.global_position
	return Vector2(pos.x, pos.z)


func _mini_rect() -> Rect2:
	var view := size / _scale_factor()
	return Rect2(view - MINI_MARGIN - Vector2.ONE * MINI_SIZE, Vector2.ONE * MINI_SIZE)


## Extend the chart under the margins on wide and tall displays.
func _frame() -> Rect2:
	if not expanded:
		return _mini_rect().grow(-4)
	var view := size / _scale_factor()
	return Rect2((BASE - view) * 0.5, view)


func _resize_map() -> void:
	if _center.is_finite():
		_show_at(_center)


func _has_point(point: Vector2) -> bool:
	if expanded:
		return true
	var delta := point / _scale_factor() - _mini_rect().get_center()
	return Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and (delta.length() <= MINI_SIZE * 0.5
			or Rect2(-15, 72, 30, 26).has_point(delta))


func set_expanded(value: bool) -> void:
	expanded = value
	_dragging = false
	set_process_input(expanded)
	_clear_hover()
	var player := _player_point()
	_show_at(_atlas.opening_center(player) if expanded and _map_units == _opening_units else player)


func _units() -> float:
	return _map_units if expanded else _mini_units


func _show_at(point: Vector2) -> void:
	_center = point
	_seed = WorldGen.world_seed
	var span := _frame().size * _units()
	_panned = expanded and not point.is_equal_approx(_atlas.opening_center(_player_point()))
	_atlas.request(_center, span, _units())
	_paper.queue_redraw()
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
	if aim.distance_squared_to(_aim) > 0.0001 or heading.distance_squared_to(_bearing) > 0.0001:
		_aim = aim
		_bearing = heading
		queue_redraw()


## Keep each chart's existing steps, then halve the span down to a
## 25.6 m window. Smooth scrolling and pinch can stop between steps.
static func _zoom_stops(scales: Array) -> Array:
	var stops := scales.duplicate()
	while stops[0] > MIN_UNITS:
		stops.push_front(maxf(MIN_UNITS, stops[0] * .5))
	return stops


func _zoom_by(step: int, point := CHART.get_center()) -> void:
	var index := _scales.bsearch(_map_units, step < 0) - (1 if step < 0 else 0)
	if index >= 0 and index < _scales.size():
		_zoom_at(_scales[index], point)


func _zoom_at(units: float, point: Vector2) -> void:
	var old := _map_units
	_map_units = clampf(units, MIN_UNITS, _scales.back())
	if _map_units == old:
		return
	_dragging = false
	_show_at(_center + (point - CHART.get_center()) * (old - _map_units))


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	if event.is_action_pressed("zoom_in"):
		_zoom_by(-1)
	elif event.is_action_pressed("zoom_out"):
		_zoom_by(1)
	elif event.keycode in [KEY_0, KEY_KP_0]:
		_dragging = false
		_map_units = _opening_units
		_show_at(_atlas.opening_center(_player_point()))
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
	if expanded and event is InputEventGesture:
		var focus: Vector2 = (event.position - _offset()) / _scale_factor()
		if event is InputEventMagnifyGesture and event.factor > 0:
			_zoom_at(_map_units / event.factor, focus)
		elif event is InputEventPanGesture:
			_zoom_at(_map_units * pow(2.0, event.delta.y * .1), focus)
		accept_event()
		return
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
	var on_map := not _hover.has_area() and _frame().has_point(point)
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
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var step := -1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1
			if event.factor > 0 and event.factor < 1.0:
				_zoom_at(_map_units * pow(2.0, step * event.factor), point)
			else:
				_zoom_by(step, point)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			var target := _center + (point - CHART.get_center()) * _units()
			if visit_requested.has_connections():
				visit_requested.emit(target)
			elif flight_requested.has_connections():
				flight_requested.emit(target)


func _draw_paper() -> void:
	if not _center.is_finite():
		return
	var rect := _frame()
	_paper.draw_set_transform(_offset() if expanded else Vector2.ZERO, 0, Vector2.ONE * _scale_factor())
	_lens.set_shader_parameter(&"frame", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	_lens.set_shader_parameter(&"round_lens", not expanded)
	_paper.draw_rect(rect, NIGHT)
	_atlas.draw(_paper, rect, _center, rect.size * _units(), _units())


func _draw() -> void:
	if not _center.is_finite():
		return
	_begin_layout(expanded)
	var rect := _frame()
	var origin := rect.get_center()
	if not expanded:
		_landmarks(origin)
		_draw_mini(origin)
		return
	var offset := (_player_point() - _center) / _units()
	var bounds := rect.size * 0.5 - Vector2(26, 26)
	var ratio := maxf(absf(offset.x / bounds.x), absf(offset.y / bounds.y))
	var player := origin + offset / maxf(1.0, ratio)
	if _panned and offset.length() > 28:
		_crest(origin, 6, PAPER)
	if not _atlas.draw_labels(self, rect, player):
		_landmarks(player)
	if ratio > 1.0:
		_pointer(player, offset.normalized(), GOLD)
	else:
		_pointer(player, _bearing, PAPER)
	_draw_panel()


func _draw_mini(pos: Vector2) -> void:
	draw_arc(pos, 67, 0, TAU, 96, NIGHT, 5, true)
	draw_arc(pos, 69, 0, TAU, 96, Color(GOLD, .84), 1, true)
	draw_arc(pos, 65, 0, TAU, 96, Color(GOLD, .56), 1, true)
	for i in 4:
		var direction := Vector2.UP.rotated(i * PI * 0.5)
		draw_line(pos + direction * 65, pos + direction * 69, GOLD, 1, true)
	_serif("N", pos.x - 14, pos.y - 73, 28, 15, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_key_hint("M", "", pos + Vector2.DOWN * 85, HORIZONTAL_ALIGNMENT_CENTER)
	# Feather the camera fan towards its far edge.
	var fan := PackedVector2Array([pos])
	var tint := PackedColorArray([Color("fff7e792")])
	for i in 17:
		fan.append(pos + _aim.rotated((i - 8) * 0.075) * 64)
		tint.append(Color("fff7e700"))
	draw_polygon(fan, tint)
	_pointer(pos, _bearing, PAPER, 0.58)


func _pointer(pos: Vector2, direction: Vector2, colour: Color, factor := 1.0) -> void:
	# A dark medallion and pale keyline keep the bearing legible over
	# both sunlit grass and deep water. The point breaks the outer rim.
	draw_circle(pos, 25 * factor, Color("06090b74"))
	draw_circle(pos, 19 * factor, Color("101a1c"))
	draw_arc(pos, 19 * factor, 0, TAU, 48, GOLD, 1.3, true)
	if expanded:
		draw_arc(pos, 23 * factor, 0, TAU, 48, Color(GOLD, .76), .8, true)
	var side := direction.orthogonal() * (10 * factor)
	var tail := pos - direction * (10 * factor)
	var tip := pos + direction * (23 * factor)
	var notch := pos - direction * (4 * factor)
	draw_polyline(PackedVector2Array([tail - side, tip, tail + side]), NIGHT, 3 * factor, true)
	draw_colored_polygon(PackedVector2Array([tip, tail + side, notch, tail - side]), colour)
	draw_colored_polygon(PackedVector2Array([tip, notch, tail + side]), Color("efbd66") if colour == PAPER else Color("d69745"))


## One centre per grid cell. Adjacent cells can still overlap at a cell
## boundary, so check the immediate neighbours before reserving a mark.
static func _reserve_mark(pos: Vector2, diameter: float, cells: Dictionary[Vector2i, Vector2]) -> bool:
	var cell := Vector2i((pos / diameter).floor())
	if cells.has(cell):
		return false
	for z in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			var other := Vector2i(x, z)
			if cells.has(other) and cells[other].distance_squared_to(pos) < diameter * diameter:
				return false
	cells[cell] = pos
	return true


static func _place_mark(anchor: Vector2, diameter: float, cells: Dictionary[Vector2i, Vector2],
		frame: Rect2, player: Vector2, full: bool) -> Vector2:
	var radius := diameter * .5
	# The full-screen terrain extends underneath the heading and legend.
	var center := anchor
	if full:
		center.y = clampf(center.y, 90, 550 - radius)
		if TITLE_AREA.grow(radius).has_point(center):
			center.y = TITLE_AREA.end.y + radius
	for ring in 4:
		var count := maxi(1, ring * 8)
		for i in count:
			var point := center + Vector2.RIGHT.rotated(i * TAU / count) * (diameter + 1) * ring
			if point.distance_to(player) < radius + (22 if full else 12):
				continue
			if full:
				if not frame.grow(-radius).has_point(point) or point.y > 550 - radius or point.y < 90:
					continue
				if COMPASS_AREA.grow(radius).has_point(point) or TITLE_AREA.grow(radius).has_point(point):
					continue
			elif point.distance_to(player) > frame.size.x * .5 - radius:
				continue
			if _reserve_mark(point, diameter, cells):
				return point
	return Vector2.INF


func _landmarks(player: Vector2) -> void:
	var frame := _frame()
	var sites := _atlas.visible_sites()
	if sites.is_empty():
		return
	var diameter := clampf(60 / sqrt(_units()), 20, 46) if expanded else 24.0
	if sites.any(func(site) -> bool: return site.kind == &"fountain"):
		diameter = minf(diameter, maxf(20.0, 10 / _units()))
	var occupied: Dictionary[Vector2i, Vector2] = {}
	var labels: Dictionary[Vector2, String] = {}
	var blocked: Array[Rect2] = [Rect2(player - Vector2.ONE * 26, Vector2.ONE * 52), COMPASS_AREA, TITLE_AREA]
	for site in sites:
		var pos := frame.get_center() + (site.position - _center) / _units()
		if expanded:
			if not frame.has_point(pos):
				continue
		elif pos.distance_to(player) > frame.size.x * .5:
			continue
		# Small, repeated features belong on their actual footprints. At
		# the panel edges let them slide out of sight instead of drawing
		# leaders across the legend or stacking them against the frame.
		if expanded and site.label.is_empty():
			var radius := diameter * .5
			if pos.y < 90 or pos.y > 550 - radius or not frame.grow(-radius).has_point(pos):
				continue
			if TITLE_AREA.grow(radius).has_point(pos) or COMPASS_AREA.grow(radius).has_point(pos):
				continue
		# Keep nearby symbols distinct, even when a town and its fountain
		# share a centre. The leader points to the exact surveyed position.
		var anchor := pos
		if _atlas.live_objects and site.label.is_empty():
			var radius := diameter * .5
			if not expanded and pos.distance_to(player) > frame.size.x * .5 - radius:
				continue
			if pos.distance_to(player) < radius + (22 if expanded else 12) or not _reserve_mark(pos, diameter, occupied):
				continue
		else:
			pos = _place_mark(anchor, diameter, occupied, frame, player, expanded)
		if not pos.is_finite():
			continue
		if pos != anchor:
			draw_line(anchor, pos, NIGHT, 3, true)
			draw_line(anchor, pos, GOLD, 1, true)
		var natural := _atlas.live_objects and site.label.is_empty() and site.kind not in [&"ruin", &"cave", &"den"]
		Icons.draw(self, site.kind, pos, minf(26, diameter) if natural else diameter)
		if expanded and _units() <= maxf(2.0, _opening_units):
			blocked.append(Rect2(pos - Vector2.ONE * diameter * .5, Vector2.ONE * diameter))
			if site.label:
				labels[pos] = site.label
	# Reserve all symbols before fitting names. Beyond a chart's opening
	# scale the compact legend stands in for repeated text.
	for pos in labels:
		_site_name(pos, labels[pos], diameter, blocked)


func _site_name(pos: Vector2, label: String, diameter: float, blocked: Array[Rect2]) -> void:
	var width := _measure(label, 22, true) + 6
	var gap := 100.0 if label == "South Gate" else diameter * .5 + 9
	for side in [1, -1]:
		var x := pos.x + gap if side == 1 else pos.x - width - gap
		var area := Rect2(x, pos.y - 15, width, 30)
		if not _frame().grow(-28).encloses(area):
			continue
		if blocked.any(func(other: Rect2) -> bool: return other.intersects(area.grow(5))):
			continue
		if gap > 60:
			var start := pos + Vector2(side * diameter * .5, 0)
			var end := pos + Vector2(side * (gap - 5), 0)
			draw_line(start, end, NIGHT, 2.6, true)
			draw_line(start, end, GOLD, 1, true)
		for i in 7:
			_box(area.grow(i * 2.3), Color(NIGHT, .11), Color.TRANSPARENT, 22)
		_serif(label, x + 1, pos.y + 8, width, 22, NIGHT)
		_serif(label, x, pos.y + 7, width, 22, PAPER)
		blocked.append(area)
		break


func _compass() -> void:
	for r in range(36, 58, 3):
		draw_circle(ROSE, r, Color(NIGHT, .09))
	for r in [38, 35, 28]:
		draw_arc(ROSE, r, 0, TAU, 96, Color(GOLD, .8), .7, true)
	for i in 72:
		var north := Vector2.UP.rotated(i * TAU / 72)
		draw_line(ROSE + north * 35, ROSE + north * (30 if i % 3 == 0 else 32), GOLD, .6, true)
	for i in 8:
		var north := Vector2.UP.rotated(i * PI / 2 + (PI / 4 if i < 4 else 0.0))
		var tip := ROSE + north * (32 if i < 4 else 51)
		var side := north.orthogonal() * 5.8
		draw_colored_polygon(PackedVector2Array([ROSE, tip, ROSE + side]), GOLD)
		draw_colored_polygon(PackedVector2Array([ROSE, tip, ROSE - side]), NIGHT)
		draw_polyline(PackedVector2Array([ROSE + side, tip, ROSE - side]), GOLD, .8, true)
	draw_circle(ROSE, 5, NIGHT)
	draw_arc(ROSE, 5, 0, TAU, 20, GOLD, .8, true)
	draw_circle(ROSE, 2.4, GOLD)
	_serif("N", ROSE.x - 20, ROSE.y - 55, 40, 18, GOLD, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_panel() -> void:
	_heading(_title)
	var here := _center if _panned else _player_point()
	var x := 68.0
	for axis in ["X", "Z"]:
		_text(axis, x, 116, 16, 14, GOLD)
		var number := str(roundi(here.x if axis == "X" else here.y))
		_serif(number, x + 18, 116, 110, 17, PAPER)
		x += 40 + _measure(number, 17, true)
	_compass()
	_scale_bar()
	_draw_legend()
	if _hover.has_area():
		_box(_hover.grow(-2), Color(GOLD, .22), Color(GOLD, .35), 2)
	_key_hint("ESC", "Close", Vector2(1215, 58), HORIZONTAL_ALIGNMENT_RIGHT)
	_key_hint("W A S D", "Pan", Vector2(67, 654))
	for button: Rect2 in [MINUS, PLUS]:
		var center := button.get_center()
		_box(button.grow(-4), FOCUS if _hover == button else EMPTY, GOLD, 4)
		draw_line(center + Vector2.LEFT * 8, center + Vector2.RIGHT * 8, PAPER, 2)
		if button == PLUS:
			draw_line(center + Vector2.UP * 8, center + Vector2.DOWN * 8, PAPER, 2)
	_text("Scroll / pinch to zoom", 295, 660, 190, 16, PAPER)
	_key_hint("0", "Reset view", Vector2(493, 654))
	if visit_requested.has_connections():
		_key_hint("RMB", "Visit nearest stop", Vector2(647, 654))
	elif flight_requested.has_connections():
		_key_hint("RMB", "Fly here", Vector2(647, 654))
	_key_hint("HOME", "Centre on player", Vector2(1215, 654), HORIZONTAL_ALIGNMENT_RIGHT)


## Keep the scale bar clear when a detailed chart adds local features.
func _draw_legend() -> void:
	var kinds := _atlas.legend_kinds()
	var terrain: Array[String] = []
	var width := 0.0
	for label: String in _legend:
		if StringName(label.to_lower()) not in kinds:
			terrain.append(label)
			width += _measure(label, 16) + 43
	for kind in kinds:
		width += _measure(Icons.title(kind), 16) + 54
	var wrap := width > 955
	var size_px := 14 if wrap else 16
	var pos := Vector2(75, 566 if wrap else 579)
	for label in terrain:
		_diamond(pos, 7.5, Color(PAPER, .55))
		_diamond(pos, 6.6, _legend[label])
		var w := _measure(label, size_px)
		_text(label, pos.x + 14, pos.y + 6, w + 2, size_px, PAPER)
		pos.x += w + (33 if wrap else 43)
	for kind in kinds:
		var label := Icons.title(kind)
		var w := _measure(label, size_px)
		if wrap and pos.x + w + 27 > 1030:
			pos = Vector2(75, pos.y + 32)
		Icons.draw(self, kind, pos + Vector2(6, 0), 28 if wrap else 32)
		_text(label, pos.x + 27, pos.y + 6, w + 2, size_px, PAPER)
		pos.x += w + (43 if wrap else 54)


func _scale_bar() -> void:
	# Choose a round number of metres from the 1–2–5 sequence.
	var limit := 150 * _units()
	var distance := pow(10, floorf(log(limit) / log(10)))
	if distance * 5 <= limit:
		distance *= 5
	elif distance * 2 <= limit:
		distance *= 2
	var width := distance / _units()
	var label := "%d m" % int(distance) if distance < 1000 else "%.1f km" % (distance / 1000.0)
	var pos := Vector2(1140 - width / 2, 584)
	_serif(label, pos.x, pos.y - 14, width, 17, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	draw_line(pos, pos + Vector2.RIGHT * width, GOLD, 1.3)
	for x in [0, width / 2, width]:
		draw_line(pos + Vector2(x, 0), pos + Vector2(x, -6), GOLD, 1.3)
