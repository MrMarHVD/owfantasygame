class_name BraceSpell
extends Node3D
## Floating amber shards lock into a ring on release. The ward follows its
## wearer's effect clock. Shattered fragments fall independently in the world.

const CRYSTAL := preload("res://assets/shaders/magic/brace.gdshader")
static var _shard: ArrayMesh

var _fighter: Combatant
var _ward: ActiveEffect
var _light: OmniLight3D
var _material: ShaderMaterial
var _age := 0.0


static func hand() -> Node3D:
	var palm := BraceSpell.new()
	palm.name = "AmberInHand"
	return palm


static func launch(player: CharacterBody3D, spell: SpellDef, _origin: Vector3, _aim_point: Vector3) -> void:
	var fighter := player.get_node("Combatant") as Combatant
	if fighter.action == &"death":
		return
	var ward := fighter.sheet.apply_effect(spell.caster_effects[0], fighter.sheet)
	if not ward:
		return
	var shell := player.get_node_or_null("AmberWard") as BraceSpell
	if shell and not shell.is_queued_for_deletion():
		shell._ward = ward
		return
	shell = BraceSpell.new()
	shell.name = "AmberWard"
	shell._fighter = fighter
	shell._ward = ward
	shell.position.y = 0.91
	player.add_child(shell)
	fighter.ward_struck.connect(shell._shatter)


func _ready() -> void:
	if not _shard:
		_shard = _cut_crystal()
	var palm := not _fighter
	_light = OmniLight3D.new()
	_light.light_color = Color("ffad45")
	_light.omni_range = 0.85 if palm else 2.25
	add_child(_light)
	_material = ShaderMaterial.new()
	_material.shader = CRYSTAL
	_material.set_shader_parameter("palm", palm)
	var gems := MultiMesh.new()
	gems.transform_format = MultiMesh.TRANSFORM_3D
	gems.use_custom_data = true
	gems.mesh = _shard
	gems.instance_count = 9 if palm else 24
	for i in gems.instance_count:
		var phase := float(i) / gems.instance_count
		var axis := Basis(Vector3.UP, phase * TAU)
		var size: Vector3
		var centre: Vector3
		if palm:
			size = Vector3(.035, .077, .026) if i == 0 else Vector3(.01, .024, .008)
			centre = Vector3.ZERO if i == 0 else Vector3(0, .025 * cos(i * PI), .067)
			if i > 0:
				axis = Basis(Vector3.UP, (i - 1) * TAU / 8)
		else:
			# Two offset rows overlap at the tips, leaving the face clear.
			var high := i % 2 == 0
			size = Vector3(.138, .32 if high else .24, .046)
			centre = Vector3(0, .16 if high else -.18, .51)
		var tilt := 0.12 if i % 2 == 0 else -0.12
		var basis := axis * Basis(Vector3.RIGHT, tilt) * Basis.from_scale(size)
		gems.set_instance_transform(i, Transform3D(basis, axis * centre))
		gems.set_instance_custom_data(i, Color(phase, 0, 0, 1))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = gems
	batch.material_override = _material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.extra_cull_margin = .5
	add_child(batch)
	_process(0.0)


func _process(delta: float) -> void:
	var strength := 1.0
	var flash: float
	if _ward:
		if _fighter.action == &"death" or not _fighter.sheet.tags.has_tag(&"state.braced"):
			queue_free()
			return
		_age = _ward.definition.duration - _ward.remaining_time
		strength = smoothstep(0.0, 0.15, _ward.remaining_time)
		flash = 1.0 - smoothstep(Combatant.BRACE_WINDOW - .05, Combatant.BRACE_WINDOW, _age)
		rotation.y = -0.35 * exp(-22.0 * _age)
		_light.light_energy = (0.65 + 1.3 * flash + 2.5 * exp(-18.0 * _age)) * strength
	else:
		_age += delta
		flash = .36 + .26 * sin(_age * 4.0)
		rotation = Vector3(.25, _age * 1.85, .28 * cos(_age * 2.0))
		_light.light_energy = (.37 + flash * .3) * scale.x
	_material.set_shader_parameter("age", _age)
	_material.set_shader_parameter("flash", flash)
	_material.set_shader_parameter("strength", strength)


## The flash detaches at weapon contact and sheds chips away from the wearer.
func _shatter(point: Vector3, perfect: bool) -> void:
	if is_queued_for_deletion():
		return
	var arena := _fighter.get_parent().get_parent()
	var chips := CPUParticles3D.new()
	chips.name = "AmberSplinters"
	chips.top_level = true
	chips.position = point
	chips.mesh = _shard
	chips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var amber := StandardMaterial3D.new()
	amber.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	amber.cull_mode = BaseMaterial3D.CULL_DISABLED
	amber.albedo_color = Color("ffac3c")
	amber.emission_enabled = true
	amber.emission = Color("ffd687") if perfect else Color("ff9238")
	amber.emission_energy_multiplier = 3.0
	chips.material_override = amber
	chips.one_shot = true
	chips.explosiveness = 1.0
	chips.amount = 36 if perfect else 18
	chips.lifetime = .48
	chips.direction = (global_position.direction_to(point) + Vector3.UP * .65).normalized()
	chips.spread = 74
	chips.gravity = Vector3.DOWN * 9.8
	chips.initial_velocity_min = 1.4
	chips.initial_velocity_max = 4.2 if perfect else 2.6
	chips.particle_flag_align_y = true
	chips.scale_amount_min = .008
	chips.scale_amount_max = .037
	chips.scale_amount_curve = Curve.new()
	chips.scale_amount_curve.add_point(Vector2(0, 1))
	chips.scale_amount_curve.add_point(Vector2(.55, .74))
	chips.scale_amount_curve.add_point(Vector2(1, 0))
	chips.finished.connect(chips.queue_free)
	arena.add_child(chips)
	_light.reparent(chips, false)
	_light.light_energy = 6.0 if perfect else 3.0
	chips.create_tween().tween_property(_light, "light_energy", 0.0, .23).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	SpellAudio.impact(arena, &"brace", point)
	queue_free()


## Give every facet independent barycentric coordinates for edge highlights.
static func _cut_crystal() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edges := [Color.RED, Color.GREEN, Color.BLUE]
	for side in [-1, 1]:
		for i in 4:
			var a := Vector3.BACK.rotated(Vector3.UP, i * PI * .5)
			var b := Vector3.BACK.rotated(Vector3.UP, (i + side) * PI * .5)
			var triangle := [Vector3.UP * side, a, b]
			for j in 3:
				surface.set_color(Color(edges[j], .25 + .23 * ((i + side + 1) % 4)))
				surface.add_vertex(triangle[j])
	return surface.commit()
