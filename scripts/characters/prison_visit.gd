class_name PrisonVisit
extends Node
## One daily chance per occupied jail. A visitor uses the watch's existing
## paths and pauses at the bars before the two actors share a channel clock.

enum Phase { WAITING, APPROACH, DRAIN, PAUSE, FINISHED }
const CHANCE := 0.45
const DURATION := 4.0
const WINDUP := 0.72

var phase := Phase.WAITING
var prisoners: Array[OreicPrisoner] = []
var visitor: AptyneCaster
var cell := -1
var _den: OreicDen
var _watch: DenRoutine
var _jail: OreicJail
var _showcase: bool
var _rng := RandomNumberGenerator.new()
var _fx: AptyneSiphonFX
var _elapsed := 0.0
var _due := 0.0
var _night := false


func setup(den: OreicDen, site_seed: int, showcase: bool) -> void:
	_den = den
	_watch = den.routine
	_jail = den.jail
	_showcase = showcase
	_rng.seed = site_seed ^ 0x1A11
	_jail.opened.connect(_release)


## Prepare one captive at a time while the watch is inactive. The den places
## the completed roster in the live scene together at the patrol boundary.
func prepare_prisoner() -> OreicPrisoner:
	var index := prisoners.size()
	var body := OreicPrisoner.new()
	body.name = "Prisoner%d" % (index + 1)
	body.appearance_seed = _rng.randi()
	body.transform = (_den.global_transform * _jail.transform).translated_local(Vector3(_lane(index), 0.02, -2.35))
	prisoners.append(body)
	if prisoners.size() == _den.plan.prisoner_count:
		_schedule()
	return body


func _lane(index: int) -> float:
	return OreicJail.CENTRE * (-1 if index == 0 else 1)


func _schedule() -> void:
	_elapsed = 0.0
	_due = 36.0 if _showcase else _rng.randf_range(24.0, 85.0)
	phase = Phase.WAITING if _showcase or _rng.randf() < CHANCE else Phase.FINISHED


func _locked(index: int) -> bool:
	return is_instance_valid(prisoners[index]) and not prisoners[index].collapsed and not _jail.is_open(index)


func _release(index: int) -> void:
	if index >= prisoners.size() or not is_instance_valid(prisoners[index]) or prisoners[index].collapsed:
		return
	# Clear the bars before turning, then retrace the walkable route up the ramp.
	var route: Array[Vector3] = [
		_jail.to_global(Vector3(_lane(index), 0, 1.1)),
		_jail.to_global(Vector3(0, 0, 2.6)),
		_den.to_global(CavePlan.HALL), _den.to_global(Vector3(0, -10, -24)),
		_den.global_position, _den.to_global(Vector3(0, 0, 9))
	]
	prisoners[index].free_from_cell(route)


func _start() -> void:
	var options: Array[int] = []
	for i in prisoners.size():
		if _locked(i):
			options.append(i)
	if options.is_empty():
		phase = Phase.FINISHED
		return
	for actor in _den.residents.get_children():
		if actor is AptyneCaster and actor.activity and _watch.can_visit(actor) and not actor.target and actor.combatant.action == &"ready":
			cell = options[0] if _showcase else options[_rng.randi_range(0, options.size() - 1)]
			visitor = actor
			_watch.visit_cell(visitor, _lane(cell))
			phase = Phase.APPROACH
			_elapsed = 0.0
			return


func _physics_process(delta: float) -> void:
	if _night != _watch.night:
		_night = _watch.night
		if _night:
			_stop()
		else:
			_schedule()
	if _night or phase == Phase.FINISHED:
		return
	_elapsed += delta
	if phase == Phase.WAITING:
		if _elapsed >= _due:
			_start()
		return
	if not is_instance_valid(visitor) or visitor.combatant.action != &"ready" or visitor.target \
			or visitor.combatant.sheet.tags.has_tag(&"state.silenced"):
		_stop()
		return
	if phase == Phase.PAUSE:
		if _elapsed >= 1.7:
			_stop()
		return
	if not _locked(cell):
		_stop()
		return
	if phase == Phase.APPROACH:
		if _watch.at_cell(visitor) and visitor.cast_charge <= 0.0 and visitor.cast_release <= 0.0:
			_elapsed = 0.0
			phase = Phase.DRAIN
			_fx = AptyneSiphonFX.new()
			visitor.add_child(_fx)
		elif _elapsed > 45.0:
			_stop()
		return
	_channel(delta)


func _channel(delta: float) -> void:
	var victim := prisoners[cell]
	var focus := visitor.model.to_global(AptyneSiphon.MEDALLION)
	var span := victim.heart() - focus
	if span.length() > AptyneSiphon.RANGE or visitor.global_basis.z.dot(span.normalized()) < 0.8:
		_stop()
		return
	visitor.cast_spell = &"siphon"
	visitor.cast_charge = clampf(_elapsed / WINDUP, 0, 1)
	visitor.aim_pitch = atan2(span.y, span.slide(Vector3.UP).length())
	_fx.update_stream(victim.heart(), focus, visitor.cast_charge, delta)
	if _elapsed < WINDUP:
		return
	var before := victim.sheet.get_stat(&"hp")
	victim.drain(minf(1.0, (_elapsed - WINDUP) / DURATION))
	var drained := before - victim.sheet.get_stat(&"hp")
	if drained > 0.0:
		visitor.combatant.sheet.stats.add_to_base_value(&"hp", drained)
	if victim.collapsed:
		_end_stream()
		phase = Phase.PAUSE
		_elapsed = 0.0


func _end_stream() -> void:
	if is_instance_valid(_fx):
		_fx.finish()
	_fx = null
	if is_instance_valid(visitor) and visitor.cast_spell == &"siphon":
		visitor.cast_charge = 0.0


func _stop() -> void:
	if phase == Phase.DRAIN:
		_end_stream()
		if is_instance_valid(prisoners[cell]):
			prisoners[cell].cancel_drain()
	if is_instance_valid(visitor) and visitor.combatant.action != &"death":
		_watch.leave_cell(visitor)
	visitor = null
	phase = Phase.FINISHED
