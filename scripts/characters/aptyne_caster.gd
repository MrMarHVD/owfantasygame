class_name AptyneCaster
extends Aptyne
## A hovering Oreum caster. Use the faction fighters' awareness, damage and
## reactions, but channel through the medallion instead of a weapon socket.

const HEALTH := 600.0
const ORIGIN := AptyneCues.FOCUS
const SIPHON := &"siphon"
const STORM := &"ice_storm"
const LANCE := &"spark_lance"
const FIRE := &"fireball"
const DISSOLVE_TIME := 1.65

var faction: StringName = &"skeleton"
var is_mage := true
var fighter_seed: int
var combatant := Combatant.new()
var target: CharacterBody3D

var _senses := FighterSenses.new()
var _rng := RandomNumberGenerator.new()
var _cues := AptyneCues.new()
var _siphon := AptyneSiphon.new()
var _cast: SpellDef
var _last: StringName
var _wait := 0.0
var _side := 1.0
var _cooldowns: Dictionary[StringName, float] = {}
var _aim := Vector3.ZERO


func _ready() -> void:
	super._ready()
	fighter_seed = appearance_seed
	_rng.seed = fighter_seed
	var sheet := CharacterSheet.new()
	sheet.name = "CharacterSheet"
	add_child(sheet)
	sheet.stats.set_base_value(&"max_hp", HEALTH)
	sheet.stats.set_base_value(&"mana_regen", SpellHands.MANA_REGEN)
	combatant.name = "Combatant"
	combatant.faction = faction
	add_child(combatant)
	combatant.setup(sheet)
	combatant.struck.connect(_on_struck)
	model.add_child(_cues)
	_senses.setup(self)


func _on_struck(attacker: Combatant, _point: Vector3, _direction: Vector3,
		_kind: StringName, _damage: float) -> void:
	if attacker and attacker.get_parent() is CharacterBody3D:
		_senses.hurt_by(attacker.get_parent())


func _physics_process(delta: float) -> void:
	if combatant.action == &"death":
		if death_progress == 0.0:
			_interrupt()
			_cues.die()
			collision_layer = 0
			collision_mask = 0
		death_progress = minf(1.0, death_progress + delta / DISSOLVE_TIME)
		if death_progress >= 1.0:
			queue_free()
		return

	cast_release = move_toward(cast_release, 0.0, delta / SpellHands.RECOVERY)
	for id in _cooldowns:
		_cooldowns[id] = maxf(0.0, _cooldowns[id] - delta)
	_wait -= delta
	var visible_foe := _senses.update(delta)
	if visible_foe != target:
		_interrupt()
		target = visible_foe
		_side = -1.0 if _rng.randf() < 0.5 else 1.0
		_wait = maxf(_wait, _rng.randf_range(0.4, 0.72))

	var motion := Vector3.ZERO
	if combatant.action != &"ready" or not is_on_floor():
		_interrupt()
	elif target or _senses.searching:
		var point := target.global_position if target else _senses.last_known
		var offset := (point - global_position).slide(Vector3.UP)
		var bearing := atan2(offset.x, offset.z)
		rotation.y = rotate_toward(rotation.y, bearing, delta * 4.25)
		if target:
			motion = _engage(offset.normalized(), offset.length(), delta)
		elif offset.length() > 0.65:
			motion = offset.limit_length(2.2)
	else:
		_interrupt()

	combatant.advance(delta, is_on_floor())
	motion *= combatant.sheet.get_stat(&"move_speed")
	var horizontal := velocity.slide(Vector3.UP).move_toward(motion, delta * 13.0)
	if not horizontal.is_zero_approx():
		var ahead := global_position + horizontal.normalized() * 0.36
		if WorldGen.get_water_level(ahead.x, ahead.z) != -INF:
			horizontal = Vector3.ZERO
	velocity = horizontal + Vector3.UP * velocity.y + get_gravity() * delta
	move_and_slide()


