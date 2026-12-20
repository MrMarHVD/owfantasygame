extends SceneTree
## godot --headless --path . -s res://tests/alpine_rocks.gd
## Alternate index buffers must keep each ledge closed and must never
## reference a neighbouring ledge when variants share one draw.

const Stone := preload("res://scripts/world/alpine/stone.gd")
const Valley := preload("res://scripts/world/alpine/valley.gd")


func _initialize() -> void:
	var stone := Stone.new()
	stone._prepare(Valley.new(), 55003)
	var batch := Stone.Shell.new(0)
	for i in 10:
		var block := stone._block(Stone.Kind.LEDGE)
		var start := batch._vertices.size()
		var offset := batch._distant.size()
		batch.append(block, Transform3D(Basis.IDENTITY, Vector3(i * 3, 0, 0)), 0, stone._noise)
		var far := batch._distant.slice(offset)
		if far.size() >= block._indices.size() / 2 or not _closed(far, start, batch._vertices.size()):
			push_error("Distant ledge %d lost its closed surface" % i)
			quit(1)
			return
	var mesh := batch.finish(stone._stone)
	var solid := mesh.create_trimesh_shape()
	if solid.get_faces().size() != batch._indices.size():
		push_error("Distant ledge indices changed collision")
		quit(1)
		return
	print("Ledge triangles per block ", batch._indices.size() / 30, " near, ", batch._distant.size() / 30, " distant")
	quit()


func _closed(indices: PackedInt32Array, start: int, end: int) -> bool:
	var edges := {}
	if indices.size() % 3 != 0 or indices.is_empty():
		return false
	for i in indices.size():
		var a := indices[i]
		var b := indices[i - 2 if i % 3 == 2 else i + 1]
		var edge := Vector2i(a, b)
		if a < start or a >= end or a == b or edges.has(edge):
			return false
		edges[edge] = true
	for edge: Vector2i in edges:
		if not edges.has(Vector2i(edge.y, edge.x)):
			return false
	return true
