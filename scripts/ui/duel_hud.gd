extends Control
## Mirrored health and stamina bars. Keep fractional values through drawing.

const INK := Color("121315dc")
const GOLD := Color("e6c997")
const HEALTH := Color("c9483d")
const STAMINA := Color("76ba86")
const FEEDBACK := {&"guard_break": "Guard broken", &"block": "Blocked", &"parry": "Parried", &"hit": "Hit"}

var _fighters: Array[StatsComponent] = []
var _locked := false
var _result := ""
var _remaining := 0.0


func setup(player: StatsComponent, partner: StatsComponent) -> void:
	_fighters.assign([player, partner])
	for stats in _fighters:
		stats.stat_changed.connect(_refresh)
	queue_redraw()


func _refresh(_id: StringName, _old: float, _new: float) -> void:
	queue_redraw()


func set_locked(locked: bool) -> void:
	if locked != _locked:
		_locked = locked
		queue_redraw()


func show_result(kind: StringName, on_player: bool) -> void:
	if kind == &"death":
		_result = "Defeat    ·    R  Rematch" if on_player else "Victory    ·    R  Rematch"
		_remaining = INF
	else:
		_result = ("You    ·    " if on_player else "Rival    ·    ") + FEEDBACK.get(kind, "")
		_remaining = 0.5
	queue_redraw()


func _process(delta: float) -> void:
	if _remaining > 0.0:
		_remaining -= delta
		if _remaining <= 0.0:
			_result = ""
			queue_redraw()


func _draw() -> void:
	var scale_factor := minf(size.x / 1280.0, size.y / 720.0)
	if scale_factor <= 0.0:
		return
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * scale_factor)
	var view := size / scale_factor
	for i in _fighters.size():
		var stats := _fighters[i]
		var x := 36.0 if i == 0 else view.x - 436.0
		draw_rect(Rect2(x - 12, 24, 424, 84), INK)
		_label("YOU" if i == 0 else "SPARRING PARTNER", Rect2(x, 30, 400, 24), 15, GOLD)
		_bar(x, 62, 16, stats.get_fraction(&"hp"), HEALTH, i == 1)
		_bar(x, 85, 9, stats.get_fraction(&"stamina"), STAMINA, i == 1)
	if _locked:
		_label("TARGET LOCKED", Rect2(0, 40, view.x, 30), 16, GOLD)
	if not _result.is_empty():
		var rect := Rect2(view.x / 2 - 180, view.y * 0.22, 360, 48)
		draw_rect(rect, INK)
		_label(_result, rect, 23, GOLD)
	var hint := Rect2(view.x / 2 - 486, view.y - 60, 972, 36)
	draw_rect(hint, INK)
	_label("LMB  Attack     RMB  Guard     F  Parry     Alt  Dodge     MMB  Lock     Space  Jump     Shift  Sprint     R  Restart", hint, 16, Color.WHITE)


func _bar(x: float, y: float, height: float, fraction: float, color: Color, reverse: bool) -> void:
	var width := 400.0 * fraction
	draw_rect(Rect2(x, y, 400, height), Color("393736"))
	draw_rect(Rect2(x + (400.0 - width if reverse else 0.0), y, width, height), color)


func _label(text: String, rect: Rect2, font_size: int, color: Color) -> void:
	var origin := rect.position + Vector2(0, rect.size.y / 2 + font_size * 0.35)
	draw_string(ThemeDB.fallback_font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, color)
