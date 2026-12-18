class_name GarmentPhysics
extends SpringBoneSimulator3D
## Spring-bone simulation of a garment's chains (skirt tabs, cape columns), with
## collision against body capsules and an air force from world wind and the
## wearer's own motion. Created by GarmentEquipper; a child of the Skeleton3D.
##
## Trailing behind a moving wearer comes mostly from the chains' own inertia/drag
## (steady trail angle ~ atan(drag * speed / gravity), independent of frame rate);
## on top, air force = (wind velocity - MOTION_AIR * wearer velocity) * AIR_DRAG, so a
## tail wind pushes a cape forward and a head wind lifts it. Each chain also gets its
## own flutter (phase-shifted turbulence) through its gravity vector, so a cape
## ripples instead of moving as one board.

## Force per m/s of relative air speed.
const AIR_DRAG := 0.12
## Share of the wearer's own velocity felt as head wind (the rest is chain inertia).
const MOTION_AIR := 0.25
## Upper bound for the air force so a teleport or a huge fall can't blow chains out.
const MAX_AIR_FORCE := 6.0
## Smoothing rate (1/s) of the measured wearer velocity.
const VELOCITY_SMOOTHING := 12.0
const GRAVITY := 9.8

var garment: GarmentDef
## The garment's SPRING chains (KINEMATIC ones are left to GarmentDeflector), in setting order.
var _spring_chains: Array[GarmentChain] = []
var _center := Node3D.new()
var _step := Vector3.ZERO
var _previous_position := Vector3.ZERO
var _velocity := Vector3.ZERO
var _has_previous := false
var _time := 0.0
## Collision nodes borrowed from garments worn underneath (see set_layer_colliders).
var _layer_collision_nodes: Array[SpringBoneCollision3D] = []


func setup(garment_def: GarmentDef) -> void:
	garment = garment_def
	_center.name = "MotionCenter"
	_center.top_level = true
	add_child(_center)
	name = "%sPhysics" % String(garment.garment_id).to_pascal_case()
	for collider in garment.colliders:
		add_child(_make_collision(collider))
	for chain in garment.chains:
		if chain.mode == GarmentChain.Mode.SPRING:
			_spring_chains.append(chain)
	setting_count = _spring_chains.size()
	for index in _spring_chains.size():
		var chain: GarmentChain = _spring_chains[index]
		set_root_bone_name(index, chain.root_bone)
		set_center_from(index, CENTER_FROM_NODE)
		set_center_node(index, ^"MotionCenter")
		set_end_bone_name(index, chain.end_bone)
		set_extend_end_bone(index, true)
		set_end_bone_direction(index, BONE_DIRECTION_PLUS_Y)
		set_end_bone_length(index, chain.end_length)
		set_radius(index, chain.radius)
		set_stiffness(index, chain.stiffness)
		set_drag(index, chain.drag)
		set_gravity(index, chain.gravity)
		set_gravity_direction(index, Vector3.DOWN)
		set_enable_all_child_collisions(index, false)
	_assign_collisions()


## Colliders of garments worn underneath (their GarmentDef.layer_colliders, e.g. the
## tunic's skirt tabs under a cape): every chain of this garment also collides with them.
func set_layer_colliders(colliders: Array[GarmentCollider]) -> void:
	for node in _layer_collision_nodes:
		node.queue_free()
		remove_child(node)
	_layer_collision_nodes.clear()
	var skeleton := get_skeleton()
	for collider in colliders:
		if skeleton != null and skeleton.find_bone(collider.bone) == -1:
			continue
		var node := _make_collision(collider)
		node.name = "Layer_" + String(collider.collider_name)
		add_child(node)
		_layer_collision_nodes.append(node)
	_assign_collisions()


func _assign_collisions() -> void:
	for index in _spring_chains.size():
		var chain: GarmentChain = _spring_chains[index]
		var paths: Array[NodePath] = []
		for collider_name in chain.collider_names:
			paths.append(NodePath(collider_name))
		for node in _layer_collision_nodes:
			paths.append(NodePath(node.name))
		set_collision_count(index, paths.size())
		for collider_index in paths.size():
			set_collision_path(index, collider_index, paths[collider_index])


func _make_collision(collider: GarmentCollider) -> SpringBoneCollision3D:
	var shape: SpringBoneCollision3D
	if collider.height > 0.0:
		var capsule := SpringBoneCollisionCapsule3D.new()
		capsule.radius = collider.radius
		capsule.height = collider.height
		shape = capsule
	else:
		var sphere := SpringBoneCollisionSphere3D.new()
		sphere.radius = collider.radius
		shape = sphere
	shape.name = String(collider.collider_name)
	shape.bone_name = collider.bone
	shape.position_offset = collider.position_offset
	shape.rotation_offset = collider.rotation_offset
	return shape


func _physics_process(delta: float) -> void:
	var skeleton := get_skeleton()
	if not active or not skeleton or delta <= 0.0:
		return
	var origin := skeleton.global_position
	if _has_previous:
		_step = origin - _previous_position
		if _step.length() > 30.0 * delta:
			# Never extrapolate a teleport or feed it into the wind response.
			reset_motion()
		else:
			_velocity = _velocity.lerp(_step / delta, 1.0 - exp(-VELOCITY_SMOOTHING * delta))
	_previous_position = origin
	_has_previous = true


func _process(delta: float) -> void:
	if garment == null or delta <= 0.0 or not active:
		return
	_time += delta
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	# Spring bones run every rendered frame, but the wearer moves in discrete
	# physics steps. Offset the simulation origin by the missing fraction of
	# a step so the hem does not alternate between trailing and catching up.
	_center.position = -_step * Engine.get_physics_interpolation_fraction()
	var origin := skeleton.global_position - _center.position

	var air := GarmentWind.velocity_at(origin, _time) - _velocity * MOTION_AIR
	var force := air * AIR_DRAG * garment.wind_response
	if force.length() > MAX_AIR_FORCE:
		force = force.normalized() * MAX_AIR_FORCE
	external_force = force

	# Per-chain flutter: turbulence phase-shifted along the garment, strongest across
	# the airflow. Applied through each chain's gravity vector.
	var air_speed := air.length()
	var across := Vector3.UP.cross(air).normalized() if air_speed > 0.01 else Vector3.ZERO
	for index in _spring_chains.size():
		var chain: GarmentChain = _spring_chains[index]
		var phase := float(index) * 1.7
		var flutter := (sin(_time * 6.3 + phase) * 0.6 + sin(_time * 9.7 + phase * 1.9) * 0.4) * minf(air_speed, 8.0) * 0.06
		var lift := sin(_time * 4.1 + phase * 0.8) * minf(air_speed, 8.0) * 0.03
		var pull := Vector3.DOWN * chain.gravity * GRAVITY + (across * flutter + air.normalized() * lift) * chain.wind_factor * garment.wind_response
		set_gravity(index, pull.length() / GRAVITY)
		set_gravity_direction(index, pull.normalized() if pull.length() > 0.0001 else Vector3.DOWN)


## Clears velocities (call after teleporting the wearer).
func reset_motion() -> void:
	_step = Vector3.ZERO
	_center.position = Vector3.ZERO
	_has_previous = false
	_velocity = Vector3.ZERO
	reset()
