class_name WitherFX
extends Node3D
## The seal is fixed to the first cast point. One shared cloud covers the
## field, and a separate plume follows each body for as long as it is held.

const SEAL := preload("res://assets/shaders/magic/wither_seal.gdshader")
const ASH := preload("res://assets/shaders/magic/wither_ash.gdshader")
const CHANT := preload("res://assets/audio/magic/mass_wither.wav")
const FADE := 0.64

static var _field: MultiMesh
static var _plume: MultiMesh
static var _grain: Texture2D
var _glyph := ShaderMaterial.new()
var _ash := ShaderMaterial.new()
var _jets: Dictionary[int, MultiMeshInstance3D] = {}
var _floor := OmniLight3D.new()
var _hand := OmniLight3D.new()
var _choir := AudioStreamPlayer3D.new()
var _elapsed := 0.0
var _charge := 0.0
var _release := 0.0
var _beat := 0.0


func setup(center: Vector3, radius: float, normal: Vector3) -> void:
	name = "WitherFX"
	top_level = true
	global_transform = Transform3D(Basis.IDENTITY, center)
	set_process(false)
	var box := BoxMesh.new()
	box.size = Vector3(radius * 2.18, MassWither.HALF_HEIGHT * 2.0, radius * 2.18)
	var ring := MeshInstance3D.new()
	ring.name = "OreicSeal"
	ring.mesh = box
	ring.quaternion = Quaternion(Vector3.UP, normal.normalized())
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glyph.shader = SEAL
	_glyph.set_shader_parameter(&"radius", radius)
	_glyph.set_shader_parameter(&"half_height", MassWither.HALF_HEIGHT)
	ring.material_override = _glyph
	add_child(ring)
	if not _field:
		_field = _seed_cloud(698)
		_plume = _seed_cloud(184)
		var noise := FastNoiseLite.new()
		noise.frequency = .053
		noise.fractal_octaves = 4
		var image := noise.get_seamless_image(128, 128)
		image.generate_mipmaps()
		_grain = ImageTexture.create_from_image(image)
	_ash.shader = ASH
	_ash.set_shader_parameter(&"grain", _grain)
	_ash.set_shader_parameter(&"radius", radius)
	_ash.set_shader_parameter(&"slope", -Vector2(normal.x, normal.z) / maxf(.2, normal.y))
	_cloud(_field).name = "CirclingAsh"
	for light in [_floor, _hand]:
		light.light_color = Color("ac58ff")
		light.light_energy = 0.0
		light.shadow_enabled = false
		add_child(light)
	_floor.omni_range = radius * 1.36
	_floor.position.y = 1.15
	_floor.light_color = Color("ff6a32")
	_hand.omni_range = 1.84
	_choir.name = "WitherChoir"
	_choir.stream = CHANT
	_choir.unit_size = radius
	_choir.max_distance = 41.0
	_choir.volume_db = -55.0
	_choir.position.y = .69
	add_child(_choir)
	if AudioServer.get_driver_name() != "Dummy":
		_choir.play()
	SpellAudio.cast(self, &"second_sight")


static func _seed_cloud(count: int) -> MultiMesh:
	var cloud := MultiMesh.new()
	cloud.mesh = QuadMesh.new()
	cloud.transform_format = MultiMesh.TRANSFORM_3D
	cloud.use_custom_data = true
	cloud.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = 1931 + count
	for i in count:
		cloud.set_instance_transform(i, Transform3D.IDENTITY)
		cloud.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	return cloud


func _cloud(batch: MultiMesh) -> MultiMeshInstance3D:
	var particles := MultiMeshInstance3D.new()
	particles.multimesh = batch
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.material_override = _ash
	# Include the bridge to the caster, even when the seal is offscreen.
	if batch == _field:
		particles.custom_aabb = AABB(-Vector3.ONE * 21, Vector3.ONE * 42)
	else:
		particles.custom_aabb = AABB(Vector3(-1.5, -.8, -1.5), Vector3(3, 6, 3))
	add_child(particles)
	return particles


func update_field(delta: float, origin: Vector3, charge: float, victims: Array[CharacterBody3D]) -> void:
	_elapsed += delta
	if _charge < 1.0 and charge >= 1.0:
		_beat = 1.0
		_floor.light_color = _hand.light_color
		SpellAudio.impact(self, &"rally", global_position)
	_charge = charge
	_hand.global_position = origin
	_ash.set_shader_parameter(&"palm", origin - global_position)
	var gone := _jets.keys()
	for body in victims:
		if not is_instance_valid(body):
			continue
		var id := body.get_instance_id()
		var jet: MultiMeshInstance3D = _jets.get(id)
		if not jet:
			jet = _cloud(_plume)
			jet.global_position = body.global_position
			_jets[id] = jet
		gone.erase(id)
		var height := 1.62 + body.global_position.y - jet.global_position.y
		jet.set_instance_shader_parameter(&"height", maxf(height, .3))
	for id: int in gone:
		_jets[id].queue_free()
		_jets.erase(id)
	_refresh(delta)


func pulse() -> void:
	_beat = 1.0


func _refresh(delta: float) -> void:
	_beat *= exp(-10.0 * delta)
	for material in [_glyph, _ash]:
		material.set_shader_parameter(&"age", _elapsed)
		material.set_shader_parameter(&"beat", _beat)
		material.set_shader_parameter(&"charge", _charge)
		material.set_shader_parameter(&"release", _release)
	var power := smoothstep(.0, .88, _charge) * (1.0 - _release)
	_floor.light_energy = power * (3.25 + 2.16 * _beat)
	_hand.light_energy = power * (1.12 + _beat) * (1.0 - smoothstep(.0, .21, _release))
	_choir.volume_db = linear_to_db(maxf(.001, power * (.78 + .22 * _beat)))


func finish() -> void:
	if is_processing():
		return
	if _charge < 1.0:
		# A cancelled windup leaves no danger zone, even while the ash fades.
		$OreicSeal.hide()
	SpellAudio.cancel(self)
	if _charge > .15:
		SpellAudio.impact(self, &"hush", global_position)
	set_process(true)


func _process(delta: float) -> void:
	_elapsed += delta
	_release = minf(1.0, _release + delta / FADE)
	_refresh(delta)
	if _release >= 1.0:
		queue_free()
