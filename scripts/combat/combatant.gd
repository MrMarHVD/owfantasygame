class_name Combatant
extends Node
## Shared melee rules. The controller supplies requests, advances time,
## moves the body, poses the weapon and finally samples its edge each tick.

signal weapons_clashed(attacker: Combatant, kind: StringName)
signal projectile_hit(attacker: CharacterBody3D, direction: Vector3)
## A damaging spell can have no projectile, physical wound or hit reaction.
signal spell_damaged(attacker: Combatant)
signal ward_struck(point: Vector3, perfect: bool)
signal axe_stopped(time: float)
signal swing(clip: StringName)
signal landed(clip: StringName)
signal blade_blood()
signal impact(kind: StringName)
signal struck(attacker: Combatant, point: Vector3, direction: Vector3, damage_type: StringName, damage: float)

const BRACE := preload("res://data/effects/brace.tres")
const BRACE_WINDOW := 0.25
const CHOP := preload("res://data/combat/chop.tres")
var using_axe := false

const MOVES: Array[MoveDef] = [
	preload("res://data/combat/longsword/cut_left.tres"),
	preload("res://data/combat/longsword/cut_right.tres"),
	preload("res://data/combat/longsword/thrust.tres"),
]
const HEAVY := preload("res://data/combat/longsword/heavy.tres")
const SPIN := preload("res://data/combat/longsword/spin.tres")
const RUNNING_CUT := preload("res://data/combat/longsword/running_cut.tres")
const PLUNGE := preload("res://data/combat/longsword/plunge.tres")
const LIGHT_CHAIN := [&"cut_left", &"cut_right", &"thrust"]
const WEAPONS := {
	&"longsword": {
		&"cut_left": MOVES[0], &"cut_right": MOVES[1], &"thrust": MOVES[2],
		&"heavy": HEAVY, &"spin": SPIN, &"running_cut": RUNNING_CUT, &"plunge": PLUNGE,
	},
	&"shortsword": {
		&"cut_left": preload("res://data/combat/shortsword/cut_left.tres"),
		&"cut_right": preload("res://data/combat/shortsword/cut_right.tres"),
		&"thrust": preload("res://data/combat/shortsword/thrust.tres"),
		&"heavy": preload("res://data/combat/shortsword/heavy.tres"),
		&"spin": preload("res://data/combat/shortsword/spin.tres"),
		&"running_cut": preload("res://data/combat/shortsword/running_cut.tres"),
		&"plunge": preload("res://data/combat/shortsword/plunge.tres"),
	},
	&"battleaxe": {
		&"cut_left": preload("res://data/combat/battleaxe/cut_left.tres"),
		&"cut_right": preload("res://data/combat/battleaxe/cut_right.tres"),
		&"thrust": preload("res://data/combat/battleaxe/thrust.tres"),
		&"heavy": preload("res://data/combat/battleaxe/heavy.tres"),
		&"spin": preload("res://data/combat/battleaxe/spin.tres"),
		&"running_cut": preload("res://data/combat/battleaxe/running_cut.tres"),
		&"plunge": preload("res://data/combat/battleaxe/plunge.tres"),
	},
}
const PLUNGE_HOLD := 0.20
const DURATION := {
	&"parry": 0.62, &"recoil": 0.65, &"guard_break": 0.70, &"block": 0.20,
	&"dodge": 0.45, &"hit": 0.30, &"deflected": 0.40,
}
const REGEN_DELAY := 0.6
const BUFFER := 0.15
const CHAIN_RESET := 0.90
const LINK := 0.08
const EPSILON := 0.000001

@export var has_blood := true
@export var armored := false

var weapon_kind: StringName = &"longsword":
	set(value):
		if weapon_kind != value:
			weapon_kind = value
			_next_move = 0
			_blade.clear()
			_haft.clear()

var faction: StringName
var intruder: Combatant  ## Only den defenders treat an unaffiliated explorer as an enemy.
var sheet: CharacterSheet
var action: StringName = &"ready"
var elapsed := 0.0
var dodge_direction := Vector3.ZERO
var hit_sweep := Vector3.ZERO  ## World-space blade travel for the current reaction.

