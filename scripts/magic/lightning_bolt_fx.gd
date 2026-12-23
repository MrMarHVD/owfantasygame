class_name LightningBoltFX
extends Node3D
## A persistent channel with a slower wandering spine and faster, short-lived
## leaders. The channel follows both hands and impacts between discharges.

const Ribbons := preload("res://scripts/magic/lightning_ribbons.gd")
const REDRAW := 1.0 / 22.0

var _wires := Ribbons.new()
var _source := OmniLight3D.new()
var _spill: OmniLight3D
var _impact: OmniLight3D
var _sparks: CPUParticles3D
var _rng := RandomNumberGenerator.new()
var _palm := false
var _contact := false
var _span := 0.0
var _baked_span := 0.0
var _age := 0.0
var _next := 0.0
var _flash := 0.0
var _spine := PackedVector3Array()


static func hand() -> Node3D:
	var effect := LightningBoltFX.new()
	effect.name = "PalmLightning"
	effect._palm = true
	return effect


func _ready() -> void:
	add_child(_wires)
	_source.light_color = Color("849aff")
	_source.omni_range = 1.1 if _palm else 2.65
	_source.light_energy = 0.0
	add_child(_source)
	if _palm:
		_draw_hand()
		return
	top_level = true
	visible = false
	_spill = OmniLight3D.new()
	_spill.light_color = Color("667dff")
	_spill.omni_range = 3.4
	_spill.light_energy = 0.0
	add_child(_spill)
	_impact = OmniLight3D.new()
	_impact.light_color = Color("9eb7ff")
	_impact.omni_range = 3.3
	_impact.light_energy = 0.0
	add_child(_impact)
	_sparks = _metal_sparks()
	add_child(_sparks)


## The physics ray is authoritative. Rotate and stretch the current path
## every tick, even when the fork pattern has not changed yet.
func update_arc(origin: Vector3, endpoint: Vector3, contact: bool) -> void:
	_span = origin.distance_to(endpoint)
	visible = _span > 0.025
	if not visible:
		_sparks.emitting = false
		_contact = false
		return
	var axis := (endpoint - origin) / _span
	var up := Vector3.UP if absf(axis.y) < 0.99 else Vector3.RIGHT
	global_transform = Transform3D(Basis.looking_at(axis, up, true), origin)
	_source.position.z = minf(0.14, _span * 0.25)
	_impact.position.z = _span - minf(0.25, _span * 0.3)
	_sparks.position.z = _span - minf(0.045, _span * 0.2)
	_sparks.emitting = contact
	if contact != _contact or absf(_span - _baked_span) > _baked_span * 0.22:
		_contact = contact
		_flash = 1.0
		_discharge()
	_wires.scale.z = _span / _baked_span


func _process(delta: float) -> void:
	if not visible:
		return
	_age += delta
	var pulse := 0.13 * sin(_age * 47.0) + 0.09 * sin(_age * 91.0)
	if _palm:
		if _age >= _next:
			_draw_hand()
		_source.light_energy = (0.36 + pulse * 0.5) * scale.x
		return
	if _age >= _next:
		_discharge()
	_flash *= exp(-delta * 15.0)
	_source.light_energy = 1.25 + pulse + 0.45 * _flash
	_spill.position = _spine[4] * minf(_span * 0.24, 1.0) + Vector3.BACK * _span * 0.5
	_spill.light_energy = (0.85 + pulse + 0.32 * _flash) * smoothstep(0.75, 3.0, _span)
	_impact.light_energy = 1.7 + 1.6 * _flash + 1.7 * pulse if _contact else 0.0


## Bisect the links recursively. Each shorter split has a smaller deflection
## while both ends stay pinned at the exact contact or fork locations.
func _fracture(line: PackedVector3Array, stride: int, scatter: float) -> void:
	while stride > 1:
		var half := stride >> 1
		for i in range(half, line.size(), stride):
			var angle := _rng.randf() * TAU
			var offset := Vector3(cos(angle), sin(angle), _rng.randf_range(-0.26, 0.26))
			line[i] = (line[i - half] + line[i + half]) * 0.5 + offset * scatter * _rng.randf_range(0.3, 1.0)
		scatter *= 0.55
		stride = half


