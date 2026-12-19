extends "res://scripts/ui/components/surface.gd"
## Live time and watch phase in the occupied cave preview.

var _time: String
var _stage: String


func show_watch(minutes: int, stage: String) -> void:
	_time = "%02d:%02d" % [minutes / 60, minutes % 60]
	_stage = stage
	queue_redraw()


func _draw() -> void:
	var center := _begin_layout().x * 0.5
	_caps("Oreic Den", center - 50, 45, 100, 13, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_shade(Rect2(center - 104, 40, 52, 1), Color(GOLD, 0.73), false, true)
	_shade(Rect2(center + 52, 40, 52, 1), Color(GOLD, 0.73))
	var time_width := _measure(_time, 16, true)
	var stage_width := _measure(_stage, 17, true)
	var divider := center + (time_width - stage_width) * 0.5
	_serif(_time, divider - 12 - time_width, 67, time_width + 1, 16, PAPER)
	_diamond(Vector2(divider, 61), 2.4, GOLD)
	_serif(_stage, divider + 12, 67, stage_width + 1, 17, PAPER)