var _guard_held := false
var _next_move := 0
var _move: MoveDef
var _queued: StringName
var _queued_move: MoveDef
var _dodge_link := false
var _queued_direction := Vector3.ZERO
var _hit_stop := 0.0
var _regen_delay := 0.0
var _regen_paused := false
var _step := 0.0
var _previous_time := 0.0
var _blade := PackedVector3Array()
var _haft := PackedVector3Array()
var _targets := {}


## Animation and combat share the same window, recovery and travel data.
static func weapon_move(kind: StringName, clip: StringName) -> MoveDef:
	if not WEAPONS.has(kind):
		return null
	return WEAPONS[kind].get(clip)


func setup(character_sheet: CharacterSheet) -> void:
	sheet = character_sheet
	sheet.stats.stat_changed.connect(_on_stat_changed)
	if sheet.get_stat(&"hp") <= 0.0:
		_change(&"death")


func _on_stat_changed(id: StringName, _old: float, value: float) -> void:
	if id == &"hp" and value <= 0.0 and action != &"death":
		_guard_held = false
		_change(&"death")
		# Fatal damage may come from a strike or a periodic effect.
		impact.emit(action)


func react_to_blast() -> void:
	if action != &"death":
		_change(&"hit")
		impact.emit(action)


## Release a held guard and any pending swing when leaving ground combat.
func cancel_action() -> void:
	_guard_held = false
	if action != &"death":
		_change(&"ready")


func _change(next: StringName) -> void:
	action = next
	hit_sweep = Vector3.ZERO
	elapsed = 0.0
	_previous_time = 0.0
	_move = null
	_queued = &""
	_queued_move = null
	_dodge_link = false
	_hit_stop = 0.0
	_targets.clear()
	_update_regen()


func _update_regen() -> void:
	var pause := action != &"ready" or _regen_delay > EPSILON
	if pause == _regen_paused:
		return
	_regen_paused = pause
	if pause:
		sheet.stats.add_modifier(StatModifier.create(&"stamina_regen", StatModifier.Op.MUL, 0.0), self)
	else:
		sheet.stats.remove_modifiers_from_source(self)


func _pay(amount: float) -> bool:
	if sheet.get_stat(&"stamina") < amount:
		return false
	sheet.stats.add_to_base_value(&"stamina", -amount)
	_regen_delay = REGEN_DELAY
	_update_regen()
	return true


func spend_sprint(delta: float) -> bool:
	return action == &"ready" and delta > 0.0 and _pay(100.0 * delta)


func spend_draw(delta: float) -> bool:
	return action == &"ready" and delta > 0.0 and _pay(120.0 * delta)


func set_guard(held: bool) -> void:
	if action == &"death" or (held and weapon_kind == &"bow"):
		return
	_guard_held = held
	if held and action == &"ready":
		_change(&"guard")
	elif not held and action == &"guard":
		_change(&"ready")


## One buffered input, captured in world space even if lock-on turns.
## Interruption clears it. Stamina is charged only at execution.
func _buffer(command: StringName, cost: float, direction := Vector3.ZERO, dodge_link := false) -> bool:
	var duration: float = _move.duration() if _move else DURATION.get(action, INF)
	var open := duration - BUFFER
	if action == &"block" and command == &"attack" and _has_shield():
		open = 0.0
	elif _move and command == &"attack":
		open = _move.wind_up
	elif dodge_link:
		# Commit the follow-up from the dodge midpoint, after direction locks.
		open = duration * 0.5
	elif command == &"dodge" and action in [&"heavy", &"plunge", &"spin", &"running_cut"]:
		open = _move.wind_up + _move.active
	if _queued != &"" or elapsed + EPSILON < open or sheet.get_stat(&"stamina") < cost:
		return false
	_queued = command
	_queued_direction = direction
	_dodge_link = dodge_link
	return true


func active_move() -> MoveDef:
	return _move


func follow_up() -> StringName:
	var counter := action == &"block" and _has_shield() and _queued_move and _queued_move.clip == &"thrust"
	if (_dodge_link or counter) and elapsed >= DURATION[action] - BUFFER:
		return _queued_move.clip
	if not using_axe and _move and _queued_move and elapsed >= _move.wind_up + _move.active:
		return _queued_move.clip
	return &""


