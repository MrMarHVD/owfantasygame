class_name SpellHands
extends RefCounted
## One cast at a time. Both hands share cooldowns, even across weapon swaps.
## The player advances the clock after moving so release uses the posed hand.

signal changed
signal notice(message: String)

const RECOVERY := 0.32
const MANA_REGEN := 8.0

var _player: CharacterBody3D
var _animator: PlayerAnimator
var _sheet: CharacterSheet
var _bag: PlayerInventory
var _hands: Dictionary[bool, StringName] = {true: &"", false: &""}
var _glows: Dictionary[bool, Node3D] = {}
var _cooldown: Dictionary[StringName, float] = {}
var _pending := false
var _left := false
var _cast: SpellDef
var _bolt: LightningBolt
var _elapsed := 0.0


func _init(player: CharacterBody3D, inventory: PlayerInventory = null) -> void:
	_bag = inventory
	_player = player
	_animator = player.animator
	_sheet = player.combatant.sheet
	_sheet.stats.stat_changed.connect(_on_stat_changed)
	_sheet.stats.add_modifier(StatModifier.create(&"mana_regen", StatModifier.Op.ADD_FLAT, MANA_REGEN), self)


func spell(left: bool) -> StringName:
	return _hands[left]


func equipped() -> bool:
	return spell(true) != &"" or spell(false) != &""


func casting() -> bool:
	return _cast != null


func cooldown(id: StringName) -> float:
	return _cooldown.get(id, 0.0)


func equip(id: StringName, left: bool) -> void:
	cancel_input()
	_remove(left)
	if id != &"":
		_hands[left] = id
		var glow := SpellDelivery.hand(id)
		_animator.spell_socket(left).add_child(glow)
		_glows[left] = glow
	if not equipped():
		_animator.sheathe_spells()
	changed.emit()


func clear() -> void:
	if not equipped():
		return
	cancel_input()
	_remove(true)
	_remove(false)
	_animator.sheathe_spells()
	changed.emit()


func _remove(left: bool) -> void:
	if _left == left:
		_interrupt()
	_hands[left] = &""
	if _glows.has(left):
		_glows[left].queue_free()
		_glows.erase(left)


func press(left: bool) -> void:
	if not casting() and not _pending and spell(left) != &"":
		_pending = true
		_left = left


func cancel_input() -> void:
	_pending = false
	if _cast and _cast.id == LightningBolt.ID:
		_interrupt()


func _end_bolt() -> void:
	_bolt.stop()
	_bolt = null
	_cooldown[_cast.id] = _cast.cooldown


func _interrupt() -> void:
	if _bolt:
		_end_bolt()
	elif _cast and _elapsed < _cast.cast_time:
		SpellAudio.cancel(_player)
	_cast = null


## Periodic damage and hits absorbed by poise can break the channel even
## without putting the combatant into the hit animation.
func _on_stat_changed(id: StringName, previous: float, current: float) -> void:
	if id == &"hp" and current < previous and _cast and _cast.id == &"mend" and _elapsed < _cast.cast_time:
		_interrupt()
		notice.emit("Mend interrupted")


func _begin() -> void:
	var bag: PlayerInventory = _bag if _bag else _player.get_node("Inventory").bag
	if bag.quantity(spell(_left)) == 0:
		return
	var definition := _sheet.database.get_spell(spell(_left))
	if not definition:
		return
	if _sheet.tags.has_tag(&"state.silenced"):
		notice.emit("Silenced")
		return
	if definition.id == &"mend" and _sheet.stats.get_fraction(&"hp") >= 1.0:
		notice.emit("Health full")
		return
	if cooldown(definition.id) > 0.0:
		notice.emit(definition.display_name + " is recharging")
		return
	if _sheet.get_stat(&"mana") < definition.costs[&"mana"]:
		notice.emit("Not enough mana")
		return
	_cast = definition
	_elapsed = 0.0
	SpellAudio.cast(_player, _cast.id)