func _branch(start: Vector3, end: Vector3, steps: int, scatter: float, width: float,
		strength: float, taper := true) -> PackedVector3Array:
	var path := PackedVector3Array()
	path.resize(steps + 1)
	path[0] = start
	path[steps] = end
	_fracture(path, steps, scatter)
	_wires.add_arc(path, width, strength, taper)
	return path


func _discharge() -> void:
	_next = _age + REDRAW
	_baked_span = _span
	_wires.scale = Vector3.ONE
	_wires.clear_arcs()
	var reach := minf(_span * 0.24, 1.0)
	var size := minf(0.03, 0.007 + _span * 0.0038)
	var steps := 256 if _span >= 8.0 else 128
	var stride := steps >> 3
	var main := PackedVector3Array()
	main.resize(steps + 1)
	# Preserve the broad bends for several return strokes. Fine paths
	# re-form much faster as adjacent air breaks down.
	if _spine.is_empty() or _rng.randf() < 0.19:
		_spine.resize(9)
		_fracture(_spine, 8, 0.46)
		_flash = 1.0
	for i in 9:
		main[i * stride] = _spine[i] * reach + Vector3.BACK * (_span * i / 8.0)
	_fracture(main, stride, 0.164 * reach)
	_wires.add_arc(main, size, 0.82 + 0.18 * _flash)
	for i in clampi(ceili(_span * 1.6), 10, 17):
		# Several paths split from the fingers and rejoin downstream.
		# Blind leaders fork into hair-thin side branches and die away.
		var first := 0 if i < 3 else _rng.randi_range(1, steps - stride)
		var last := mini(steps, first + _rng.randi_range(stride, 3 * stride))
		var free_tip := i % 3 == 2 or i == 0
		var end := main[last]
		var angle := _rng.randf() * TAU
		var side := Vector3(cos(angle), sin(angle), 0.0)
		if free_tip:
			end += side * reach * _rng.randf_range(0.32, 0.76)
		var arc := _branch(main[first], end, 64, reach * _rng.randf_range(0.21, 0.58),
				size * _rng.randf_range(0.16, 0.46), _rng.randf_range(0.27, 0.56), free_tip)
		if free_tip or i < 2:
			_branch(arc[24], arc[46] - side * reach * 0.28, 16, reach * 0.09, size * 0.16, 0.3)
	_wires.add_flare(Vector3.ZERO, 0.255, 0.41)
	if _contact:
		var point := main[steps] - Vector3.BACK * minf(0.055, _span * 0.2)
		_wires.add_flare(point, 0.41, 0.77 + 0.23 * _flash)
		for i in 9:
			var angle := (i + _rng.randf()) * TAU / 9.0
			var ray := Vector3(cos(angle), sin(angle), -_rng.randf())
			_branch(point, point + ray * _rng.randf_range(0.075, 0.32), 8, 0.033, 0.012, 0.56)
	_wires.finish_arcs()


func _draw_hand() -> void:
	_next = _age + 0.078
	_wires.clear_arcs()
	for i in 5:
		var angle := i * TAU / 5.0 + _age * 2.1
		var tip := Vector3(cos(angle), sin(angle), _rng.randf_range(-0.55, 0.55)) * 0.068
		_branch(Vector3.ZERO, tip, 16, 0.026, 0.006, 0.63)
	_wires.add_flare(Vector3.ZERO, 0.118, 0.49)
	_wires.finish_arcs()


## Detached incandescent fragments travel in world space after a hit.
static func _metal_sparks() -> CPUParticles3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color(6.0, 3.2, 1.6)
	var fleck := BoxMesh.new()
	fleck.size = Vector3(0.006, 0.042, 0.006)
	fleck.material = material
	var sparks := CPUParticles3D.new()
	sparks.mesh = fleck
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.emitting = false
	sparks.amount = 58
	sparks.lifetime = 0.23
	sparks.lifetime_randomness = 0.62
	sparks.direction = Vector3.FORWARD
	sparks.spread = 86.0
	sparks.gravity = Vector3.DOWN * 9.8
	sparks.initial_velocity_min = 1.9
	sparks.initial_velocity_max = 4.4
	sparks.particle_flag_align_y = true
	sparks.scale_amount_min = 0.36
	sparks.scale_amount_max = 1.15
	sparks.color_ramp = Gradient.new()
	sparks.color_ramp.colors = PackedColorArray([Color.WHITE, Color(1.0, 0.32, 0.06, 0.0)])
	return sparks
