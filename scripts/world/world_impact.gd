class_name WorldImpact
extends RefCounted
## World-space impacts shared by spells, creatures and scripted events. Call
## from a physics tick with a node in the affected world. The attack owns its
## direct damage and resolves cover before any obstructing material is removed.

const Buildings := preload("res://scripts/city/city_destruction.gd")
const Debris := preload("res://scripts/world/blast_debris.gd")
const Flash := preload("res://scripts/world/blast_fx.gd")
const SURFACES := 1 | 2
const TERRAIN := &"blast_terrain"


## A low airburst reaches the ground with a smaller footprint. For a direct
## surface strike, pass the normal and collider to preserve wall and slope hits.
static func explode(host: Node3D, point: Vector3, radius := 4.0, fiery := false,
		source: Node3D = null, normal := Vector3.ZERO, collider: CollisionObject3D = null) -> void:
	if radius <= 0.0 or not host.is_inside_tree():
		return
	var scene := _scene(host)
	var contact := point
	var footprint := radius
	var material := &"air"
	_kick_debris(scene, point, radius)
	var collapsed := Buildings.blast(scene, point, radius)
	if collapsed:
		material = &"stone"
	else:
		if not collider or collider is CharacterBody3D:
			var hit := _floor(scene, point, radius * .55)
			if hit:
				contact = hit.position
				footprint *= 1.0 - point.distance_to(contact) / radius
				normal = hit.normal
				collider = hit.collider
			else:
				collider = null
		if collider:
			material = _excavate(scene, contact, footprint) if collider.collision_layer & 1 else &"stone"
	if material != &"air":
		Debris.erupt(scene, contact, Vector3.UP if normal.is_zero_approx() else normal, footprint, material)
	Flash.burst(scene, point, normal, radius, material, fiery and not submerged(scene, point))
	if collapsed or material in [&"earth", &"sand"]:
		BurningGround.settle(scene, contact, footprint, submerged)
	if fiery and material != &"air":
		# Re-probe the new collision, including ground exposed by a collapse.
		var floor_hit := _floor(scene, contact + normal * .08, radius)
		if floor_hit:
			ignite(scene, floor_hit.position, footprint * .66, 7.0, source)


static func ignite(host: Node3D, point: Vector3, radius := 2.5, duration := 7.0,
		source: Node3D = null) -> void:
	BurningGround.ignite(_scene(host), point, radius, duration, source, submerged)


static func extinguish(host: Node3D, point: Vector3, radius: float) -> void:
	BurningGround.extinguish(host, point, radius)


static func submerged(host: Node3D, point: Vector3) -> bool:
	for water: Node3D in host.get_tree().get_nodes_in_group(&"blast_water"):
		if water.get_world_3d() == host.get_world_3d() and point.y <= water.blast_water_level(point):
			return true
	return false


static func _excavate(host: Node3D, point: Vector3, radius: float) -> StringName:
	for land: Node3D in host.get_tree().get_nodes_in_group(TERRAIN):
		if land.get_world_3d() == host.get_world_3d() and land.excavate(point, radius):
			return land.blast_material(point) if land.has_method("blast_material") else &"earth"
	return &"stone"


static func _floor(host: Node3D, point: Vector3, reach: float) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * .12,
			point - Vector3.UP * reach, SURFACES)
	return host.get_world_3d().direct_space_state.intersect_ray(ray)


## Effects outlive the projectile, caster and streamed actors.
static func _scene(host: Node3D) -> Node3D:
	var scene := host.get_tree().current_scene as Node3D
	if scene and scene.is_ancestor_of(host) and scene.get_world_3d() == host.get_world_3d():
		return scene
	return host


static func _kick_debris(host: Node3D, point: Vector3, radius: float) -> void:
	for body: RigidBody3D in host.get_tree().get_nodes_in_group(&"blast_debris"):
		if body.get_world_3d() != host.get_world_3d():
			continue
		var offset := body.global_position - point
		var pressure := 1.0 - offset.length() / radius
		if pressure > 0.0:
			body.apply_central_impulse((offset.normalized() + Vector3.UP * .55) * pressure * minf(3.0, body.mass * 7.0))
