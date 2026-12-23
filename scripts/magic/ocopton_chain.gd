class_name OcoptonChain
extends Node
## Boss-only lightning channel. The first victim conducts each return stroke
## to the three closest exposed enemies. Losing the primary breaks every link.

const SPELL: SpellDef = preload("res://data/combat/ocopton_chain.tres")
const DURATION := 2.45
const RADIUS := 5.5
const MAX_FORKS := 3

var _caster: CharacterBody3D
var _source: Combatant
var _primary: CharacterBody3D
var _links: Array[CharacterBody3D] = []
var _beam := LightningBoltFX.new()
var _forks := LightningRibbons.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _area := PhysicsShapeQueryParameters3D.new()
var _rng := RandomNumberGenerator.new()
var _elapsed := 0.0
var _pulses := 0
var _redraw := 0.0


static func begin(caster: CharacterBody3D, primary: CharacterBody3D) -> OcoptonChain:
	if not is_instance_valid(caster) or not caster.is_inside_tree() or caster.is_in_group("player"):
		return null
	var source := caster.get_node_or_null("Combatant") as Combatant
	if not source or not source.sheet or not _ready_to_cast(source) or not _enemy(source, primary):
		return null
	if source.sheet.get_stat(&"mana") < SPELL.costs[&"mana"]:
		return null
	var chain := OcoptonChain.new()
	chain.name = "OcoptonChain"
	chain._caster = caster
	chain._source = source
	chain._primary = primary
	chain._ray.exclude = [caster.get_rid()]
	chain._ray.hit_from_inside = true
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	chain._area.shape = sphere
	chain._area.collision_mask = SpellDelivery.CHARACTERS
	chain._area.exclude = [caster.get_rid(), primary.get_rid()]
	caster.add_child(chain)
	chain.add_child(chain._beam)
	chain._forks.top_level = true
	chain.add_child(chain._forks)
	SpellAudio.lightning_start(caster)
	return chain


static func _ready_to_cast(source: Combatant) -> bool:
	return source.action == &"ready" and source.sheet.get_stat(&"hp") > 0.0 \
			and not source.sheet.tags.has_tag(&"state.silenced")


static func _enemy(source: Combatant, body: CharacterBody3D) -> bool:
	if not is_instance_valid(body) or not body.is_inside_tree() or body.is_queued_for_deletion():
		return false
	var target := body.get_node_or_null("Combatant") as Combatant
	return target and target != source and target.sheet and target.action != &"death" and source.can_harm(target)


func stop() -> void:
	if is_queued_for_deletion():
		return
	for body in _links:
		_release(body)
	_links.clear()
	_release(_primary)
	_beam.hide()
	_forks.hide()
	SpellAudio.lightning_stop(_caster)
	queue_free()


func _release(body: Variant) -> void:
	if is_instance_valid(body):
		OcoptonHold.release(body, self, &"shock")


func _trace(start: Vector3, end: Vector3, mask := SpellDelivery.WORLD) -> Dictionary:
	if start.is_equal_approx(end):
		return {}
	_ray.from = start
	_ray.to = end
	_ray.collision_mask = mask
	return _caster.get_world_3d().direct_space_state.intersect_ray(_ray)


func advance(delta: float, origin: Vector3) -> bool:
	if is_queued_for_deletion():
		return false
	if not is_instance_valid(_primary) or not _ready_to_cast(_source) \
			or not _enemy(_source, _primary) or not origin.is_finite():
		stop()
		return false
	var chest := _caster.global_position + Vector3.UP * 1.25
	var center := RedDragon.vital_point(_primary)
	if origin.distance_to(center) > SPELL.cast_range:
		stop()
		return false
	# A shield of bodies or a wall cuts the main channel even between pulses.
	var hit := _trace(chest, origin)
	if hit.is_empty():
		hit = _trace(origin, center, SpellDelivery.WORLD | SpellDelivery.CHARACTERS)
	else:
		origin = chest
	if hit.get("collider") != _primary:
		if not hit.is_empty() and not hit.collider is CharacterBody3D:
			_flash(origin, hit.position)
			SpellAudio.impact(_caster.get_parent(), LightningBolt.ID, hit.position)
		stop()
		return false
	var contact: Vector3 = hit.position
	_beam.update_arc(origin, contact, true)
	_elapsed += delta
	_redraw -= delta
	for i in range(_links.size() - 1, -1, -1):
		var body := _links[i]
		if not is_instance_valid(body) or not _enemy(_source, body) or not _connected(center, body):
			_unlink(i)
	while _pulses * LightningBolt.INTERVAL < DURATION and _elapsed + .000001 >= _pulses * LightningBolt.INTERVAL:
		if not _pulse(origin, contact, center):
			stop()
			return false
		_pulses += 1
	if _elapsed >= DURATION:
		stop()
		return false
	if _redraw <= 0.0:
		_draw_forks(center)
	return true


