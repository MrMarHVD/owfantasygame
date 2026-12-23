class_name Ocopton
extends AptyneCaster
## The left palm anchors a fixed seal. The right aims independently, even
## while the caster is sustaining a field. Either free palm can raise a ward.

signal ability_started(id: StringName)

const BOSS_HEALTH := 10400.0
const BOSS_MANA := 1750.0
const WARD := &"ward"
const WITHER := &"mass_wither"
const CHAIN := &"ocopton_chain"
const STRIKES := [&"cleave", &"bind", &"impale"]

var _body := OcoptonModel.new()
var _tentacles := OcoptonTentacles.new()
var _ward := OcoptonWard.new()
var _wither: MassWither
var _chain: OcoptonChain
var _ward_right := false
var _ward_check := 0.0
var _next_strike := 0
var _melee_wait := 0.0
var _left_spell: StringName
var _left_charge := 0.0
var _left_wait := 0.0
var _engaged_time := 0.0
var _focus := 0.0


func _build_model() -> void:
	model = _body
	model.name = "Model"
	add_child(model)
	_body.setup()
	_clock = float(appearance_seed & 255) * TAU / 256.0


func _ready() -> void:
	super._ready()
	var stats := combatant.sheet.stats
	stats.set_base_value(&"max_hp", BOSS_HEALTH)
	stats.set_base_value(&"hp", BOSS_HEALTH)
	stats.set_base_value(&"max_mana", BOSS_MANA)
	stats.set_base_value(&"mana", BOSS_MANA)
	stats.set_base_value(&"mana_regen", 24.0)
	_summon.configure_boss()
	_cues.single_hand = true
	add_child(_ward)
	_ward.setup(self)
	add_child(_tentacles)
	_tentacles.setup(self)
	# A survival encounter includes the player. Creative spectators can
	# stage battles between the factions without becoming a target.
	var player := get_tree().get_first_node_in_group(&"player")
	if player and player.get("creative_mode") == false:
		combatant.intruder = player.get_node_or_null("Combatant")


