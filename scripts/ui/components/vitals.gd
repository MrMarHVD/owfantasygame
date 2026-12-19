extends "res://scripts/ui/components/surface.gd"
## Continuous pool bars use the live fraction, including fractional damage.
const HUD_MARGIN := 40.0
const TITLE_HEIGHT := 32.0
const ROW_HEIGHT := 23.0
const LOW_HEALTH := 0.25
const MANA := Color("8bbcff")


func _card_rect(view: Vector2, opponent: bool, rows: int) -> Rect2:
	if opponent:
		return Rect2(view.x - HUD_MARGIN - 252, 32, 252, TITLE_HEIGHT + rows * ROW_HEIGHT)
	return Rect2(HUD_MARGIN, 35, 296, rows * ROW_HEIGHT)


func _filled(track: Rect2, fraction: float, reverse: bool) -> Rect2:
	var width := track.size.x * clampf(fraction, 0.0, 1.0)
	var x := track.end.x - width if reverse else track.position.x
	return Rect2(x, track.position.y, width, track.size.y)


## Shear both ends equally so even a hairline of health retains its exact width.
func _strip(rect: Rect2, top: Color, bottom: Color) -> void:
	var skew := Vector2(rect.size.y * 0.18, 0)
	var points := PackedVector2Array([
		rect.position + skew, Vector2(rect.end.x, rect.position.y) + skew,
		rect.end - skew, Vector2(rect.position.x, rect.end.y) - skew,
	])
	draw_polygon(points, PackedColorArray([top, top, bottom, bottom]))


func _pool(rect: Rect2, row: int, stats: StatsComponent, pool: StringName, opponent: bool,
		label: String, highlight := false) -> void:
	var amount := stats.get_fraction(pool)
	var low := pool == &"hp" and amount <= LOW_HEALTH
	var color := MANA if pool == &"mana" else MINT
	if pool == &"hp":
		color = DANGER if low else HEALTH
	var x := rect.position.x + (0 if opponent else 52)
	var y := rect.position.y + (TITLE_HEIGHT if opponent else 0.0) + (row + 0.5) * ROW_HEIGHT
	var start := x + (78 if opponent else 58)
	var track := Rect2(start, y - 3, rect.end.x - start, 6)
	_strip(track.grow(0.8), Color("f7e5bf66"), Color("f7e5bf44"))
	_strip(track, Color("05080a"), Color("0a1015"))
	var fill := _filled(track, amount, opponent)
	if fill.size.x > 0:
		_strip(fill, color.lightened(0.24), color.darkened(0.1))
	var ink := GOLD if highlight else PAPER
	var px := 15
	while px > 11 and _measure(label, px) > start - x - 2:
		px -= 1
	_text(label, x, y + 5, start - x - 2, px, DANGER if low else ink)


func _player_pools(view: Vector2, stats: StatsComponent, show_mana: bool) -> Rect2:
	var rect := _card_rect(view, false, 3 if show_mana else 2)
	_sun(Vector2(HUD_MARGIN + 20, rect.get_center().y), 20)
	_pool(rect, 0, stats, &"hp", false, "Health")
	_pool(rect, 1, stats, &"stamina", false, "Stamina")
	if show_mana:
		_pool(rect, 2, stats, &"mana", false, "Mana")
	return rect
