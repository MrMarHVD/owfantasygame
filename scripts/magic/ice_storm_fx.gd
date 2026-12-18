class_name IceStormFX
extends Node3D
## Ice forms at the surface and thaws independently of the damage volume.
## One clock drives the crystals, weather and light, including on pause.

const CRYSTAL := preload("res://assets/shaders/magic/ice_crystal.gdshader")
const FLURRY := preload("res://assets/shaders/magic/ice_flurry.gdshader")
const THAW := 2.5
const STATUS := &"ChilledMist"

static var _prism: ArrayMesh
static var _grain: Texture2D
static var _rime: Texture2D

var _age := 0.0
var _duration := 0.0
var _radius := 0.0
var _target: Combatant
var _weather: ShaderMaterial
var _snow: MultiMeshInstance3D
var _crystals: ShaderMaterial
var _formation: MultiMeshInstance3D
var _light: OmniLight3D
var _frost: Decal


static func hand() -> Node3D:
	var effect := IceStormFX.new()
	effect.name = "IceInHand"
	effect._radius = 0.078
	return effect


static func storm(normal: Vector3, radius: float, duration: float) -> Node3D:
	var effect := IceStormFX.new()
	effect.name = "IceStorm"
	effect._radius = radius
	effect._duration = duration
	if not normal.is_zero_approx():
		effect.quaternion = Quaternion(Vector3.UP, normal.normalized())
	return effect


## One drifting veil per victim, even as the storm refreshes the slow.
static func chill(target: Combatant) -> void:
	var body := target.get_parent() as Node3D
	if body.has_node(NodePath(STATUS)) or target.action == &"death":
		return
	var effect := IceStormFX.new()
	effect.name = STATUS
	effect._target = target
	effect._radius = 0.51
	body.add_child(effect)


func _ready() -> void:
	if not _grain:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.07
		noise.fractal_octaves = 4
		var image := noise.get_seamless_image(96, 96)
		image.generate_mipmaps()
		_grain = ImageTexture.create_from_image(image)
	var rng := RandomNumberGenerator.new()
	rng.seed = 98165
	if _target:
		var body := _target.get_parent()
		var height: float = body.strike_height if body is HerdAnimal else 1.24
		_flurry(rng, 68, height)
		# A shallow projection frosts the shins, or the flanks of a low animal.
		# Leave faces and the collar clear so reactions stay readable.
		_frost = _decal(Vector3(0.9, height, 1.65 if body is HerdAnimal else 0.81))
		_frost.position.y = height * 0.58
		_frost.modulate.a = 0.56
		return

	_light = OmniLight3D.new()
	_light.light_color = Color("7cdfff")
	_light.shadow_enabled = false
	_light.omni_range = _radius * 1.42 if _duration > 0 else 0.86
	_light.position.y = 1.2 if _duration > 0 else 0.03
	add_child(_light)
	if _duration > 0:
		_frost = _decal(Vector3(_radius * 2.15, 1.45, _radius * 2.15))
		_frost.normal_fade = 0.36
		_flurry(rng, 425, 3.85)
	else:
		_flurry(rng, 41, 0.16)
	_grow_crystals(rng)
	_process(0.0)


func _process(delta: float) -> void:
	_age += delta
	_weather.set_shader_parameter("age", _age)
	if _target:
		if _target.action == &"death" or not _target.sheet.tags.has_tag(&"chilled"):
			queue_free()
		return
	_crystals.set_shader_parameter("age", _age)
	if _duration == 0.0:
		_formation.rotation = Vector3(0.31 * sin(_age * 1.8), _age * 1.55, 0.17)
		_formation.position.y = 0.007 * sin(_age * 3.7)
		_light.light_energy = (0.53 + 0.12 * sin(_age * 4.0)) * scale.x
		return

	var thaw := smoothstep(_duration + 0.35, _duration + THAW, _age)
	var storm_strength := 1.0 - smoothstep(_duration - 0.32, _duration + 0.42, _age)
	var pulse := exp(-8.0 * fmod(_age, 0.6)) if _age < _duration else 0.0
	_light.light_energy = (2.9 + pulse * 4.3) * storm_strength
	_snow.visible = storm_strength > 0.0
	_formation.visible = _age < _duration + 1.5
	_weather.set_shader_parameter("strength", storm_strength * smoothstep(0.0, 0.16, _age))
	_frost.modulate.a = (1.0 - thaw) * smoothstep(0.0, 0.38, _age)
	if _age >= _duration + THAW:
		queue_free()


## Shader-driven motion keeps the number of scene nodes and draw calls
## independent of particle count. The bounds include displaced vertices.
func _batch(mesh: Mesh, count: int, material: ShaderMaterial, extent: float) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(-Vector3.ONE * extent, Vector3.ONE * extent * 2.0)
	add_child(node)
	return node


func _flurry(rng: RandomNumberGenerator, count: int, height: float) -> void:
	_weather = ShaderMaterial.new()
	_weather.shader = FLURRY
	_weather.set_shader_parameter("grain", _grain)
	_weather.set_shader_parameter("radius", _radius)
	_weather.set_shader_parameter("height", height)
	_weather.set_shader_parameter("hail", _duration > 0.0)
	_weather.set_shader_parameter("strength", 1.0)
	_snow = _batch(QuadMesh.new(), count, _weather, maxf(height, _radius) * 1.6)
	_snow.name = "Flurry"
	if not _target and _duration == 0.0:
		_snow.position.y = -height * 0.5
	for index in count:
		_snow.multimesh.set_instance_transform(index, Transform3D.IDENTITY)
		_snow.multimesh.set_instance_custom_data(index, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))


