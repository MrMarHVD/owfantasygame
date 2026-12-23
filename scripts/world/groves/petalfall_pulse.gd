extends Node3D
## One petal and one spore pulse belong to each trunk. The clock advances
## through the fall, contact, propagation and dark recovery in that order.
const PERIOD := 7.6
const DESCENT := 3.3
var _clock: float
var _bloom := ShaderMaterial.new()
var _petal := MeshInstance3D.new()
var _perch: Vector3
var _light := OmniLight3D.new()
var _end: Vector3


func plant(tissue: Mesh, petal: Mesh, start: Vector3, end: Vector3, phase: float) -> void:
	_clock = phase
	_perch = start
	_end = end
	_bloom.shader = preload("res://assets/groves/petalfall_gills.gdshader")
	var fruit := MeshInstance3D.new()
	fruit.name = "OysterFans"
	fruit.mesh = tissue
	fruit.material_override = _bloom
	fruit.visibility_range_end = 50
	add_child(fruit)
	_petal.name = "WisteriaPetal"
	_petal.mesh = petal
	_petal.visibility_range_end = 34
	add_child(_petal)
	_light.name = "Gills"
	_light.light_color = Color("92ffc1")
	_light.omni_range = 1.25
	_light.omni_attenuation = 1.13
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 20
	_light.distance_fade_length = 8
	add_child(_light)
	_process(0.0)


func _process(delta: float) -> void:
	_clock = fmod(_clock + delta, PERIOD)
	_bloom.set_shader_parameter("age", _clock)
	var t := maxf(0, _clock + DESCENT - PERIOD)
	var u := t / DESCENT
	var spiral := Vector3(sin(5.1 * t), 0.0, cos(5.1 * t)) * .235
	_petal.position = _perch + (Vector3(.28, 3.7, -.23) + spiral) * (1.0 - u) if t > 0.0 else _perch
	_petal.rotation = Vector3(.47 * sin(5.0 * t), t * 4.1, .48 * sin(6.4 * t)) * (1.0 - u)
	var size := smoothstep(0.0, .36, t) if t > 0.0 else 1.0 - smoothstep(3.8, 4.3, _clock)
	_petal.scale = Vector3.ONE * maxf(.001, size)
	_light.position = _perch.lerp(_end, smoothstep(.8, 3.15, _clock)) + Vector3.UP * .1
	_light.light_energy = .27 * smoothstep(.0, .32, _clock) * (1.0 - smoothstep(2.7, 5.3, _clock))
