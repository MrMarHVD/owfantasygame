class_name BowHands
extends RefCounted
## One clock for the visible draw, string tension and physical arrow. Input
## only queues the loose. Advance after movement to fire from this tick's hand.

const NOCK := 0.52
const DRAW := 0.61
const FULL := NOCK + DRAW
const RECOVERY := 0.42
const SNAP := 0.30
const SPEED := 34.0
const DAMAGE := 260.0

var _actor: CharacterBody3D
var _fighter: Combatant
var _rig: Skeleton3D
var _pose: BowPose
var _audio: AudioStreamPlayer3D
var _time := 0.0
var _pulling := false
var _loose := false
var _recovery := 0.0
var _aim := Vector3.BACK

# Faction archers make the same press and release decisions as a player.
var _foe: CharacterBody3D
var _rng := RandomNumberGenerator.new()
var _side := 1.0
var _pause := 0.0
var _hold := 0.0
var _evade := 1.55
var _strafe := 0.0
var _pursuit := 0.0


func _init(actor: CharacterBody3D) -> void:
	_actor = actor
	_fighter = actor.combatant
	actor.animator.active = false
	_rig = actor.get_node("Model/Skeleton3D")
	_pose = BowPose.new(_rig)
	_aim = _rig.global_basis.z
	_audio = BowAudio.equip(actor)
	if _fighter.faction != &"":
		_rng.seed = actor.fighter_seed
		_side = -1.0 if _rng.randf() < 0.5 else 1.0
		_pause = _rng.randf_range(0.15, 0.43)


func drawing() -> bool:
	return _pulling


func power() -> float:
	return clampf((_time - NOCK) / DRAW, 0.0, 1.0) if _pulling else 0.0


func press() -> void:
	if _pulling or _time > 0.0 or _recovery > 0.0 or _fighter.action != &"ready":
		return
	# Faction archers always hold for a full shot. Waiting for the entire
	# cost prevents repeatedly drawing to exhaustion before release.
	var reserve := 190.0 if _fighter.faction != &"" else 90.0
	if _fighter.sheet.get_stat(&"stamina") < reserve:
		return
	_pulling = true


func release() -> void:
	# A tap still has to nock and partly draw the arrow.
	_loose = _pulling


func cancel() -> void:
	_time = minf(_time, FULL)
	_pulling = false
	_loose = false
	_audio.stop()


func sheathe() -> void:
	cancel()
	_audio.queue_free()
	_pose.sheathe()
	_actor.animator.active = true


func advance(delta: float) -> void:
	if _fighter.action != &"ready" or _actor.duel_over:
		cancel()
		_time = 0.0
		_recovery = 0.0
	if _fighter.action == &"death":
		return
	if _pulling and not _fighter.spend_draw(delta):
		cancel()
	_recovery = maxf(_recovery - delta, 0.0)
	var previous := _time
	if _pulling:
		_time = minf(_time + delta, FULL + 1.0)
	else:
		_time = maxf(0.0, _time - delta * 2.6)
	if previous < NOCK and _time >= NOCK:
		BowAudio.draw(_audio)
	if _pulling:
		_aim = _direction(_rig.global_position + Vector3.UP * 1.55)
	elif _recovery == 0.0 and _time == 0.0:
		_aim = _rig.global_basis.z

	var phase := &"ready"
	var progress := 0.0
	if _fighter.action in [&"dodge", &"hit"]:
		phase = _fighter.action
		progress = _fighter.elapsed / Combatant.DURATION[phase]
	elif _recovery > 0.0:
		phase = &"release"
		progress = 1.0 - _recovery / RECOVERY
	elif _time >= FULL:
		phase = &"hold"
	elif _time >= NOCK:
		phase = &"draw"
		progress = (_time - NOCK) / DRAW
	elif _time > 0.0:
		phase = &"nock"
		progress = _time / NOCK
	_update_pose(delta, phase, progress)

	if _loose and power() >= SNAP:
		var origin := _pose.nock_position()
		var velocity := _direction(origin) * _speed()
		if _fighter.faction != &"" and not _clear_arc(origin, velocity):
			cancel()
			_strafe = 0.55
			return
		ArrowFlight.launch(_actor, origin, velocity, DAMAGE * power())
		_aim = velocity.normalized()
		cancel()
		_time = 0.0
		_recovery = RECOVERY
		_update_pose(0.0, &"release", 0.0)


func _update_pose(delta: float, phase: StringName, progress: float) -> void:
	var local := _rig.global_basis.inverse()
	_pose.update(delta, local * _actor.get_real_velocity(), _actor.is_on_floor(),
			phase, progress, local * _aim)


func _speed() -> float:
	return lerpf(11.0, SPEED, maxf(SNAP, power()))


## Solve for time of flight to the moving target, allowing for gravity and
## for the tip starting one shaft length ahead of the nock.
static func intercept(offset: Vector3, motion: Vector3, speed: float) -> Vector3:
	var aim := offset
	var shaft_time := ArrowFlight.LENGTH / speed
	for i in 4:
		var travel := maxf(0.0, aim.length() / speed - shaft_time)
		# The tip also pitches down as flight bends the shaft's tangent.
		var drop := ArrowFlight.GRAVITY * travel * (0.5 * travel + shaft_time)
		aim = offset + motion * travel + Vector3.UP * drop
	return aim.normalized()


