class_name AptyneCaster
extends Aptyne
## A hovering Oreum caster. Use the faction fighters' awareness, damage and
## reactions while channelling through the hands and medallion.

const HEALTH := 1650.0
const MANA := 1000.0
const SPELL_POWER := 1.2
const STORM_PRIORITY_RANGE := 7.6
const ORIGIN := AptyneCues.FOCUS
const SIPHON := &"siphon"
const STORM := &"ice_storm"
const LANCE := &"spark_lance"
const BOLT := &"lightning_bolt"
const BOLT_CHANCE := 0.65
const BOLT_RECOVERY := 2.5
const FIRE := &"fireball"
const DISSOLVE_TIME := 1.65

var routine: DenRoutine
var faction: StringName = &"skeleton"
var is_mage := true
var fighter_seed: int
var combatant := Combatant.new()
var target: CharacterBody3D

var _senses := FighterSenses.new()
var _patrol := preload("res://scripts/characters/idle_patrol.gd").new()
var _rng := RandomNumberGenerator.new()
var _cues := AptyneCues.new()
var _siphon := AptyneSiphon.new()
var _summon := AptyneSummon.new()
var _cast: SpellDef
var _bolt: LightningBolt
var _bolt_remaining := 0.0
var _last: StringName
var _wait := 0.0
var _side := 1.0
var _orbit := 0.0
var _yaw_rate := 0.0
var _stride_phase := 0.0
var _cooldowns: Dictionary[StringName, float] = {}
var _aim := Vector3.ZERO


func _ready() -> void:
	super._ready()
	fighter_seed = appearance_seed
	_rng.seed = fighter_seed
	_stride_phase = float(fighter_seed & 255) * TAU / 256.0
	var sheet := CharacterSheet.new()
	sheet.name = "CharacterSheet"
	add_child(sheet)
	sheet.stats.set_base_value(&"max_hp", HEALTH)
	sheet.stats.set_base_value(&"hp", HEALTH)
	sheet.stats.set_base_value(&"max_mana", MANA)
	sheet.stats.set_base_value(&"mana", MANA)
	sheet.stats.set_base_value(&"mana_regen", 16.0)
	sheet.stats.set_base_value(&"spell_power", SPELL_POWER)
	combatant.name = "Combatant"
	combatant.faction = faction
	add_child(combatant)
	combatant.setup(sheet)
	combatant.struck.connect(_on_struck)
	model.add_child(_cues)
	_senses.setup(self)
	_patrol.setup(self)


func _on_struck(attacker: Combatant, _point: Vector3, direction: Vector3,
		_kind: StringName, damage: float) -> void:
	recoil(direction, damage)
	if attacker and attacker.get_parent() is CharacterBody3D:
		_senses.hurt_by(attacker.get_parent())


func _physics_process(delta: float) -> void:
	activity = &""
	if combatant.action == &"death":
		if death_progress == 0.0:
			_interrupt()
			_summon.dismiss()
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
	_drive(delta)


## Player-controlled casters replace perception and steering while keeping
## the same combat clocks, channel effects and death sequence.
func _drive(delta: float) -> void:
	var visible_foe := _senses.update(delta)
	_summon.advance(delta)
	if visible_foe != target or _senses.searching:
		_patrol.interrupt()
	if visible_foe != target:
		# Redirect a gathering spell when the front rank changes. The
		# continuous spells must break before linking to another foe.
		if _siphon.active or (_cast and _cast.id == BOLT):
			_break_link()
		elif visible_foe and not is_instance_valid(target):
			_side = -1.0 if _rng.randf() < 0.5 else 1.0
			_wait = maxf(_wait, _rng.randf_range(0.17, 0.32))
		target = visible_foe

	var motion := Vector3.ZERO
	_stride_phase += delta * 1.72
	var bearing := rotation.y
	aim_pitch = 0.0
	if combatant.action != &"ready" or not is_on_floor():
		_interrupt()
	elif not target and _summon_at_rest(delta):
		# Hold position while raising a guard, then resume the route.
		motion = Vector3.ZERO
	elif target or _senses.searching:
		var point := target.global_position if target else _senses.last_known
		var offset := (point - global_position).slide(Vector3.UP)
		bearing = atan2(offset.x, offset.z)
		if target:
			motion = _engage(offset.normalized(), offset.length(), delta)
			var aim := _aim if _cast or cast_release > 0.0 else point + Vector3.UP * 1.35
			var sight := aim - model.to_global(Vector3(0, 1.56, 0))
			aim_pitch = clampf(atan2(sight.y, sight.slide(Vector3.UP).length()), -0.53, 0.53)
		elif offset.length() > 0.65:
			motion = offset.limit_length(2.2)
	elif routine:
		motion = routine.motion(self, delta)
		var facing := routine.facing(self)
		bearing = atan2(facing.x, facing.z)
		activity = routine.activity(self)
	elif cast_release <= 0.0:
		motion = _patrol.motion(self, global_basis.z, delta)
		bearing = atan2(_patrol.facing.x, _patrol.facing.z)

	# Turning carries a little momentum. Ease out of a bank instead of
	# stopping instantly as the target crosses the centre of the view.
	var yaw_error := angle_difference(rotation.y, bearing)
	var desired_rate := clampf(yaw_error * 8.0, -4.25, 4.25)
	_yaw_rate = lerpf(_yaw_rate, desired_rate, 1.0 - exp(-16.0 * delta))
	rotation.y += _yaw_rate * delta
	combatant.advance(delta, is_on_floor())
	motion *= combatant.sheet.get_stat(&"move_speed")
	var horizontal := velocity.slide(Vector3.UP)
	var response := 12.0 if _siphon.active or combatant.action != &"ready" else 6.75
	horizontal = horizontal.lerp(motion, 1.0 - exp(-response * delta))
	if horizontal.length_squared() < 0.0001:
		horizontal = Vector3.ZERO
	if not horizontal.is_zero_approx():
		var ahead := global_position + horizontal.normalized() * 0.36
		if WorldGen.get_water_level(ahead.x, ahead.z) != -INF:
			horizontal = Vector3.ZERO
	velocity = horizontal + Vector3.UP * velocity.y + get_gravity() * delta
	move_and_slide()


