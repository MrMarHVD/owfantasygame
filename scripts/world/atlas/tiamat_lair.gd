extends RefCounted
## The caldera owns a single encounter. Streaming the mountain out releases
## its rig, while the result of the fight belongs to this Journey session.

const STOP := "Mt. Davimishi"
const APPROACH := 32.0

var defeated := false
var _arrival: Control
var _chunk: Node3D
var _coord: Vector2i
var _site: Vector2
var _axis: Vector2
var _queen: Tiamat


func install(world: Node3D, arrival: Control, stop: Vector2, direction: Vector2) -> void:
	_arrival = arrival
	_axis = direction.normalized()
	_site = stop + _axis * APPROACH
	_coord = WorldGen.chunk_coord_for(Vector3(_site.x, 0, _site.y))
	world.chunk_loaded.connect(_loaded)
	_arrival.visibility_changed.connect(_sync)


func _loaded(coord: Vector2i, chunk: Node3D) -> void:
	if coord == _coord and not defeated:
		_chunk = chunk
		_sync()


## A second map jump can occur before the old tiles leave the tree, or even
## return to the same stop. Suspend a live attack while travel hides the view.
func _sync() -> void:
	if not is_instance_valid(_chunk) or _chunk.is_queued_for_deletion():
		return
	if is_instance_valid(_queen):
		_queen.process_mode = Node.PROCESS_MODE_DISABLED if _arrival.visible else Node.PROCESS_MODE_INHERIT
		return
	if defeated or _arrival.visible:
		return

	var ground := WorldGen.get_height(_site.x, _site.y)
	_queen = Tiamat.new()
	_queen.name = "Tiamat"
	_queen.fighter_seed = WorldGen.chunk_seed(_coord, 73691)
	_queen.rotation.y = atan2(-_axis.x, -_axis.y)
	_queen.position = _chunk.to_local(Vector3(_site.x, ground, _site.y))
	_queen.combatant.impact.connect(_impact)
	_chunk.add_child(_queen)


func _impact(kind: StringName) -> void:
	if kind == &"death":
		defeated = true
