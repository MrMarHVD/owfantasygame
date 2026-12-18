extends "res://scripts/ui/components/surface.gd"
## Pool lengths use the live fractional value. Only readouts round to whole units.
const CARD_WIDTH := 364.0
const TITLE_HEIGHT := 32.0
const ROW_HEIGHT := 25.0
const LOW_HEALTH := 0.25
const MANA := Color("8bbcff")


func _card_rect(view: Vector2, opponent: bool, rows: int) -> Rect2:
	var x: float = view.x - MARGIN - CARD_WIDTH if opponent else MARGIN
	return Rect2(x, MARGIN, CARD_WIDTH, TITLE_HEIGHT + rows * ROW_HEIGHT + 9)


func _card(rect: Rect2, title: String, highlighted := false) -> void:
	var color := MINT if highlighted else GOLD
	_box(rect, INK, color if highlighted else RULE, 12)
	_crest(rect.position + Vector2(21, 19), 8, color)
	_text(title, rect.position.x + 39, rect.position.y + 24, rect.size.x - 52, CAPTION, color)


func _filled(track: Rect2, fraction: float, reverse: bool) -> Rect2:
	var width := track.size.x * clampf(fraction, 0.0, 1.0)
	var x := track.end.x - width if reverse else track.position.x
	return Rect2(x, track.position.y, width, track.size.y)


func _pool(rect: Rect2, row: int, stats: StatsComponent, pool: StringName, reverse: bool,
		label: String, highlight := false) -> void:
	var amount := stats.get_fraction(pool)
	var health := pool == &"hp"
	var low := health and amount <= LOW_HEALTH
	var color := MANA if pool == &"mana" else MINT
	if health:
		color = DANGER if low else HEALTH
	var height := 10 if health else 7
	var y := rect.position.y + TITLE_HEIGHT + (row + 0.5) * ROW_HEIGHT
	var track := Rect2(rect.position.x + 94, y - height * 0.5, rect.size.x - 158, height)
	var fill := _filled(track, amount, reverse)
	_box(track.grow(2), EMPTY, RULE, 4)
	if fill.size.x > 0:
		draw_rect(fill, color)
		draw_rect(Rect2(fill.position, Vector2(fill.size.x, 2)), Color(1, 1, 1, 0.22))
	var x := rect.position.x + 14
	if highlight:
		_diamond(Vector2(x + 4, y), 4, MINT)
		x += 12
	_text(label, x, y + 5, 76, CAPTION, MINT if highlight else SILVER)
	var units := ceili(stats.get_value(pool))
	_text(str(units), rect.end.x - 57, y + 5, 43, CAPTION, HEALTH if low else PAPER, HORIZONTAL_ALIGNMENT_RIGHT)


func _fighter(view: Vector2, stats: StatsComponent, title: String, reverse := false, locked := false,
		show_mana := false) -> Rect2:
	var rect := _card_rect(view, reverse, 3 if show_mana else 2)
	_card(rect, title, locked)
	_pool(rect, 0, stats, &"hp", reverse, "Health")
	_pool(rect, 1, stats, &"stamina", reverse, "Stamina")
	if show_mana:
		_pool(rect, 2, stats, &"mana", reverse, "Mana")
	return rect
