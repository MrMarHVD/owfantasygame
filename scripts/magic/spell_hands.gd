class_name SpellHands
extends RefCounted
## Each hand winds up, delivers and recovers independently. Mana and each
## spell's cooldown belong to the caster, even across equipment changes.

signal changed
signal notice(message: String)

const RECOVERY := 0.32
const MANA_REGEN := 8.0


class Hand:
	var left: bool
	var voice: StringName
	var id: StringName
	var glow: Node3D
	var pending := false
	var cast: SpellDef
	var bolt: LightningBolt
	var elapsed := 0.0
	var phase := -1.0
	var release := false

	func _init(is_left: bool) -> void:
		left = is_left
		voice = &"SpellCast" if left else &"SpellCastRight"

	func winding_up() -> bool:
		return cast != null and elapsed < cast.cast_time


var _player: CharacterBody3D
var _animator: PlayerAnimator
var _sheet: CharacterSheet
var _bag: PlayerInventory
var _hands: Dictionary[bool, Hand] = {true: Hand.new(true), false: Hand.new(false)}
var _cooldown: Dictionary[StringName, float] = {}


func _init(player: CharacterBody3D, inventory: PlayerInventory = null) -> void:
	_bag = inventory
	_player = player
	_animator = player.animator
	_sheet = player.combatant.sheet
	_sheet.stats.stat_changed.connect(_on_stat_changed)
	_sheet.stats.add_modifier(StatModifier.create(&"mana_regen", StatModifier.Op.ADD_FLAT, MANA_REGEN), self)


func spell(left: bool) -> StringName:
	return _hands[left].id


func equipped() -> bool:
	return spell(true) != &"" or spell(false) != &""


func casting() -> bool:
	return _hands[true].cast != null or _hands[false].cast != null


func cooldown(id: StringName) -> float:
	return _cooldown.get(id, 0.0)


func equip(id: StringName, left: bool) -> void:
	if id != &"" and not SpellRules.granted(id):
		return
	_remove(left)
	if id != &"":
		var hand := _hands[left]
		hand.id = id
		hand.glow = SpellDelivery.hand(id)
		_animator.spell_socket(left).add_child(hand.glow)
	if not equipped():
		_animator.sheathe_spells()
	changed.emit()


func clear() -> void:
	if not equipped():
		return
	_remove(true)
	_remove(false)
	_animator.sheathe_spells()
	changed.emit()


func _remove(left: bool) -> void:
	var hand := _hands[left]
	_cancel(hand)
	hand.id = &""
	if hand.glow:
		hand.glow.queue_free()
		hand.glow = null


func press(left: bool) -> void:
	var hand := _hands[left]
	if not hand.cast and hand.id != &"":
		hand.pending = true


func cancel_input() -> void:
	for hand: Hand in _hands.values():
		hand.pending = false
		if hand.cast and hand.id == LightningBolt.ID:
			_cancel(hand)


func _end_bolt(hand: Hand) -> void:
	hand.bolt.stop()
	hand.bolt = null
	_cooldown[hand.id] = hand.cast.cooldown


func _cancel(hand: Hand) -> void:
	if hand.bolt:
		_end_bolt(hand)
	elif hand.winding_up():
		SpellAudio.cancel(_player, hand.voice)
	hand.pending = false
	hand.cast = null
	hand.phase = -1.0
	hand.release = false


func _interrupt() -> void:
	_cancel(_hands[true])
	_cancel(_hands[false])


## Periodic damage and hits absorbed by poise can break Mend without
## interrupting a different spell in the other hand.
func _on_stat_changed(id: StringName, previous: float, current: float) -> void:
	if id != &"hp" or current >= previous:
		return
	for hand: Hand in _hands.values():
		if hand.id == &"mend" and hand.winding_up():
			_cancel(hand)
			notice.emit("Mend interrupted")


func _begin(hand: Hand) -> void:
	var bag: PlayerInventory = _bag if _bag else _player.get_node("Inventory").bag
	if bag.quantity(hand.id) == 0:
		return
	var definition := _sheet.database.get_spell(hand.id)
	if not definition:
		return
	if definition.id == &"mend" and _sheet.stats.get_fraction(&"hp") >= 1.0:
		notice.emit("Health full")
		return
	var other := _hands[not hand.left]
	if cooldown(hand.id) > 0.0 or (other.cast and other.id == hand.id):
		notice.emit(definition.display_name + " is recharging")
		return
	if _sheet.get_stat(&"mana") < definition.costs[&"mana"]:
		notice.emit("Not enough mana")
		return
	hand.cast = definition
	hand.elapsed = 0.0
	SpellAudio.cast(_player, hand.id, hand.voice)


func advance(delta: float) -> void:
	for id in _cooldown:
		_cooldown[id] = maxf(0.0, _cooldown[id] - delta)
	if not equipped():
		return
	var fighter: Combatant = _player.combatant
	if fighter.action != &"ready" or _player.duel_over:
		_interrupt()
	var silenced := _sheet.tags.has_tag(&"state.silenced")
	var disrupted := false
	for hand: Hand in _hands.values():
		if silenced and (hand.pending or hand.bolt or hand.winding_up()):
			_cancel(hand)
			disrupted = true
		elif hand.pending:
			_begin(hand)
			hand.pending = false
		_advance_hand(hand, delta)
	if disrupted:
		notice.emit("Silenced")

	# Solve the rig once, then release from the two resulting wrist sockets.
	var velocity: Vector3 = _player.model.global_basis.inverse() * _player.get_real_velocity()
	var lead := _hands[true].cast != null
	_animator.update_spells(delta, velocity, _player.is_on_floor(), spell(true), spell(false),
			lead, _hands[lead].phase, fighter.action, fighter.elapsed, _hands[not lead].phase)
	for hand: Hand in _hands.values():
		if hand.glow:
			hand.glow.visible = fighter.action != &"death"
			var size := 1.0
			if hand.phase >= 0.0:
				size = 1.0 + smoothstep(0.0, 1.0, hand.phase) if hand.phase < 1.0 else lerpf(0.1, 1.0, smoothstep(1.0, 2.0, hand.phase))
			hand.glow.scale = Vector3.ONE * size
		if hand.bolt or hand.release:
			_deliver(hand, delta)


