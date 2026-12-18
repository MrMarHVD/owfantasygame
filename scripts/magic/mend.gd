class_name MendSpell
extends Node3D
## The hand gathers strands of light. At release they wrap around the
## caster and unwind into drifting motes. Both stages use the game clock.

const SILK := preload("res://assets/shaders/magic/mend.gdshader")
const DURATION := 1.4

var _age := 0.0
var _caster: CharacterSheet
var _origin: Vector3
var _silk: ShaderMaterial
var _light: OmniLight3D


static func hand() -> Node3D:
	var glow := MendSpell.new()
	glow.name = "MendInHand"
	return glow


static func launch(player: CharacterBody3D, spell: SpellDef, origin: Vector3, _aim_point: Vector3) -> void:
	var sheet := CharacterSheet.find_on(player)
	if not sheet or sheet.get_stat(&"hp") <= 0.0:
		return
	var power := SpellCaster.get_spell_magnitude(sheet, spell)
	for effect in spell.caster_effects:
		sheet.effects.apply_effect(effect, sheet, power)
	var glow := MendSpell.new()
	glow.name = "Mending"
	glow._caster = sheet
	glow._origin = player.to_local(origin)
	player.add_child(glow)
	SpellAudio.impact(player.get_parent(), spell.id, origin)


func _ready() -> void:
	_silk = ShaderMaterial.new()
	_silk.shader = SILK
	_silk.set_shader_parameter("release", _caster != null)
	_silk.set_shader_parameter("palm", _origin)
	_threads(4, true)
	_threads(54 if _caster else 18, false)
	_light = OmniLight3D.new()
	_light.light_color = Color("ff9e76")
	_light.shadow_enabled = false
	_light.omni_range = 2.6 if _caster else 0.84
	add_child(_light)
	_process(0.0)


## Two instanced draws per effect. The shader bends the strips along their
## length and uses the same phases for the glints travelling between them.
func _threads(count: int, ribbon: bool) -> void:
	var mesh := QuadMesh.new()
	if ribbon:
		mesh.subdivide_width = 48
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = count
	for i in count:
		batch.set_instance_transform(i, Transform3D.IDENTITY)
		batch.set_instance_custom_data(i, Color(0.0 if ribbon else 1.0, float(i) / count,
				fmod(i * 0.618034, 1.0), fmod(i * 0.414214, 1.0)))
	var node := MultiMeshInstance3D.new()
	node.name = "Silk" if ribbon else "Motes"
	node.multimesh = batch
	node.material_override = _silk
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(-Vector3.ONE * 0.2, Vector3.ONE * 0.4)
	if _caster:
		node.custom_aabb = AABB(Vector3(-1, -0.2, -1), Vector3(2, 2.5, 2))
	add_child(node)


func _process(delta: float) -> void:
	_age += delta
	_silk.set_shader_parameter("age", _age)
	if not _caster:
		_light.light_energy = scale.x * (0.54 + 0.1 * sin(_age * 4.7))
		return
	if _age >= DURATION or _caster.get_stat(&"hp") <= 0.0:
		queue_free()
		return
	_light.position = _origin.lerp(Vector3.UP * 1.14, smoothstep(0.0, 0.42, _age))
	_light.light_energy = (2.1 + 1.4 * sin(PI * smoothstep(0.0, 0.45, _age))) * (1.0 - smoothstep(0.36, 1.26, _age))