## Group broken prisms on the storm's flank. Keep the centre readable for
## melee combat. The same geometry forms a floating geode in the hand.
func _grow_crystals(rng: RandomNumberGenerator) -> void:
	if not _prism:
		_prism = _make_prism()
	_crystals = ShaderMaterial.new()
	_crystals.shader = CRYSTAL
	_crystals.set_shader_parameter("lifetime", _duration)
	_crystals.set_shader_parameter("grain", _grain)
	var ground := _duration > 0.0
	var clusters := 24 if ground else 1
	var pieces := 3 if ground else 7
	_formation = _batch(_prism, clusters * pieces, _crystals, _radius * 1.5)
	_formation.name = "Crystals"
	var index := 0
	for group in clusters:
		var yaw := (float(group) + rng.randf()) * TAU / clusters
		var distance := rng.randf_range(0.48, 0.94) * _radius
		var center := Vector3.BACK.rotated(Vector3.UP, yaw) * distance
		var height := rng.randf_range(0.43, 1.18) if ground else 0.086
		if ground:
			# Probe the actual hillside, including any logs and rocks.
			# Do this just once per cluster when the spell lands.
			var world := to_global(center)
			var query := PhysicsRayQueryParameters3D.create(world + Vector3.UP, world + Vector3.DOWN * 1.8, 3)
			var floor_hit := get_world_3d().direct_space_state.intersect_ray(query)
			if floor_hit.is_empty():
				continue
			center = to_local(floor_hit.position)
		for piece in pieces:
			var angle := yaw + rng.randf_range(-1.3, 1.3) if ground else TAU * piece / (pieces - 1)
			var radial := Vector3.BACK.rotated(Vector3.UP, angle)
			var length := height if piece == 0 else height * rng.randf_range(0.32, 0.73)
			var width := length * rng.randf_range(0.083, 0.174)
			var point := center + radial * width * piece
			var tilt := rng.randf_range(0.18, 0.77)
			if not ground:
				width = length * 0.25
				point = Vector3.ZERO if piece == 0 else radial * 0.048
				point.y = -length * 0.52 + rng.randf_range(-0.009, 0.009)
				tilt = 0.0 if piece == 0 else 0.5
			var axes := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, tilt)
			axes *= Basis(Vector3.UP, rng.randf() * TAU)
			axes *= Basis.from_scale(Vector3(width, length, width))
			_formation.multimesh.set_instance_transform(index, Transform3D(axes, point))
			_formation.multimesh.set_instance_custom_data(index, Color(distance / _radius, rng.randf(), rng.randf()))
			index += 1
	_formation.multimesh.visible_instance_count = index


## A skewed, tapering hexagonal shaft with asymmetric fracture planes.
static func _make_prism() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var root := Vector3(0, -0.22, 0)
	var tip := Vector3(0.37, 1.0, 0.23)
	for i in 6:
		var a := Vector3.RIGHT.rotated(Vector3.DOWN, i * TAU / 6.0)
		var b := Vector3.RIGHT.rotated(Vector3.DOWN, (i + 1) * TAU / 6.0)
		var c := a * 0.76 + Vector3.UP * (0.72 + a.x * 0.13)
		var d := b * 0.76 + Vector3.UP * (0.72 + b.x * 0.13)
		for point in [b, a, root, a, b, d, a, d, c, c, d, tip]:
			surface.add_vertex(point)
	surface.generate_normals()
	return surface.commit()


func _decal(size: Vector3) -> Decal:
	if not _rime:
		_rime = _make_rime()
	var frost := Decal.new()
	frost.name = "Rime"
	frost.texture_albedo = _rime
	frost.size = size
	add_child(frost)
	return frost


## The decal catches on grass, stone and nearby bark. Domain-warped cell
## borders leave ice veins amid thinner patches of translucent frost.
static func _make_rime() -> Texture2D:
	const SIZE := 128
	var cells := FastNoiseLite.new()
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cells.frequency = 0.065
	cells.fractal_octaves = 3
	cells.domain_warp_enabled = true
	cells.domain_warp_type = FastNoiseLite.DOMAIN_WARP_BASIC_GRID
	cells.domain_warp_fractal_type = FastNoiseLite.DOMAIN_WARP_FRACTAL_NONE
	cells.domain_warp_amplitude = 6.7
	cells.domain_warp_frequency = 0.09
	var image := cells.get_image(SIZE, SIZE)
	image.convert(Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var distance := Vector2(x, y).distance_to(Vector2.ONE * (SIZE / 2.0)) / (SIZE * 0.5)
			var value := image.get_pixel(x, y).r
			var edge := 1.0 - smoothstep(0.56, 1.0, distance + value * 0.35)
			var vein := 1.0 - smoothstep(0.085, 0.31, value)
			var ice := Color("71b7dc").lerp(Color("efffff"), vein)
			ice.a = edge * (0.48 + vein * 0.45)
			image.set_pixel(x, y, ice)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