func _advance_hand(hand: Hand, delta: float) -> void:
	hand.release = false
	hand.phase = -1.0
	if not hand.cast:
		return
	# A press still has to reach gameplay to start the spell. Poll the held
	# action so even a release swallowed by another control stops the stream.
	if hand.id == LightningBolt.ID and not Input.is_action_pressed(&"attack" if hand.left else &"guard"):
		if hand.bolt:
			_end_bolt(hand)
		elif hand.winding_up():
			_cancel(hand)
			return
	if hand.bolt:
		hand.phase = 1.0
		return
	var cast_time := hand.cast.cast_time
	var previous := hand.elapsed
	hand.elapsed += delta
	if hand.elapsed < cast_time:
		hand.phase = hand.elapsed / cast_time
	elif previous < cast_time:
		hand.release = true
		hand.phase = 1.0
	elif hand.elapsed < cast_time + RECOVERY:
		hand.phase = 1.0 + (hand.elapsed - cast_time) / RECOVERY
	else:
		hand.cast = null


func _deliver(hand: Hand, delta: float) -> void:
	var origin := _animator.spell_socket(hand.left).global_position
	var aim := _aim_point(origin, hand.cast.cast_range) if hand.cast.cast_range > 0.0 else _player.global_position
	if hand.bolt:
		if not hand.bolt.advance(delta, origin, aim):
			_end_bolt(hand)
		return
	if hand.id == &"mend" and _sheet.stats.get_fraction(&"hp") >= 1.0:
		notice.emit("Health full")
		_cancel(hand)
		return
	# The other hand may have spent the remaining mana during this windup.
	if not aim.is_finite() or not SpellRules.pay(_sheet, hand.cast):
		if aim.is_finite():
			notice.emit("Cannot cast " + hand.cast.display_name)
		SpellAudio.cancel(_player, hand.voice)
		_cancel(hand)
		return
	if hand.id == LightningBolt.ID:
		hand.bolt = LightningBolt.begin(_player, hand.cast)
		if not hand.bolt.advance(hand.elapsed - hand.cast.cast_time, origin, aim):
			_end_bolt(hand)
		hand.elapsed = hand.cast.cast_time
	else:
		_cooldown[hand.id] = hand.cast.cooldown
		SpellDelivery.launch(_player, hand.cast, origin, aim)


## Ward users can read an incoming cast before release, including a sustained
## beam. Only hostile gestures aimed near the defender count as a threat.
func threatens(body: CharacterBody3D) -> bool:
	if not casting() or not is_instance_valid(body):
		return false
	var chest := body.global_position + Vector3.UP * 1.15
	for hand: Hand in _hands.values():
		if not (hand.bolt or hand.winding_up()):
			continue
		if hand.id not in [&"fireball", &"explosion", &"ice_storm", &"hush", &"spark_lance", LightningBolt.ID]:
			continue
		var origin := _animator.spell_socket(hand.left).global_position
		var reach := hand.cast.cast_range
		var radius := 1.0
		if hand.id == &"ice_storm":
			radius = SpellDelivery.STORM_RADIUS
		elif hand.id == &"fireball":
			radius = SpellDelivery.FIRE_RADIUS
		elif hand.id == &"explosion":
			radius = SpellDelivery.EXPLOSION_RADIUS
		if origin.distance_to(chest) > reach + radius:
			continue
		var aim := _aim_point(origin, reach)
		if not aim.is_finite() or origin.is_equal_approx(aim):
			continue
		var closest := Geometry3D.get_closest_point_to_segment(chest, origin, aim)
		if closest.distance_to(chest) > radius:
			continue
		var ray := PhysicsRayQueryParameters3D.create(origin, chest, SpellDelivery.WORLD)
		if _player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			return true
	return false


func lock_point() -> Vector3:
	var target: CharacterBody3D = _player.opponent
	var height: float = target.strike_height if target is HerdAnimal else 1.1
	return target.global_position + Vector3.UP * height


## Free aim converges on the reticle, compensating for the offset shoulder
## camera. Delivery checks solids from the hand, even while locked on.
func _aim_point(origin: Vector3, reach: float) -> Vector3:
	if _player.target_locked and _player.opponent:
		return lock_point()
	var camera: Camera3D = _player.camera
	var centre := camera.get_viewport().get_visible_rect().get_center()
	var start := camera.project_ray_origin(centre)
	var end := start + camera.project_ray_normal(centre) * (reach + start.distance_to(origin))
	var query := PhysicsRayQueryParameters3D.create(start, end, 1 | 2 | 4 | 8, [_player.get_rid()])
	var contact := _player.get_world_3d().direct_space_state.intersect_ray(query)
	return contact.get("position", end)
