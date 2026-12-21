class_name MageHands
extends SpellHands
## Use the same hand, pose, cast timing and costs as the player. A mage
## watches its opponent and moves for a clear shot instead of using a camera.

const FIRE := &"fireball"
var _rng := RandomNumberGenerator.new()
var _side := 1.0
var _wait := 0.0
var _strafe := 0.0
var _evade := 1.4


func _init(actor: CharacterBody3D, bag: PlayerInventory) -> void:
	super(actor, bag)
	_animator.active = false
	_rng.seed = actor.fighter_seed
	equip(FIRE, true)


## Preserve the final wrist pose for the ragdoll instead of returning to idle.
func extinguish() -> void:
	cancel_input()
	_remove(true)


func retarget() -> void:
	# Lose the windup on a broken sightline, but finish an existing throw.
	if _hands[true].winding_up():
		_interrupt()
	_wait = _rng.randf_range(0.34, 0.70)
	_side = -1.0 if _rng.randf() < 0.5 else 1.0


func decide(foe: CharacterBody3D, delta: float) -> Vector3:
	_wait -= delta
	_evade -= delta
	_strafe -= delta
	var fighter: Combatant = _player.combatant
	if fighter.action != &"ready":
		return Vector3.ZERO
	var offset := (foe.global_position - _player.global_position).slide(Vector3.UP)
	var distance := offset.length()
	var forward := offset.normalized()
	var lateral := forward.cross(Vector3.UP) * _side
	var facing: float = _player.model.global_basis.z.dot(forward)
	if casting():
		# Plant the feet for the throw. A rush can catch a committed mage.
		return Vector3.ZERO

	if distance < 2.5 and _evade <= 0 and facing > 0.5:
		if fighter.request_dodge(lateral - forward):
			_evade = _rng.randf_range(3.8, 5.0)
			_side *= -1.0
			return Vector3.ZERO
	var definition := _sheet.database.get_spell(FIRE)
	if _wait <= 0 and facing > 0.92 and cooldown(FIRE) <= 0 and distance <= definition.cast_range \
			and not _sheet.tags.has_tag(&"state.silenced") and _sheet.get_stat(&"mana") >= definition.costs[&"mana"]:
		var origin := _animator.spell_socket(true).global_position
		if _aim_point(origin, definition.cast_range).is_finite():
			press(true)
			# Leave room for a melee opponent to close between casts.
			_wait = _rng.randf_range(2.38, 3.10)
			_side *= -1.0
			return Vector3.ZERO
		_strafe = 0.50
		_wait = 0.17
	var radial := clampf((distance - 11.0) * 0.72, -1.15, 3.6)
	return forward * radial + lateral * (2.8 if _strafe > 0 else 0.8)


## Predict a short intercept from observed motion. A long-range dodge or
## reversal after release can still evade this projectile.
func _aim_point(origin: Vector3, _reach: float) -> Vector3:
	var foe: CharacterBody3D = _player.target
	if not is_instance_valid(foe) or foe.combatant.action == &"death":
		return Vector3.INF
	var chest := foe.global_position + Vector3.UP * 1.1
	var travel := origin.distance_to(chest) / SpellDelivery.FIRE_SPEED
	var velocity := foe.get_real_velocity().slide(Vector3.UP)
	var aim := chest + velocity * minf(travel, 0.65)
	var ray := PhysicsRayQueryParameters3D.create(origin, aim, 1 | 2 | 4 | 8, [_player.get_rid()])
	ray.hit_from_inside = true
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and hit.collider != foe:
		return Vector3.INF
	return aim
