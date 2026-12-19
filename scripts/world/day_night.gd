extends Node
## Local solar time for this streamed world. Keep a single shadow atlas for
## sun and moon by exchanging the key light during the dimmest part of dusk.

## A real-time duration of zero freezes the clock, including in previews.
@export_range(0.0, 86400.0, 1.0, "or_greater") var day_seconds := 1200.0
@export_range(0.0, 24.0, 0.01) var hour := 12.0:
	set(value):
		hour = fposmod(value, 24.0)
		if is_node_ready():
			_illuminate()

@onready var _light: DirectionalLight3D = $"../Sun"
@onready var _environment: Environment = $"../WorldEnvironment".environment
@onready var _sky: ShaderMaterial = _environment.sky.sky_material
@onready var _ground: ShaderMaterial = $"../Terrain".material

var _noon: Vector3
var _west: Vector3
var _shelter := 0.0
var _depth := 0.0


func _ready() -> void:
	# Follow a tilted great circle through the art-directed noon direction.
	_noon = _light.basis.z.normalized()
	_west = Vector3.UP.cross(_noon).normalized()
	_shelter = _depth
	_illuminate()


## Night patrols start once the sun is well below the horizon.
func is_night() -> bool:
	return hour >= 19.0 or hour < 5.0


## Pass a continuous depth at the cave mouth. A short response time softens
## the outdoors/indoors transition even with intermittent streaming updates.
func set_underground(amount: float) -> void:
	_depth = clampf(amount, 0.0, 1.0)


func _process(delta: float) -> void:
	var adapting := _shelter != _depth
	if adapting:
		_shelter = lerpf(_shelter, _depth, 1.0 - exp(-8.0 * delta))
		if absf(_shelter - _depth) < 0.001:
			_shelter = _depth
	if day_seconds > 0.0:
		hour += 24.0 * delta / day_seconds
	elif adapting:
		_illuminate()


func _illuminate() -> void:
	var phase := (hour - 12.0) * TAU / 24.0
	var sun := _noon * cos(phase) + _west * sin(phase)
	var dawn := smoothstep(-0.16, -0.01, sun.y)
	var day := smoothstep(-0.01, 0.30, sun.y)
	var moon := sun.y < -0.025
	_light.basis = Basis.looking_at(sun if moon else -sun)
	var energy: float
	if moon:
		_light.light_color = Color(0.63, 0.755, 1.0)
		energy = 0.29 * smoothstep(0.03, 0.26, -sun.y)
	else:
		_light.light_color = Color(1.0, 0.485, 0.245).lerp(Color(1.0, 0.927, 0.822), day)
		energy = smoothstep(-0.005, 0.11, sun.y) * lerpf(0.58, 1.95, smoothstep(0.02, 0.45, sun.y))
	_light.light_energy = energy * (1.0 - _shelter)
	_light.visible = _light.light_energy > 0.0
	_sky.set_shader_parameter("solar_cycle", Vector4(sun.x, sun.y, sun.z, _shelter))
	# Snell's law at a level water surface. Trace from the lake bed towards the sun.
	var horizontal := Vector2(sun.x, sun.z) / 1.333
	var offset := horizontal / sqrt(1.0 - horizontal.length_squared())
	_ground.set_shader_parameter(&"bed_light", Vector3(offset.x, offset.y, day * (1.0 - _shelter)))

	# The diffuse skylight fades into cool reflected light under stone. Keep
	# torch colour, intensity and the actual sky beyond the entrance intact.
	_environment.ambient_light_sky_contribution = 1.0 - _shelter
	_environment.ambient_light_energy = lerpf(0.84, 0.31, _shelter)
	_environment.ssil_intensity = lerpf(0.7, 0.86, _shelter)
	_environment.ssil_radius = lerpf(2.6, 1.5, _shelter)
	var mist := Color(0.19, 0.265, 0.435).lerp(Color(0.78, 0.55, 0.51), dawn)
	_environment.fog_light_color = mist.lerp(Color(0.68, 0.77, 0.88), day).lerp(Color(0.24, 0.265, 0.34), _shelter)
	_environment.fog_light_energy = lerpf(lerpf(0.52, 1.0, day), 0.32, _shelter)
	_environment.fog_sun_scatter = 0.29 * (1.0 - _shelter)
	_environment.fog_aerial_perspective = 0.85 * (1.0 - _shelter)
	_environment.fog_density = lerpf(0.00086 + 0.0008 * (1.0 - day), 0.014, _shelter)
