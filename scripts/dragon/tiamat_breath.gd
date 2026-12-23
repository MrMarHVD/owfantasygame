class_name TiamatBreath
extends Node3D
## One saving throw per creature per exhalation. The muzzle and the growing
## front are shared by the visible plume and the world-space damage volume.

const Plume := preload("res://scripts/dragon/tiamat_plume.gd")
const FOOT := 0.3048
const LINE := 120.0 * FOOT
const CONE := 90.0 * FOOT
const LINE_RADIUS := 5.0 * FOOT
const SAVE_DC := 27
const DAMAGE := {&"black": 670, &"blue": 880, &"green": 770, &"red": 910, &"white": 720}
const ELEMENT := {
	&"black": &"acid", &"blue": &"lightning", &"green": &"poison", &"red": &"fire", &"white": &"cold",
}
const SPEED := {&"black": 68.0, &"blue": 380.0, &"green": 38.0, &"red": 85.0, &"white": 60.0}
const RESIDUE := {&"red": &"burning", &"white": &"chilled", &"blue": &"shocked"}

var _owner_body: RedDragon
var _area := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _struck := {}
var _head: StringName
var _front := 0.0
var _rng := RandomNumberGenerator.new()
var _plume := Plume.new()
var _full: SpellDef
var _half: SpellDef


func setup(owner_body: RedDragon) -> void:
	_owner_body = owner_body
	_rng.seed = owner_body.fighter_seed
	_ray.collision_mask = SpellDelivery.WORLD
	_ray.hit_from_inside = true
	_area.collision_mask = SpellDelivery.CHARACTERS
	_area.exclude = [owner_body.get_rid()]
	_area.shape = BoxShape3D.new()
	_plume._dragon = owner_body
	add_child(_plume)


func charge(head: StringName, mouth: Vector3, strength: float) -> void:
	_plume.charge(head, mouth, strength)


func advance(delta: float, head: StringName, mouth: Vector3, direction: Vector3, strength: float) -> void:
	if strength <= 0.0 or direction.is_zero_approx() or not DAMAGE.has(head):
		_head = &""
		_front = 0.0
		_struck.clear()
		_plume.release(delta)
		return
	if head != _head:
		_head = head
		_front = 0.0
		_struck.clear()
		_full = _payload(head, DAMAGE[head])
		_half = _payload(head, DAMAGE[head] * 0.5)
		_plume.begin(head)
	var line := head in [&"black", &"blue"]
	var limit := LINE if line else CONE
	_front = minf(limit, _front + SPEED[head] * delta)
	var axis := direction.normalized()
	var hit := _solid(mouth, mouth + axis * _front)
	var reach := mouth.distance_to(hit.position) if hit else _front
	if reach <= 0.01:
		_plume.release(delta)
		return
	var side := (Vector3.RIGHT if absf(axis.y) > 0.99 else Vector3.UP).cross(axis).normalized()
	var frame := Basis(side, axis, side.cross(axis))
	_plume.flow(delta, mouth, frame, reach, strength, hit, limit, LINE_RADIUS if line else 0.0)
	# Do not hit before a faint opening wisp fills the volume.
	if strength >= 0.35:
		_sweep(mouth, frame, reach, line)


func _solid(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func _sweep(mouth: Vector3, frame: Basis, reach: float, line: bool) -> void:
	var width := LINE_RADIUS * 2.0 if line else reach
	_area.shape.size = Vector3(width, reach, width)
	_area.transform = Transform3D(frame, mouth + frame.y * (reach * 0.5))
	for hit in get_world_3d().direct_space_state.intersect_shape(_area, 256):
		var body := hit.collider as CharacterBody3D
		if not body or _struck.has(body.get_instance_id()) or not RedDragon.can_attack(body):
			continue
		var point := RedDragon.vital_point(body)
		var along := frame.y.dot(point - mouth)
		if along < 0.0 or along > reach:
			continue
		# 5e cones are one metre across per metre travelled.
		var radius := LINE_RADIUS if line else along * 0.5
		if point.distance_squared_to(mouth + frame.y * along) > radius * radius:
			continue
		if not _solid(mouth, point).is_empty():
			continue
		_struck[body.get_instance_id()] = true
		var victim := body.get_node("Combatant") as Combatant
		# A timed dodge avoids the complete sweep, including its trailing gas.
		if victim._evading():
			continue
		var attribute := &"stability" if _head == &"green" else &"flow"
		var saved := TiamatSaves.passes(victim.sheet, attribute, SAVE_DC, _rng)
		if not SpellRules.hit(_owner_body.combatant.sheet, victim, _half if saved else _full):
			continue
		_plume.contact(body, victim, point)
		if victim.action != &"death":
			victim.projectile_hit.emit(_owner_body, frame.y)


## Use the sheet's average damage at ten game health per point. A short
## visible residue shares the game's existing elemental effect lifecycles,
## without applying extra periodic damage, slows or recovery penalties.
static func _payload(head: StringName, damage: float) -> SpellDef:
	var hp := StatModifier.new()
	hp.stat_id = &"hp"
	hp.value = -damage
	var burst := EffectDef.new()
	burst.duration_policy = EffectDef.DurationPolicy.INSTANT
	burst.base_changes = [hp]
	var spell := SpellDef.new()
	spell.id = StringName("tiamat_" + String(ELEMENT[head]))
	spell.element_ids = [ELEMENT[head]]
	spell.targeting = SpellDef.Targeting.AREA
	spell.target_effects = [burst]
	if RESIDUE.has(head):
		var residue := EffectDef.new()
		residue.id = StringName(String(spell.id) + "_residue")
		residue.duration = 1.7
		residue.save_with_character = false
		residue.granted_tags = [RESIDUE[head]]
		spell.target_effects.append(residue)
	return spell