## Resolve intent when pressed so the animation and eventual cost agree.
## Running and aerial openers require the controller's current movement.
func request_attack(variant: StringName = &"") -> bool:
	var available := action in [&"ready", &"guard"]
	var next: MoveDef
	if using_axe:
		if variant != &"":
			return false
		next = CHOP
	else:
		var clip: StringName
		match variant:
			&"", &"light":
				if _has_shield() and action == &"block":
					# Counter straight out from behind the shield.
					clip = &"thrust"
				elif variant == &"light" and available and elapsed >= CHAIN_RESET:
					clip = LIGHT_CHAIN[0]
				else:
					clip = LIGHT_CHAIN[_next_move]
			&"heavy":
				clip = &"spin" if action in LIGHT_CHAIN or action in [&"dodge", &"running_cut"] else &"heavy"
			&"thrust": clip = &"thrust"
			&"running_cut" when available: clip = &"running_cut"
			&"plunge" when action == &"ready": clip = &"plunge"
			_: return false
		next = weapon_move(weapon_kind, clip)
		if not next:
			return false
	if available:
		return _commit_attack(next)
	var dodge_link := action == &"dodge" and variant in [&"heavy", &"thrust"]
	if not _buffer(&"attack", next.stamina_cost, Vector3.ZERO, dodge_link):
		return false
	_queued_move = next
	return true


func _commit_attack(next: MoveDef) -> bool:
	if not _pay(next.stamina_cost):
		return false
	_change(next.clip)
	_move = next
	if not using_axe:
		# Special moves are outside the light chain and reset to its opener.
		_next_move = (LIGHT_CHAIN.find(next.clip) + 1) % LIGHT_CHAIN.size()
	return true


func request_parry() -> bool:
	if weapon_kind == &"bow":
		return false
	if action not in [&"ready", &"guard"]:
		return _buffer(&"parry", 100.0)
	if not _pay(100.0):
		return false
	_change(&"parry")
	return true


func request_dodge(direction: Vector3) -> bool:
	if action not in [&"ready", &"guard"]:
		return _buffer(&"dodge", 250.0, direction)
	if not _pay(250.0):
		return false
	dodge_direction = Vector3(direction.x, 0.0, direction.z).normalized()
	if dodge_direction.is_zero_approx():
		dodge_direction = -_forward()
	_change(&"dodge")
	return true


func advance(delta: float, grounded := true) -> void:
	_regen_delay = maxf(0.0, _regen_delay - delta)
	_step = delta
	_previous_time = elapsed
	# A brief catch on a landed edge, local to the attacking weapon.
	var paused := minf(delta, _hit_stop)
	_hit_stop -= paused
	elapsed += delta - paused
	if action == &"plunge" and not grounded and _previous_time <= PLUNGE_HOLD:
		elapsed = minf(elapsed, PLUNGE_HOLD)
	if _move and _previous_time < _move.wind_up - 0.06 and elapsed >= _move.wind_up - 0.06:
		swing.emit(action)
	var duration: float = _move.duration() if _move else DURATION.get(action, INF)
	if elapsed + EPSILON >= duration:
		# A buffered strike already wound up during the preceding recovery.
		# At this point no blade sweep or forward movement has been skipped.
		var linked := follow_up() != &""
		var command := _queued
		var queued_move := _queued_move
		_change(&"guard" if _guard_held else &"ready")
		if grounded:
			match command:
				&"attack":
					if _commit_attack(queued_move) and linked:
						elapsed = LINK
				&"parry": request_parry()
				&"dodge": request_dodge(_queued_direction)
	_update_regen()


## Integrate a smooth step over the physics interval to avoid frame-rate
## dependent displacement. Lunge starts just before the blade becomes live.
func movement_velocity(forward: Vector3) -> Vector3:
	var delta := _step
	if delta <= 0.0:
		return Vector3.ZERO
	if action == &"dodge":
		var duration: float = DURATION[action]
		return dodge_direction * 2.5 * (smoothstep(0.0, duration, elapsed) - smoothstep(0.0, duration, _previous_time)) / delta
	if _move:
		return forward * _move.lunge * (_lunge_progress(elapsed) - _lunge_progress(_previous_time)) / delta
	return Vector3.ZERO


func _lunge_progress(time: float) -> float:
	if action == &"running_cut":
		# Cubic Hermite with sprint speed at takeoff and zero at the end.
		var duration := _move.wind_up + _move.active
		var t := clampf(time / duration, 0.0, 1.0)
		var slope := 6.5 * duration / _move.lunge
		return smoothstep(0.0, 1.0, t) + slope * t * (1.0 - t) * (1.0 - t)
	if action == &"spin":
		return smoothstep(_move.wind_up * 0.42, _move.wind_up + _move.active - 0.02, time)
	return smoothstep(_move.wind_up * 0.5, _move.wind_up + _move.active, time)


