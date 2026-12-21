class_name OcoptonWard
extends Node3D
## A short-lived spell shield. It has no physics body, so a sword or arrow
## can still interrupt the caster while the ward is raised.

const SHELL := preload("res://assets/shaders/magic/ocopton_ward.gdshader")
const COST := 50.0
const DURATION := 1.6
const RADII := Vector3(1.05, 1.39, 1.05)

var active := false
var _caster: CharacterBody3D
var _fighter: Combatant
var _age := 0.0
var _since_hit := 1.0
var _material := ShaderMaterial.new()
var _light := OmniLight3D.new()


func setup(caster: CharacterBody3D) -> void:
	name = "OcoptonWard"
	_caster = caster
	_fighter = caster.get_node("Combatant")
	position.y = 1.34
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	var shell := MeshInstance3D.new()
	shell.mesh = sphere
	shell.scale = RADII
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shader = SHELL
	shell.material_override = _material
	add_child(shell)
	_light.omni_range = 3.7
	_light.light_color = Color("aa82ff")
	add_child(_light)
	hide()


func _uninterrupted() -> bool:
	return _fighter.action == &"ready" and not _fighter.sheet.tags.has_tag(&"state.silenced")


func threatened() -> bool:
	if active or not _uninterrupted() or _fighter.sheet.get_stat(&"mana") < COST:
		return false
	for spell: SpellDelivery in get_tree().get_nodes_in_group(SpellDelivery.IN_FLIGHT):
		if spell.threatens(_caster):
			return true
	var player := get_tree().get_first_node_in_group(&"player")
	var opponent := _caster.get("target") as CharacterBody3D
	return _winding_up(player) or (opponent != player and _winding_up(opponent))


func _winding_up(body: Node) -> bool:
	if not is_instance_valid(body):
		return false
	var hands := body.get("spells") as SpellHands
	var attacker := body.get_node_or_null("Combatant") as Combatant
	return hands and attacker and attacker.can_harm(_fighter) and hands.threatens(_caster)


func begin() -> bool:
	if active or not _uninterrupted() or _fighter.sheet.get_stat(&"mana") < COST:
		return false
	_fighter.sheet.stats.add_to_base_value(&"mana", -COST)
	active = true
	_age = 0.0
	_since_hit = 1.0
	show()
	SpellAudio.cast(self, &"brace")
	advance(0.0, global_position + _caster.global_basis.z * .5)
	return true


func cancel() -> void:
	if active:
		active = false
		hide()
		SpellAudio.cancel(self)


func advance(delta: float, origin: Vector3) -> void:
	if not active:
		return
	_age += delta
	_since_hit += delta
	if _age >= DURATION or not _uninterrupted():
		cancel()
		return
	var hand := to_local(origin)
	_material.set_shader_parameter(&"age", _age)
	_material.set_shader_parameter(&"fade", smoothstep(0, .23, DURATION - _age))
	_material.set_shader_parameter(&"palm", (hand / RADII).normalized())
	_material.set_shader_parameter(&"since_hit", _since_hit)
	if _since_hit >= .22:
		_light.position = hand
	_light.light_energy = (.76 + 2.3 * exp(-10.0 * _age) + 6.0 * exp(-14.0 * _since_hit)) * smoothstep(0, .18, DURATION - _age)


## Each incoming pulse is suppressed. Multiple contacts in one physics tick
## share a single impact sound and a ripple centred on the incoming direction.
func intercept(source: CharacterSheet) -> bool:
	if not active or source == _fighter.sheet:
		return false
	if not _uninterrupted():
		cancel()
		return false
	if _since_hit < .12:
		return true
	var from := source.get_parent() as Node3D
	var incoming := to_local(from.global_position + Vector3.UP * 1.25) if from else Vector3.ZERO
	var contact := (incoming / RADII).normalized() if not incoming.is_zero_approx() else Vector3.BACK
	_material.set_shader_parameter(&"impact", contact)
	_light.position = contact * RADII
	_since_hit = 0.0
	_material.set_shader_parameter(&"since_hit", 0.0)
	_light.light_energy = 6.76
	SpellAudio.impact(self, &"brace", _light.global_position)
	_splinters(_light.global_position, global_basis * contact)
	return true


func _splinters(point: Vector3, direction: Vector3) -> void:
	var sparks := CPUParticles3D.new()
	sparks.name = "WardSplinters"
	sparks.top_level = true
	sparks.position = point
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.amount = 26
	sparks.direction = direction
	sparks.spread = 83.0
	sparks.initial_velocity_min = 1.3
	sparks.initial_velocity_max = 4.6
	sparks.gravity = Vector3.DOWN * 6.4
	sparks.lifetime = .44
	sparks.particle_flag_align_y = true
	sparks.scale_amount_min = .012
	sparks.scale_amount_max = .048
	sparks.scale_amount_curve = Curve.new()
	sparks.scale_amount_curve.add_point(Vector2(0, 1))
	sparks.scale_amount_curve.add_point(Vector2(1, 0))
	var crystal := PrismMesh.new()
	crystal.size = Vector3(.45, 2.35, .28)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("e4d3ff")
	material.emission_enabled = true
	material.emission = Color("7f52ff")
	material.emission_energy_multiplier = 3.2
	crystal.material = material
	sparks.mesh = crystal
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.finished.connect(sparks.queue_free)
	_caster.add_child(sparks)
