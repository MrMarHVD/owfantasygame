extends DenRoutine
## A single scholar tends three stations in the same vault. Keep the routine
## world-aligned so its motion and facing vectors support any room rotation.

var _complex: Node3D
var _previous: Vector3


func station(caster: AptyneCaster, study: Node3D, seats: Array, first_task: int, site_seed: int) -> void:
	_complex = study.get_parent().get_parent() as Node3D
	_rooms = [study.global_transform]
	_seats = seats
	_rng.seed = site_seed
	var member := _assign(caster, 0)
	_work(member, first_task)
	_place(member, caster)
	_previous = caster.global_position


func motion(actor: CharacterBody3D, delta: float) -> Vector3:
	# Combat can interrupt a walk as well as a sitting. Discard stale
	# waypoints when the caster has fought its way out of the aisle.
	var member := _residents[actor]
	if actor.global_position.distance_to(_previous) > 0.5:
		member.path.clear()
		member.stand_up = 0.0
	_previous = actor.global_position
	return super.motion(actor, delta)


func _return_to_work(member: Resident, here: Vector3, _seat: Vector3) -> void:
	var local := _rooms[0].affine_inverse() * here
	var plan := _complex.get("plan") as CatacombPlan if _complex else null
	if maxf(absf(local.x), absf(local.z)) > CatacombPlan.HALF_ROOM and plan:
		var path := plan.return_path(_complex.to_local(here),
				_complex.to_local(_rooms[0].origin))
		for point in path:
			member.path.append(_complex.to_global(point))
	elif absf(local.z) > 3.0 and absf(local.x) < 4.8:
		# Behind the bench, clear its end into the central aisle first.
		member.path.append(_rooms[0] * Vector3(0, 0, local.z))
		member.path.append(_rooms[0].origin)
	else:
		member.path.append(_rooms[0] * Vector3(local.x, 0, 0.3))
	_work(member, member.seat)
