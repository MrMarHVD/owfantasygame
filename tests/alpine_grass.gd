extends SceneTree
## Verify exact clump placement after a jump, including a changed obstacle map.
## godot --headless --path . -s res://tests/alpine_grass.gd

const Valley := preload("res://scripts/world/alpine/valley.gd")
const Sward := preload("res://scripts/world/alpine/sward.gd")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var land := Valley.new()
	land.register_tree(Vector3(-35, 0, 66), 1.5)
	var meadow := Sward.new()
	meadow.plant(land)
	root.add_child(meadow)
	meadow.set_process(false)
	var home := Vector3(-35, 24, 66)
	var bank := Vector3(-12, 4, 277)
	var first := _jump(meadow, camera, home)
	var before := _jump(meadow, camera, bank)
	var neighbour := Valley.new()
	neighbour.register_rock(bank, 6.0)
	land.neighbours[Valley.tile_at(bank.x, bank.z)] = neighbour
	_check(_jump(meadow, camera, home) == first, "Grasses changed at home")
	_check(_jump(meadow, camera, bank) != before, "Ignored new rocks outside home")
	land.neighbours.clear()
	_check(_jump(meadow, camera, home) == first, "Revisiting changed home")
	_check(_jump(meadow, camera, bank) == before, "Removed rocks still block grass")
	quit(1 if _failed else 0)


func _jump(meadow: Sward, camera: Camera3D, point: Vector3) -> String:
	camera.position = point
	var start := Time.get_ticks_usec()
	meadow._process(0.0)
	var elapsed := Time.get_ticks_usec() - start
	var keys := meadow._cells.keys()
	keys.sort()
	_check(keys.size() == 49, "Incomplete grass ring after jump")
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for coord: Vector2i in keys:
		digest.update(var_to_bytes(coord))
		var field: MultiMeshInstance3D = meadow._cells[coord]
		if field:
			var batch := field.multimesh
			digest.update(var_to_bytes(meadow._patches.find(batch.mesh)))
			digest.update(batch.buffer.to_byte_array())
	var result := digest.finish().hex_encode()
	print("Alpine grass ", point, " jump_us=", elapsed, " digest=", result)
	return result


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)
