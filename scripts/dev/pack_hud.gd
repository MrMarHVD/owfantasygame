extends "res://scripts/ui/duel_hud.gd"

var _player: CharacterBody3D
var _pack: Array


func watch(player: CharacterBody3D, pack: Array) -> void:
	_player = player
	_pack = pack
	_player.combatant.impact.connect(_feedback)


func _feedback(kind: StringName) -> void:
	if kind != &"death":
		show_result(kind, true)


func _process(delta: float) -> void:
	super._process(delta)
	set_locked(_player.target_locked)
	queue_redraw()


func _draw() -> void:
	super._draw()
	var scale_factor := minf(size.x / 1280.0, size.y / 720.0)
	if scale_factor <= 0.0:
		return
	var stats: StatsComponent = _player.combatant.sheet.stats
	draw_rect(Rect2(24, 24, 424, 84), INK)
	_label("YOU", Rect2(36, 30, 400, 24), 15, GOLD)
	_bar(36, 62, 16, stats.get_fraction(&"hp"), HEALTH, false)
	_bar(36, 85, 9, stats.get_fraction(&"stamina"), STAMINA, false)
	var x := size.x / scale_factor - 436
	draw_rect(Rect2(x - 12, 24, 424, 84), INK)
	for i in _pack.size():
		var wolf: HerdAnimal = _pack[i]
		var y := 28 + i * 40
		var focus: bool = _locked and _player.opponent == wolf
		_label("WOLF %d" % (i + 1), Rect2(x, y, 400, 20), 14, GOLD if focus else Color.WHITE)
		_bar(x, y + 23, 10, wolf.combatant.sheet.stats.get_fraction(&"hp"), HEALTH, true)
