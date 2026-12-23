class_name SecondSightSpell
extends Node3D
## A rolling trail shared by both hands. Only sample while held or active.
## The marks are projected from measured motion, never extrapolated from
## facing. Line checks let the caster see through undergrowth but not stone.

const EYE := preload("res://assets/shaders/magic/second_sight.gdshader")
const MARK := preload("res://assets/shaders/magic/second_sight_mark.gdshader")
const TRACK := preload("res://assets/shaders/magic/second_sight_tracks.gdshader")
const DURATION := 8.0
const HISTORY := 5.0
const INTERVAL := 0.18
const MAX_TRACKS := 128
const MAX_BODIES := 16
const NAME := &"SecondSight"

class Trail:
	var body: CharacterBody3D
	var last: Vector3
	var side := 1.0
	var eye: MeshInstance3D

var _player: CharacterBody3D
var _sheet: CharacterSheet
var _hands := 0
var _clock := 0.0
var _next := 0.0
var _release := -DURATION
var _range: float = preload("res://data/spells/second_sight.tres").cast_range
var _trails := {}
var _prints: Array[Transform3D] = []
var _times: Array[Color] = []
var _tracks: MultiMeshInstance3D
var _eyes: ShaderMaterial
var _wave: Decal


class Palm extends MeshInstance3D:
	var clock := 0.0

	func _ready() -> void:
		var node := get_parent()
		while node and not node is CharacterBody3D:
			node = node.get_parent()
		if node:
			var sight := SecondSightSpell._watch(node)
			sight._hands += 1
			tree_exiting.connect(sight._drop_hand, CONNECT_ONE_SHOT)

	func _process(delta: float) -> void:
		clock += delta
		material_override.set_shader_parameter("age", clock)


static func hand() -> Node3D:
	var lens := Palm.new()
	lens.name = "IndigoLens"
	var material := ShaderMaterial.new()
	material.shader = EYE
	_set_lens(lens, material, 0.21)
	var light := OmniLight3D.new()
	light.light_color = Color("9571ff")
	light.light_energy = 0.75
	light.omni_range = 0.8
	light.shadow_enabled = false
	lens.add_child(light)
	return lens


static func _set_lens(lens: MeshInstance3D, material: ShaderMaterial, side: float) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * side
	lens.mesh = quad
	lens.extra_cull_margin = side
	lens.material_override = material
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _watch(player: CharacterBody3D) -> SecondSightSpell:
	var sight := player.get_node_or_null(NodePath(NAME)) as SecondSightSpell
	if not sight:
		sight = SecondSightSpell.new()
		sight.name = NAME
		sight._player = player
		sight._sheet = CharacterSheet.find_on(player)
		sight.top_level = true
		player.add_child(sight)
		sight.global_transform = Transform3D.IDENTITY
	return sight


func _drop_hand() -> void:
	_hands -= 1


static func launch(player: CharacterBody3D, spell: SpellDef, origin: Vector3, _aim_point: Vector3) -> void:
	var sight := _watch(player)
	sight._release = sight._clock
	sight._range = spell.cast_range
	sight._next = sight._clock
	sight._reveal()
	SpellAudio.impact(player.get_parent(), spell.id, origin)


func _reveal() -> void:
	if not _tracks:
		_eyes = ShaderMaterial.new()
		_eyes.shader = MARK
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 0.385
		batch.mesh = quad
		batch.instance_count = MAX_TRACKS
		batch.visible_instance_count = 0
		_tracks = MultiMeshInstance3D.new()
		_tracks.multimesh = batch
		_tracks.extra_cull_margin = 0.25
		_tracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := ShaderMaterial.new()
		material.shader = TRACK
		_tracks.material_override = material
		add_child(_tracks)
	_tracks.show()
	if not _wave:
		var ring := GradientTexture2D.new()
		ring.width = 256
		ring.height = 256
		ring.fill = GradientTexture2D.FILL_RADIAL
		ring.fill_from = Vector2(0.5, 0.5)
		ring.fill_to = Vector2(1, 0.5)
		ring.gradient = Gradient.new()
		ring.gradient.offsets = PackedFloat32Array([0, 0.65, 0.83, 0.88, 0.92, 0.94, 1])
		ring.gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0),
				Color("5635ca88"), Color("7152ec33"), Color("caa5ffff"), Color("673cff44"), Color(0, 0, 0, 0)])
		_wave = Decal.new()
		_wave.texture_albedo = ring
		_wave.texture_emission = ring
		_wave.emission_energy = 1.4
		_wave.normal_fade = 0.45
		add_child(_wave)
	_wave.position = _player.global_position
	_wave.show()
	_update_glow(0.0)


