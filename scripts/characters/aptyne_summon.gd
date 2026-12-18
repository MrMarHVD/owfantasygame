class_name AptyneSummon
extends RefCounted
## Reserve a patch of floor during the gesture. A fighter can prevent the
## summoning by interrupting the caster or occupying the seal before release.

const SPELL: SpellDef = preload("res://data/combat/summon_skeleton.tres")
const BODY := preload("res://scenes/characters/sparring_partner.tscn")
const KITS := [&"longsword", &"shortsword", &"battleaxe", &"bow", &"mage"]
const LIMIT := 2
const INTERVAL := 10.0
const CHANCE := 0.30
const LIFETIME := 42.0
const RISE := 0.62

var _rng := RandomNumberGenerator.new()
var _elapsed := 0.0
var _pending := false
var _allies: Array[FactionFighter] = []
var _seal: AptyneSummonFX
var _point: Vector3
var _query := PhysicsShapeQueryParameters3D.new()


func _init() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.46
	capsule.height = 2.08
	_query.shape = capsule
	_query.collision_mask = 1 | 2 | 4 | 8 | 16


## Keep one casting opportunity until the next roll, even across combat transitions.
func advance(delta: float) -> void:
	_elapsed += delta
	while _elapsed + 0.000001 >= INTERVAL:
		_elapsed -= INTERVAL
		_pending = _rng.randf() < CHANCE and _has_room()


func take_roll() -> bool:
	var success := _pending
	_pending = false
	return success


func _has_room() -> bool:
	_allies = _allies.filter(func(ally): return is_instance_valid(ally) and ally.combatant.action != &"death")
	return _allies.size() < LIMIT


func begin(caster: Aptyne, direction: Vector3, side: float) -> bool:
	if is_instance_valid(_seal) or not _has_room():
		return false
	# Place reinforcements off the line of fire, favouring the side away
	# from the caster's strafe. Probe real floors, including subterranean ones.
	var space := caster.get_world_3d().direct_space_state
	for angle: float in [0.79, -0.79, 0.0, 1.47, -1.47, 2.4, -2.4, PI]:
		var p := caster.global_position + direction.rotated(Vector3.UP, angle * side) * SPELL.cast_range
		var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.2, p + Vector3.DOWN * 1.2, 1)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y < 0.87:
			continue
		p = hit.position
		if not _clear(caster, p) or WorldGen.get_water_level(p.x, p.z) != -INF:
			continue
		_point = p
		_seal = AptyneSummonFX.new()
		caster.add_child(_seal)
		_seal.place(p, hit.normal)
		return true
	return false


func _clear(caster: Aptyne, p: Vector3) -> bool:
	var space := caster.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(caster.global_position + Vector3.UP * 1.4, p + Vector3.UP, 1 | 2)
	ray.hit_from_inside = true
	if not space.intersect_ray(ray).is_empty():
		return false
	_query.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.15)
	return space.intersect_shape(_query, 1).is_empty()


func charge(amount: float) -> void:
	_seal.charge(amount)


func cancel() -> void:
	if is_instance_valid(_seal):
		_seal.queue_free()
		_seal = null


func release(caster: Aptyne, foe: CharacterBody3D, rng: RandomNumberGenerator) -> bool:
	var sheet := caster.get_node("CharacterSheet") as CharacterSheet
	var cost: float = SPELL.costs[&"mana"]
	if not is_instance_valid(_seal) or sheet.get_stat(&"mana") < cost or not _clear(caster, _point):
		return false
	sheet.stats.add_to_base_value(&"mana", -cost)
	_seal.release()
	_seal = null

	# Set up the kit before _ready equips it. Parent beside the caster so
	# fighter movement, ragdolls and spell delivery use the same scene space.
	var host := caster.get_parent() as Node3D
	var ally := BODY.instantiate() as CharacterBody3D
	ally.set_script(FactionFighter)
	var kit: StringName = KITS[rng.randi_range(0, KITS.size() - 1)]
	ally.fighter_seed = rng.randi()
	ally.faction = &"skeleton"
	ally.is_mage = kit == &"mage"
	if not ally.is_mage:
		ally.weapon_kind = kit
	ally.position = host.to_local(_point + Vector3.UP * 0.08)
	ally.add_to_group(&"oreum_summons")
	host.add_child(ally)
	# Keep den patrol routes and the observer clear, just like the garrison.
	for resident in caster.get_collision_exceptions():
		ally.add_collision_exception_with(resident)
		resident.add_collision_exception_with(ally)
	ArmorLoadout.outfit(ally)
	_allies.append(ally)
	caster.tree_exiting.connect(ally.queue_free)
	# The physical capsule reserves the seal as the bones rise through it.
	# Combat becomes active at the end of the rise, when the hands are clear.
	var facing := foe.global_position - _point if foe else _point - caster.global_position
	ally.model.global_rotation.y = atan2(facing.x, facing.z)
	ally.set_physics_process(false)
	var rest: float = ally.model.position.y
	ally.model.position.y = rest - 1.96
	ally.model.rotation.x = 0.36
	var arrival := ally.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	arrival.tween_property(ally.model, "position:y", rest, RISE)
	arrival.parallel().tween_property(ally.model, "rotation:x", 0.0, RISE)
	arrival.tween_callback(ally.set_physics_process.bind(true))
	arrival.tween_interval(LIFETIME)
	arrival.tween_callback(_collapse.bind(ally))
	arrival.tween_interval(2.0)
	arrival.tween_callback(ally.queue_free)
	return true


func dismiss() -> void:
	for ally in _allies:
		if is_instance_valid(ally):
			_collapse(ally)


static func _collapse(ally: FactionFighter) -> void:
	if ally.combatant.action != &"death":
		ally.combatant.sheet.stats.set_base_value(&"hp", 0.0)
