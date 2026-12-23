extends Node3D
## A compressed bead of light with two counter-rotating shock fronts.
## SpellHands drives the socket scale throughout windup and recovery.

const CHARGE := preload("res://assets/shaders/magic/explosion_charge.gdshader")
const TRAIL := preload("res://assets/shaders/magic/explosion_trail.gdshader")

static var _core_mesh: QuadMesh
static var _trail_mesh: QuadMesh
var _core: MeshInstance3D
var _trail: MeshInstance3D
var _light: OmniLight3D
var _age := 0.0
var _start: Vector3


static func hand() -> Node3D:
	var bead := new()
	bead.name = "PressureSeed"
	bead._build(false)
	return bead


static func projectile() -> Node3D:
	var bead := new()
	bead.name = "Concussion"
	bead._build(true)
	return bead


static func _billboard(shader: Shader) -> QuadMesh:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("turbulence", FireballFX.turbulence())
	var quad := QuadMesh.new()
	quad.material = mat
	return quad


func _build(flying: bool) -> void:
	if not _core_mesh:
		_core_mesh = _billboard(CHARGE)
	_core = MeshInstance3D.new()
	_core.mesh = _core_mesh
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core.scale = Vector3.ONE * (.95 if flying else .39)
	add_child(_core)
	if flying:
		if not _trail_mesh:
			_trail_mesh = _billboard(TRAIL)
		_trail = MeshInstance3D.new()
		_trail.mesh = _trail_mesh
		_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_trail.custom_aabb = AABB(-Vector3.ONE * 3.0, Vector3.ONE * 6.0)
		_trail.visible = false
		add_child(_trail)
	_light = OmniLight3D.new()
	_light.light_color = Color("ffda87")
	_light.omni_range = 4.6 if flying else 1.45
	add_child(_light)


func _ready() -> void:
	_start = global_position


func _process(delta: float) -> void:
	_age += delta
	var charge := 1.0 if _trail else clampf(scale.x - 1.0, 0.0, 1.0)
	_core.set_instance_shader_parameter("age", _age)
	_core.set_instance_shader_parameter("charge", charge)
	_light.light_energy = (3.8 if _trail else .35 * scale.x * scale.x) * (1. + .12 * sin(_age * 42.))
	if _trail:
		# Keep the wake attached to the actual flight path at any render rate.
		var path := global_position - _start
		_trail.visible = path.length_squared() > .01
		_trail.set_instance_shader_parameter("wake", path.limit_length(2.6))
		_trail.set_instance_shader_parameter("age", _age)
