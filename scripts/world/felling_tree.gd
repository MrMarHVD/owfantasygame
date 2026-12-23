class_name FellingTree
extends Node3D
## A promoted tree belongs to its original chunk. Only impacts and falls tick.
signal fell

var progress: Dictionary
var angle := 0.0
var rest_angle := 0.0
var _speed := 0.0
var _settle := -1.0
var _kick := 0.0
var _stump := MeshInstance3D.new()
var _log := MeshInstance3D.new()
var _hinge := AnimatableBody3D.new()
var _crown := MeshInstance3D.new()
var _shape: CollisionShape3D
var _trunk: CutTrunk
var _scale: float
var _length: float
var _radius: float
var _axis: Vector3
var _pivot: Vector3
var _direction: Vector3


func setup(tree: Dictionary, data: Dictionary, shape: CollisionShape3D, placement: Transform3D,
		fade := Vector2(164.0, 180.0)) -> void:
	progress = data
	_shape = shape
	_scale = placement.basis.get_scale().x
	_length = tree.height * _scale - data.height
	_radius = tree.trunk_radius * _scale
	_direction = data.direction
	_axis = Vector3.UP.cross(_direction).normalized()
	_pivot = Vector3.UP * data.height + _direction * _radius * .68
	_trunk = tree.cut_trunk
	_hinge.collision_layer = 2
	_hinge.collision_mask = 0
	_hinge.sync_to_physics = false
	add_child(_hinge)
	add_child(_stump)
	_hinge.add_child(_log)
	_hinge.add_child(_crown)
	_crown.mesh = _trunk.crown
	for mesh: MeshInstance3D in [_stump, _log, _crown]:
		mesh.basis = placement.basis
		mesh.visibility_range_end = fade.y + _length
		mesh.set_instance_shader_parameter("lod_fade_range", Vector4(-2, -1, fade.x, fade.y))
	_shape.set_meta("chop", chop)
	set_physics_process(false)
	if data.hits:
		_rebuild()
		if data.felled:
			_break()
			angle = rest_angle
			_pose()
			if progress.has("timber"):
				_hinge.free()
				for data_record: Dictionary in progress.timber:
					_spawn_timber(data_record, false)


func chop(point: Vector3, attacker: Vector3) -> void:
	if progress.felled:
		return
	progress.hits += 1
	var outward := (point - global_position).slide(Vector3.UP).normalized()
	if outward.is_zero_approx():
		outward = (attacker - global_position).slide(Vector3.UP).normalized()
	var local := _stump.basis.inverse() * outward
	var added: Vector3 = local.normalized() / progress.required
	var cuts: Array = progress.cuts
	var merged := false
	for i in cuts.size():
		if cuts[i].normalized().dot(added.normalized()) > .77:
			cuts[i] = (cuts[i] + added).normalized() * (cuts[i].length() + added.length())
			merged = true
			break
	if not merged:
		cuts.append(added)
	_rebuild()
	_chips(point, outward)
	_sound(point, false)
	_kick = .36
	if progress.hits >= progress.required:
		progress.felled = true
		fell.emit()
		_break()
		_speed = .046
	set_physics_process(true)


func _rebuild() -> void:
	_stump.mesh = _trunk.section(progress.height / _scale, progress.cuts, false)
	_log.mesh = _trunk.section(progress.height / _scale, progress.cuts, true)


func _break() -> void:
	var cylinder := _shape.shape as CylinderShape3D
	cylinder.height = progress.height
	_shape.position.y = position.y + progress.height * .5
	_shape.remove_meta("chop")
	# Tapered collision follows the hinge throughout the fall.
	for i in 4:
		var part := CollisionShape3D.new()
		var piece := CylinderShape3D.new()
		piece.height = _length * .24
		piece.radius = _radius * (.86 - .2*i)
		part.shape = piece
		part.position.y = progress.height + (i+.5) * piece.height
		part.set_meta("chop", _buck)
		_hinge.add_child(part)
	_hinge.add_to_group("logs")
	rest_angle = _landing_angle()


func _landing_angle() -> float:
	# Solve the first ground contact of trunk or yielding crown. Query only
	# once, even on a long fall over uneven terrain.
	var lo := .25
	var hi := 2.55
	for iteration in 14:
		var mid := (lo + hi) * .5
		var rotation_basis := Basis(_axis, mid)
		var blocked := false
		for j in range(1, 21):
			var t := j * .05
			var sample: Vector3 = Vector3.UP * (progress.height + _length*t)
			var world := global_position + _pivot + rotation_basis * (sample - _pivot)
			var padding := _radius * (1.0 - t*.8) + smoothstep(.47, .83, t) * _length*.064
			if world.y - padding <= WorldGen.get_height(world.x,world.z):
				blocked = true
				break
		if blocked:
			hi = mid
		else:
			lo = mid
	return lo