func _connected(center: Vector3, body: CharacterBody3D) -> bool:
	var point := RedDragon.vital_point(body)
	return center.distance_squared_to(point) <= RADIUS * RADIUS and _trace(center, point).is_empty()


func _unlink(index: int) -> void:
	_release(_links[index])
	_links.remove_at(index)
	_redraw = 0.0


## Keep established links until broken. Acquire empty slots only on a paid
## pulse, measured from the original target so the chain cannot walk away.
func _collect(center: Vector3) -> void:
	if _links.size() >= MAX_FORKS:
		return
	_area.transform.origin = center
	var candidates: Array[CharacterBody3D] = []
	for hit in _caster.get_world_3d().direct_space_state.intersect_shape(_area, 64):
		var body := hit.collider as CharacterBody3D
		if not body or body.is_in_group("player") or body in _links or body in candidates:
			continue
		if _enemy(_source, body) and _connected(center, body):
			candidates.append(body)
	candidates.sort_custom(func(a: CharacterBody3D, b: CharacterBody3D) -> bool:
		return center.distance_squared_to(RedDragon.vital_point(a)) < center.distance_squared_to(RedDragon.vital_point(b)))
	for body in candidates:
		_links.append(body)
		_redraw = 0.0
		if _links.size() == MAX_FORKS:
			break


## A lethal pulse or grounding on stone may close the channel on its first
## frame. Give that last stroke a brief visual tail without retaining a hold.
func _flash(origin: Vector3, contact: Vector3) -> void:
	var flash := LightningBoltFX.new()
	flash.name = "ReturnStroke"
	_caster.get_parent().add_child(flash)
	flash.update_arc(origin, contact, true)
	flash.create_tween().tween_callback(flash.queue_free).set_delay(.12)


func _strike(body: CharacterBody3D, origin: Vector3, contact: Vector3) -> bool:
	var target := body.get_node("Combatant") as Combatant
	if not SpellRules.hit(_source.sheet, target, SPELL):
		return false
	if target.action == &"death":
		_flash(origin, contact)
	else:
		OcoptonHold.apply(body, self, &"shock", LightningBolt.INTERVAL + .075)
		ElectrocutionFX.apply(body, target.sheet, contact)
		target.projectile_hit.emit(_caster, origin.direction_to(contact))
	return true


func _pulse(origin: Vector3, contact: Vector3, center: Vector3) -> bool:
	var cost: float = SPELL.costs[&"mana"]
	if _source.sheet.get_stat(&"mana") < cost:
		return false
	_source.sheet.stats.add_to_base_value(&"mana", -cost)
	if not _strike(_primary, origin, contact):
		return false
	_collect(center)
	for i in range(_links.size() - 1, -1, -1):
		var body := _links[i]
		var point := RedDragon.vital_point(body)
		if not _strike(body, center, point) or not _enemy(_source, body):
			_unlink(i)
	# Rotate the sound of successive impacts instead of stacking four voices.
	var voice := _pulses % (_links.size() + 1)
	var impact := contact if voice == 0 else RedDragon.vital_point(_links[voice - 1])
	SpellAudio.impact(_caster.get_parent(), LightningBolt.ID, impact)
	return _enemy(_source, _primary)


## All branches share one draw call. The primary carries the main spill light
## and each secondary's ElectrocutionFX supplies its own local light and arcs.
func _draw_forks(center: Vector3) -> void:
	_redraw = LightningBoltFX.REDRAW
	_forks.global_position = center
	_forks.clear_arcs()
	for body in _links:
		var end := RedDragon.vital_point(body) - center
		var reach := minf(.4, end.length() * .14)
		var path := PackedVector3Array([Vector3.ZERO])
		var bow := _rng.randf_range(.4, 1.25) * reach
		for i in range(1, 48):
			var t := i / 48.0
			var offset := Vector3.UP * bow + _jitter(reach * .28)
			path.append(end * t + offset * sin(PI * t))
		path.append(end)
		_forks.add_arc(path, .019, .88)
		_forks.add_flare(end, .28, .72)
		for i in 5:
			var start := _rng.randi_range(0, 37)
			var leader := path[start] + _jitter(reach)
			var tip := path[start + 10] if i % 2 else leader + _jitter(reach * .7)
			_forks.add_arc([path[start], path[start].lerp(leader, .55) + _jitter(.05),
					leader, leader.lerp(tip, .6) + _jitter(.065), tip], .008, .48, true)
	_forks.finish_arcs()


func _jitter(width: float) -> Vector3:
	return Vector3(_rng.randf_range(-width, width), _rng.randf_range(-width, width), _rng.randf_range(-width, width))