func winding_up() -> bool:
	return _move != null and elapsed < _move.wind_up


func _forward() -> Vector3:
	var model := get_parent().get_node("Model") as Node3D
	var facing := model.global_basis.z if model.is_inside_tree() else model.basis.z
	return Vector3(facing.x, 0, facing.z).normalized()


func sample_blade(segment: PackedVector3Array) -> void:
	var previous := _blade
	_blade = segment.duplicate()
	var previous_haft := _haft
	if _move and weapon_kind == &"battleaxe" and not using_axe:
		var animator := get_parent().get_node_or_null("Model/AnimationTree")
		if animator:
			_haft = animator.haft_segment()
	if not _move or segment.size() != 2 or elapsed <= _previous_time:
		return
	var end := _move.wind_up + _move.active
	if elapsed < _move.wind_up or _previous_time > end:
		return
	if previous.size() != 2:
		previous = segment
	var start_weight := maxf(0.0, inverse_lerp(_previous_time, elapsed, _move.wind_up))
	var end_weight := minf(1.0, inverse_lerp(_previous_time, elapsed, end))
	_trace_segment(previous, segment, start_weight, end_weight, false)
	# The axe head can clear a close opponent while the wooden haft still
	# strikes them. Both traces share the once-per-swing contact set.
	if _move and _haft.size() == 2:
		if previous_haft.size() != 2:
			previous_haft = _haft
		_trace_segment(previous_haft, _haft, start_weight, end_weight, true)


func _trace_segment(previous: PackedVector3Array, segment: PackedVector3Array,
		start: float, end: float, haft: bool) -> void:
	var contacts := BladeSweep.trace(get_parent(), previous, segment, start, end,
			using_axe, action == &"spin")
	for contact in contacts:
		if not _move: # A prior block or parry stopped this swing.
			break
		if not _targets.has(contact.collider):
			_resolve_contact(contact, segment[1] - previous[1], haft)


## Faction strikes and blasts only harm opposing fighters. Unaffiliated
## players, animals and scripted encounters retain their usual targeting.
func can_harm(target: Combatant) -> bool:
	if target.faction == &"" and is_in_group(&"controlled_forms") and target.get_parent().is_in_group(&"wolves"):
		return true
	return faction == &"" or target == intruder or (target.faction != &"" and target.faction != faction)


func _resolve_contact(contact: Dictionary, sweep: Vector3, haft: bool) -> void:
	if using_axe:
		if not _targets.is_empty():
			return
		if contact.collider is StaticBody3D or contact.collider is RigidBody3D:
			_targets[contact.collider] = true
			axe_stopped.emit(elapsed)
			var body: CollisionObject3D = contact.collider
			var shape := body.shape_owner_get_owner(body.shape_find_owner(contact.shape))
			if shape and shape.has_meta("chop"):
				shape.get_meta("chop").call(contact.position, get_parent().global_position)
			return
	var target := contact.collider.get_node_or_null("Combatant") as Combatant
	if target and target.sheet and can_harm(target):
		_targets[contact.collider] = true
		var offset: Vector3 = get_parent().global_position - contact.collider.global_position
		target.receive_strike(self, _move.haft_blow() if haft else _move, offset, contact.position, sweep)


func _has_shield() -> bool:
	return weapon_kind == &"shortsword" and not using_axe


func guard_cost(move: MoveDef) -> float:
	if _has_shield():
		# A shield saves effort against a cut. Its padding can absorb only
		# so much of a heavy axe blow before the arm takes the load.
		return move.block_cost - minf(70.0, move.block_cost * 0.35)
	if weapon_kind == &"battleaxe" and not using_axe:
		return move.block_cost * 1.2
	return move.block_cost


func _covers(direction: Vector3) -> bool:
	# 150° of coverage with the shield raised, 120° for blades.
	var threshold := cos(deg_to_rad(75.0)) if _has_shield() else 0.5
	return _forward().dot(direction) >= threshold - EPSILON


func _evading() -> bool:
	return action == &"dodge" and elapsed + EPSILON >= 0.08 and elapsed <= 0.25 + EPSILON