func _direction(origin: Vector3) -> Vector3:
	if _fighter.faction != &"":
		if not is_instance_valid(_foe):
			return _rig.global_basis.z
		var offset := _foe.global_position + Vector3.UP * 1.18 - origin
		return intercept(offset, _foe.get_real_velocity().slide(Vector3.UP), SPEED)
	var camera: Camera3D = _actor.camera
	var centre := camera.get_viewport().get_visible_rect().get_center()
	var start := camera.project_ray_origin(centre)
	var forward := camera.project_ray_normal(centre)
	var ray := PhysicsRayQueryParameters3D.create(start, start + forward * 100.0,
			1 | 2 | 4 | 8, [_actor.get_rid()])
	var hit := _actor.get_world_3d().direct_space_state.intersect_ray(ray)
	# Converge both camera modes at the reticle. Limit compensation on
	# distant terrain so a light draw still drops short at long range.
	if hit.is_empty():
		return forward
	var offset: Vector3 = hit.position - origin
	if offset.dot(forward) <= 0.1:
		return forward
	return intercept(offset.limit_length(32.0 * maxf(SNAP, power())), Vector3.ZERO, _speed())


## Sample the arc at commitment, then recheck at release in case an ally
## crossed the firing lane. Actual collision is handled by ArrowFlight.
func _clear_arc(origin: Vector3, velocity: Vector3) -> bool:
	if not is_instance_valid(_foe) or _foe.combatant.action == &"death":
		return false
	var distance := origin.distance_to(_foe.global_position + Vector3.UP * 1.18)
	var ray := PhysicsRayQueryParameters3D.create(origin, origin, 1 | 2 | 4 | 8, [_actor.get_rid()])
	ray.hit_from_inside = true
	var world := _actor.get_world_3d().direct_space_state
	for part in range(1, 5):
		var travel := distance * part / (4.0 * SPEED)
		ray.to = origin + velocity * travel + Vector3.DOWN * (0.5 * ArrowFlight.GRAVITY * travel * travel)
		var hit := world.intersect_ray(ray)
		if not hit.is_empty():
			return hit.collider == _foe
		ray.from = ray.to
	return true


func decide(foe: CharacterBody3D, delta: float) -> Vector3:
	_foe = foe
	_pause -= delta
	_evade -= delta
	_strafe -= delta
	if _fighter.action != &"ready":
		return Vector3.ZERO
	var offset := (foe.global_position - _actor.global_position).slide(Vector3.UP)
	var distance := offset.length()
	var forward := offset.normalized()
	var lateral := forward.cross(Vector3.UP) * _side
	var facing := _rig.global_basis.z.dot(forward)
	# Run obliquely between shots. On the draw, slow to a retreating step
	# and settle the shoulders for the loose. A close rush can pin the feet.
	# Stay with the line when the enemy is occupied elsewhere. Only yield
	# extra ground to a pursuer, and slow down as reserves run low.
	var closing := foe.get_real_velocity().dot(-forward)
	_pursuit = 1.0 if closing > 1.7 else maxf(0.0, _pursuit - delta)
	var desired := lerpf(10.0, 16.0, _pursuit)
	var room := smoothstep(2.4, 5.6, distance) * smoothstep(100, 335, _fighter.sheet.get_stat(&"stamina"))
	var pressure := 1.0 - smoothstep(desired - 5.0, desired + 1.0, distance)
	var threat: Combatant = foe.combatant
	var danger := distance < 3.9 and threat.winding_up() and threat.elapsed > 0.15
	if danger and _evade <= 0.0 and power() < 0.7 and _fighter.sheet.get_stat(&"stamina") > 440.0:
		if _fighter.request_dodge(lateral - forward):
			cancel()
			_evade = _rng.randf_range(3.0, 5.0)
			return Vector3.ZERO
	if _pulling:
		var rushed := distance < 5.0 or closing > 4.0
		if _time >= FULL + (0.0 if rushed else _hold) and facing > 0.91:
			release()
			_pause = RECOVERY + _rng.randf_range(0.32, 0.64)
			_side *= -1.0
		elif _time > FULL + 0.75:
			cancel()
		var pace := lerpf(2.12, 1.05, power()) * pressure
		return -forward * pace * room + lateral * 0.64 * (1.0 - power())

	if _pause <= 0.0 and facing > 0.94 and distance <= FighterSenses.SIGHT:
		var origin := _actor.global_position + Vector3.UP * 1.55
		if _clear_arc(origin, _direction(origin) * SPEED):
			press()
			_hold = _rng.randf_range(0.10, 0.32)
		else:
			_strafe = 0.58
		_pause = 0.23
	var radial := clampf((distance - desired) * 0.8, -3.1, 3.6) * lerpf(0.35, 1.0, room)
	return forward * radial + lateral * (2.9 if _strafe > 0.0 else 1.35)