## Interpolate the last physics turn just like the hover's displacement.
## Sample this same heading for the bank, otherwise it rocks backwards
## between physics ticks on a high-refresh display.
func _visual_yaw_offset() -> float:
	if is_physics_interpolated_and_enabled() or death_progress > 0.0:
		return 0.0
	return -_yaw_rate * (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second


func _pose_parts(delta: float, motion: Vector3, _local: Basis, fall: float) -> void:
	var right := WARD if _ward_right else cast_spell
	var power := 1.0 if _ward_right else cast_charge
	var gesture := _tentacles.gesture() * (1.0 - fall)
	var pivot := model.basis * BALANCE_POINT
	# Carry the centre of mass around the turn. A banking caster dips
	# into the arc and rises as the shoulders unwind. The capsule stays put.
	var focus := maxf(maxf(power, _left_charge), gesture.x + gesture.y)
	_focus = lerpf(_focus, focus, 1.0 - exp(-12.0 * delta))
	var freedom := (1.0 - _focus) * (1.0 - fall)
	var bank := _bank * .20
	var drift := sin(_clock * .86 + .47 * sin(_clock * .51))
	var breath := sin(_clock * 1.64 + .23 * drift)
	var rest := 1.0 - smoothstep(.2, 3.0, motion.length())
	model.position += Vector3(.037 * drift + .069 * bank, .026 * breath - .092 * bank * bank,
			.043 * cos(_clock * 1.09) * rest - .045 * bank * bank) * freedom
	model.rotation += Vector3(.026 * breath + .044 * bank * bank, .045 * drift,
			.026 * sin(_clock * .86 - .76)) * freedom
	if not gesture.is_zero_approx():
		# Limit the twist when a palm is directing another spell.
		var twist := .46 if _tentacles.kind == &"cleave" else .17
		var sweep := Vector3(-.16, twist, -.11) * gesture.x + Vector3(.25, -twist, .13) * gesture.y
		model.rotation += sweep * (1.0 - .75 * maxf(power, _left_charge))
	model.rotation.y += _visual_yaw_offset()
	model.position += pivot - model.basis * BALANCE_POINT
	_body.pose(delta, _left_spell, _left_charge, right, power,
			_pitch + model.rotation.x, fall, _tentacles.kind, gesture, _yaw_rate)


func _spell_origin() -> Vector3:
	return _body.palm(false)


func _physics_process(delta: float) -> void:
	_left_wait = maxf(0, _left_wait - delta)
	_melee_wait = maxf(0, _melee_wait - delta)
	_ward_check -= delta
	super._physics_process(delta)
	if combatant.action == &"death":
		return
	_tentacles.advance(delta)
	if combatant.action != &"ready" or combatant.sheet.tags.has_tag(&"state.silenced"):
		_interrupt()
		return
	if _wither:
		if _wither.advance(delta, _body.palm(true)):
			_left_charge = _wither.charge()
		else:
			_end_field()
	if _ward.active:
		_ward.advance(delta, _body.palm(not _ward_right))
		if not _ward.active:
			_end_ward()
	elif _ward_check <= 0.0 and is_on_floor():
		_ward_check = .06
		_defend()


func _defend() -> void:
	if _cooldowns.get(WARD, 0.0) > 0.0:
		return
	var right := _wither != null or _left_wait > 0.0
	if right and (_cast or _siphon.active or cast_release > 0.0):
		return
	if _ward.threatened():
		_raise_ward(right)


func _raise_ward(right: bool) -> bool:
	if not _ward.begin():
		return false
	_ward_right = right
	if not right:
		_left_spell = WARD
		_left_charge = 1.0
	_cooldowns[WARD] = 6.0
	ability_started.emit(WARD)
	return true


func _end_ward() -> void:
	_ward.cancel()
	if _ward_right:
		_wait = maxf(.3, _wait)
	else:
		_left_wait = .38
		_left_charge = 0.0
	_ward_right = false


func _end_field() -> void:
	if _wither and not _wither.is_queued_for_deletion():
		_wither.stop()
	_wither = null
	_left_charge = 0.0
	_left_wait = .42


func _try_field(distance: float) -> void:
	if _wither or _ward.active or _left_wait > 0 or _cooldowns.get(WITHER, 0.0) > 0.0:
		return
	if distance > MassWither.SPELL.cast_range or distance < 3.0 or OcoptonHold.held(target):
		return
	# Lead the front rank only during the tell. Even an empty field stays
	# committed to this patch of floor if the entire formation dodges away.
	var step := target.get_real_velocity().slide(Vector3.UP) * (MassWither.SPELL.cast_time * .6)
	var point := target.global_position + step.limit_length(MassWither.RADIUS * .9)
	if not _begin_field(point):
		_left_wait = .55


func _begin_field(point: Vector3) -> bool:
	_wither = MassWither.begin(self, point)
	if not _wither:
		return false
	_left_spell = WITHER
	_cooldowns[WITHER] = MassWither.SPELL.cooldown
	# Leave the full warning clear before choosing a follow-up spell.
	_wait = maxf(_wait, MassWither.SPELL.cast_time + .24)
	ability_started.emit(WITHER)
	return true


func _engage(forward: Vector3, distance: float, delta: float) -> Vector3:
	_engaged_time += delta
	var aligned := global_basis.z.dot(forward) > .94
	var silenced := combatant.sheet.tags.has_tag(&"state.silenced")
	if silenced:
		_interrupt()
		return _glide_motion(forward, distance, delta)
	# Observe a new patrol long enough to estimate its approach before
	# committing the first mark, even if it spawned at rest.
	if _engaged_time < .44:
		return _glide_motion(forward, distance, delta) * .16
	if aligned:
		_try_field(distance)
	if aligned and not _tentacles.active and _melee_wait <= 0.0 and distance <= OcoptonTentacles.RANGE \
			and not OcoptonHold.held(target) and not (_wither and _wither.charge() < 1.0):
		var strike: StringName = STRIKES[_next_strike]
		if _tentacles.begin(target, strike):
			_next_strike = (_next_strike + 1) % STRIKES.size()
			_melee_wait = 3.35
			_wait = maxf(_wait, OcoptonTentacles.WINDUP)
			ability_started.emit(strike)
	if _siphon.active:
		if _siphon.advance(delta):
			cast_spell = SIPHON
			cast_charge = _siphon.charge()
		else:
			_end_siphon()
		return Vector3.ZERO
	if not _ward_right:
		if not _cast and aligned and cast_release <= 0.0 and _wait <= 0.0:
			_choose_right(forward, distance)
		if _cast:
			_channel(delta, forward)
	var glide := _glide_motion(forward, distance, delta)
	if _wither:
		return glide * .16
	return glide * (.34 if _tentacles.active else 1.0)


func _choose_right(forward: Vector3, distance: float) -> void:
	if _engaged_time >= 4.0 and _cooldowns.get(AptyneSummon.SPELL.id, 0.0) <= 0.0 \
			and combatant.sheet.get_stat(&"mana") >= AptyneSummon.SPELL.costs[&"mana"]:
		if _summon.begin(self, forward, _side):
			_cast = AptyneSummon.SPELL
			_aim = _summon._point
			SpellAudio.cast(self, &"hush")
			ability_started.emit(_cast.id)
			return
		_cooldowns[AptyneSummon.SPELL.id] = 2.0
	# A full dual channel outdamages a fresh explorer. Use the other hand
	# for a ward or reinforcements while the player cannot act.
	if target.is_in_group(&"player") and _wither and target in _wither.victims:
		_wait = .25
		return
	if _can_drain(forward, distance) and _siphon.begin(self, target.combatant):
		cast_spell = SIPHON
		ability_started.emit(SIPHON)
		return
	var chain := OcoptonChain.SPELL
	if _cooldowns.get(CHAIN, 0.0) <= 0.0 and distance < chain.cast_range \
			and combatant.sheet.get_stat(&"mana") >= chain.costs[&"mana"] \
			and _clear_shot(_spell_origin(), RedDragon.vital_point(target)):
		_cast = chain
	else:
		_cast = _select_spell(distance)
	if not _cast:
		_wait = .25
		return
	_aim = _predict(_cast)
	SpellAudio.cast(self, BOLT if _cast == chain else _cast.id)
	ability_started.emit(_cast.id)


func _channel(delta: float, forward: Vector3) -> void:
	if _cast != OcoptonChain.SPELL:
		super._channel(delta, forward)
		return
	if _chain and _chain._primary != target:
		_break_link()
		return
	cast_spell = CHAIN
	_aim = RedDragon.vital_point(target)
	if not _chain:
		cast_charge = minf(1.0, cast_charge + delta / _cast.cast_time)
		_cues.charge(BOLT, cast_charge)
		if cast_charge < 1.0:
			return
		_chain = OcoptonChain.begin(self, target)
		if not _chain:
			_break_link()
			return
		_cues.release()
	if not _chain.advance(delta, _spell_origin()):
		_chain = null
		_finish_cast()


func _finish_cast() -> void:
	super._finish_cast()
	if _last == AptyneSummon.SPELL.id:
		_cooldowns[_last] = 15.0
	elif _last == CHAIN:
		# Don't immediately follow a paralysis with another lightning stream.
		_cooldowns[BOLT] = 6.0


## A lost target cancels a directed spell, never the stationary circle.
func _summon_at_rest(delta: float) -> bool:
	if _cast == AptyneSummon.SPELL and not combatant.sheet.tags.has_tag(&"state.silenced"):
		_channel(delta, global_basis.z)
		return true
	if _cast or _siphon.active:
		_break_link()
	return _wither != null or _ward.active


func _break_link() -> void:
	if _chain:
		_chain.stop()
		_chain = null
		_cooldowns[CHAIN] = OcoptonChain.SPELL.cooldown
	super._interrupt()


func _interrupt() -> void:
	_break_link()
	if _wither:
		_end_field()
	if _ward.active or _ward_right:
		_end_ward()
	_tentacles.cancel()
