class_name TiamatMelee
extends Node3D
## Each attack has one victim. Sweep the posed teeth, talons or vertebrae
## between physics samples, including the edges of the contact window.

const START := .40
const END := .68
const DAMAGE := {&"claw_left": 240.0, &"claw_right": 240.0, &"tail": 280.0, &"bite": 320.0}
const ELEMENT := {&"red": &"fire", &"blue": &"lightning", &"green": &"poison",
	&"black": &"acid", &"white": &"cold"}
const TINT := {&"red": Color("ff8033"), &"blue": Color("69bfff"), &"green": Color("bbee53"),
	&"black": Color("4ceab1"), &"white": Color("dfefff")}

static var _wind: AudioStreamWAV
static var _flesh: AudioStreamWAV
static var _steel: AudioStreamWAV
static var _earth: AudioStreamWAV
var _dragon: RedDragon
var _rig: Skeleton3D
var _sockets := {&"claw_left": [], &"claw_right": [], &"tail": []}
var _previous := PackedVector3Array()
var _phase := 0.0
var _action: StringName
var _resolved := false
var _surface_hit := false
var _area := PhysicsShapeQueryParameters3D.new()
var _wall := PhysicsRayQueryParameters3D.new()
var _volume := CapsuleShape3D.new()


func setup(owner_body: RedDragon) -> void:
	_dragon = owner_body
	_rig = _dragon.pose.skeleton
	for i in 3:
		_sockets[&"claw_left"].append(_rig.find_bone("ForeLToe%dClaw" % i))
		_sockets[&"claw_right"].append(_rig.find_bone("ForeRToe%dClaw" % i))
	for i in range(3, 19):
		_sockets[&"tail"].append(_rig.find_bone("Tail%02d" % i))
	_area.shape = _volume
	_area.collision_mask = SpellDelivery.CHARACTERS
	_area.exclude = [_dragon.get_rid()]
	_wall.collision_mask = SpellDelivery.WORLD
	_wall.hit_from_inside = true
	if not _wind:
		_wind = BladeAudio._rush(.45, .67, .94)
		_flesh = BladeAudio._impact(.31, 69)
		_steel = BladeAudio._impact(.42, 460, true, 125)
		_earth = DragonAudio._impact(false)


func _points(mouth: Vector3, direction: Vector3) -> PackedVector3Array:
	if _action == &"bite":
		return PackedVector3Array([mouth, mouth - direction * .8])
	var points := PackedVector3Array()
	for index: int in _sockets[_action]:
		var p := _rig.to_global(_rig.get_bone_global_pose(index).origin)
		if _action == &"tail" and not points.is_empty():
			# Fill the gap between the centres of adjacent vertebrae.
			points.append(points[-1].lerp(p, .5))
		points.append(p)
	return points


func advance(_delta: float, action: StringName, phase: float, head: StringName,
		mouth: Vector3, direction: Vector3) -> void:
	if not DAMAGE.has(action):
		_action = &""
		return
	var fresh := _action != action or phase < _phase
	_action = action
	var points := _points(mouth, direction)
	if fresh:
		_previous = points
		_phase = 0.0
		_resolved = false
		_surface_hit = false
	if _dragon.combatant.action in [&"recoil", &"deflected", &"death"]:
		_resolved = true
		_phase = phase
		return
	if not _resolved and _phase < .31 and phase >= .31:
		var pitch := .69 if action == &"tail" else (1.17 if action == &"bite" else .93)
		_sound(_wind, points[points.size() >> 1], pitch)
	if not _resolved and phase >= START and _phase <= END:
		var span := maxf(.00001, phase - _phase)
		var first := maxf(0.0, (START - _phase) / span)
		var last := minf(1.0, (END - _phase) / span)
		_sweep(points, first, last, head)
	_previous = points
	_phase = phase


func _solid(a: Vector3, b: Vector3) -> Dictionary:
	if a.is_equal_approx(b):
		return {}
	_wall.from = a
	_wall.to = b
	return get_world_3d().direct_space_state.intersect_ray(_wall)


func _sweep(points: PackedVector3Array, first: float, last: float, head: StringName) -> void:
	var space := get_world_3d().direct_space_state
	var origin := _dragon.to_global(RedDragon.CHEST)
	var earliest := INF
	var victim: CharacterBody3D
	var contact := Vector3.ZERO
	var travel := Vector3.ZERO
	for i in points.size():
		var a := _previous[i].lerp(points[i], first)
		var b := _previous[i].lerp(points[i], last)
		var radius := .68 if _action == &"bite" else .49
		if _action == &"tail":
			radius = lerpf(.83, .34, float(i) / (points.size() - 1))
		var path := b - a
		var length := path.length()
		var frame := Basis.IDENTITY
		if length > .0001:
			frame = Basis(Quaternion(Vector3.UP, path / length))
		_volume.radius = radius
		_volume.height = length + 2.0 * radius
		_area.transform = Transform3D(frame, (a + b) * .5)
		if not _surface_hit:
			_surface(a, b, radius, origin)
		for collision in space.intersect_shape(_area, 32):
			var body := collision.collider as CharacterBody3D
			if not body or body == _dragon or not RedDragon.can_attack(body):
				continue
			var center := RedDragon.vital_point(body)
			# Large creatures can present several distinct collision shapes.
			var owner_id := body.shape_find_owner(collision.shape)
			var shape := body.shape_owner_get_owner(owner_id) as CollisionShape3D
			if shape:
				center = shape.global_position
			var fraction := clampf((center - a).dot(path) / maxf(.00001, path.length_squared()), 0, 1)
			if fraction >= earliest:
				continue
			var point := a.lerp(b, fraction)
			var nearest := center
			if shape and shape.shape is CapsuleShape3D:
				var capsule := shape.shape as CapsuleShape3D
				var axis := shape.global_basis.y * (capsule.height * .5 - capsule.radius)
				if not axis.is_zero_approx():
					nearest = Geometry3D.get_closest_point_to_segment(point, center - axis, center + axis)
			if not _solid(origin, nearest).is_empty() or not _solid(point, nearest).is_empty():
				continue
			earliest = fraction
			victim = body
			travel = path.normalized() if length > .0001 else origin.direction_to(nearest)
			contact = nearest + (point - nearest).limit_length(.18)
	if victim:
		_resolved = true
		_strike(victim, origin, contact, travel, head)


