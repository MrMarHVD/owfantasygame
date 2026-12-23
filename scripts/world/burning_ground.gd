class_name BurningGround
extends Node3D
## Fire left on the ground after a blast. One field owns its heat, contact
## damage and soot, independent of the spell and the lifetime of its caster.

const GROUP := &"burning_ground"
const LIMIT := 16
const WORLD := 1 | 2
const CHARACTERS := 4 | 8
const BURN := preload("res://data/effects/burning.tres")
const FIREBALL := preload("res://data/spells/fireball.tres")
const CLEARANCE := Vector3.UP * .18
const CHECK_INTERVAL := .1
const ASH_DURATION := 13.0

static var _contact: EffectDef
static var _crackle: AudioStreamWAV
var _attacker: Combatant
var _faction: StringName
var _submerged: Callable
var _radius: float
var _remaining: float
var _next_check: float
var _area := PhysicsShapeQueryParameters3D.new()
var _flames: FireballFX
var _marks: Array[Decal] = []
var _sound: AudioStreamPlayer3D


static func ignite(host: Node3D, point: Vector3, radius: float, duration: float,
		source: Node3D = null, submerged := Callable()) -> void:
	if radius <= 0 or duration <= 0 or not host.is_inside_tree():
		return
	var ground := _ray(host, point + CLEARANCE, point - CLEARANCE)
	if ground.is_empty() or ground.normal.y < .5:
		return
	point = ground.position
	if submerged.is_valid() and submerged.call(host, point):
		return
	var oldest: BurningGround
	var count := 0
	for patch: BurningGround in host.get_tree().get_nodes_in_group(GROUP):
		if patch.is_queued_for_deletion() or patch.get_world_3d() != host.get_world_3d():
			continue
		if point.distance_to(patch.global_position) < .4 * minf(radius, patch._radius) and patch._reaches(point):
			patch._submerged = submerged
			patch._light(point, maxf(radius, patch._radius), maxf(duration, patch._remaining), source)
			return
		count += 1
		if not oldest or patch._remaining < oldest._remaining:
			oldest = patch
	if count >= LIMIT:
		oldest.queue_free()
	var patch := new() as BurningGround
	patch._submerged = submerged
	patch.name = "BurningGround"
	patch.top_level = true
	host.add_child(patch)
	patch.add_to_group(GROUP)
	patch._light(point, radius, duration, source)


## Refit existing fire to a fresh crater without resetting its damage timer.
## A destroyed floor with no nearby support can no longer carry a fire.
static func settle(host: Node3D, point: Vector3, radius: float, submerged := Callable()) -> void:
	for patch: BurningGround in host.get_tree().get_nodes_in_group(GROUP):
		if patch.is_queued_for_deletion() or patch._remaining <= 0 or patch.get_world_3d() != host.get_world_3d():
			continue
		var center := patch.global_position
		if center.distance_to(point) > radius + patch._radius:
			continue
		var hit := _ray(host, center + CLEARANCE, center - Vector3.UP * (radius * .37 + .18))
		if submerged.is_valid():
			patch._submerged = submerged
		if hit.is_empty() or hit.normal.y < .5 or patch._wet(hit.position):
			patch.queue_free()
			continue
		patch.global_position = hit.position
		patch._area.transform.origin = hit.position + Vector3.UP * 2.0
		patch._anchor_fire()
		patch.reset_physics_interpolation()


static func extinguish(host: Node3D, point: Vector3, radius: float) -> void:
	for patch: BurningGround in host.get_tree().get_nodes_in_group(GROUP):
		if patch.is_queued_for_deletion() or patch._remaining <= 0 or patch.get_world_3d() != host.get_world_3d():
			continue
		if point.distance_to(patch.global_position) <= radius and patch._reaches(point):
			patch._put_out()