func advance(delta: float) -> void:
	for id in _cooldown:
		_cooldown[id] = maxf(0.0, _cooldown[id] - delta)
	if not equipped():
		return
	var fighter: Combatant = _player.combatant
	if fighter.action != &"ready" or _player.duel_over:
		_interrupt()
	elif _cast and (_bolt or _elapsed < _cast.cast_time) and _sheet.tags.has_tag(&"state.silenced"):
		_interrupt()
		notice.emit("Silenced")
	elif _pending:
		_begin()
	_pending = false

	# A press still has to reach gameplay to start the spell. Poll the held
	# action so even a release swallowed by another control stops the stream.
	if _cast and _cast.id == LightningBolt.ID and not Input.is_action_pressed(&"attack" if _left else &"guard"):
		if _bolt:
			_end_bolt()
		elif _elapsed < _cast.cast_time:
			_interrupt()

	var phase := -1.0
	var release := false
	if _bolt:
		phase = 1.0
	elif _cast:
		var previous := _elapsed
		_elapsed += delta
		if _elapsed >= _cast.cast_time + RECOVERY:
			_cast = null
		elif _elapsed >= _cast.cast_time:
			release = previous < _cast.cast_time
			phase = 1.0 if release else 1.0 + (_elapsed - _cast.cast_time) / RECOVERY
		else:
			phase = _elapsed / _cast.cast_time

	var velocity: Vector3 = _player.model.global_basis.inverse() * _player.get_real_velocity()
	_animator.update_spells(delta, velocity, _player.is_on_floor(), spell(true), spell(false),
			_left, phase, fighter.action, fighter.elapsed)
	for left in _glows:
		var glow := _glows[left]
		glow.visible = fighter.action != &"death"
		var size := 1.0
		if _cast and left == _left:
			size = 1.0 + smoothstep(0.0, 1.0, phase) if phase < 1.0 else lerpf(0.1, 1.0, smoothstep(1.0, 2.0, phase))
		glow.scale = Vector3.ONE * size
	if _bolt:
		var palm := _animator.spell_socket(_left).global_position
		if not _bolt.advance(delta, palm, _aim_point(palm)):
			_end_bolt()
	elif release:
		if _cast.id == &"mend" and _sheet.stats.get_fraction(&"hp") >= 1.0:
			notice.emit("Health full")
			_cast = null
			return
		var origin := _animator.spell_socket(_left).global_position
		var aim := _aim_point(origin) if _cast.cast_range > 0.0 else _player.global_position
		if not aim.is_finite():
			# An ally may have moved in front of an AI caster during windup.
			SpellAudio.cancel(_player)
			_cast = null
		elif SpellRules.pay(_sheet, _cast):
			if _cast.id == LightningBolt.ID:
				_bolt = LightningBolt.begin(_player, _cast)
				if not _bolt.advance(_elapsed - _cast.cast_time, origin, aim):
					_end_bolt()
				_elapsed = _cast.cast_time
			else:
				_cooldown[_cast.id] = _cast.cooldown
				SpellDelivery.launch(_player, _cast, origin, aim)
		else:
			notice.emit("Cannot cast " + _cast.display_name)
			_cast = null


func lock_point() -> Vector3:
	var target: CharacterBody3D = _player.opponent
	var height: float = target.strike_height if target is HerdAnimal else 1.1
	return target.global_position + Vector3.UP * height


## Free aim converges on the reticle, compensating for the offset shoulder
## camera. Delivery checks solids from the hand, even while locked on.
func _aim_point(origin: Vector3) -> Vector3:
	if _player.target_locked and _player.opponent:
		return lock_point()
	var camera: Camera3D = _player.camera
	var centre := camera.get_viewport().get_visible_rect().get_center()
	var start := camera.project_ray_origin(centre)
	var end := start + camera.project_ray_normal(centre) * (_cast.cast_range + start.distance_to(origin))
	var query := PhysicsRayQueryParameters3D.create(start, end, 1 | 2 | 4 | 8, [_player.get_rid()])
	var contact := _player.get_world_3d().direct_space_state.intersect_ray(query)
	return contact.get("position", end)
