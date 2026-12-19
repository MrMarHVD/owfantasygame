extends SceneTree
## Exercise the production worker queue with cheap stand-ins for generated plants.
## godot --headless --path . --fixed-fps 60 -s res://tests/foliage_stream.gd

const Tiles := preload("res://scripts/world/foliage_tiles.gd")

class Ground extends TerrainStreamer:
	var available := true

	func has_terrain_for(_footprint: Rect2) -> bool:
		return available

var _ground := Ground.new()
var _parent := Node3D.new()
var _built := 0
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_parent)
	await _cross(DistantTrees.END, 145, 13)
	await _cross(preload("res://scripts/world/vegetation.gd").BUSH_FAR_END, 37, 7)
	_ground.free()
	quit(1 if _failed else 0)


func _cross(reach: float, count: int, strip: int) -> void:
	var tiles := Tiles.new()
	_built = 0
	var left := Vector3(-0.01, 1, 1)
	var right := Vector3(0.01, 1, 1)
	await _settle(tiles, left, reach)
	var initial := tiles._tiles.duplicate()
	_check(_built == count, "Wrong initial tile coverage")
	await _settle(tiles, right, reach)
	_check(_built == count + strip and tiles._spares.size() == strip, "Wrong strip size")
	_ground.available = false
	tiles.stream(_parent, _ground, left, reach, _build, _finish)
	_check(tiles._waiting_for_terrain.size() == strip, "Restored tiles bypassed the terrain check")
	for key in tiles._waiting_for_terrain:
		_check(not tiles._tiles[key].visible, "Restored foliage floated above missing terrain")
	_ground.available = true
	for pass_index in 4:
		await _settle(tiles, right, reach)
		await _settle(tiles, left, reach)
		for key in initial:
			_check(tiles._tiles.get(key) == initial[key] and initial[key].visible, "Replacement on reversal")
		for node: Node3D in tiles._spares.values():
			_check(not node.visible, "Retained batch still visible")
	_check(_built == count + strip, "Repeated boundary crossing rebuilt a tile")
	print("Range ", reach, ", initial ", count, ", new on first crossing ", strip,
			", extra builds on reversals ", _built - count - strip)
	tiles.stream(_parent, _ground, Vector3(9000, 0, -9000), reach, _build, _finish)
	_check(tiles._spares.is_empty() and tiles._tiles.is_empty(), "Retained old tiles after teleport")
	tiles.stop()


func _settle(tiles: Tiles, camera: Vector3, reach: float) -> void:
	for frame in 5000:
		tiles.stream(_parent, _ground, camera, reach, _build, _finish)
		if tiles.is_settled():
			return
		await process_frame
	_check(false, "Foliage queue did not settle")


static func _build(key: Vector2i, result: Dictionary) -> void:
	result.key = key


func _finish(key: Vector2i, result: Dictionary) -> Node3D:
	_check(result.key == key, "Mismatched worker result")
	_built += 1
	return Node3D.new()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)
