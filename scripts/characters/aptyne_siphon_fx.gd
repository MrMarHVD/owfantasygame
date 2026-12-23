class_name AptyneSiphonFX
extends MeshInstance3D
## A single draw for the braided current, droplets and both contact flares.
## The channel owns the clock so hit stop and interruptions also stop the drain.

const STREAM := preload("res://assets/shaders/magic/aptyne_siphon.gdshader")
const STEPS := 56
const RELEASE := 0.18
const BEAT := 0.4
const TRANSIT := 0.6

static var _ribbons: ArrayMesh
var _effect := ShaderMaterial.new()
var _source := OmniLight3D.new()
var _sink := OmniLight3D.new()
var _age := 0.0
var _charge := 0.0
var _release := 0.0
var _ending := false


func _ready() -> void:
	top_level = true
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not _ribbons:
		_ribbons = _build_stream()
	mesh = _ribbons
	# The shader expands the strip IDs over six metres, plus both halos.
	custom_aabb = AABB(Vector3(-0.8, -0.8, -0.6), Vector3(1.6, 1.6, 7.6))
	_effect.shader = STREAM
	material_override = _effect
	_source.light_color = Color("ff2041")
	_sink.light_color = Color("cb3bff")
	for lamp in [_source, _sink]:
		lamp.shadow_enabled = false
		lamp.omni_range = 1.25
		lamp.light_energy = 0.0
		add_child(lamp)
	set_process(false)


## Endpoints are in world space. Local +Z always points at the caster.
func update_stream(heart: Vector3, focus: Vector3, charge: float, delta: float) -> void:
	if _ending:
		return
	var span := heart.distance_to(focus)
	visible = span > 0.05
	if not visible:
		return
	var direction := (focus - heart) / span
	var up := Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT
	global_transform = Transform3D(Basis.looking_at(direction, up, true), heart)
	_source.position.z = minf(0.32, span * 0.3)
	_sink.position.z = span - minf(0.21, span * 0.25)
	_age += delta
	_charge = clampf(charge, 0.0, 1.0)
	_effect.set_shader_parameter(&"span", span)
	_effect.set_shader_parameter(&"charge", _charge)
	_refresh()


func _refresh() -> void:
	# A pulse leaves the wound, then lights the brooch on arrival.
	var phase := _age / BEAT
	var delay := TRANSIT / BEAT
	_effect.set_shader_parameter(&"pulse", Vector2(phase, delay))
	_effect.set_shader_parameter(&"release", _release)
	var strength := _charge * _charge * (1.0 - _release)
	_source.light_energy = strength * (0.44 + 0.8 * _beat(phase))
	_sink.light_energy = strength * (0.57 + 1.1 * _beat(phase - delay))


static func _beat(phase: float) -> float:
	return pow(0.5 + 0.5 * cos(phase * TAU), 8.0)


func finish() -> void:
	_ending = true
	set_process(true)


func _process(delta: float) -> void:
	_age += delta
	_release = minf(_release + delta / RELEASE, 1.0)
	_refresh()
	if _release >= 1.0:
		queue_free()


static func _build_stream() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	# Vertex.x is a strip ID. Five long ribbons, two flares and 22 motes.
	# The shader positions these from the same spine to avoid drifting apart.
	for strip in 29:
		var steps := STEPS if strip < 5 else 1
		for i in steps + 1:
			var start := vertices.size()
			for side in [-1, 1]:
				vertices.append(Vector3(strip, 0, 0))
				uv.append(Vector2(side, float(i) / steps))
			if i < steps:
				indices.append_array([start, start + 1, start + 2, start + 2, start + 1, start + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var stream := ArrayMesh.new()
	stream.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return stream
