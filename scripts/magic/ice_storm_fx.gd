class_name IceStormFX
extends Node3D
## The storm drives icicles into the landscape. The ice outlasts its damage volume.
## One clock drives the crystals, weather and light, including on pause.

const CRYSTAL := preload("res://assets/shaders/magic/ice_crystal.gdshader")
const FLURRY := preload("res://assets/shaders/magic/ice_flurry.gdshader")
const LINGER := 5.0
const THAW := 2.5
const VOLLEY := 0.6
const ICICLES := 24
const SPLINTERS := 4
const CHIPS := 6
const PIECES := 1 + SPLINTERS + CHIPS
const STORMS := &"ice_storm_fields"
const FIELD_LIMIT := 8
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
var _supports: Array[PhysicsRayQueryParameters3D] = []
var _next_check := 0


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
	set_physics_process(false)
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
		_limit_fields()
		rng.seed = hash([global_position, Engine.get_physics_frames(), get_tree().get_node_count_in_group(STORMS)])
		_frost = _decal(Vector3(_radius * 2.15, 1.45, _radius * 2.15))
		_frost.normal_fade = 0.36
		_flurry(rng, 425, 3.85)
	else:
		_flurry(rng, 41, 0.16)
	_make_crystals(rng)
	set_physics_process(not _supports.is_empty())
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

	var thaw := smoothstep(_duration, _duration + LINGER + THAW, _age)
	var storm_strength := 1.0 - smoothstep(_duration - 0.32, _duration + 0.42, _age)
	var pulse := exp(-8.0 * fmod(_age, VOLLEY)) if _age < _duration else 0.0
	_light.light_energy = (2.9 + pulse * 4.3) * storm_strength
	_snow.visible = storm_strength > 0.0
	_light.visible = _snow.visible
	_weather.set_shader_parameter("strength", storm_strength * smoothstep(0.0, 0.16, _age))
	_frost.modulate.a = (1.0 - thaw) * smoothstep(0.0, 0.38, _age)
	if _age >= _duration + LINGER + THAW:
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


## Retire the oldest visual field on repeated casts. Damage is independent.
func _limit_fields() -> void:
	var oldest: IceStormFX
	var count := 0
	for field: IceStormFX in get_tree().get_nodes_in_group(STORMS):
		if field.is_queued_for_deletion() or field.get_world_3d() != get_world_3d():
			continue
		count += 1
		if not oldest or field._age > oldest._age:
			oldest = field
	if count >= FIELD_LIMIT:
		oldest.queue_free()
	add_to_group(STORMS)


func _make_crystals(rng: RandomNumberGenerator) -> void:
	if not _prism:
		_prism = _make_prism()
	_crystals = ShaderMaterial.new()
	_crystals.shader = CRYSTAL
	_crystals.set_shader_parameter("lifetime", _duration)
	_crystals.set_shader_parameter("thaw_start", _duration + LINGER)
	_crystals.set_shader_parameter("grain", _grain)
	if _duration > 0.0:
		_formation = _batch(_prism, ICICLES * PIECES, _crystals, _radius + 5.0)
		_formation.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_volley(rng)
	else:
		_formation = _batch(_prism, 7, _crystals, _radius * 1.5)
		for piece in 7:
			var angle := TAU * piece / 6.0
			var length := 0.086 if piece == 0 else 0.086 * rng.randf_range(0.32, 0.73)
			var point := Vector3.ZERO if piece == 0 else Vector3.BACK.rotated(Vector3.UP, angle) * 0.048
			point.y = -length * 0.52 + rng.randf_range(-0.009, 0.009)
			var axes := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, 0.0 if piece == 0 else 0.5)
			_piece(piece, point, axes.y, length, length * 0.25, 0.0, 0.0, rng)
	_formation.name = "Crystals"


## Cast along each shaft, checking cover from the storm and clearance above
## the impact. Low ceilings shorten the flight, and ledges can miss entirely.
func _volley(rng: RandomNumberGenerator) -> void:
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = SpellDelivery.WORLD
	ray.hit_from_inside = true
	var waves := maxi(1, roundi(_duration / VOLLEY))
	for i in ICICLES:
		var angle := (i + rng.randf()) * TAU / ICICLES
		var center := to_global(Vector3.BACK.rotated(Vector3.UP, angle) * _radius * rng.randf_range(0.46, 0.91))
		var axis := global_basis * Vector3.UP.rotated(Vector3.RIGHT, rng.randf_range(0.09, 0.43))
		axis = axis.rotated(global_basis.y, angle + rng.randf_range(-1.5, 1.5))
		ray.from = global_position + global_basis.y * 0.6
		ray.to = center + axis
		if not space.intersect_ray(ray).is_empty():
			continue
		ray.from = ray.to
		ray.to = center - axis * 1.4
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or axis.dot(hit.normal) < 0.42:
			continue
		var contact: Vector3 = hit.position
		var normal: Vector3 = hit.normal
		ray.from = contact + axis * 0.04
		ray.to = contact + axis * 4.6
		var ceiling := space.intersect_ray(ray)
		var room := contact.distance_to(ceiling.get("position", ray.to)) - 0.12
		var length := minf(room * 0.52, rng.randf_range(0.51, 1.23))
		if length < 0.22:
			continue
		var arrival := (i % waves) * VOLLEY + rng.randf_range(0.025, 0.18)
		var start := _supports.size() * PIECES
		var point := to_local(contact)
		var flight := minf(room - length, 3.35)
		_piece(start, point, global_basis.inverse() * axis, length, length * rng.randf_range(0.08, 0.14),
				arrival, flight / length, rng)
		# Fresh fractures fan out from the very same hole, following the
		# actual face of the rock or log even on a broken hillside.
		var face := global_basis.inverse() * Basis(Quaternion(Vector3.UP, normal))
		for j in range(1, PIECES):
			var fan := Basis(Vector3.UP, j * 2.4 + angle) * Basis(Vector3.RIGHT, rng.randf_range(0.44, 1.25))
			var chip := j > SPLINTERS
			var size := length * (rng.randf_range(0.04, 0.1) if chip else rng.randf_range(0.19, 0.43))
			_piece(start + j, point, face * fan.y, size, size * rng.randf_range(0.18, 0.37),
					arrival, -1.0 if chip else 0.0, rng)
		_supports.append(PhysicsRayQueryParameters3D.create(contact + normal * 0.04, contact - normal * 0.04,
				SpellDelivery.WORLD))
	_formation.multimesh.visible_instance_count = _supports.size() * PIECES


func _piece(index: int, point: Vector3, axis: Vector3, length: float, width: float,
		arrival: float, travel: float, rng: RandomNumberGenerator) -> void:
	var axes := Basis(Quaternion(Vector3.UP, axis)) * Basis(Vector3.UP, rng.randf() * TAU)
	axes *= Basis.from_scale(Vector3(width, length, width))
	_formation.multimesh.set_instance_transform(index, Transform3D(axes, point))
	_formation.multimesh.set_instance_custom_data(index, Color(arrival, rng.randf(), rng.randf(), travel))


## Recheck two contacts per tick so a felled tree, cut log or unloaded
## chunk cannot leave ice suspended. Each group shares a single support.
func _physics_process(_delta: float) -> void:
	for i in 2:
		var index := _next_check
		_next_check = (_next_check + 1) % _supports.size()
		var ray := _supports[index]
		if ray and get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			_supports[index] = null
			for j in PIECES:
				_formation.multimesh.set_instance_custom_data(index * PIECES + j, Color(-1, 0, 0, 0))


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
