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
var _hands: Dictionary[bool, StringName] = {true: &"", false: &""}
var _glows: Dictionary[bool, Node3D] = {}
var _cooldown: Dictionary[StringName, float] = {}
var _pending := false
var _left := false
var _cast: SpellDef
var _elapsed := 0.0


func _init(player: CharacterBody3D) -> void:
	_player = player
	_animator = player.animator
	_sheet = player.combatant.sheet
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
		var glow := FireballFX.hand() if id == &"fireball" else IceStormFX.hand()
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


func _interrupt() -> void:
	if _cast and _elapsed < _cast.cast_time:
		SpellAudio.cancel(_player)
	_cast = null


func _begin() -> void:
	if _player.get_node("Inventory").bag.quantity(spell(_left)) == 0:
		return
	var definition := _sheet.database.get_spell(spell(_left))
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
	elif _pending:
		_begin()
	cancel_input()

	var phase := -1.0
	var release := false
	if _cast:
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
	if release:
		if SpellRules.pay(_sheet, _cast):
			_cooldown[_cast.id] = _cast.cooldown
			var origin := _animator.spell_socket(_left).global_position
			SpellDelivery.launch(_player, _cast, origin, _aim_point(origin))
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
