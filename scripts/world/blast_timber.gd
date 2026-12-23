extends RefCounted
## Trunk contact is measured along the planted axis, including lean. Split
## the actual procedural wood, retaining bark, wind and crown textures.
const Debris := preload("res://scripts/world/blast_debris.gd")
const GROUP := &"blast_timber"
const MAX_CROWNS := 10


## A high strike can leave a lower, rooted stem. A later hit can remove it.
class Stump extends StaticBody3D:
	var foot: Vector3
	var girth: float
	var tint: Color

	func blast(point: Vector3, radius: float) -> bool:
		var nearest := Geometry3D.get_closest_point_to_segment(point, foot, 2.0 * global_position - foot)
		if point.distance_squared_to(nearest) > (radius + girth) ** 2 or is_queued_for_deletion():
			return false
		Debris.erupt(get_parent(), nearest, Vector3.UP, radius, &"wood", tint, 8)
		collision_layer = 0
		hide()
		queue_free()
		return true


static func strike(host: Node3D, pose: Transform3D, tree: Dictionary,
		point: Vector3, radius: float) -> bool:
	var axis := pose.basis.y.normalized()
	var size := pose.basis.y.length()
	var height: float = tree.height * size
	var girth: float = tree.trunk_radius * size
	var along := clampf((point - pose.origin).dot(axis), 0.0, height * .62)
	var hit := pose.origin + axis * along
	var distance := hit.distance_to(point)
	if distance > radius + girth or radius <= 0:
		return false
	var mesh: Mesh = tree.woods_near
	var bark: Color = mesh.surface_get_material(0).get_shader_parameter("tint")
	var tint: Variant = mesh.surface_get_material(1).get_shader_parameter("tint")
	var leaves: Color = tint if tint is Color else Color(.57, .68, .29)
	var wood := bark * Color("bf9269")
	var direction := (hit - point).slide(Vector3.UP).normalized()
	if direction.is_zero_approx():
		direction = pose.basis.x.slide(Vector3.UP).normalized()
	var force := clampf((radius + girth - distance) / (radius + girth), .08, 1.0)
	var lift := (direction + Vector3.UP * .62).normalized()
	Debris.erupt(host, hit, lift, radius, &"wood", wood, roundi(5 + 10 * force))
	# A thin graze strips bark but the central fibres still carry the crown.
	if distance > radius + .25 * girth or radius < .68 * girth:
		return false
	var reach := sqrt(maxf(0.0, radius * radius - distance * distance))
	var lower := maxf(0, along - reach)
	var upper := clampf(along + minf(.48 * reach, 1.6), size * .48, height * .64)
	# Reuse the crown mesh for the common low cuts. Keep at most one
	# additional crown per species, regardless of how many blasts hit it.
	var trunk: CutTrunk = tree.get("blast_trunk")
	if not trunk or upper / size > 2.0:
		trunk = CutTrunk.new({"near": mesh, "trunk_radius": tree.trunk_radius,
				"trunk_stride": tree.trunk_stride}, upper / size)
		if upper / size <= 2.0:
			tree.blast_trunk = trunk
	var cuts := [pose.basis.inverse() * direction * size, Vector3.LEFT * .46]
	if lower > .32 * size:
		var stump := Stump.new()
		stump.girth = girth
		stump.foot = pose.origin
		stump.tint = wood
		stump.collision_layer = 2
		stump.collision_mask = 0
		stump.top_level = true
		stump.transform = Transform3D(pose.basis.orthonormalized(), pose.origin + axis * lower * .5)
		_shape(stump, lower, girth * .9, 0.0)
		_piece(stump, trunk.section(lower / size, cuts, false), size, lower * .5)
		host.add_child(stump)
		stump.add_to_group(&"blast_forest")
	_fall(host, pose, trunk, cuts, upper, height, girth, direction, force, tree.crown_radius * size)
	var branch := pose.origin + axis * maxf(.53 * height, upper)
	Debris.erupt(host, branch, lift, radius, &"foliage", leaves * Color("aaca79"), 9)
	return true


static func _fall(host: Node3D, pose: Transform3D, trunk: CutTrunk, cuts: Array, upper: float,
		height: float, girth: float, direction: Vector3, force: float, spread: float) -> void:
	var live := host.get_tree().get_nodes_in_group(GROUP)
	if live.size() >= MAX_CROWNS:
		live[0].remove_from_group(GROUP)
		live[0].queue_free()
	var size := pose.basis.y.length()
	var length := height - upper
	var center := upper + length * .48
	var body := RigidBody3D.new()
	body.name = "BrokenTree"
	body.top_level = true
	body.transform = Transform3D(pose.basis.orthonormalized(), pose.origin + pose.basis.y.normalized() * center)
	body.collision_layer = 0
	body.collision_mask = 3
	body.mass = clampf(390 * PI * girth * girth * length, 10, 1200)
	body.linear_damp = .22
	body.angular_damp = .26
	body.linear_velocity = direction * (1.4 + 3.5 * force) + Vector3.UP * (1.0 + force)
	body.angular_velocity = Vector3.UP.cross(direction) * (1.05 + .64 * force) + Vector3.UP * .29
	# The bole contacts the ground first. A compressible canopy is represented
	# by a much smaller collision core, so the outer boughs settle into soil.
	_shape(body, length * .87, girth * .77, upper + length * .435 - center)
	var crown := CollisionShape3D.new()
	var core := SphereShape3D.new()
	core.radius = clampf(spread * .32, girth, .25 * length)
	crown.shape = core
	crown.position.y = .24 * length
	body.add_child(crown)
	_piece(body, trunk.section(upper / size, cuts, true), size, center)
	_piece(body, trunk.crown, size, center)
	host.add_child(body)
	body.add_to_group(GROUP)
	var fade := body.create_tween()
	fade.tween_interval(7.0)
	fade.tween_method(_fade.bind(body), 0.0, 1.0, .85)
	fade.tween_callback(body.queue_free)


static func _fade(amount: float, body: RigidBody3D) -> void:
	var start := -amount * 10000.0
	for child in body.get_children():
		if child is MeshInstance3D:
			child.set_instance_shader_parameter("lod_fade_range", Vector4(-2,-1,start,start + 10000.0))


static func _shape(body: PhysicsBody3D, height: float, radius: float, offset: float) -> void:
	var part := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = height
	part.shape = cylinder
	part.position.y = offset
	body.add_child(part)


static func _piece(body: PhysicsBody3D, mesh: Mesh, size: float, center: float) -> void:
	var model := MeshInstance3D.new()
	model.mesh = mesh
	model.scale = Vector3.ONE * size
	model.position.y = -center
	model.visibility_range_end = 185
	model.set_instance_shader_parameter("lod_fade_range", Vector4(-2,-1,155,180))
	body.add_child(model)
