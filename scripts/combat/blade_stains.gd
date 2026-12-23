extends Node3D
## A fresh hit renews all blood on this weapon for ten minutes of gameplay.
## Hiding the weapon when sheathed does not stop physics processing.

const LIFETIME := 600.0

@onready var blade: MeshInstance3D = $Steel/blade
var _remaining := 0.0
var _hits := 0
var _overlay := ShaderMaterial.new()


func _ready() -> void:
	set_physics_process(false)


func stain() -> void:
	_remaining = LIFETIME
	_hits += 1
	if not _overlay.shader:
		_overlay.shader = preload("res://assets/shaders/blade_stains.gdshader")
	_overlay.set_shader_parameter("coverage", minf(0.90, 0.31 + _hits * 0.14))
	blade.material_overlay = _overlay
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_remaining -= delta
	if _remaining <= 0.0:
		_hits = 0
		blade.material_overlay = null
		set_physics_process(false)
