class_name WorldImpact
extends RefCounted
## World-space impacts shared by spells, creatures and scripted events. Call
## from a physics tick with a node in the affected world. The attack owns its
## direct damage and resolves cover before any obstructing material is removed.

const Props := preload("res://scripts/world/blast_props.gd")
const Buildings := preload("res://scripts/city/city_destruction.gd")
const Debris := preload("res://scripts/world/blast_debris.gd")
const Flash := preload("res://scripts/world/blast_fx.gd")
const SURFACES := 1 | 2
const TERRAIN := &"blast_terrain"


## Fireball supplies heat and light without transferring destructive pressure.
static func fire(host: Node3D, point: Vector3, source: Node3D, normal: Vector3) -> void:
	var scene := _scene(host)
	SpellAudio.impact(scene, &"fireball", point)
	if submerged(scene, point):
		return
	var burst := FireballFX.burst(normal, 2.2)
	burst.top_level = true
	burst.position = point
	scene.add_child(burst)
	var hit := _floor(scene, point + normal * .08, 2.2)
	if hit:
		ignite(scene, hit.position, 2.64, 7.0, source)


## Dispatch one sphere to every intersecting system. The contact determines
## the flash and dust, never which other surfaces are eligible for damage.
static func explode(host: Node3D, point: Vector3, radius := 4.0, fiery := false,
		source: Node3D = null, normal := Vector3.ZERO, collider: CollisionObject3D = null) -> void:
	if radius <= 0.0 or not host.is_inside_tree():
		return
	var scene := _scene(host)
	var space := scene.get_world_3d()
	var tree := scene.get_tree()
	var axis := Vector3.UP if normal.is_zero_approx() else normal.normalized()
	var ground := _floor(scene, point, radius, 1)
	var wet := submerged(scene, point)
	var material := &"air"
	var tint := Color.TRANSPARENT
	var struck := collider != null and not collider is CharacterBody3D
	if struck:
		material = &"stone"
		if collider.get_parent() is MeshInstance3D:
			tint = Debris.sample_color(collider.get_parent(), point)
	_kick_debris(scene, point, radius)
	var props := Props.new()
	props.strike(scene, point, radius)
	if props.material != &"":
		material = props.material
		tint = props.tint

	# A tree needs its original root position to choose the break height.
	for forest: Node3D in tree.get_nodes_in_group(&"blast_forest"):
		if forest.get_world_3d() == space and forest.blast(point, radius):
			material = forest.last_blast_material if "last_blast_material" in forest else &"wood"
	var building := {}
	if Buildings.blast(scene, point, radius, building):
		material = building.get("material", &"stone")
		tint = building.get("tint", Color.TRANSPARENT)
		Debris.erupt(scene, point, axis, radius, material, tint, 7)
	for structure: Node3D in tree.get_nodes_in_group(&"blast_structure"):
		if structure.get_world_3d() == space and structure.blast(point, radius, normal):
			material = structure.last_blast_material if "last_blast_material" in structure else &"stone"
			if "last_blast_tint" in structure:
				tint = structure.last_blast_tint

	# A high strike must not excavate a full-radius shadow beneath it. A
	# grazing sphere has a narrow section and very little penetration.
	if ground:
		var gap := point.distance_to(ground.position)
		var footprint := minf(sqrt(maxf(0.0, radius * radius - gap * gap)), (radius - gap) / .33)
		var surface := _excavate(scene, ground.position, footprint)
		if surface != &"":
			Debris.erupt(scene, ground.position, ground.normal, footprint, surface)
			if gap < .08 or material == &"air":
				material = surface
				tint = Color.TRANSPARENT
				axis = ground.normal
	if wet:
		material = &"water"
		tint = Color.TRANSPARENT
		axis = Vector3.UP
		Debris.erupt(scene, point, axis, radius, material)
	Flash.burst(scene, point, axis, radius, material, fiery and not wet, tint)
	SpellAudio.impact(scene, &"explosion", point)
	BurningGround.settle(scene, point, radius, submerged)
	if fiery and not wet:
		var hit := _floor(scene, point + normal * .08, radius)
		if hit:
			ignite(scene, hit.position, radius * .66, 7.0, source)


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
	var material := &""
	if radius <= .01:
		return material
	for land: Node3D in host.get_tree().get_nodes_in_group(TERRAIN):
		if land.get_world_3d() == host.get_world_3d() and land.excavate(point, radius):
			material = land.blast_material(point) if land.has_method("blast_material") else &"earth"
	return material


static func _floor(host: Node3D, point: Vector3, reach: float, mask := SURFACES) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * .12,
			point - Vector3.UP * reach, mask)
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
