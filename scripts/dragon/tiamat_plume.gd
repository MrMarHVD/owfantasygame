extends DragonFire
## Reuse the dragon's bounded volume, noise field, wake and light falloff.
## TiamatBreath supplies the collision front instead of DragonFire's pulses.

const MEDIUM := {&"red": 0, &"black": 1, &"blue": 2, &"green": 3, &"white": 4}
const COLOR := {
	&"red": Color("ff8029"), &"black": Color("efd63e"), &"blue": Color("839cff"),
	&"green": Color("72d943"), &"white": Color("97e2ff"),
}
const SOUND := {
	&"red": &"fireball", &"black": &"spark_lance", &"blue": &"lightning_bolt",
	&"green": &"hush", &"white": &"ice_storm",
}
const PITCH := {&"red": .81, &"black": .64, &"blue": .79, &"green": .34, &"white": 1.16}

var _head: StringName
var _charge := OmniLight3D.new()
var _bolt := LightningBoltFX.new()
var _voice := AudioStreamPlayer3D.new()
var _contact_sound := false


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_build_volume()
	_build_wake()
	_wake.lifetime = 1.44
	_build_sparks()
	_jet.custom_aabb = AABB(Vector3(-26, 0, -26), Vector3(52, 38, 52))
	for light in [_charge, _throat, _near_jet, _mid, _far_jet, _glow]:
		light.visible = false
		add_child(light)
	_charge.omni_range = 4.1
	_throat.omni_range = 5.0
	add_child(_bolt)
	_voice.unit_size = 21.0
	_voice.max_distance = 104.0
	_voice.max_db = -5.0
	add_child(_voice)


func charge(head: StringName, mouth: Vector3, strength: float) -> void:
	_charge.visible = strength > 0.0 and COLOR.has(head)
	if _charge.visible:
		_charge.position = mouth
		_charge.light_color = COLOR[head]
		_charge.light_energy = strength * (4.0 + .35 * sin(strength * 29.0))


func begin(head: StringName) -> void:
	_head = head
	_pressure = 0.0
	_cooldown = 0.0
	_last_mark = Vector3.INF
	_contact_sound = false
	var tint: Color = COLOR[head]
	for light in [_throat, _near_jet, _mid, _far_jet, _glow]:
		light.light_color = tint
	_material.set_shader_parameter("medium", MEDIUM[head])
	_wake.mesh.material.set_shader_parameter("tint", Vector3.ZERO if head == &"red" else Vector3(tint.r, tint.g, tint.b))
	_wake.gravity = Vector3(.32, 3.6 if head == &"red" else -.62, .18)
	_cinders.mesh.material.albedo_color = tint * 3.0
	_cinders.color_ramp.colors = PackedColorArray([Color.WHITE, Color(tint, 0.0)])
	_cinders.gravity = Vector3.DOWN * (14.0 if head == &"black" else 4.7)
	_voice.stream = SpellAudio.ARC if head == &"blue" else SpellAudio.IMPACT[SOUND[head]]
	_voice.pitch_scale = PITCH[head]


