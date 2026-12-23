extends Node3D
## Optical-centre targeting for the playable Ocopton. The projected shapes
## have no collision and never reserve a seal or start a combat action.

const GROUND := preload("res://assets/shaders/magic/ocopton_aim.gdshader")
const FOCUS := preload("res://assets/shaders/magic/ocopton_focus.gdshader")
const WORLD := SpellDelivery.WORLD
const SOLID := WORLD | SpellDelivery.CHARACTERS

var point := Vector3.ZERO
var target: CharacterBody3D
var reason := ""

var _actor: Ocopton
var _camera: Camera3D
var _ray := PhysicsRayQueryParameters3D.new()
var _marks: Array[MeshInstance3D] = []
var _jewel := MeshInstance3D.new()


func setup(actor: Ocopton, camera: Camera3D) -> void:
	_actor = actor
	_camera = camera
	_ray.exclude = [actor.get_rid()]
	_ray.hit_from_inside = true
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var volume := BoxMesh.new()
	volume.size = Vector3.ONE
	volume.material = ShaderMaterial.new()
	volume.material.shader = GROUND
	for i in AptyneSummon.BOSS_LIMIT:
		var mark := MeshInstance3D.new()
		mark.mesh = volume
		mark.extra_cull_margin = MassWither.RADIUS + .4
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mark)
		_marks.append(mark)
	_jewel.mesh = QuadMesh.new()
	_jewel.mesh.material = ShaderMaterial.new()
	_jewel.mesh.material.shader = FOCUS
	_jewel.extra_cull_margin = 1.0
	_jewel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_jewel)
	clear()


func clear() -> void:
	target = null
	reason = ""
	for mark in _marks:
		mark.hide()
	_jewel.hide()


func _trace(start: Vector3, end: Vector3, mask := WORLD) -> Dictionary:
	if start.is_equal_approx(end):
		return {}
	_ray.from = start
	_ray.to = end
	_ray.collision_mask = mask
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func _mark(center: Vector3, radius: float, basis_at := Basis.IDENTITY,
		span := 0.0, height := .65, index := 0) -> void:
	var mark := _marks[index]
	mark.global_transform = Transform3D(basis_at, center)
	mark.set_instance_shader_parameter(&"bounds", Vector3(radius, span * .5, height))
	mark.show()


func _reject(hint: String) -> bool:
	target = null
	reason = hint
	return false


func update(id: StringName, reach: float) -> bool:
	clear()
	point = _actor.global_position
	if id == &"ward":
		_mark(point, OcoptonWard.RADII.x)
		return true
	var centre := _camera.get_viewport().get_visible_rect().get_center()
	var start := _camera.project_ray_origin(centre)
	var direction := _camera.project_ray_normal(centre)
	if id == &"summon_skeleton":
		var facing := direction.slide(Vector3.UP).normalized()
		point += facing * AptyneSummon.SPELL.cast_range
		var sites := _actor._summon.preview(_actor, facing, 1.0)
		if sites.is_empty():
			return _reject("No free summoning sites")
		for i in sites.size():
			_mark(sites[i], .78, Basis.IDENTITY, 0, .65, i)
		return true

	var end := start + direction * (reach + start.distance_to(point) + 1.0)
	var hit := _trace(start, end, SOLID)
	point = hit.get("position", end)
	var body := hit.get("collider") as CharacterBody3D
	if id in [Ocopton.CHAIN, Ocopton.SIPHON, &"bind"]:
		return _unit(id, body, reach)
	if id == &"fireball":
		return _fireball(body, hit, reach)
	return _ground(id, body, hit, reach)


