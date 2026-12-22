class_name AptyneSummon
extends RefCounted
## Reserve the floor during the gesture. A fighter can interrupt the cast
## or stand over one seal to prevent just that reinforcement from rising.

const SPELL: SpellDef = preload("res://data/combat/summon_skeleton.tres")
const BODY := preload("res://scenes/characters/sparring_partner.tscn")
const KITS := [&"longsword", &"shortsword", &"battleaxe", &"bow", &"mage"]
const LIMIT := 2
const BOSS_LIMIT := 4
const SINGLE_ANGLES := [0.79, -0.79, 0.0, 1.47, -1.47, 2.4, -2.4, PI]
const BOSS_ANGLES := [PI / 4, -PI / 4, 3 * PI / 4, -3 * PI / 4, PI / 2, -PI / 2, 0.0, PI]
const INTERVAL := 10.0
const CHANCE := 0.30
const LIFETIME := 42.0
const RISE := 0.62

var _rng := RandomNumberGenerator.new()
var _elapsed := 0.0
var _pending := false
var _allies: Array[FactionFighter] = []
var _limit := LIMIT
var _seals: Dictionary[Vector3, AptyneSummonFX] = {}
var _point: Vector3
var _seal: AptyneSummonFX:
	get:
		return _seals.get(_point)
var _query := PhysicsShapeQueryParameters3D.new()


func _init() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.46
	capsule.height = 2.08
	_query.shape = capsule
	_query.collision_mask = 1 | 2 | 4 | 8 | 16


func configure_boss() -> void:
	_limit = BOSS_LIMIT


## Keep one casting opportunity until the next roll, even across combat transitions.
func advance(delta: float) -> void:
	_elapsed += delta
	while _elapsed + 0.000001 >= INTERVAL:
		_elapsed -= INTERVAL
		_pending = _rng.randf() < CHANCE and _living().size() < _limit


func take_roll() -> bool:
	var success := _pending
	_pending = false
	return success


func _living() -> Array[FactionFighter]:
	return _allies.filter(func(ally):
		return is_instance_valid(ally) and not ally.is_queued_for_deletion() and ally.combatant.action != &"death")


## Aim without reserving the floor, starting effects or changing the squad.
func preview(caster: Aptyne, direction: Vector3, side: float) -> Array[Vector3]:
	return _sites(caster, direction, side, _living().size()).keys()


func begin(caster: Aptyne, direction: Vector3, side: float) -> bool:
	_allies = _living()
	var sites := _sites(caster, direction, side, _allies.size())
	for p: Vector3 in sites:
		if _seals.is_empty():
			_point = p
		var seal := AptyneSummonFX.new()
		caster.add_child(seal)
		seal.place(p, sites[p])
		_seals[p] = seal
	return not sites.is_empty()


func _sites(caster: Aptyne, direction: Vector3, side: float, living: int) -> Dictionary[Vector3, Vector3]:
	var sites: Dictionary[Vector3, Vector3] = {}
	if not _seals.is_empty() or living >= _limit or not direction.is_finite():
		return sites
	# Aptyne favour a single flank. Ocopton reserve four quadrants first,
	# then try the gaps to accommodate walls and previously raised allies.
	var boss := _limit == BOSS_LIMIT
	var count := _limit - living if boss else 1
	var forward := direction.slide(Vector3.UP).normalized()
	if forward.is_zero_approx():
		forward = caster.global_basis.z
	var turn := -1.0 if side < 0.0 else 1.0
	var space := caster.get_world_3d().direct_space_state
	for angle: float in (BOSS_ANGLES if boss else SINGLE_ANGLES):
		var p := caster.global_position + forward.rotated(Vector3.UP, angle * turn) * SPELL.cast_range
		var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.2, p + Vector3.DOWN * 1.2, 1)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y < 0.87:
			continue
		p = hit.position
		if sites.has(p) or not _clear(caster, p) or WorldGen.get_water_level(p.x, p.z) != -INF:
			continue
		sites[p] = hit.normal
		if sites.size() == count:
			break
	return sites


func _clear(caster: Aptyne, p: Vector3) -> bool:
	var space := caster.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(caster.global_position + Vector3.UP * 1.4, p + Vector3.UP, 1 | 2)
	ray.hit_from_inside = true
	if not space.intersect_ray(ray).is_empty():
		return false
	_query.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.15)
	return space.intersect_shape(_query, 1).is_empty()


func charge(amount: float) -> void:
	for seal: AptyneSummonFX in _seals.values():
		seal.charge(amount)


func cancel() -> void:
	for seal: AptyneSummonFX in _seals.values():
		if is_instance_valid(seal):
			seal.queue_free()
	_seals.clear()


func release(caster: Aptyne, foe: CharacterBody3D, rng: RandomNumberGenerator) -> bool:
	var sheet := caster.get_node("CharacterSheet") as CharacterSheet
	var cost: float = SPELL.costs[&"mana"]
	if sheet.get_stat(&"mana") < cost:
		cancel()
		return false
	var paid := false
	for point: Vector3 in _seals:
		var seal := _seals[point]
		if not is_instance_valid(seal):
			continue
		var ground := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.1, point + Vector3.DOWN * 0.1, 1)
		if not _clear(caster, point) or caster.get_world_3d().direct_space_state.intersect_ray(ground).is_empty():
			seal.queue_free()
			continue
		if not paid:
			sheet.stats.add_to_base_value(&"mana", -cost)
			paid = true
		seal.release()
		_raise(caster, foe, rng, point)
	_seals.clear()
	return paid


func _raise(caster: Aptyne, foe: CharacterBody3D, rng: RandomNumberGenerator, point: Vector3) -> void:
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
	ally.position = host.to_local(point + Vector3.UP * 0.08)
	ally.add_to_group(&"oreum_summons")
	host.add_child(ally)
	if caster is AptyneCaster and is_instance_valid(caster.combatant.intruder):
		ally.combatant.intruder = caster.combatant.intruder
	if caster is AptyneCaster and caster.routine:
		caster.routine.allow_passage(ally)
	ArmorLoadout.outfit(ally)
	_allies.append(ally)
	caster.tree_exiting.connect(ally.queue_free)
	# The physical capsule reserves the seal as the bones rise through it.
	# Combat becomes active at the end of the rise, when the hands are clear.
	var facing := foe.global_position - point if is_instance_valid(foe) else point - caster.global_position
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


func dismiss() -> void:
	cancel()
	for ally in _allies:
		if is_instance_valid(ally):
			_collapse(ally)


static func _collapse(ally: FactionFighter) -> void:
	if ally.combatant.action != &"death":
		ally.combatant.sheet.stats.set_base_value(&"hp", 0.0)