func flow(delta: float, mouth: Vector3, frame: Basis, reach: float, strength: float,
		hit: Dictionary, limit: float, line_radius: float) -> void:
	var line := line_radius > 0.0
	var radius := line_radius if line else .5 * reach
	var end := mouth + frame.y * reach
	var lightning := _head == &"blue"
	_reach = reach
	_power = clampf(strength, 0.0, 1.0)
	_jet.transform = Transform3D(frame, mouth)
	_material.set_shader_parameter("opening", 0.0 if line else .5)
	_material.set_shader_parameter("nozzle", line_radius if line else .16)
	_material.set_shader_parameter("max_reach", limit)
	_material.set_shader_parameter("reach", reach)
	_material.set_shader_parameter("contact", 0.0 if hit.is_empty() else 1.0)
	_bolt.update_arc(mouth, end if lightning else mouth, not hit.is_empty())
	if lightning and _bolt.visible:
		# Broaden the forks without displacing either endpoint.
		_bolt.scale = Vector3(2.15, 2.15, 1.0)
	_throat.position = mouth + frame.y * minf(.3, reach * .5)
	_near_jet.position = mouth.lerp(end, .21)
	_mid.position = mouth.lerp(end, .47)
	_far_jet.position = mouth.lerp(end, .72)
	_glow.position = end - frame.y * minf(.5, reach * .1)
	_mid.omni_range = maxf(radius, 8.0)
	_near_jet.omni_range = 8.0
	_far_jet.omni_range = _mid.omni_range
	_glow.omni_range = maxf(7.0, radius * 1.22)
	_illuminate(delta)
	_voice.position = mouth.lerp(end, .35)
	_voice.volume_db = linear_to_db(maxf(.015, _power))
	if not _voice.playing and AudioServer.get_driver_name() != "Dummy":
		_voice.play()

	_wake.emitting = not lightning and reach > 1.0
	_wake.transform = Transform3D(frame, mouth.lerp(end, .64))
	_wake.emission_box_extents = Vector3(radius * .38, reach * .27, radius * .38)
	_wake.direction = Vector3.UP
	_wake.initial_velocity_min = reach * .07
	_wake.initial_velocity_max = reach * .24
	_wake.scale_amount_min = radius * .33
	_wake.scale_amount_max = radius * .78
	_cinders.emitting = _head not in [&"green", &"blue"]
	_cinders.position = end
	_cinders.direction = frame.y if hit.is_empty() else hit.normal
	_cooldown -= delta
	if not hit.is_empty() and _cooldown <= 0.0 and _last_mark.distance_squared_to(end) > 2.25:
		_last_mark = end
		_cooldown = .36
		_surface(end, hit.normal, clampf(radius, 1.2, 3.3))
		if not line and radius >= 4.5:
			# Leave a broader footprint where the expanding cone strikes a
			# hillside. Only mark the wings of the fan that actually hit.
			for sign_x: float in [-1.0, 1.0]:
				var edge := end + frame.x * sign_x * radius * .63
				var ray := PhysicsRayQueryParameters3D.create(mouth, edge, SpellDelivery.WORLD)
				var wing := get_world_3d().direct_space_state.intersect_ray(ray)
				if wing and end.distance_squared_to(wing.position) > 6.25:
					_surface(wing.position, wing.normal, minf(2.0, radius * .35))


func release(delta: float) -> void:
	if _head == &"" or (_pressure == 0.0 and not _voice.playing and not _bolt.visible):
		return
	_bolt.update_arc(Vector3.ZERO, Vector3.ZERO, false)
	_wake.emitting = false
	_cinders.emitting = false
	_power = 0.0
	_illuminate(delta)
	_voice.volume_db -= delta * 360.0
	if _voice.volume_db < -45.0 or _pressure == 0.0:
		_voice.stop()


func contact(body: CharacterBody3D, victim: Combatant, point: Vector3) -> void:
	_sound_at(point)
	match _head:
		&"blue": ElectrocutionFX.apply(body, victim.sheet, point)
		&"red": FireballFX.burn(victim)
		&"white": IceStormFX.chill(victim)
		_: _fumes(body, body.to_local(point), Vector3.UP, .55)


func _surface(point: Vector3, normal: Vector3, radius: float) -> void:
	_sound_at(point)
	var flash: Node3D
	match _head:
		&"blue": return # The channel forks with sparks at the contact.
		&"red":
			WorldImpact.ignite(_dragon.get_parent(), point, radius, 5.0, _dragon)
			flash = FireballFX.burst(normal, radius)
		&"white":
			WorldImpact.extinguish(self, point, radius)
			flash = IceStormFX.storm(normal, radius, 1.25)
		_:
			_fumes(self, point, normal, radius)
			return
	flash.position = point
	add_child(flash)


func _sound_at(point: Vector3) -> void:
	if _contact_sound:
		return
	_contact_sound = true
	SpellAudio.impact(self, SOUND[_head], point)


## Acid steams off the struck surface. Heavier poison rolls down the body
## or settles on the floor. Particles detach while their emitter follows.
func _fumes(parent: Node3D, point: Vector3, normal: Vector3, radius: float) -> void:
	var steam := CPUParticles3D.new()
	steam.name = "AcidSteam" if _head == &"black" else "PoisonMist"
	steam.mesh = _wake.mesh.duplicate()
	steam.mesh.material = _wake.mesh.material.duplicate()
	steam.local_coords = false
	steam.position = point
	steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steam.amount = 24
	steam.lifetime = 1.65
	steam.one_shot = true
	steam.explosiveness = .54
	steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	steam.emission_sphere_radius = radius * .56
	steam.scale_amount_min = radius * .78
	steam.scale_amount_max = radius * 1.44
	steam.spread = 75.0
	steam.direction = normal
	steam.initial_velocity_min = .3
	steam.initial_velocity_max = radius * .86
	steam.gravity = Vector3(.12, 1.45 if _head == &"black" else -.79, -.05)
	steam.color_initial_ramp = _wake.color_initial_ramp
	steam.color_ramp = _wake.color_ramp
	steam.finished.connect(steam.queue_free)
	parent.add_child(steam)
	steam.emitting = true