func _begin_summon(forward: Vector3) -> bool:
	var spell := AptyneSummon.SPELL
	if not _summon.take_roll() or combatant.sheet.get_stat(&"mana") < spell.costs[&"mana"]:
		return false
	if not _summon.begin(self, forward, _side):
		return false
	_cast = spell
	_aim = _summon._point
	SpellAudio.cast(self, &"hush")
	return true


func _summon_at_rest(delta: float) -> bool:
	if (_cast and _cast != AptyneSummon.SPELL) or _siphon.active or combatant.sheet.tags.has_tag(&"state.silenced"):
		_interrupt()
		return false
	if _cast != AptyneSummon.SPELL:
		if cast_release > 0.0 or _wait > 0.0:
			return false
		# Leave seated work and prison Siphon uninterrupted. Hostile
		# contact still triggers the usual combat roll.
		if routine and (routine.at_cell(self) or routine.activity(self)):
			return false
		if not _begin_summon(global_basis.z):
			return false
	_channel(delta, global_basis.z)
	return true


func _engage(forward: Vector3, distance: float, delta: float) -> Vector3:
	var silenced := combatant.sheet.tags.has_tag(&"state.silenced")
	if silenced:
		_interrupt()
	if _siphon.active:
		if _siphon.advance(delta):
			cast_spell = SIPHON
			cast_charge = _siphon.charge()
		else:
			_end_siphon()
		return Vector3.ZERO
	if _cast:
		_channel(delta, forward)
	elif cast_release <= 0.0 and not silenced and _wait <= 0.0 and global_basis.z.dot(forward) > 0.94:
		if not _begin_summon(forward):
			if _can_drain(forward, distance) and _siphon.begin(self, target.combatant):
				cast_charge = _siphon.charge()
				return Vector3.ZERO
			_cast = _select_spell(distance)
			if _cast:
				SpellAudio.cast(self, _cast.id)
			else:
				_wait = 0.2
		if _cast:
			_channel(delta, forward)

	return _glide_motion(forward, distance, delta)


func _glide_motion(forward: Vector3, distance: float, delta: float) -> Vector3:
	var tangent := forward.cross(Vector3.UP)
	if is_on_wall():
		_side = 1.0 if get_wall_normal().dot(tangent) >= 0.0 else -1.0
	# Keep gliding at full pace when cornered, and ease into the
	# release at a safer distance.
	# Reverse over a curved arc instead of changing strafe direction on
	# the exact frame a spell leaves the hand.
	_orbit = lerpf(_orbit, _side, 1.0 - exp(-4.0 * delta))
	var stand_off := 7.25 + 0.44 * sin(_stride_phase * 0.69)
	var radial := clampf((distance - stand_off) * 1.1, -2.6, 3.25)
	var glide := forward * radial + tangent * _orbit * (1.62 + 0.38 * cos(_stride_phase))
	var ease := smoothstep(2.0, 5.0, distance) * maxf(cast_charge, cast_release)
	return glide * (1.0 - 0.5 * ease)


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
	if distance < STORM_PRIORITY_RANGE and not target.combatant.sheet.tags.has_tag(&"chilled"):
		choices.append(STORM)
	# Slow a closing enemy first, then favour a sustained attack while
	# there's room to track them. Keep the cheaper bolt as a fallback.
	var prefer_bolt: bool = _cooldowns.get(BOLT, 0.0) <= 0.0 and _rng.randf() < BOLT_CHANCE
	if prefer_bolt:
		choices.append(BOLT)
	if distance >= 14.0 or _last == FIRE:
		choices.append(LANCE)
	choices.append(FIRE)
	if distance >= STORM_PRIORITY_RANGE:
		choices.append(STORM)
	if not prefer_bolt:
		choices.append(BOLT)
	for id in choices:
		var spell := combatant.sheet.database.get_spell(id)
		if _cooldowns.get(id, 0.0) > 0.0 or distance > spell.cast_range:
			continue
		if combatant.sheet.get_stat(&"mana") < spell.costs[&"mana"]:
			continue
		if id in [FIRE, BOLT] and not _clear_shot(_spell_origin(), _predict(spell)):
			continue
		return spell
	return null


