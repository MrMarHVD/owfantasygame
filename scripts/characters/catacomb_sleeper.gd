class_name CatacombSleeper
extends FactionFighter
## A tomb guard owns one bier for life. The actor, equipment, damage and
## collision remain present in repose, including during a fatal ambush.

const Rest := preload("res://scripts/characters/catacomb_rest.gd")
const Bier := preload("res://scripts/world/catacomb_bier.gd")
enum Phase { ASLEEP, RISING, WATCH, RECLINING }

## A fight can draw a warrior through a door or around a stone coffin.
## Remember the route and unwind it once both combat and searching finish.
class Vigil extends DenRoutine:
	var path: Array[Vector3] = []
	var face: Vector3
	var home: Vector3
	var direction: Vector3
	var remaining := 0.0

	func remember(point: Vector3) -> void:
		if point.distance_squared_to(path.back()) < .36:
			return
		for i in path.size():
			if point.distance_squared_to(path[i]) < .36:
				path.resize(i + 1)
				return
		path.append(point)

	func facing(_actor: CharacterBody3D) -> Vector3:
		return face

	func motion(actor: CharacterBody3D, delta: float) -> Vector3:
		var offset: Vector3 = (path.back() - actor.global_position).slide(Vector3.UP)
		while path.size() > 1 and offset.length() < .34:
			path.pop_back()
			offset = (path.back() - actor.global_position).slide(Vector3.UP)
		face = offset.normalized() if offset.length() > .18 else direction
		if offset.length() < .008:
			if actor.combatant.action == &"ready":
				remaining -= delta
			return Vector3.ZERO
		return (offset * 3.).limit_length(1.65)


var phase := Phase.ASLEEP
var _rest: Rest
var _vigil := Vigil.new()
var _bed: Transform3D
var _room: Transform3D
var _bones: MeshInstance3D
var _progress := 0.0
var _sleep_left := 0.0
var _scan_left := 0.0
var _alarmed := false


static func install(room: Node3D, garrison: Node3D, site_seed: int) -> void:
	var batch := CityMesh.new()
	for index in 2:
		var bed := Transform3D(Basis.IDENTITY, Vector3(-3.65, 0, -3.55 if index == 0 else 3.55))
		batch.frame = bed
		Bier.carve(batch, site_seed + index)
		var actor := FighterSpawner.PARTNER.instantiate() as CharacterBody3D
		actor.set_script(CatacombSleeper)
		var guard := actor as CatacombSleeper
		guard.name = "Sleeper%d_%d" % [site_seed, index]
		guard.faction = &"skeleton"
		guard.fighter_seed = hash([site_seed, &"vigil", index])
		guard._room = room.global_transform.affine_inverse()
		guard._bed = room.global_transform * bed
		guard.position = garrison.to_local(guard._bed.origin)
		guard.routine = guard._vigil
		garrison.add_child(guard)
		ArmorLoadout.outfit(guard)
		guard._settle()
	batch.instantiate(room, "WatchersBiers", OreicFurnishings.material())


func _settle() -> void:
	_vigil.name = "Vigil"
	add_child(_vigil)
	_vigil.home = _bed * (Vector3.RIGHT * Rest.POST)
	_vigil.direction = _bed.basis.x
	_vigil.face = _vigil.direction
	_vigil.path.append(_vigil.home)
	_bones = _rig.get_node("Bones")
	_rest = Rest.new(_rig, animator._longsword, $CollisionShape3D)
	_scan_left = _rng.randf_range(.01, .23)
	_pose()
	_sleep()


func _sleep() -> void:
	phase = Phase.ASLEEP
	_sleep_left = _rng.randf_range(150., 330.)
	_alarmed = false


func _occupied() -> bool:
	# Deliberately limited to the chamber. Passing a neighbouring tomb does
	# not wake its inhabitants even if a long corridor gives line of sight.
	var visitors := get_tree().get_nodes_in_group(FighterSenses.GROUP)
	if is_instance_valid(combatant.intruder):
		visitors.append(combatant.intruder.get_parent())
	for visitor: CharacterBody3D in visitors:
		if visitor.is_queued_for_deletion():
			continue
		if visitor.combatant.action == &"death" or not combatant.can_harm(visitor.combatant):
			continue
		var p := _room * visitor.global_position
		if absf(p.x) < 6. and absf(p.z) < 6. and p.y >= -.5 and p.y < 4.0:
			return true
	return false


func _pose() -> void:
	_rest.pose(_progress, _bed, self, model)
	var glow := smoothstep(.0, .16, _progress)
	_bones.set_instance_shader_parameter(&"ember_strength", glow)
	_bones.set_instance_shader_parameter(&"violet_eyes", glow > 0.0)


func _physics_process(delta: float) -> void:
	if combatant.action == &"death":
		super._physics_process(delta)
		return
	if phase == Phase.WATCH:
		super._physics_process(delta)
		if target or _senses.searching or combatant.action != &"ready":
			_vigil.remember(global_position)
			_vigil.remaining = maxf(8., _vigil.remaining)
		elif _vigil.remaining <= 0.:
			if _occupied():
				_vigil.remaining = 2.
			elif global_position.distance_to(_vigil.home) < .075:
				phase = Phase.RECLINING
				velocity = Vector3.ZERO
				_alarmed = false
		return
	if not _alarmed:
		_scan_left -= delta
		if _scan_left <= 0.:
			_scan_left = .23
			_alarmed = _occupied()
		if combatant.action != &"ready" or _senses.searching:
			_alarmed = true
		_sleep_left -= delta
		if _alarmed or (phase == Phase.ASLEEP and _sleep_left <= 0.):
			phase = Phase.RISING
	if phase == Phase.ASLEEP:
		return
	combatant.advance(delta)
	var rising := phase == Phase.RISING
	var duration := 2.9
	if rising:
		duration = 1.55 if _alarmed else 2.55
	_progress = move_toward(_progress, 1. if rising else 0., delta / duration)
	_pose()
	if _progress >= 1.:
		apply_floor_snap()
		phase = Phase.WATCH
		_vigil.remaining = _rng.randf_range(12., 26.)
	elif _progress <= 0.:
		_sleep()