static func _ray(host: Node3D, start: Vector3, end: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(start, end, WORLD)
	ray.hit_from_inside = true
	return host.get_world_3d().direct_space_state.intersect_ray(ray)


func _wet(point: Vector3) -> bool:
	return _submerged.is_valid() and _submerged.call(get_parent(), point)


## Test cover just above the ground. A floor between two levels or a wall
## beside the impact cuts off both sources of flame and damaging contact.
func _reaches(point: Vector3) -> bool:
	if global_position.distance_squared_to(point) < .000001:
		return true
	return _ray(self, global_position + CLEARANCE, point + CLEARANCE).is_empty()


func _light(point: Vector3, radius: float, duration: float, source: Node3D) -> void:
	_attacker = source.get_node_or_null("Combatant") if is_instance_valid(source) else null
	_faction = _attacker.faction if _attacker else &""
	if _remaining <= 0.0:
		_next_check = .55
		set_physics_process(true)
	elif is_equal_approx(radius, _radius) and global_position.distance_squared_to(point) < .000001:
		_remaining = duration
		return
	_remaining = duration
	if _flames and radius != _radius:
		_flames.queue_free()
		_flames = null
	_radius = radius
	global_position = point
	var shape := CylinderShape3D.new()
	shape.radius = radius
	# Wildlife and dragons can have their lowest collider well above the feet.
	shape.height = radius * 2.0 + 4.0
	_area.shape = shape
	_area.transform.origin = point + Vector3.UP * 2.0
	_area.collision_mask = CHARACTERS
	_anchor_fire()
	reset_physics_interpolation()
	if not _sound and AudioServer.get_driver_name() != "Dummy":
		_start_crackle()


## Probe a sunflower spiral down onto the live collision surface. Smaller
## tangent decals follow a crater bowl more closely than a single deep box.
func _anchor_fire() -> void:
	for mark in _marks:
		mark.queue_free()
	_marks.clear()
	var anchors := PackedVector3Array()
	var count := clampi(roundi(_radius * _radius * 11.0), 12, 84)
	var phase := fposmod(global_position.x * 2.3 + global_position.z, TAU)
	for i in count + 8:
		var angle := phase + i * 2.4
		var reach := sqrt(maxf(i - 8, 0) / count)
		if i < 8:
			angle = phase + i * TAU / 7.0
			reach = .57 + .07 * sin(i + phase) if i > 0 else 0.0
		reach *= _radius
		var sample := global_position + Vector3.RIGHT.rotated(Vector3.UP, angle) * reach
		var probe := Vector3.UP * (.18 + reach * .83)
		var hit := _ray(self, sample + probe, sample - probe)
		if hit.is_empty() or hit.normal.y < .5 or not _reaches(hit.position) or _wet(hit.position):
			continue
		anchors.append(hit.position - global_position + hit.normal * .055)
		if i < 8:
			var mark := FireballFX.scorch(_radius * (1.38 if i == 0 else 1.08), .36)
			mark.emission_energy = 2.8
			add_child(mark)
			mark.transform = Transform3D(Basis(Quaternion(Vector3.UP, hit.normal)).rotated(hit.normal, phase + i),
					hit.position - global_position)
			_marks.append(mark)
	if anchors.is_empty():
		queue_free()
		return
	if _flames:
		_flames.move_flames(anchors)
	else:
		_flames = FireballFX.ground_flames(anchors, _radius)
		add_child(_flames)


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	_remaining -= delta
	if _remaining <= 0:
		_put_out()
		return
	_next_check -= delta
	if _next_check > .00001:
		return
	_next_check += CHECK_INTERVAL
	if _ray(self, global_position + CLEARANCE, global_position - CLEARANCE).is_empty():
		queue_free()
		return
	var seen := {}
	for hit in get_world_3d().direct_space_state.intersect_shape(_area, 128):
		var body := hit.collider as CharacterBody3D
		if not body or seen.has(body):
			continue
		seen[body] = true
		var target := body.get_node_or_null("Combatant") as Combatant
		if not target or not target.sheet or target.action == &"death":
			continue
		var feet := body.global_position
		var offset := feet - global_position
		if Vector2(offset.x, offset.z).length() > _radius or absf(offset.y) > _radius:
			continue
		var floor_hit := _ray(self, feet + CLEARANCE, feet - Vector3.UP * .27)
		if floor_hit.is_empty() or not _reaches(floor_hit.position) or _wet(floor_hit.position):
			continue
		_touch(target)


## One instant hit and a short visual tag. Overlapping patches share the
## cooldown, and walking out cannot schedule another damage tick.
func _touch(target: Combatant) -> void:
	var caster: CharacterSheet
	if is_instance_valid(_attacker):
		if not _attacker.can_harm(target):
			return
		caster = _attacker.sheet
	elif _faction != &"" and target.faction in [&"", _faction]:
		return
	if not _contact:
		_contact = BURN.duplicate()
		_contact.id = &"ground_fire"
		_contact.duration = BURN.period
		_contact.period = 0.0
		_contact.save_with_character = false
	var effects := target.sheet.effects
	if effects.has_effect(BURN):
		# The direct burn already deals this interval's damage.
		effects.apply_effect(_contact, caster, 0.0)
		return
	if effects.has_effect(_contact):
		return
	if caster and SpellRules.warded(caster, target, FIREBALL):
		return
	if not caster and target.has_method("resists_spell") and target.resists_spell(null, FIREBALL):
		return
	if effects.apply_effect(_contact, caster):
		target.spell_damaged.emit(_attacker if is_instance_valid(_attacker) else null)
		FireballFX.burn(target)


func _put_out() -> void:
	_remaining = 0.0
	set_physics_process(false)
	_flames.smother()
	_flames = null
	if _sound:
		var fade := _sound.create_tween()
		fade.tween_property(_sound, "volume_db", -70.0, .35)
		fade.tween_callback(_sound.queue_free)
		_sound = null


func _process(delta: float) -> void:
	if _remaining > 0:
		return
	_remaining -= delta
	if _remaining <= -ASH_DURATION:
		queue_free()
		return
	var coals := 2.8 * exp(_remaining * 1.8)
	var opacity := smoothstep(-ASH_DURATION, -7.0, _remaining)
	for mark in _marks:
		mark.emission_energy = coals
		mark.modulate.a = opacity


func _start_crackle() -> void:
	if not _crackle:
		_crackle = _make_crackle()
	_sound = AudioStreamPlayer3D.new()
	_sound.stream = _crackle
	_sound.unit_size = 3.0
	_sound.max_distance = 21.0
	_sound.max_db = -9.0
	_sound.pitch_scale = 1.0 + .08 * sin(global_position.z)
	add_child(_sound)
	_sound.play(fposmod(global_position.x, _crackle.get_length()))


## A low rushing bed punctuated by short, uneven snaps. Share one seamless
## loop between fires, with the playhead and pitch varied by location.
static func _make_crackle() -> AudioStreamWAV:
	const RATE := 12000
	const LENGTH := RATE * 3
	var rng := RandomNumberGenerator.new()
	rng.seed = 68776
	var samples := PackedByteArray()
	samples.resize(2 * LENGTH)
	var low := 0.0
	var snap := 0.0
	for i in LENGTH:
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, .052)
		snap *= .973
		if rng.randf() < .0016:
			snap = rng.randf_range(.08, .81)
		var envelope := smoothstep(0, 96, mini(i, LENGTH - 1 - i))
		var value := low * .84 + noise * (snap + .025)
		samples.encode_s16(2 * i, int(31000 * envelope * clampf(value, -1.0, 1.0)))
	var loop := AudioStreamWAV.new()
	loop.mix_rate = RATE
	loop.format = AudioStreamWAV.FORMAT_16_BITS
	loop.data = samples
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = LENGTH
	return loop
