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
const GOLD := Color("f5d399")
const MINT := Color("95ead2")
const PAPER := Color("fff7e7")
const SILVER := Color("c2d2cf")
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
	draw_string(ThemeDB.fallback_font, Vector2(x, y), value, align, width, px, color)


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