func _parrying() -> bool:
	return action == &"parry" and elapsed + EPSILON >= 0.05 and elapsed <= 0.22 + EPSILON


## True means the arrow can lodge in the victim or the raised shield.
## Use its arrival direction even if the archer has moved since release.
func receive_arrow(attacker: Combatant, point: Vector3, direction: Vector3, damage: float) -> bool:
	if not is_instance_valid(attacker) or attacker == self or not attacker.can_harm(self):
		return false
	if not sheet or action == &"death" or _evading() or damage <= 0:
		return false
	direction = direction.normalized()
	projectile_hit.emit(attacker.get_parent(), direction)
	var reaction := &"hit"
	if _has_shield() and (action in [&"guard", &"block"] or _parrying()) \
			and _covers(-direction.slide(Vector3.UP).normalized()):
		if _pay(80.0):
			_change(&"block")
			impact.emit(&"block")
			return true
		_pay(sheet.get_stat(&"stamina"))
		reaction = &"guard_break"
	return _take_hit(attacker, point, direction, direction, reaction, damage)


## Offset points from the defender to the attacker, independent of blade angle.
func receive_strike(attacker: Combatant, move: MoveDef, offset: Vector3, point: Vector3, sweep := Vector3.ZERO) -> void:
	if action == &"death" or _evading():
		return
	var direction := Vector3(offset.x, 0, offset.z).normalized()
	var frontal := _covers(direction)
	if frontal and _parrying():
		attacker._change(&"recoil")
		_change(&"guard" if _guard_held else &"ready")
		weapons_clashed.emit(attacker, &"parry")
		impact.emit(&"parry")
		return
	var reaction := &"hit"
	if frontal and action in [&"guard", &"block"]:
		if _pay(guard_cost(move)):
			attacker._change(&"deflected")
			# A hard impact knocks the shield aside. The hit is stopped,
			# but both fighters must recover before either can counter.
			var driven_back := _has_shield() and move.block_cost >= 350.0
			_change(&"deflected" if driven_back else &"block")
			weapons_clashed.emit(attacker, &"block")
			impact.emit(&"block")
			return
		_pay(sheet.get_stat(&"stamina"))
		reaction = &"guard_break"
		weapons_clashed.emit(attacker, reaction)
	_take_hit(attacker, point, -direction, sweep, reaction, move.damage, move)


func _take_hit(attacker: Combatant, point: Vector3, direction: Vector3, sweep: Vector3,
		reaction: StringName, damage: float, move: MoveDef = null) -> bool:
	# A dodge, parry or successful physical block preserves the ward.
	# Consume it before applying damage so even a lethal hit can shatter it.
	var damage_type := move.damage_type if move else &"piercing"
	var ward := sheet.effects.find_effect(BRACE) if damage > 0.0 else null
	if ward:
		var perfect := BRACE.duration - ward.remaining_time <= BRACE_WINDOW + EPSILON
		sheet.effects.remove_effect(ward)
		ward_struck.emit(point, perfect)
		if perfect:
			if move:
				attacker._change(&"recoil")
			return false
		damage *= 0.3
	# A committed two-handed cleave can trade through light attacks.
	# The windup is still vulnerable, and damage always applies.
	var committed := weapon_kind == &"battleaxe" and _move and not using_axe \
			and elapsed >= _move.wind_up - 0.14 and elapsed <= _move.wind_up + _move.active
	var light_hit := not move or move.clip not in [&"heavy", &"spin", &"plunge", &"chop"]
	var poised := reaction == &"hit" and light_hit and (committed or sheet.tags.has_tag(&"state.rallied"))
	if move and attacker._move:
		attacker._hit_stop = move.hit_stop
	sheet.stats.add_to_base_value(&"hp", -damage)
	if action != &"death" and not ward and not poised:
		_change(reaction)
		if reaction == &"hit" and (not move or not attacker.using_axe):
			hit_sweep = sweep.normalized()
	if has_blood and not armored and damage_type != &"blunt" and damage > 0.0 and is_inside_tree():
		Wound.apply(get_parent().get_node("Model"), point, sweep, damage_type != &"slashing")
	if move and damage > 0.0:
		attacker.landed.emit(move.clip)
		if has_blood and damage_type != &"blunt":
			attacker.blade_blood.emit()
	struck.emit(attacker, point, direction, damage_type, damage)
	if action != &"death":
		impact.emit(&"hit" if ward else reaction)
	return true