func _spell_origin() -> Vector3:
	return model.to_global(ORIGIN)


func _predict(spell: SpellDef) -> Vector3:
	var point := target.global_position + Vector3.UP * 1.1
	var travel := 0.0
	if spell.id == FIRE:
		travel = minf(0.65, _spell_origin().distance_to(point) / SpellDelivery.FIRE_SPEED)
	elif spell.id == STORM:
		travel = 0.55
	return point + target.get_real_velocity().slide(Vector3.UP) * travel


func _clear_shot(origin: Vector3, point: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(origin, point, 1 | 2 | 4 | 8, [get_rid()])
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit.collider == target


func _channel(delta: float, forward: Vector3) -> void:
	if _bolt:
		_channel_bolt(delta, forward)
		return
	# The lance strikes instantly. Commit to the line before release so a
	# lateral dodge can evade it, even at long range.
	# A flanker can draw the caster's attention during windup, but
	# keep the original aim until the hands can face the new target.
	if _cast != AptyneSummon.SPELL and (_cast.id != LANCE or cast_charge < 0.72) \
			and global_basis.z.dot(forward) > 0.75:
		_aim = _predict(_cast)
	_advance_cast(delta, forward)


func _advance_cast(delta: float, forward: Vector3, check_target := true) -> void:
	cast_spell = _cast.id
	cast_charge = minf(1.0, cast_charge + delta / _cast.cast_time)
	_cues.charge(_cast.id, cast_charge)
	if _cast == AptyneSummon.SPELL:
		_summon.charge(cast_charge)
	if cast_charge < 1.0:
		return
	if _cast.id == BOLT:
		_channel_bolt(delta, forward)
		return
	var origin := _spell_origin()
	if _cast == AptyneSummon.SPELL:
		if not _summon.release(self, target, _rng):
			_break_link()
			return
	else:
		if (check_target and _cast.id == FIRE and not _clear_shot(origin, _aim)) or not SpellRules.pay(combatant.sheet, _cast):
			_break_link()
			return
		SpellDelivery.launch(self, _cast, origin, _aim)
	_cues.release()
	_finish_cast()


func _channel_bolt(delta: float, forward: Vector3) -> void:
	var origin := _cues.lightning_origin()
	_aim = _predict(_cast)
	if global_basis.z.dot(forward) < 0.75 or origin.distance_to(_aim) > _cast.cast_range \
			or not _clear_shot(origin, _aim):
		_break_link()
		return
	if not _bolt:
		if not SpellRules.pay(combatant.sheet, _cast):
			_break_link()
			return
		_cues.release()
		_bolt = LightningBolt.begin(self, _cast)
		_bolt_remaining = _rng.randf_range(2.0, 2.7)
	_bolt_remaining -= delta
	if not _bolt.advance(delta, origin, _aim) or _bolt_remaining <= 0.0:
		_finish_cast()


func _finish_cast() -> void:
	_last = _cast.id
	# Give opponents time to escape the field or the next lightning cast.
	var interval := _cast.cooldown
	if _bolt:
		_bolt.stop()
		_bolt = null
		interval = maxf(interval, BOLT_RECOVERY)
	elif _last == STORM:
		interval = maxf(interval, 4.5)
	elif _last == LANCE:
		interval = maxf(interval, 2.9)
	_cooldowns[_last] = interval
	_side *= -1.0
	_wait = _rng.randf_range(1.15, 1.5)
	cast_charge = 0.0
	cast_release = 1.0
	_cast = null


func _end_siphon() -> void:
	_cooldowns[SIPHON] = AptyneSiphon.COOLDOWN
	_wait = maxf(_wait, 0.75)
	cast_charge = 0.0


func _break_link() -> void:
	_interrupt()


func _interrupt() -> void:
	if _bolt:
		_finish_cast()
		return
	if _siphon.active:
		_siphon.cancel()
		_end_siphon()
	if _cast:
		if _cast == AptyneSummon.SPELL:
			_summon.cancel()
		SpellAudio.cancel(self)
		_cues.cancel()
		cast_charge = 0.0
		_cast = null
		_wait = maxf(_wait, 0.4)


@onready var _fighter_grid := FighterGrid.new(self)


func _notification(what: int) -> void:
	if (what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED or what == NOTIFICATION_TRANSFORM_CHANGED) and _fighter_grid:
		_fighter_grid.update()