func _strike(body: CharacterBody3D, origin: Vector3, point: Vector3, travel: Vector3, head: StringName) -> void:
	var foe := body.get_node("Combatant") as Combatant
	var move := MoveDef.new()
	move.clip = _action
	move.damage = DAMAGE[_action]
	move.damage_type = &"piercing" if _action in [&"tail", &"bite"] else &"slashing"
	move.block_cost = move.damage * 1.25
	var hp := foe.sheet.get_stat(&"hp")
	foe.receive_strike(_dragon.combatant, move, origin - body.global_position, point, travel)
	if hp <= foe.sheet.get_stat(&"hp"):
		if _dragon.combatant.action in [&"deflected", &"recoil"]:
			_sound(_steel, point, 1.0)
			_spray(point, -travel, Color("ffbc52"), true)
		return
	_sound(_steel if foe.armored else _flesh, point, .76 if _action == &"tail" else 1.0)
	if foe.armored:
		_spray(point, -travel, Color("ffd078"), true)
	elif foe.has_blood:
		_spray(point, travel, Color("8c1012"), false)
	if _action == &"bite" and foe.action != &"death":
		_bite(foe, head, point, travel)


## The elemental component requires a penetrating bite. A parry, dodge or
## perfect ward prevents both parts and a spell ward can stop the element.
func _bite(foe: Combatant, head: StringName, point: Vector3, travel: Vector3) -> void:
	var damage := StatModifier.new()
	damage.stat_id = &"hp"
	damage.value = -140.0
	var puncture := EffectDef.new()
	puncture.duration_policy = EffectDef.DurationPolicy.INSTANT
	puncture.base_changes = [damage]
	var spell := SpellDef.new()
	spell.id = StringName("tiamat_bite_" + String(ELEMENT[head]))
	spell.element_ids = [ELEMENT[head]]
	spell.target_effects = [puncture]
	if SpellRules.hit(_dragon.combatant.sheet, foe, spell):
		_spray(point, travel, TINT[head], true)


func _surface(a: Vector3, b: Vector3, radius: float, origin: Vector3) -> void:
	var hit := _solid(a, b)
	if hit.is_empty():
		hit = _solid(b, b + Vector3.DOWN * radius)
	if hit.is_empty():
		hit = _solid(origin, b)
	if hit.is_empty() or hit.normal.is_zero_approx():
		return
	_surface_hit = true
	var prop: bool = (hit.collider.collision_layer & 2) != 0
	_sound(_earth, hit.position, .76 if _action == &"tail" else 1.1)
	_spray(hit.position, hit.normal, Color("837867") if prop else Color("665038"), false)


func _sound(stream: AudioStreamWAV, point: Vector3, pitch: float) -> void:
	var source := SpellAudio._source(self, stream, point, 7.0, 60.0, true)
	source.pitch_scale = pitch


func _spray(point: Vector3, normal: Vector3, tint: Color, hot: bool) -> void:
	var particles := CPUParticles3D.new()
	particles.top_level = true
	particles.position = point
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.amount = 26
	particles.one_shot = true
	particles.lifetime = .31 if hot else .52
	particles.lifetime_randomness = .4
	particles.explosiveness = .96
	particles.direction = normal
	particles.spread = 81.0 if hot else 57.0
	particles.initial_velocity_min = 1.8
	particles.initial_velocity_max = 6.2
	particles.gravity = Vector3.DOWN * 9.8
	particles.scale_amount_min = .35
	particles.particle_flag_align_y = true
	var grain := SphereMesh.new()
	grain.radius = .012 if hot else .03
	grain.height = .095
	grain.radial_segments = 5
	grain.rings = 2
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var flash: OmniLight3D
	if hot:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		flash = OmniLight3D.new()
		flash.light_color = tint
		flash.omni_range = 2.6
		flash.light_energy = 2.8
		particles.add_child(flash)
	grain.material = material
	particles.mesh = grain
	particles.color_ramp = Gradient.new()
	var fade := Color(tint.darkened(.55), 0.0)
	particles.color_ramp.colors = PackedColorArray([tint * (3.0 if hot else 1.0), tint, fade])
	particles.finished.connect(particles.queue_free)
	add_child(particles)
	if flash:
		flash.create_tween().tween_property(flash, "light_energy", 0.0, .18)
	particles.restart()
