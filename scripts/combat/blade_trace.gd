extends MeshInstance3D
## A short exposure of the moving steel. Store the last few poses in
## world space, so the trace stays behind when the fighter lunges.

const EXPOSURE := 0.058
var _ribbon := ImmediateMesh.new()
var _poses: Array[PackedVector3Array] = []
var _fighter: Combatant
var _animator: PlayerAnimator
var _age := 0.0


func _ready() -> void:
	name = "BladeTrace"
	top_level = true
	global_transform = Transform3D.IDENTITY
	# Cull the effect along with the head if the view changes mid-swing.
	layers = PlayerAppearance.HEAD_LAYER
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	mesh = _ribbon
	var silver := StandardMaterial3D.new()
	silver.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	silver.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	silver.cull_mode = BaseMaterial3D.CULL_DISABLED
	silver.vertex_color_use_as_albedo = true
	material_override = silver
	# After pose solving and hit resolution, including developer scenes.
	process_physics_priority = 20
	set_physics_process(false)


func start(fighter: Combatant) -> void:
	_fighter = fighter
	_animator = fighter.get_parent().get_node("Model/AnimationTree")
	_poses.clear()
	_age = 0.0
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_ribbon.clear_surfaces()
	var move := _fighter.active_move()
	if move and _fighter.elapsed < move.wind_up:
		return
	if move and _fighter.elapsed <= move.wind_up + move.active:
		_poses.push_front(_animator.blade_segment())
		_age = 0.0
	else:
		_age += delta
	while not _poses.is_empty() and _age + (_poses.size() - 1) * delta > EXPOSURE:
		_poses.pop_back()
	if _poses.is_empty():
		set_physics_process(false)
		return
	if _poses.size() < 2:
		return
	_ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _poses.size():
		var blade := _poses[i]
		var neighbour := _poses[i - 1] if i > 0 else _poses[1]
		var speed := blade[1].distance_to(neighbour[1]) / delta
		var fade := 1.0 - (_age + i * delta) / EXPOSURE
		var opacity := 0.19 * smoothstep(7.0, 25.0, speed) * fade * fade
		_ribbon.surface_set_color(Color(0.86, 0.90, 0.96, 0.0))
		_ribbon.surface_add_vertex(blade[0].lerp(blade[1], 0.24))
		_ribbon.surface_set_color(Color(0.86, 0.90, 0.96, opacity))
		_ribbon.surface_add_vertex(blade[1])
	_ribbon.surface_end()


## A guard resolves at the body. Place the flash on the posed shield boss
## or blade without adding a second collision rule.
func clash(defender: PlayerAnimator, attacker: PlayerAnimator, parry: bool, boss: Marker3D = null) -> void:
	var point: Vector3
	if boss and boss.is_visible_in_tree():
		point = boss.global_position
	else:
		var guard := defender.blade_segment()
		var strike := attacker.blade_segment()
		point = Geometry3D.get_closest_points_between_segments(guard[0], guard[1], strike[0], strike[1])[0]
	var sparks := CPUParticles3D.new()
	sparks.name = "SteelSparks"
	sparks.layers = layers
	sparks.cast_shadow = SHADOW_CASTING_SETTING_OFF
	sparks.amount = 15 if parry else 8
	sparks.lifetime = 0.24 if parry else 0.17
	sparks.lifetime_randomness = 0.4
	sparks.one_shot = true
	sparks.explosiveness = 0.96
	sparks.particle_flag_align_y = true
	sparks.direction = Vector3.UP
	sparks.spread = 115.0
	sparks.initial_velocity_min = 1.4
	sparks.initial_velocity_max = 3.8 if parry else 2.8
	sparks.gravity = Vector3.DOWN * 9.8
	sparks.scale_amount_min = 0.5
	sparks.color_ramp = Gradient.new()
	sparks.color_ramp.colors = PackedColorArray([Color(3.2, 1.9, 0.7), Color(1.0, 0.24, 0.04, 0)])
	var ember := SphereMesh.new()
	ember.radius = 0.006
	ember.height = 0.054
	ember.radial_segments = 5
	ember.rings = 2
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hot.vertex_color_use_as_albedo = true
	ember.material = hot
	sparks.mesh = ember
	sparks.position = point
	sparks.finished.connect(sparks.queue_free)
	add_child(sparks)
	sparks.emitting = true