func _physics_process(delta: float) -> void:
	if _sheet and _sheet.get_stat(&"hp") <= 0.0:
		queue_free()
		return
	_clock += delta
	var age := _clock - _release
	var active := age < DURATION
	if not active and _hands == 0:
		queue_free()
		return
	if _clock >= _next:
		_next = _clock + INTERVAL
		_sample(active)
	if active:
		_update_glow(age)
	elif _tracks and _tracks.visible:
		_tracks.hide()
		_wave.hide()
		for trail: Trail in _trails.values():
			if trail.eye:
				trail.eye.hide()


func _sample(active: bool) -> void:
	var seen := {}
	for sheet: CharacterSheet in get_tree().get_nodes_in_group(CharacterSheet.GROUP):
		var body := sheet.get_parent() as CharacterBody3D
		if not body or body == _player or not sheet.is_initialized() or sheet.get_stat(&"hp") <= 0.0:
			continue
		if body.global_position.distance_squared_to(_player.global_position) > _range * _range:
			continue
		var id := body.get_instance_id()
		seen[id] = true
		if not _trails.has(id):
			var fresh := Trail.new()
			fresh.body = body
			fresh.last = body.global_position
			_trails[id] = fresh
		var trail: Trail = _trails[id]
		var motion := body.global_position - trail.last
		if motion.length_squared() > 0.48 * 0.48:
			if motion.length_squared() < 9.0:
				_step(trail, motion)
			trail.last = body.global_position
		if active:
			_mark(trail)
		if seen.size() >= MAX_BODIES:
			break
	for id in _trails.keys():
		if not seen.has(id):
			var trail: Trail = _trails[id]
			if trail.eye:
				trail.eye.queue_free()
			_trails.erase(id)
	while not _times.is_empty() and (_times.size() > MAX_TRACKS or _times[0].r <= _clock / HISTORY - 1.0):
		_times.pop_front()
		_prints.pop_front()
	if active:
		var count := 0
		for i in _prints.size():
			if _player.global_position.distance_squared_to(_prints[i].origin) > _range * _range:
				continue
			_tracks.multimesh.set_instance_transform(count, _prints[i])
			_tracks.multimesh.set_instance_custom_data(count, _times[i])
			count += 1
		_tracks.multimesh.visible_instance_count = count


func _mark(trail: Trail) -> void:
	if not trail.eye:
		trail.eye = MeshInstance3D.new()
		_set_lens(trail.eye, _eyes, 0.74)
		add_child(trail.eye)
	var camera := get_viewport().get_camera_3d()
	var from := camera.global_position if camera else _player.global_position + Vector3.UP * 1.6
	var height: float = trail.body.strike_height if trail.body is HerdAnimal else 1.2
	var point := trail.body.global_position + Vector3.UP * height
	var ray := PhysicsRayQueryParameters3D.create(from, point, 1 | 2)
	ray.hit_from_inside = true
	trail.eye.visible = get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _step(trail: Trail, motion: Vector3) -> void:
	var heading := Vector3(motion.x, 0.0, motion.z).normalized()
	if heading.is_zero_approx():
		return
	var right := heading.cross(Vector3.UP)
	var point := trail.last + right * trail.side * 0.12
	var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.45, point - Vector3.UP * 0.65, 1 | 2))
	if hit.is_empty() or hit.normal.y < 0.65:
		return
	var up: Vector3 = hit.normal
	right = heading.cross(up).normalized()
	# Quad local +Y follows travel in the tangent plane of the ground.
	var basis := Basis(right, up.cross(right), up)
	_prints.append(Transform3D(basis, hit.position + up * 0.08))
	var species := 1.0 if trail.body.is_in_group("wolves") else (0.5 if trail.body is HerdAnimal else 0.0)
	_times.append(Color(_clock / HISTORY, species, 0.0))
	trail.side *= -1.0


func _update_glow(age: float) -> void:
	var strength := smoothstep(0.0, 0.23, age) * (1.0 - smoothstep(DURATION - 0.8, DURATION, age))
	_eyes.set_shader_parameter("age", age)
	_eyes.set_shader_parameter("strength", strength)
	_tracks.material_override.set_shader_parameter("age", _clock / HISTORY)
	_tracks.material_override.set_shader_parameter("strength", strength)
	if age < 0.85:
		var width := 0.5 + 10.0 * age
		_wave.size = Vector3(width, 1.6, width)
		_wave.modulate.a = 1.0 - smoothstep(0.32, 0.85, age)
	else:
		_wave.hide()
	for trail: Trail in _trails.values():
		if not trail.eye or not trail.eye.visible or not is_instance_valid(trail.body):
			continue
		var height: float = trail.body.strike_height + 0.94 if trail.body is HerdAnimal else 2.15
		trail.eye.position = trail.body.global_position + Vector3.UP * height
