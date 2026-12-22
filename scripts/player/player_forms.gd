class_name PlayerForms
extends RefCounted
## Keep the explorer as the streaming anchor, camera and inventory owner.
## Exactly one body moves, collides and accepts combat input at a time.

var actor: OcoptonAvatar
var _first_person := false
var _pitch := 0.0
var _zoom := 0.0
var _ticks := false
var _layer := 0
var _mask := 0
var _cooldowns: Dictionary[StringName, float] = {}
var _melee_wait := 0.0
var _left_at := 0


func blocked(player: CharacterBody3D) -> String:
	var body := actor as CharacterBody3D if actor else player
	if player.opponent or player.duel_over:
		return "Form fixed for this encounter"
	if player.is_swimming or OcoptonHold.held(body) or body.combatant.action not in [&"ready", &"guard"]:
		return "Cannot change form right now"
	return ""


func _transfer(source: Combatant, destination: Combatant) -> void:
	for pool: StringName in [&"hp", &"mana"]:
		var fraction := source.sheet.stats.get_fraction(pool)
		destination.sheet.stats.set_base_value(pool, fraction * destination.sheet.get_stat("max_" + pool))


func enter(player: CharacterBody3D) -> void:
	_first_person = player.first_person
	_pitch = player._camera_pitch
	_zoom = player._target_zoom
	_layer = player.collision_layer
	_mask = player.collision_mask
	if player.flying:
		player._stop_flight()
	if player.bow:
		player.bow.cancel()
	player.spells._interrupt()
	player.combatant.cancel_action()
	_ticks = player.combatant.sheet.process_ticks
	player.combatant.sheet.process_ticks = false
	player.set_first_person(false)
	player.set_zoom(5.4)
	player._camera_pitch = -.30
	player.set_physics_process(false)
	player.model.hide()
	player.collision_layer = 0
	player.collision_mask = 0
	actor = OcoptonAvatar.new()
	actor.name = "PlayableOcopton"
	actor.player = player
	actor.position = player.position
	actor.rotation.y = player._camera_yaw + PI
	player.active_form = actor
	player.get_parent().add_child(actor)
	player.spring_arm.add_excluded_object(actor.get_rid())
	_transfer(player.combatant, actor.combatant)
	var elapsed := float(Engine.get_physics_frames() - _left_at) / Engine.physics_ticks_per_second
	for id in _cooldowns:
		actor._cooldowns[id] = maxf(0, _cooldowns[id] - elapsed)
	actor._melee_wait = maxf(0, _melee_wait - elapsed)


func leave(player: CharacterBody3D) -> void:
	player.spring_arm.remove_excluded_object(actor.get_rid())
	player.active_form = null
	player.collision_layer = _layer
	player.collision_mask = _mask
	player.velocity = actor.velocity
	player._model_yaw = actor.rotation.y
	player.model.show()
	player.combatant.sheet.process_ticks = _ticks
	player.set_physics_process(true)
	player.set_zoom(_zoom)
	player._camera_pitch = _pitch
	player.set_first_person(_first_person and actor.combatant.action != &"death")
	_transfer(actor.combatant, player.combatant)
	actor.retire()
	_cooldowns = actor._cooldowns.duplicate()
	_melee_wait = actor._melee_wait
	_left_at = Engine.get_physics_frames()
	actor = null
