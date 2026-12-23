extends Control
## Shared design units, color and drawing primitives. Menus center on BASE,
## HUDs anchor against the entire scaled view, including ultrawide margins.
const BODY := 16
const CAPTION := 14
const MARGIN := 24
const HINT_HEIGHT := 36
const HINT_INSET := MARGIN + HINT_HEIGHT
const EMPTY := Color("0b151ae5")
const TILE := Color("27383ef8")
const ACTIVE := Color("23564ff5")
const FOCUS := Color("524937")
const HEALTH := Color("fa8275")
const DANGER := Color("ff544c")
const GOLD := Color("f5d796")
const VIOLET := Color("d1b1ff")
const MINT := Color("95ead2")
const PAPER := Color("f8f3df")
const SILVER := Color("d4d1c4")
const RULE := Color("d7dfcd42")
const INK := Color("101e23f5")
const BASE := Vector2(1280, 720)


func _scale_factor() -> float:
	return maxf(0.001, minf(size.x / BASE.x, size.y / BASE.y))


func _offset() -> Vector2:
	return (size - BASE * _scale_factor()) * 0.5


func _box(rect: Rect2, fill: Color, outline := Color.TRANSPARENT, radius := 7) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	style.border_color = outline
	style.set_border_width_all(1 if outline.a > 0 else 0)
	draw_style_box(style, rect)


func _text(value: String, x: float, y: float, width: float, px: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_line_text(_font(), value, x, y, width, px, color, align)


func _diamond(center: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2.UP * radius, center + Vector2.RIGHT * radius,
		center + Vector2.DOWN * radius, center + Vector2.LEFT * radius]), color)


func _begin_layout(centered := false) -> Vector2:
	var factor := _scale_factor()
	draw_set_transform(_offset() if centered else Vector2.ZERO, 0, Vector2.ONE * factor)
	return size / factor


func _banner(rect: Rect2, value: String, color := PAPER, px := BODY) -> void:
	_box(rect, INK, RULE)
	_text(value, rect.position.x, rect.get_center().y + px * 0.35, rect.size.x, px, color, HORIZONTAL_ALIGNMENT_CENTER)


func _crest(center: Vector2, radius: float, color := GOLD) -> void:
	_diamond(center, radius, color)
	_diamond(center, radius * 0.62, INK)
	_diamond(center, radius * 0.25, color)


static var _faces: Dictionary = {}


func _font(serif := false, bold := false) -> Font:
	var key := int(serif) + int(bold) * 2
	if not _faces.has(key):
		var face := SystemFont.new()
		face.font_names = PackedStringArray(["Baskerville", "Georgia", "Liberation Serif", "DejaVu Serif"]) if serif else \
				PackedStringArray(["Gill Sans", "Segoe UI", "Liberation Sans", "DejaVu Sans"])
		face.font_weight = 700 if bold else 400
		face.fallbacks = [ThemeDB.fallback_font]
		_faces[key] = face
	return _faces[key]


## Godot 4.8 rasterizes each glyph at the requested oversampling. Round up
## to quarter steps to avoid caching a font atlas for every resize event.
func _line_text(face: Font, value: String, x: float, y: float, width: float, px: int,
		color: Color, align: HorizontalAlignment) -> void:
	var scale := _scale_factor()
	var resolution := maxf(1.0, ceilf(scale * 4.0) * 0.25)
	var point := (Vector2(x, y) * scale).round() / scale
	draw_string(face, point, value, align, width, px, color, TextServer.JUSTIFICATION_KASHIDA | TextServer.JUSTIFICATION_WORD_BOUND,
			TextServer.DIRECTION_AUTO, TextServer.ORIENTATION_HORIZONTAL, resolution)


func _serif(value: String, x: float, y: float, width: float, px: int, color: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT, bold := false) -> void:
	_line_text(_font(true, bold), value, x, y, width, px, color, align)


func _caps(value: String, x: float, y: float, width: float, px: int, color: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if not _faces.has(4):
		var face := FontVariation.new()
		face.base_font = _font()
		face.spacing_glyph = 1
		_faces[4] = face
	_line_text(_faces[4], value.to_upper(), x, y, width, px, color, align)


func _measure(value: String, px: int, serif := false) -> float:
	return _font(serif).get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


func _sun(center: Vector2, radius: float, color := GOLD) -> void:
	for i in 20:
		var axis := Vector2.from_angle(i * TAU / 20.0)
		var root := center + axis * radius * .54
		var wing := axis.orthogonal() * radius * .065
		var tip := center + axis * radius * (1.0 if i % 2 == 0 else .77)
		draw_colored_polygon(PackedVector2Array([root - wing, tip, root + wing]), color)
	draw_arc(center, radius * .49, 0, TAU, 48, color, 1.0, true)
	draw_circle(center, radius * .37, color, true, -1, true)


func _shade(rect: Rect2, color: Color, vertical := false, reverse := false) -> void:
	var clear := Color(color, 0.0)
	var a := clear if reverse else color
	var b := color if reverse else clear
	draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)]),
			PackedColorArray([a, a if vertical else b, b, b if vertical else a]))


func _menu_background() -> void:
	var edge := -_offset() / _scale_factor()
	var full := Rect2(edge, size / _scale_factor())
	draw_rect(full, Color("060b0e42"))
	for side in [false, true]:
		var x := 908.0 if side else edge.x
		var width := 372.0 - edge.x
		draw_rect(Rect2(x, edge.y, width, full.size.y), Color("070f14d7"))
		_shade(Rect2(584 if side else 372, edge.y, 324, full.size.y), Color("070f14d7"), false, side)
	_shade(Rect2(edge, Vector2(full.size.x, 174 - edge.y)), Color("05080ba8"), true)
	_shade(Rect2(edge.x, 410, full.size.x, 244), Color("060b0df0"), true, true)
	draw_rect(Rect2(edge.x, 654, full.size.x, full.end.y - 654), Color("060b0df0"))


func _heading(title: String) -> void:
	_sun(Vector2(85, 60), 21.0)
	_serif(title, 124, 76, 810, 44, PAPER)


func _key_hint_width(key: String, caption: String) -> float:
	var box := 0.0 if key.is_empty() else maxf(22.0, _measure(key, 11) + 14.0)
	return box + (9.0 if box > 0.0 and not caption.is_empty() else 0.0) + _measure(caption, 15)


func _key_hint(key: String, caption: String, at: Vector2, align := HORIZONTAL_ALIGNMENT_LEFT, color := PAPER) -> float:
	var width := _key_hint_width(key, caption)
	var x := at.x
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= width
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= width * .5
	if not key.is_empty():
		var box := maxf(22.0, _measure(key, 11) + 14.0)
		_box(Rect2(x, at.y - 10, box, 20), Color("070d1199"), Color(color, .53), 2)
		_text(key, x, at.y + 4, box, 11, color, HORIZONTAL_ALIGNMENT_CENTER)
		x += box + 9
	_text(caption, x, at.y + 5, width + 2, 15, color)
	return width


func _highlight(rect: Rect2) -> void:
	_shade(rect, Color("eabe6857"))
	var c := Vector2(rect.position.x + 18, rect.get_center().y)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -5), c + Vector2(6, 0),
			c + Vector2(-6, 5), c + Vector2(-2, 0)]), GOLD)
