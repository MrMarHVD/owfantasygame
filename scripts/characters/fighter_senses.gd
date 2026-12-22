class_name FighterSenses
extends RefCounted
## Staggered sight and sound checks for one faction fighter. A clue gives the
## controller a place to search, never a live target to strike through cover.

const GROUP := FighterGrid.GROUP
const SIGHT := 28.0
const AWARENESS := 10.0
const PERIPHERAL_COS := 0.216  # 155 degree horizontal field of view.
const MEMORY := 3.5
const EYES := Vector3.UP * 1.61

var searching := false
var last_known := Vector3.ZERO

var _actor: CharacterBody3D
var _tracked: CharacterBody3D
var _attacker: CharacterBody3D
var _threat_time := 0.0
var _memory := 0.0
var _scan_in := 0.0
var _gaze := Vector3.BACK
var _check_in := 0.0
var _ray := PhysicsRayQueryParameters3D.new()


func setup(actor: CharacterBody3D) -> void:
	_actor = actor
	_actor.add_to_group(GROUP)
	# The preview and creative mode are for observing the watch undisturbed.
	# Reinforcements inherit the same allegiance from the garrison.
	if actor.get_parent().is_in_group(&"oreic_defenders"):
		var player := actor.get_tree().get_first_node_in_group("player")
		if player and player.get("creative_mode") == false:
			actor.combatant.intruder = player.get_node_or_null("Combatant")
	_actor.combatant.projectile_hit.connect(_incoming_fire)
	_ray.collision_mask = 1 | 2  # Terrain, trees and other solid props.
	_ray.hit_from_inside = true
	_scan_in = float(hash(actor.fighter_seed) % 13) / 60.0


func hurt_by(attacker: CharacterBody3D) -> void:
	if _enemy(attacker):
		_attacker = attacker
		_threat_time = 2.2
		_scan_in = 0.0


## A blast from behind gives away the incoming direction. Turn and look
## along that line, but still require a sighting to acquire the caster.
func _incoming_fire(attacker: CharacterBody3D, direction: Vector3) -> void:
	if not _enemy(attacker):
		return
	hurt_by(attacker)
	if (_tracked and not searching) or direction.is_zero_approx():
		return
	_tracked = attacker
	last_known = _actor.global_position - direction.slide(Vector3.UP).normalized() * 6.0
	searching = true
	_memory = 1.8


func update(delta: float, look_yaw := 0.0) -> CharacterBody3D:
	if _actor.combatant.sheet and _actor.combatant.sheet.tags.has_tag(&"state.blinded"):
		_tracked = null
		searching = false
		return null
	_scan_in -= delta
	_check_in -= delta
	_threat_time -= delta
	_memory -= delta
	if _memory > 0.0 and (not is_instance_valid(_tracked) or not _enemy(_tracked)):
		_memory = 0.0
		_scan_in = 0.0
	if _memory <= 0.0:
		searching = false
		_tracked = null
	if _scan_in <= 0.0:
		_gaze = _actor.model.global_basis.z.rotated(Vector3.UP, look_yaw)
		_scan()
		_scan_in = 0.18 if _tracked else 0.30
		_check_in = 0.06
	elif _tracked and not searching and _check_in <= 0.0:
		# Verify the moving contact more often than searching the group.
		_check_in = 0.06
		var point := _tracked.global_position
		if _within_arc(point - _actor.global_position) and _clear_view(_tracked):
			last_known = point
		else:
			searching = true
	return null if searching else _tracked


func _enemy(body: CharacterBody3D) -> bool:
	return (is_instance_valid(body) and body.is_inside_tree() and not body.is_queued_for_deletion()
			and ((body.is_in_group(GROUP) and body.faction != _actor.faction)
				or (is_instance_valid(_actor.combatant.intruder) and body == _actor.combatant.intruder.get_parent()
					and body.collision_layer != 0))
			and body.combatant.action != &"death")


func _scan() -> void:
	var origin := _actor.global_position
	var fighters := FighterGrid.nearby(_actor.get_tree(), origin, SIGHT)
	# Spread across nearby opponents when allies have already paired off.
	var engaged := {}
	var enemies: Array[CharacterBody3D] = []
	var intruder: CharacterBody3D
	if is_instance_valid(_actor.combatant.intruder):
		intruder = _actor.combatant.intruder.get_parent() as CharacterBody3D
	# Group members are already in the tree. Classify them once before
	# scoring threats, since later allies can change an earlier foe's cost.
	for fighter: CharacterBody3D in fighters:
		if fighter == _actor or fighter.combatant.action == &"death":
			continue
		var allied: bool = fighter.faction == _actor.faction
		if allied and is_instance_valid(fighter.target) and origin.distance_squared_to(fighter.global_position) < 100.0:
			engaged[fighter.target] = engaged.get(fighter.target, 0) + 1
		if (not allied or fighter == intruder) and not fighter.is_queued_for_deletion():
			enemies.append(fighter)
	if intruder and not intruder.is_in_group(GROUP) and _enemy(intruder):
		enemies.append(intruder)
	var best: CharacterBody3D
	var best_cost := INF
	var heard: CharacterBody3D
	var hearing := 6.0
	if _actor.combatant.sheet and _actor.combatant.sheet.tags.has_tag(&"state.deafened"):
		hearing = 0.0
	for foe in enemies:
		var offset := foe.global_position - origin
		if not _within_arc(offset):
			continue
		var distance := offset.length()
		# A small commitment bonus prevents thrashing between similar targets.
		# A flanker landing a blow or closing to strike can still take priority.
		var cost := distance + 2.0 * mini(engaged.get(foe, 0), 2)
		if foe == _tracked:
			cost -= 1.6
		if _threat_time > 0.0 and foe == _attacker:
			cost -= 4.0
		if distance < 3.5:
			var toward_actor := -offset.normalized()
			if foe.model.global_basis.z.dot(toward_actor) > 0.65 and (
					foe.combatant.winding_up() or foe.get_real_velocity().dot(toward_actor) > 2.5):
				cost -= 3.0
		if cost >= best_cost:
			continue
		if _clear_view(foe):
			best = foe
			best_cost = cost
		elif distance < hearing and foe.get_real_velocity().length_squared() > 4.0:
			heard = foe
			hearing = distance

	if best:
		_tracked = best
		last_known = best.global_position
		searching = false
		_memory = MEMORY
	elif heard and not _tracked:
		# Footsteps are imprecise. Don't track motion behind a wall.
		_tracked = heard
		last_known = heard.global_position.snapped(Vector3(2.0, 0.0, 2.0))
		searching = true
		_memory = 1.8
	elif _tracked:
		searching = true


func _within_arc(offset: Vector3) -> bool:
	var d2 := offset.length_squared()
	if d2 <= AWARENESS * AWARENESS:
		return true
	offset.y = 0.0
	return d2 <= SIGHT * SIGHT and _gaze.dot(offset.normalized()) >= PERIPHERAL_COS


func _clear_view(body: CharacterBody3D) -> bool:
	var point := body.global_position
	var space := _actor.get_world_3d().direct_space_state
	_ray.from = _actor.global_position + EYES
	_ray.to = point + Vector3.UP * 1.15
	if space.intersect_ray(_ray).is_empty():
		return true
	# A low stone wall may hide the torso but leave the head visible.
	var height := EYES.y
	if body is Villager:
		height = minf(height, body.current_height)
	_ray.to = point + Vector3.UP * height
	return space.intersect_ray(_ray).is_empty()
