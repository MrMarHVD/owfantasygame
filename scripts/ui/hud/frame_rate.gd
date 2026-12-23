extends "res://scripts/ui/components/surface.gd"
## Separate from the combat display so a new sample only redraws this text.
## In encounters the counter shares the opponent's title row.

const WIDTH := 76.0
const FONT_SIZE := 13
var _fps := -1


func _process(_delta: float) -> void:
	var fps := Engine.get_frames_per_second()
	if fps != _fps:
		_fps = fps
		queue_redraw()


func _readout_rect(view: Vector2) -> Rect2:
	return Rect2(view.x - 40 - WIDTH, 32, WIDTH, 24)


func _draw() -> void:
	var rect := _readout_rect(_begin_layout())
	var value := "%d FPS" % _fps if _fps > 0 else "— FPS"
	_text(value, rect.position.x, rect.position.y + 17, WIDTH, FONT_SIZE, Color("010407bb"), HORIZONTAL_ALIGNMENT_RIGHT)
	_text(value, rect.position.x, rect.position.y + 16, WIDTH, FONT_SIZE, PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