func _physics_process(dt: float) -> void:
	if not progress.felled:
		_kick = maxf(0, _kick - dt)
		angle = .006 * sin((.36 - _kick)*27) * pow(_kick/.36, 2)
		if _kick <= 0:
			set_physics_process(false)
	elif _settle >= 0:
		_settle += dt
		angle = rest_angle - .045 * absf(sin(_settle*10)) * exp(-4*_settle)
		if _settle >= 1.2:
			angle = rest_angle
			set_physics_process(false)
	else:
		# Gravity about the surviving fibres, approximating a uniform rod.
		_speed += dt * (14.715 / _length * sin(angle + .064) - .065 * _speed * _speed)
		angle = minf(rest_angle, angle + dt * _speed)
		if angle >= rest_angle:
			_settle = 0.0
			var landing := global_position + _direction * _length * sin(angle) * .82
			landing.y = WorldGen.get_height(landing.x, landing.z)
			_chips(landing, Vector3.UP)
			_sound(landing, true)
	_pose()


func _pose() -> void:
	var turn := Basis(_axis, angle)
	_hinge.transform = Transform3D(turn, _pivot - turn * _pivot)


func _chips(point: Vector3, outward: Vector3) -> void:
	var burst := CPUParticles3D.new()
	burst.amount = 18
	burst.one_shot = true
	burst.explosiveness = .98
	burst.lifetime = .55
	burst.direction = outward + Vector3.UP * .65
	burst.spread = 59
	burst.initial_velocity_min = 1.0
	burst.initial_velocity_max = 3.7
	burst.angular_velocity_max = 970
	burst.gravity = Vector3.DOWN * 9.8
	burst.scale_amount_min = .32
	var chip := BoxMesh.new()
	chip.size = Vector3(.054,.009,.021)
	chip.material = StandardMaterial3D.new()
	chip.material.albedo_color = Color("e6b570")
	burst.mesh = chip
	burst.position = to_local(point)
	burst.finished.connect(burst.queue_free)
	add_child(burst)
	burst.emitting = true


## A short split followed by the trunk resonance. A heavier, layered
## burst marks the crown hitting the ground.
static var _sounds := {}


func _sound(point: Vector3, landing: bool) -> void:
	if not _sounds.has(landing):
		var stream := AudioStreamWAV.new()
		stream.mix_rate = 22050
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		var bytes := PackedByteArray()
		bytes.resize(2 * int(stream.mix_rate * (.78 if landing else .23)))
		var rng := RandomNumberGenerator.new()
		rng.seed = 733
		var filtered := 0.0
		for i in bytes.size() >> 1:
			var t := float(i) / stream.mix_rate
			var noise := rng.randf_range(-1,1)
			filtered = lerpf(filtered, noise, .13)
			var sample := noise * exp(-95*t) + .58*sin(900*t)*exp(-23*t) + .32*sin(1590*t)*exp(-36*t)
			if landing:
				sample = (1.45*filtered + .38 * sin(320*t)) * exp(-5*t)
				sample += .27*noise*pow(sin(32*t),4)*exp(-4*t)
			bytes.encode_s16(i*2, int(sample * 12000))
		stream.data = bytes
		_sounds[landing] = stream
	var audio := AudioStreamPlayer3D.new()
	audio.stream = _sounds[landing]
	audio.pitch_scale = clampf(1.2 - _radius + .04 * sin(progress.hits), .68, 1.15)
	audio.position = to_local(point)
	audio.finished.connect(audio.queue_free)
	add_child(audio)
	audio.play()


func bark_material() -> Material:
	return _trunk.crown.surface_get_material(0)


func impact(point: Vector3, direction: Vector3) -> void:
	_chips(point, direction)
	_sound(point, false)


func _buck(point: Vector3, attacker: Vector3) -> void:
	if progress.has("timber") or is_physics_processing():
		return
	# Shed the brush as the first crosscut starts. Preserve remaining taper
	# as one merchantable bole, then simulate separate pieces on each split.
	var length := _length * .96
	var pose := _hinge.global_transform.translated_local(Vector3.UP * (progress.height + length*.5))
	progress.timber = []
	_hinge.collision_layer = 0
	_hinge.remove_from_group("logs")
	var tween := create_tween()
	tween.tween_method(_fade_crown, 0.0, 1.0, .45)
	tween.tween_callback(_hinge.queue_free)
	var units := maxi(4, ceili(length * (.9 + _radius)))
	var log := add_timber(pose, length, maxf(.115, _radius*.63), units, false, false)
	log.chop(point, attacker)


func _fade_crown(amount: float) -> void:
	# Use the existing screen-door dissolve independently of camera range.
	var start := -amount * 10000
	var band := Vector4(-2,-1,start,start+10000)
	_log.set_instance_shader_parameter("lod_fade_range", band)
	_crown.set_instance_shader_parameter("lod_fade_range", band)


func add_timber(pose: Transform3D, length: float, radius: float, units: int, firewood: bool, moving: bool) -> Timber:
	var data := {"pose": pose, "length": length, "radius": radius, "units": units,
		"firewood": firewood, "hits": 0, "cut": 0.0, "entry": 0.0}
	progress.timber.append(data)
	return _spawn_timber(data, moving)


func _spawn_timber(data: Dictionary, moving: bool) -> Timber:
	var section := Timber.new()
	add_child(section)
	section.setup(self, data, moving)
	return section
