class_name WitherDust
extends Node3D
## Preserve the last suspended pose for one erosion pass. Ash and fragments
## leave each limb at the height where the spell is eating through it.

const ERODE := preload("res://assets/shaders/magic/wither_erosion.gdshader")
const ASH := preload("res://assets/shaders/magic/wither_fragments.gdshader")
const BURN_TIME := 1.12
const LIFETIME := 2.25
const FLAKES := 720

var _age := 0.0
var _height := 1.85
var _model: Node3D
var _light := OmniLight3D.new()
var _surface := ShaderMaterial.new()
var _cloud := ShaderMaterial.new()


static func dissolve(body: CharacterBody3D) -> void:
	if not is_instance_valid(body) or not body.is_inside_tree() or body.has_node("WitherDust"):
		return
	var fighter := body.get_node_or_null("Combatant") as Combatant
	if not fighter or fighter.action != &"death":
		return
	# Combatant already dispatched death. Block the next physics tick's
	# ragdoll handoff, leaving cameras, HUD and rematch logic running.
	body.set_physics_process(false)
	body.collision_layer = 0
	body.collision_mask = 0
	body.velocity = Vector3.ZERO
	var spells := body.get("spells") as SpellHands
	if spells:
		spells.clear()
	var bow := body.get("bow") as BowHands
	if bow:
		bow.cancel()
	var dust := WitherDust.new()
	dust.name = "WitherDust"
	dust.top_level = true
	dust.position = body.global_position
	dust.add_to_group(&"wither_dust")
	body.add_child(dust)


func _ready() -> void:
	var body := get_parent() as CharacterBody3D
	_model = body.get_node_or_null("Model")
	if body is RedDragon:
		_model = body.model
	if _model:
		_model.process_mode = Node.PROCESS_MODE_DISABLED
	_surface.shader = ERODE
	_surface.set_shader_parameter(&"foot", global_position)
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		# Hide ephemeral traces and keep dye overrides per surface. Whole-mesh
		# overrides do not reliably replace a fighter's personalised materials.
		if not mesh.mesh or mesh.mesh is ImmediateMesh:
			mesh.hide()
			continue
		mesh.material_overlay = null
		mesh.material_override = null
		for i in mesh.mesh.get_surface_count():
			mesh.set_surface_override_material(i, _surface)
	_seed_cloud(body)
	_light.light_color = Color("b271ff")
	_light.omni_range = 2.8
	add_child(_light)
	SpellAudio.impact(self, &"hush", global_position + Vector3.UP * 0.55 * _height)
	_process(0.0)


func _seed_cloud(body: CharacterBody3D) -> void:
	# Sample the animated pose once. A bone segment contributes flecks along
	# its length, even for weapons-up poses and non-human skeletons.
	var points := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(body.global_position)
	var rig := body.get_node_or_null("Model/Skeleton3D") as Skeleton3D
	if body is HerdAnimal and _model is AnimalModel:
		rig = _model._rig
	elif body is RedDragon:
		rig = body.pose.skeleton
	if rig:
		_height = 0.0
		var local := global_transform.affine_inverse() * rig.global_transform
		for index in rig.get_bone_count():
			var parent := rig.get_bone_parent(index)
			if parent < 0:
				continue
			var a := local * rig.get_bone_global_pose(parent).origin
			var b := local * rig.get_bone_global_pose(index).origin
			_height = maxf(_height, b.y + 0.16)
			for j in mini(64, roundi(a.distance_to(b) * 28.0)):
				points.append(a.lerp(b, rng.randf()))
		_height = maxf(0.5, _height)
	if points.is_empty():
		for i in 32:
			points.append(Vector3.UP * _height * i / 32.0)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = QuadMesh.new()
	batch.instance_count = FLAKES
	var spread := clampf(_height * 0.082, 0.06, 0.48)
	for i in FLAKES:
		var p := points[rng.randi_range(0, points.size() - 1)]
		p += Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * (spread * 0.57)
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))
	var ash := MultiMeshInstance3D.new()
	_cloud.shader = ASH
	_cloud.set_shader_parameter(&"height", _height)
	_cloud.set_shader_parameter(&"ground_y", global_position.y)
	_cloud.set_shader_parameter(&"burn_time", BURN_TIME)
	ash.multimesh = batch
	ash.extra_cull_margin = 2.5
	ash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.mesh.material = _cloud
	add_child(ash)


func _process(delta: float) -> void:
	_age += delta
	var progress := minf(_age / BURN_TIME, 1.0)
	var edge := lerpf(-0.21, _height + 0.21, progress)
	_surface.set_shader_parameter(&"edge", edge)
	_cloud.set_shader_parameter(&"age", _age)
	_light.position.y = edge
	_light.light_energy = (1.8 + 0.36 * sin(_age * 36.0)) * (1.0 - smoothstep(0.72, 1.0, progress))
	if progress >= 1.0 and is_instance_valid(_model):
		_model.hide()
		_model = null
	if _age >= LIFETIME:
		if get_parent().is_in_group(&"player"):
			queue_free()
		else:
			get_parent().queue_free()
