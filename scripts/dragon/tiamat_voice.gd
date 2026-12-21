class_name TiamatVoice
extends Node3D
## Both calls break at the midpoint of the roar. Range is measured from
## Tiamat's footprint, so creatures underneath her neck can hear the Word.

const PRESENCE_RANGE := 240.0 * 0.3048
const WORD_RANGE := 30.0 * 0.3048
const DC := 26
const ECHO := preload("res://assets/shaders/magic/tiamat_echo.gdshader")

var _dragon: RedDragon
var _rng := RandomNumberGenerator.new()
var _grit := RandomNumberGenerator.new()
var _action: StringName
var _released := false
var _last_phase := 0.0
var _light := OmniLight3D.new()
var _front := MeshInstance3D.new()
var _material := ShaderMaterial.new()


func setup(owner_body: RedDragon) -> void:
	_dragon = owner_body
	_rng.seed = owner_body.fighter_seed ^ 0x815ca
	_grit.seed = owner_body.fighter_seed ^ 0x932f
	top_level = true
	visible = false
	_light.omni_range = 15.0
	_light.shadow_enabled = true
	add_child(_light)
	_material.shader = ECHO
	_front.mesh = QuadMesh.new()
	_front.material_override = _material
	_front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_front.custom_aabb = AABB(Vector3.ONE * -15.0, Vector3.ONE * 30.0)
	add_child(_front)


func advance(_delta: float, action: StringName, phase: float, mouth: Vector3) -> void:
	var word := action == &"word"
	if not word and action != &"presence":
		if _action != &"":
			SpellAudio.cancel(self, &"Gather")
			visible = false
			_action = &""
		return
	if _action != action or phase < _last_phase:
		_action = action
		_released = false
		visible = true
		_light.light_color = Color("ffdf87") if word else Color("ec4739")
		_material.set_shader_parameter("word", word)
		SpellAudio.cast(self, &"rally" if word else &"hush", &"Gather")
		var gather := get_node("Gather") as AudioStreamPlayer3D
		gather.pitch_scale = .68
		gather.unit_size = 14
		gather.max_distance = 90
	_last_phase = phase
	if not _released:
		global_position = mouth
		if phase >= .5:
			_released = true
			SpellAudio.cancel(self, &"Gather")
			_dragon._sound.roar()
			if word:
				SpellAudio.impact(self, &"rally", mouth)
			_release(word)
	_material.set_shader_parameter("phase", phase)
	_light.light_energy = 12.0 * smoothstep(.02, .51, phase) * (1.0 - smoothstep(.52, .89, phase))


func _release(word: bool) -> void:
	var radius := WORD_RANGE if word else PRESENCE_RANGE
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	# Include raised body colliders, then check actual distance to the feet.
	sphere.radius = radius + 4.0
	query.shape = sphere
	query.transform.origin = _dragon.global_position
	query.collision_mask = SpellDelivery.CHARACTERS
	query.exclude = [_dragon.get_rid()]
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = SpellDelivery.WORLD
	ray.hit_from_inside = true
	ray.from = _dragon.global_position + Vector3.UP * 5.0
	var seen := {}
	for hit in space.intersect_shape(query, 256):
		var body := hit.collider as CharacterBody3D
		if not body or seen.has(body) or not RedDragon.can_attack(body):
			continue
		seen[body] = true
		if body.global_position.distance_to(_dragon.global_position) > radius:
			continue
		ray.to = RedDragon.vital_point(body)
		if not space.intersect_ray(ray).is_empty():
			continue
		var foe := body.get_node("Combatant") as Combatant
		if word:
			_word(foe)
		else:
			_frighten(foe)
	# A pressure front kicks up loose soil only where it reaches a surface.
	for i in 10:
		var outward := Vector3.BACK.rotated(Vector3.UP, TAU * i / 10.0)
		var point := _dragon.global_position + outward * _grit.randf_range(4.0, 8.5)
		ray.to = point + Vector3.DOWN * 3.0
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			_dust(hit.position, hit.normal, outward)


func _frighten(foe: Combatant) -> void:
	var tags := foe.sheet.tags
	if foe.faction == &"tiamat" or tags.has_tag(&"state.frightened") or tags.has_tag(&"tiamat.resolve"):
		return
	if TiamatSaves.passes(foe.sheet, &"insight", DC, _rng):
		TiamatAffliction.resolve(foe.sheet)
		return
	TiamatAffliction.apply(foe, _dragon, 0, _rng)


func _word(foe: Combatant) -> void:
	var hp := foe.sheet.get_stat(&"hp")
	if hp > 500.0 or foe.sheet.tags.has_tag(&"state.deafened"):
		return
	if SpellRules.warded(_dragon.combatant.sheet, foe) or TiamatSaves.passes(foe.sheet, &"command", DC, _rng):
		return
	var body := foe.get_parent() as CharacterBody3D
	SpellAudio.impact(body, &"hush", RedDragon.vital_point(body))
	if hp <= 200.0:
		HushFX.wave(body, global_position, RedDragon.vital_point(body), Vector3.UP)
		foe.sheet.stats.set_base_value(&"hp", 0)
		foe.spell_damaged.emit(_dragon.combatant)
	else:
		var severity := 3 if hp <= 300.0 else (2 if hp <= 400.0 else 1)
		TiamatAffliction.apply(foe, _dragon, severity, _rng)


func _dust(point: Vector3, normal: Vector3, outward: Vector3) -> void:
	var grit := CPUParticles3D.new()
	grit.top_level = true
	grit.position = point + normal * .05
	grit.amount = 18
	grit.one_shot = true
	grit.explosiveness = .86
	grit.lifetime = .86
	grit.lifetime_randomness = .38
	grit.direction = (outward + normal * .79).normalized()
	grit.initial_velocity_min = 1.5
	grit.initial_velocity_max = 7.6
	grit.spread = 31
	grit.gravity = Vector3.DOWN * 10
	grit.angular_velocity_max = 240
	grit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var stone := PrismMesh.new()
	stone.size = Vector3(.08, .045, .055)
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color("705643")
	surface.roughness = 1.0
	stone.material = surface
	grit.mesh = stone
	grit.scale_amount_min = .2
	grit.scale_amount_max = 1.4
	grit.finished.connect(grit.queue_free)
	add_child(grit)
