extends "res://scripts/ui/components/surface.gd"
## Cover the old stream until there is visible land beneath the new camera.
## Collision is prepared before the move. This layer never pauses workers.

const Chart := preload("res://scripts/world/atlas/map.gd")
var _terrain: TerrainStreamer
var _vegetation: Node
var _stop := ""
var _position := Vector2.ZERO
var _started := 0
var _fade := 0


func show_stop(label: String, point: Vector2, terrain: TerrainStreamer, vegetation: Node) -> void:
	_terrain = terrain
	_vegetation = vegetation
	_stop = label
	_position = point
	_started = Time.get_ticks_msec()
	_fade = 0
	modulate.a = 1.0
	show()
	set_process(true)
	queue_redraw()


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _fade == 0:
		if now - _started < 180:
			return
		var area := Rect2(_position, Vector2.ZERO).grow(75)
		var coord := Vector2i((_position / WorldGen.CHUNK_SIZE).floor())
		if now - _started < 6500 and (not _terrain.has_terrain_for(area) or _vegetation._chunks.has(coord)):
			return
		_fade = now
	modulate.a = 1.0 - smoothstep(0, 330, now - _fade)
	if modulate.a <= 0:
		hide()
		set_process(false)


func _draw() -> void:
	var view := _begin_layout()
	var center := view * .5
	draw_rect(Rect2(Vector2.ZERO, view), Color("253c51"))
	var margin := Chart.MARGIN_METRES
	var area := Chart.EXTENT.grow(margin)
	var units := 3.6
	var sheet := Rect2(center + (area.position - _position) / units, area.size / units)
	draw_texture_rect(Chart.SHEET, sheet, false)
	draw_rect(Rect2(Vector2.ZERO, view), Color("050d12ae"))
	_sun(center, 29)
	_serif(_stop, 0, center.y + 77, view.x, 42, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	_caps("Arriving", 0, center.y + 112, view.x, 14, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
