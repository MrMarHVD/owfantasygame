extends "res://scripts/ui/components/item_slots.gd"
## The two forms share one reference sheet so the player can check the
## Ocopton's controls without leaving the form or changing the human belt.

signal form_requested(ocopton: bool)
signal close_requested()

const Loadout := preload("res://scripts/player/ocopton_loadout.gd")
const ABILITIES := preload("res://assets/textures/inventory/ocopton.svg")
const CHOICES := [Rect2(652, 136, 266, 86), Rect2(938, 136, 276, 86)]
const MOON := Color("a8bbff")
const FAINT := Color("b5a5df55")

var _current := 0
var _selected := 1
var _close_hover := false


func present(is_ocopton: bool) -> void:
	_current = int(is_ocopton)
	_selected = 1 - _current
	_close_hover = false
	mouse_default_cursor_shape = CURSOR_ARROW
	queue_redraw()


func handle_key(event: InputEventKey) -> void:
	if not event.pressed or event.echo:
		return
	var key := event.keycode if event.keycode else event.physical_keycode
	match key:
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			_selected = 1 - _selected
			queue_redraw()
		KEY_ENTER, KEY_KP_ENTER:
			_confirm()


func _confirm() -> void:
	if _selected == _current:
		close_requested.emit()
	else:
		form_requested.emit(_selected == 1)


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var point: Vector2 = (event.position - _offset()) / _scale_factor()
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var over_close := INVENTORY_CLOSE_RECT.has_point(point)
	if over_close != _close_hover:
		_close_hover = over_close
		queue_redraw()
	if over_close and click:
		close_requested.emit()
		return
	for index in CHOICES.size():
		if CHOICES[index].has_point(point):
			mouse_default_cursor_shape = CURSOR_POINTING_HAND
			if _selected != index:
				_selected = index
				queue_redraw()
			if click:
				_confirm()
			return
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if over_close else CURSOR_ARROW


func _draw() -> void:
	_begin_layout(true)
	_menu_background()
	draw_rect(Rect2(-_offset() / _scale_factor(), size / _scale_factor()), Color("090c1cd0"))
	_heading("Character Forms")
	_inventory_close(_close_hover)
	_shade(Rect2(66, 104, 1148, 1), Color(GOLD, .52))
	_portrait_seal()
	for index in CHOICES.size():
		_choice(index)
	_abilities()
	_shade(Rect2(66, 635, 1148, 1), Color(GOLD, .52), false, true)
	_key_hint("←  →", "Choose form", Vector2(66, 675))
	_key_hint("O", "Character Forms", Vector2(226, 675))
	var label := "Stay in current form" if _current == _selected else ("Play as Ocopton" if _selected else "Return to human")
	_key_hint("Enter", label, Vector2(1214, 675), HORIZONTAL_ALIGNMENT_RIGHT, GOLD)


## A twelve-petal seal frames the cinematic portrait.
func _portrait_seal() -> void:
	var hub := Vector2(335, 371)
	_glyph("glow", Rect2(hub - Vector2(343, 342), Vector2(686, 684)), Color("8682d692"))
	for radius: float in [211.0, 226.0, 232.0]:
		draw_arc(hub, radius, 0.0, TAU, 180, FAINT, 1.0, true)
	for i in 12:
		var ray := Vector2.from_angle(TAU * i / 12.0)
		draw_arc(hub + ray * 105.5, 105.5, 0.0, TAU, 84, Color(MOON, .13), 1.0, true)
		_crest(hub + ray * 229, 7 if i % 3 == 0 else 4, Color(GOLD, .8))
	_portrait("spawn_ocopton", Rect2(34, 70, 602, 602))


func _choice(index: int) -> void:
	var rect: Rect2 = CHOICES[index]
	var center := rect.get_center()
	var chosen := _selected == index
	var tint := MOON if index else GOLD
	draw_rect(rect, Color(tint, .15 if chosen else .04))
	if chosen:
		_shade(rect, Color(tint, .18))
		draw_line(rect.position, Vector2(rect.position.x, rect.end.y), GOLD, 3.0)
	draw_rect(rect, GOLD if chosen else RULE, false, 1.0, true)
	var icon := Vector2(rect.position.x + 42, center.y)
	if index:
		_glyph("spawn_ocopton", Rect2(icon - Vector2.ONE * 23, Vector2.ONE * 46), MOON)
	else:
		_sun(icon, 23)
	var x := rect.position.x + 80
	_caps("Current form" if _current == index else "Play as", x, center.y - 10, 176, 13, tint)
	_serif("Ocopton" if index else "Human", x, center.y + 23, 170, 32, PAPER)
	if chosen:
		_crest(Vector2(rect.end.x - 22, center.y), 8, GOLD)


func _abilities() -> void:
	_caps("Ocopton abilities", 652, 270, 235, 16, GOLD)
	draw_line(Vector2(845, 264), Vector2(1210, 264), RULE)
	_diamond(Vector2(1211, 264), 3, GOLD)
	var cell := ABILITIES.get_width() / 10.0
	for i in Loadout.NAMES.size():
		var x := 652.0 if i < 5 else 938.0
		var y := 308.0 + 45 * (i % 5)
		_box(Rect2(x, y - 13, 29, 26), Color("050810aa"), Color(GOLD, .45), 2)
		_text(str((i + 1) % 10), x, y + 6, 29, 17, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
		draw_texture_rect_region(ABILITIES, Rect2(x + 44, y - 16, 32, 32), Rect2(i * cell, 0, cell, cell), MOON)
		_text(Loadout.NAMES[i], x + 89, y + 7, 188, 20, PAPER)
	draw_line(Vector2(652, 529), Vector2(1214, 529), RULE)
	_text("Press a number to aim. Press it again or left-click to cast.", 652, 569, 562, 20, PAPER)
	_text("Right-click or press Esc to cancel.", 652, 600, 562, 18, SILVER)
