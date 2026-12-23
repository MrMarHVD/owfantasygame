extends Node3D
## A single seat layout drives both the animated silhouettes and the handful
## of actual player meshes within walking distance. One transform per spectator.

const AISLE := TAU / 48.0
const CLEARANCE := 0.008
const DETAIL := 12.0
const DYES := [
	Color("752e29"), Color("91362a"), Color("93722c"), Color("c5bca0"),
	Color("363741"), Color("364864"), Color("243d51"), Color("495840"),
	Color("827565"), Color("4f382a"), Color("513738"), Color("4c3932"),
]
const POSES := [
	preload("res://assets/models/player/crowd/watching.res"),
	preload("res://assets/models/player/crowd/leaning.res"),
	preload("res://assets/models/player/crowd/cheering.res"),
]

var _stands := ShaderMaterial.new()
var _sectors: Array[PackedFloat32Array] = []
var _centres := PackedVector3Array()
var _cards: Array[MultiMesh] = []
var _near: Array[MultiMesh] = []
var _last_eye := Vector3.INF


static func build(parent: Node3D) -> void:
	var crowd := new()
	crowd.name = "Spectators"
	parent.add_child(crowd)
	crowd._fill()


func _fill() -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/crown_spectator.gdshader")
	material.set_shader_parameter("complexion", preload("res://assets/textures/player/skin_albedo.png"))
	material.set_shader_parameter("iris", preload("res://assets/textures/player/eye_brownlight.png"))
	material.set_shader_parameter("strands", preload("res://assets/textures/player/hair_strands.png"))
	material.set_shader_parameter("linen", preload("res://assets/textures/clothing/linen_albedo.jpg"))
	for pose: Mesh in POSES:
		_near.append(_batch(pose, material))
	_stands.shader = preload("res://assets/shaders/crown_stands.gdshader")
	_stands.set_shader_parameter("silhouettes", preload("res://assets/models/player/crowd/stands.res"))
	var card := QuadMesh.new()
	card.size = Vector2(1.2, 2.4)
	card.center_offset.y = 1.10
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(Vector2i.ZERO, 0xBC3109)
	for bay in 48:
		var seats := PackedFloat32Array()
		for tier in 3:
			var buffer := _section(bay, tier, rng)
			_sectors.append(buffer)
			seats.append_array(buffer)
			var a := AISLE * (bay + 0.5)
			var r := 22 + tier * 36
			_centres.append(Vector3((256 + r) * cos(a), 33.5 + tier * 15, (192 + r) * sin(a)))
		var batch := _batch(card, _stands)
		batch.instance_count = seats.size() / 16
		batch.buffer = seats
		_cards.append(batch)


## Remove only spectators in the blast, from the source used for both LODs.
func clear_seats(point: Vector3, radius: float) -> void:
	var changed := {}
	for sector in _sectors.size():
		if point.distance_to(_centres[sector]) > radius + 34.0:
			continue
		var seats := _sectors[sector]
		var kept := PackedFloat32Array()
		var start := 0
		for i in range(0, seats.size(), 16):
			var y := seats[i + 7]
			var nearest := Vector3(seats[i + 3], clampf(point.y, y, y + 1.5), seats[i + 11])
			if point.distance_to(nearest) <= radius + .23:
				kept.append_array(seats.slice(start, i))
				start = i + 16
		if start > 0:
			kept.append_array(seats.slice(start))
			_sectors[sector] = kept
			changed[sector / 3] = true
	for bay: int in changed:
		var seats := PackedFloat32Array()
		for tier in 3:
			seats.append_array(_sectors[bay * 3 + tier])
		_cards[bay].instance_count = seats.size() / 16
		if not seats.is_empty():
			_cards[bay].buffer = seats
	if not changed.is_empty():
		_last_eye = Vector3.INF
		_process(0)


func _batch(mesh: Mesh, material: Material) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = mesh
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.material_override = material
	instance.extra_cull_margin = 1.0
	if material == _stands:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return batch


func _section(bay: int, tier: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	var start := AISLE * bay + CLEARANCE
	var span := AISLE - 2 * CLEARANCE
	var mid := start + span * 0.5
	var attendance := rng.randf_range(0.79, 0.99) - tier * 0.027
	var favourite := rng.randi_range(0, DYES.size() - 1)
	for row in 32:
		var radius := 8.0 + tier * 36.0 + row * 0.875
		var y := 26.0 + tier * 15.0 + row * 0.46875
		var length := Vector2((256 + radius) * sin(mid), (192 + radius) * cos(mid)).length() * span
		var count := floori(length / 0.692)
		var occupancy := attendance * rng.randf_range(0.91, 1.06)
		for seat in count:
			if rng.randf() > occupancy:
				continue
			var a := start + span * (seat + rng.randf_range(0.44, 0.56)) / count
			var roll := rng.randf()
			var pose := 2 if roll > 0.94 else (1 if roll > 0.57 else 0)
			var r := radius + rng.randf_range(-0.036, 0.028) - (0.21 if pose == 2 else 0.0)
			var facing := a + rng.randf_range(-0.18, 0.18)
			var s := rng.randf_range(0.82, 1.01)
			var h := rng.randf_range(0.92, 1.06) if pose == 2 else rng.randf_range(0.96, 1.04)
			var index := favourite if rng.randf() < 0.15 else rng.randi_range(0, DYES.size() - 1)
			var dye: Color = DYES[index].srgb_to_linear() * rng.randf_range(0.73, 1.17)
			# Model +Z points inward. Three affine rows followed by custom RGBA.
			var x := sin(facing) * s
			var z := cos(facing) * s
			buffer.append_array(PackedFloat32Array([
				-x, 0, -z, (256 + r) * cos(a),
				0, h, 0, y - 0.011,
				z, 0, -x, (192 + r) * sin(a),
				dye.r, dye.g, dye.b, pose + rng.randf_range(0.001, 0.999)]))
	return buffer


## Refresh the three close batches and the matching card exclusion sphere
## together. Reject entire seating blocks before testing individual positions.
func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var eye := camera.global_position
	if eye.distance_squared_to(_last_eye) < 0.36:
		return
	_last_eye = eye
	_stands.set_shader_parameter("detail_sphere", Vector4(eye.x, eye.y, eye.z, DETAIL))
	var nearby := [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	for sector in _sectors.size():
		if eye.distance_to(_centres[sector]) > DETAIL + 32.0:
			continue
		var seats := _sectors[sector]
		for i in range(0, seats.size(), 16):
			var foot := Vector3(seats[i + 3], seats[i + 7], seats[i + 11])
			if eye.distance_squared_to(foot) < DETAIL * DETAIL:
				nearby[int(seats[i + 15])].append_array(seats.slice(i, i + 16))
	for pose in _near.size():
		var batch := _near[pose]
		batch.instance_count = nearby[pose].size() / 16
		if batch.instance_count:
			batch.buffer = nearby[pose]