func _unit(id: StringName, body: CharacterBody3D, reach: float) -> bool:
	var foe := body.get_node_or_null("Combatant") as Combatant if body else null
	if not foe or not foe.sheet or body.is_queued_for_deletion() or foe.action == &"death" \
			or not _actor.combatant.can_harm(foe):
		return _reject("Aim at an enemy")
	var chain := id == Ocopton.CHAIN
	var origin := _actor._spell_origin() if chain else _actor.model.to_global(AptyneSiphon.MEDALLION)
	var vital := RedDragon.vital_point(body)
	var distance := origin.distance_to(vital) if chain else _actor.global_position.distance_to(body.global_position)
	if distance > reach:
		return _reject("Out of range")
	if id == &"bind":
		point = body.global_position
		if not _strike(id):
			return false
	else:
		point = vital
		# The camera can see over a shoulder or around cover that blocks the palm.
		var blocker := _trace(origin, vital, SOLID)
		if blocker.get("collider") != body and (chain or not blocker.is_empty()):
			return _reject("Line of sight blocked")
		if chain and not _trace(_actor.global_position + Vector3.UP * 1.25, origin).is_empty():
			return _reject("Line of sight blocked")
		_mark(body.global_position, .65)
	target = body
	_jewel.global_position = vital + Vector3.UP * 1.13
	_jewel.show()
	return true


func _fireball(body: CharacterBody3D, hit: Dictionary, reach: float) -> bool:
	var origin := _actor._spell_origin()
	var distance := origin.distance_to(point)
	if distance < .1 or not _trace(_actor.global_position + Vector3.UP * 1.25, origin).is_empty():
		return _reject("Move clear of cover")
	var path := _trace(origin, point.move_toward(origin, .04), SOLID)
	if not path.is_empty() and path.collider != hit.get("collider"):
		return _reject("Line of sight blocked")
	if distance <= reach and (body or hit.get("normal", Vector3.ZERO).y > .5):
		_mark(body.global_position if body else point, SpellDelivery.FIRE_RADIUS)
	return true


func _ground(id: StringName, body: CharacterBody3D, hit: Dictionary, reach: float) -> bool:
	var feet := _actor.global_position
	if body:
		point = body.global_position
	if point.distance_to(feet) > reach:
		# A shallow camera pitch can put the horizon far beyond the cast.
		# Project back onto legal ground instead of moving the visible reticle
		# after confirmation. Account for hills in the final range check.
		for attempt in 3:
			point = feet + (point - feet).limit_length(reach - .03)
			hit = _trace(point + Vector3.UP * 1.5, point - Vector3.UP * 3.0)
			if hit.is_empty() or feet.distance_to(hit.position) <= reach:
				break
			# Falling terrain can push the projected point back outside
			# the cast sphere. Shorten the ray using the actual floor.
			point = hit.position
	elif body:
		hit = _trace(point + Vector3.UP * .8, point - Vector3.UP * 3.0)
	if hit.is_empty() or hit.normal.y < .75:
		return _reject("Aim at level ground")
	point = hit.position
	if feet.distance_to(point) > reach:
		return _reject("Out of range")
	if id in Ocopton.STRIKES:
		return _strike(id)
	if id == Ocopton.WITHER:
		if not MassWither._reachable(_actor, point):
			return _reject("Line of sight blocked")
		_mark(point, MassWither.RADIUS, Basis(Quaternion(Vector3.UP, hit.normal)), 0, MassWither.HALF_HEIGHT)
	else:
		var origin := _actor._spell_origin()
		if not _trace(feet + Vector3.UP * 1.25, origin).is_empty() \
				or not _trace(origin, point + Vector3.UP * .03).is_empty():
			return _reject("Line of sight blocked")
		_mark(point, SpellDelivery.STORM_RADIUS, Basis(Quaternion(Vector3.UP, hit.normal)))
	return true


func _strike(id: StringName) -> bool:
	var segment := _actor._tentacles.footprint(point, id)
	if segment.is_empty():
		return _reject("Line of sight blocked")
	var line := (segment[1] - segment[0]).slide(Vector3.UP)
	var axes := Basis.looking_at(line) if not line.is_zero_approx() else Basis.IDENTITY
	var center := (segment[0] + segment[1]) * .5 - OcoptonTentacles.REACH
	_mark(center, _actor._tentacles.width(id), axes, line.length(), 1.2)
	return true
