extends Node3D
## Track independent deposits by streamed chunk, even when the sword is hidden.

@onready var blade: MeshInstance3D = $Steel/blade
var _deposits := {}
var _overlay := ShaderMaterial.new()


func stain_from(chunk: Node3D) -> void:
	if not _deposits.has(chunk):
		chunk.tree_exiting.connect(_clear_chunk.bind(chunk), CONNECT_ONE_SHOT)
	_deposits[chunk] = _deposits.get(chunk, 0) + 1
	_refresh()


func _clear_chunk(chunk: Node3D) -> void:
	_deposits.erase(chunk)
	_refresh()


func _refresh() -> void:
	if _deposits.is_empty():
		blade.material_overlay = null
		return
	if not _overlay.shader:
		_overlay.shader = preload("res://assets/shaders/blade_stains.gdshader")
	var hits := 0
	for count: int in _deposits.values():
		hits += count
	_overlay.set_shader_parameter("coverage", minf(0.90, 0.31 + hits * 0.14))
	blade.material_overlay = _overlay