func _engage(forward: Vector3, distance: float, delta: float) -> Vector3:
	var silenced := combatant.sheet.tags.has_tag(&"state.silenced")
	if silenced:
		_interrupt()
	if _siphon.active:
		if _siphon.advance(delta):
			cast_charge = _siphon.charge()
		else:
			_end_siphon()
		return Vector3.ZERO
	if _cast:
		_channel(delta)
		return Vector3.ZERO
	if cast_release > 0.0:
		return Vector3.ZERO
	if not silenced and _wait <= 0.0 and global_basis.z.dot(forward) > 0.94:
		if _can_drain(forward, distance) and _siphon.begin(self, target.combatant):
			cast_charge = _siphon.charge()
			return Vector3.ZERO
		_cast = _select_spell(distance)
		if _cast:
			SpellAudio.cast(self, _cast.id)
			_channel(delta)
			return Vector3.ZERO
		_wait = 0.2

	# Hold a mid-range orbit. Long windups and a slow retreat let a melee
	# fighter close the distance. Reverse the orbit if pinned against a wall.
	if is_on_wall():
		_side = signf(get_wall_normal().dot(forward.cross(Vector3.UP)))
	var radial := clampf((distance - 10.5) * 0.72, -1.2, 3.25)
	return forward * radial + forward.cross(Vector3.UP) * _side * 1.05


## The caster must hold still. Avoid starting a tether when a melee foe
## can reach the caster before the first pulse.
func _can_drain(forward: Vector3, distance: float) -> bool:
	if distance > AptyneSiphon.RANGE or _cooldowns.get(SIPHON, 0.0) > 0.0:
		return false
	if combatant.sheet.stats.get_fraction(&"hp") >= 0.8:
		return false
	var closing := maxf(0.0, -target.get_real_velocity().dot(forward))
	var first_pulse := AptyneSiphon.WINDUP + AptyneSiphon.INTERVAL
	return distance - closing * first_pulse > 2.2 or target.combatant.weapon_kind == &"bow"


func _select_spell(distance: float) -> SpellDef:
	var choices: Array[StringName] = []
	if distance < 8.5 and not target.combatant.sheet.tags.has_tag(&"chilled"):
		choices.append(STORM)
	if distance >= 14.0 or _last == FIRE:
		choices.append(LANCE)
	choices.append(FIRE)
	if distance >= 8.5:
		choices.append(STORM)
	for id in choices:
		var spell := combatant.sheet.database.get_spell(id)
		if _cooldowns.get(id, 0.0) > 0.0 or distance > spell.cast_range:
			continue
		if combatant.sheet.get_stat(&"mana") < spell.costs[&"mana"]:
			continue
		if id == FIRE and not _clear_shot(model.to_global(ORIGIN), _predict(spell)):
			continue
		return spell
	return null


func _predict(spell: SpellDef) -> Vector3:
	var point := target.global_position + Vector3.UP * 1.1
	var travel := 0.0
	if spell.id == FIRE:
		travel = minf(0.65, model.to_global(ORIGIN).distance_to(point) / SpellDelivery.FIRE_SPEED)
	elif spell.id == STORM:
		travel = 0.3
	return point + target.get_real_velocity().slide(Vector3.UP) * travel


func _clear_shot(origin: Vector3, point: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(origin, point, 1 | 2 | 4 | 8, [get_rid()])
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit.collider == target


func _channel(delta: float) -> void:
	# The lance strikes instantly. Commit to the line before release so a
	# lateral dodge can evade it, even at long range.
	if _cast.id != LANCE or cast_charge < 0.72:
		_aim = _predict(_cast)
	cast_charge = minf(1.0, cast_charge + delta / _cast.cast_time)
	_cues.charge(_cast.id, cast_charge)
	if cast_charge < 1.0:
		return
	var origin := model.to_global(ORIGIN)
	if (_cast.id == FIRE and not _clear_shot(origin, _aim)) or not SpellRules.pay(combatant.sheet, _cast):
		_interrupt()
		return
	_cues.release()
	SpellDelivery.launch(self, _cast, origin, _aim)
	_last = _cast.id
	# The field should have time to thaw and the lance cannot be chained.
	var interval := 7.0 if _last == STORM else (5.0 if _last == LANCE else 0.0)
	_cooldowns[_last] = maxf(interval, _cast.cooldown)
	_side *= -1.0
	_wait = _rng.randf_range(1.98, 2.55)
	cast_charge = 0.0
	cast_release = 1.0
	_cast = null


func _end_siphon() -> void:
	_cooldowns[SIPHON] = AptyneSiphon.COOLDOWN
	_wait = maxf(_wait, 0.75)
	cast_charge = 0.0


func _interrupt() -> void:
	if _siphon.active:
		_siphon.cancel()
		_end_siphon()
	if _cast:
		SpellAudio.cancel(self)
		_cues.cancel()
		cast_charge = 0.0
		_cast = null
		_wait = maxf(_wait, 0.4)
