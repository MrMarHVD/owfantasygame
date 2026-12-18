class_name ArrowFlight
extends Node3D
## The nock follows a parabola. The point sweeps between successive tangents,
## including the full shaft on release so a drawn bow cannot shoot through cover.

const GRAVITY := 9.81
const LENGTH := 0.78
const ARROW := preload("res://scenes/weapons/arrow.tscn")
const CONTACTS := 1 | 2 | 4 | 8 | HumanoidRagdoll.LIMB_LAYER
const LIFETIME := 45.0

var velocity: Vector3
var lodged := false
var _damage: float
var _attacker: Combatant
var _elapsed := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _model: Node3D
var _wake: MeshInstance3D
var _hiss: AudioStreamPlayer3D
static var _streak: ArrayMesh


static func launch(shooter: CharacterBody3D, origin: Vector3, initial_velocity: Vector3,
		damage: float) -> ArrowFlight:
	var shot := ArrowFlight.new()
	shot.name = "ArrowFlight"
	shot.top_level = true
	shot.position = origin
	shot.velocity = initial_velocity
	shot._attacker = shooter.get_node("Combatant")
	shot._damage = damage
	shot._ray.exclude = [shooter.get_rid()]
	shot._ray.collision_mask = CONTACTS
	shot._ray.hit_from_inside = true
	shot._ray.from = origin
	shot._face_velocity()
	shot.process_physics_priority = 12 # After poses and weapon sweeps.
	shooter.get_parent().add_child(shot)
	shot._model = ARROW.instantiate()
	shot.add_child(shot._model)
	shot._show_wake()
	shot.reset_physics_interpolation()
	ArrowAudio.play(shot, &"release")
	shot._hiss = ArrowAudio.play(shot, &"flight")
	return shot


func _face_velocity() -> void:
	if velocity.is_zero_approx():
		return
	var forward := velocity.normalized()
	var up := Vector3.UP if absf(forward.y) < 0.999 else Vector3.RIGHT
	basis = Basis.looking_at(forward, up, true)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if lodged:
		# The shaft rings briefly around the fixed point on impact.
		var angle := sin(_elapsed * 115.0) * 0.047 * exp(-_elapsed * 15.0)
		if _elapsed >= 0.34:
			set_physics_process(false)
			angle = 0.0
		_model.rotation.x = angle
		_model.position = (Vector3.BACK - _model.basis.z) * LENGTH
		return
	if _elapsed > 9.0 or not is_instance_valid(_attacker) or not _attacker.is_inside_tree():
		queue_free()
		return
	var gravity := Vector3.DOWN * GRAVITY * delta
	position += (velocity + gravity * 0.5) * delta
	velocity += gravity
	_face_velocity()
	_ray.to = global_position + global_basis.z * LENGTH
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(_ray)
	while not hit.is_empty():
		if _impact(hit.collider, hit.position):
			return
		# A dodge clears the entire body, even across subsequent physics ticks.
		var excluded := _ray.exclude
		excluded.append(hit.rid)
		_ray.exclude = excluded
		hit = space.intersect_ray(_ray)
	_ray.from = _ray.to


func _impact(body: Node3D, point: Vector3) -> bool:
	var target := body.get_node_or_null("Combatant") as Combatant
	if not target:
		_embed(body, point + basis.z * 0.055, &"wood")
		return true
	if not _attacker.can_harm(target):
		# Allies obstruct the shot. Never damage them or shoot through them.
		queue_free()
		return true
	if not target.receive_arrow(_attacker, point, basis.z, _damage):
		return false
	var shield := body.get_node_or_null("Model/Skeleton3D/ShieldHand/Shield") as Node3D
	if shield and target.action == &"block":
		var local := shield.to_local(point)
		local.y = clampf(local.y, -0.27, 0.27)
		var width := 0.17 if local.y < -0.175 else 0.22
		local.x = clampf(local.x, -width, width)
		local.z = 0.069 - 0.57 * local.x * local.x
		_embed(shield, shield.to_global(local), &"wood")
		return true
	var model := body.get_node_or_null("Model")
	var rigs := model.find_children("*", "Skeleton3D", true, false) if model else []
	if rigs.is_empty():
		_embed(body, point + basis.z * 0.12, &"hit")
	else:
		_attach_to_pose(rigs[0], point)
	return true


## Physics capsules include empty space around moving limbs. Pick the bone
## nearest the incoming shaft and sink the point into its posed volume.
func _attach_to_pose(rig: Skeleton3D, point: Vector3) -> void:
	var start := rig.to_local(point)
	var end := rig.to_local(point + basis.z * 0.46)
	var nearest := INF
	var index := 0
	var tip := start
	for i in rig.get_bone_count():
		var pivot := rig.get_bone_global_pose(i).origin
		var along := Geometry3D.get_closest_point_to_segment(pivot, start, end)
		var parent := rig.get_bone_parent(i)
		var bone := i
		if parent >= 0:
			# Mid-shin and forearm hits follow the long bone, not the ankle or wrist.
			var base := rig.get_bone_global_pose(parent).origin
			var pair := Geometry3D.get_closest_points_between_segments(start, end, base, pivot)
			if pair[1].distance_squared_to(pivot) > 0.001:
				bone = parent
				along = pair[0]
				pivot = pair[1]
		var distance := pivot.distance_squared_to(along) + 0.06 * along.distance_squared_to(start)
		if distance < nearest:
			nearest = distance
			index = bone
			tip = pivot + (along - pivot).limit_length(0.035)
	var anchor := BoneAttachment3D.new()
	anchor.name = "ArrowSocket"
	anchor.bone_name = rig.get_bone_name(index)
	rig.add_child(anchor)
	anchor.transform = rig.get_bone_global_pose(index)
	_embed(anchor, rig.to_global(tip), &"hit")


func _embed(anchor: Node3D, point: Vector3, sound: StringName) -> void:
	lodged = true
	_elapsed = 0.0
	_attacker = null
	velocity = Vector3.ZERO
	_wake.queue_free()
	if _hiss:
		_hiss.queue_free()
	var pose := Transform3D(basis, point - basis.z * LENGTH)
	top_level = false
	reparent(anchor, false)
	global_transform = pose
	reset_physics_interpolation()
	ArrowAudio.play(self, sound)
	# Unloading the chunk or victim also removes its arrows immediately.
	var attachment := anchor if anchor is BoneAttachment3D else self
	get_tree().create_timer(LIFETIME, false).timeout.connect(attachment.queue_free)


## A short translucent afterimage keeps the fletching readable from a distance.
func _show_wake() -> void:
	if not _streak:
		var mesh := SurfaceTool.new()
		mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
		var front := Color(1.0, 0.88, 0.67, 0.32)
		for axis in [Vector3.UP, Vector3.RIGHT]:
			mesh.set_color(front)
			mesh.add_vertex(Vector3.BACK * 0.35 - axis * 0.023)
			mesh.add_vertex(Vector3.BACK * 0.35 + axis * 0.023)
			mesh.set_color(Color(front, 0.0))
			mesh.add_vertex(Vector3.FORWARD * 1.15)
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.cull_mode = BaseMaterial3D.CULL_DISABLED
		glow.vertex_color_use_as_albedo = true
		mesh.set_material(glow)
		_streak = mesh.commit()
	_wake = MeshInstance3D.new()
	_wake.mesh = _streak
	_wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wake)
