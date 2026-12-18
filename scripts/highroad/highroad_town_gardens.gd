class_name HighroadTownGardens
extends RefCounted
## Garden pockets in the Highroad district. Frontages are in house-local
## space. The planted tree sites are the gaps reserved by CityPlan.

const YARD_TREES := ["ash_a", "birch_a", "birch_b", "ash_b"]
const STONES := [&"limestone", &"cream", &"sand"]

var _flora := CityFlora.new()
var _finish := CityPaint.material()


static func build(host: Node3D, plan: Dictionary, library: VegetationLibrary) -> void:
	var garden := HighroadTownGardens.new()
	var beds := Node3D.new()
	beds.name = "StreetGardens"
	host.add_child(beds)
	for i in plan.trees.size():
		var foot: Vector3 = plan.trees[i]
		if foot.z <= 47.0:
			garden._tree(beds, library, foot, i, plan.seed)
	for i in plan.houses.size():
		var lot: Dictionary = plan.houses[i]
		if lot.frame.origin.z > 47.0:
			continue
		# Keep market stalls clear. Plant the intervening frontages and
		# alternate a sparser assortment along the outer lanes.
		if i in [0, 2, 3, 4, 6, 8] or (i > 8 and lot.seed % 3 == 0):
			garden._frontage(beds, lot, i)


func _tree(host: Node3D, library: VegetationLibrary, foot: Vector3, index: int, district: int) -> void:
	var rng := _flora._rng
	rng.seed = district ^ (0xC4A9 * (index + 1))
	var species: String = YARD_TREES[rng.randi_range(0, YARD_TREES.size() - 1)]
	var angle := rng.randf_range(0, TAU)
	var width := rng.randf_range(0.59, 0.71)
	var height := rng.randf_range(0.73, 0.91)
	var feature := index < 2
	if feature:
		# Rotate the longest boughs over the street, away from the eaves.
		species = "ash_b" if index == 0 else "oak_b"
		angle = deg_to_rad(40.0 if index == 0 else 300.0)
		width = 0.85
		height = 1.02
	var tree: Dictionary = library.trees[species]
	var frame := Transform3D(Basis(Vector3.UP, angle).scaled(Vector3(width, height, width)), foot)
	# Both materials use the forest's complementary dither at the same
	# world-space distance. Pad CPU culling for the elevated AABB centres.
	var band := Vector2(43, 53) if feature else Vector2(21, 29)
	var crown := MeshInstance3D.new()
	crown.name = "Canopy%02d" % index
	crown.transform = frame
	crown.mesh = tree.near if feature else tree.woods_near
	crown.visibility_range_end = band.y + 11.0
	crown.set_instance_shader_parameter(&"lod_fade_range", Vector4(-2, -1, band.x, band.y))
	host.add_child(crown)
	var distant := MeshInstance3D.new()
	distant.name = "Grove%02d" % index
	distant.transform = frame
	distant.mesh = tree.far if feature else tree.woods_far
	distant.visibility_range_begin = band.x - 11.0
	distant.set_instance_shader_parameter(&"lod_fade_range", Vector4(band.x, band.y, 1.0e9, 2.0e9))
	host.add_child(distant)

	var m := CityMesh.new()
	_flora._m = m
	m.frame = Transform3D(Basis.IDENTITY, foot)
	var diameter := 1.82 * width * float(tree.trunk_radius)
	m.collider(Vector3.UP * 1.65, Vector3(diameter, 3.3, diameter))
	if feature:
		_round_bed(m, index)
	else:
		# Naturalised shade gardens in the gaps behind houses.
		for j in 18:
			var base := Vector3.RIGHT.rotated(Vector3.UP, j * CityFlora.GOLDEN_ANGLE)
			base *= rng.randf_range(0.26, 1.55)
			_flora._fan(base, rng.randf_range(0.3, 0.83), 9, &"fern" if j % 3 else &"bramble")
		# A hollow of leaf mould beneath the trunk flare.
		m.cylinder(Vector3.DOWN * 0.03, Vector3.UP * 0.035, 1.02, 0.59, &"soil", 11)
	var bed := m.instantiate(host, "TreeBed%02d" % index, _finish)
	_limit_detail(bed, 50.0 if feature else 25.0)


func _round_bed(m: CityMesh, index: int) -> void:
	var rng := _flora._rng
	m.cylinder(Vector3.DOWN * 0.02, Vector3.UP * 0.244, 1.13, 1.105, &"soil", 20)
	# Stagger the joints in the two courses of the circular stone seat.
	for level in 2:
		for i in 20:
			var angle := TAU * (i + level * 0.5) / 20.0
			var basis := Basis(Vector3.UP, angle)
			var point := basis.z * 1.14 + Vector3.UP * (0.095 + level * 0.168)
			var stone: StringName = STONES[rng.randi_range(0, 2)]
			var size := Vector3(0.357, 0.21, 0.205) if level == 0 else Vector3(0.36, 0.125, 0.26)
			m.box(point, size, stone, basis)
			if level == 1:
				m.box(point + Vector3.UP * 0.067, Vector3(0.35, 0.027, 0.239), stone, basis)
	for i in 3:
		m.collider(Vector3.UP * 0.16, Vector3(1.19, 0.32, 2.3), Basis(Vector3.UP, i * PI / 3))
	for i in 31:
		var base := Vector3.UP * 0.24 + Vector3.RIGHT.rotated(Vector3.UP, i * CityFlora.GOLDEN_ANGLE) * rng.randf_range(0.53, 0.945)
		_flora._fan(base, rng.randf_range(0.33, 0.65), 10, &"fern" if i % 2 else &"plantain")
		if i % 3 == 0:
			_spray(m, base, &"white" if index == 0 else &"pink", 0.49)


func _frontage(host: Node3D, lot: Dictionary, index: int) -> void:
	var m := CityMesh.new()
	_flora._m = m
	_flora._rng.seed = lot.seed ^ 0xD7A21
	var frame: Transform3D = lot.frame
	var side := 1.0 if lot.style % 2 == 0 else -1.0
	var flower: StringName = CityFlora.FLOWERS[lot.seed % 3]
	if index != 3:
		# Fit between the plaster plinth, the door pots and the far urn.
		m.frame = frame.translated_local(Vector3(side * lot.width * 0.158, 0, 0.434))
		_window_box(m, lot.width * 0.17, flower)
	if index == 0 or index == 3:
		# The two exposed gables facing the gate frame the first view of
		# the street. Train roses across the cornice above the windows.
		var face := -1.0 if index == 0 else 1.0
		m.frame = frame.translated_local(Vector3(face * lot.width * 0.5, 0, -0.45))
		m.frame = m.frame.rotated_local(Vector3.UP, face * PI * 0.5)
		var h: float = lot.floors * CityHouse.STOREY - 0.31
		_flora._trail(PackedVector3Array([
			Vector3(0, 0, 0.145), Vector3(face * 0.4, 1.4, 0.17),
			Vector3(0, 2.8, 0.15), Vector3(face * 0.72, 3.25, 0.17),
			Vector3(face * 0.38, 4.9, 0.13), Vector3(face * 0.71, h, 0.135),
			Vector3(face * lot.depth * 0.77, h, 0.14)
		]), &"pink" if index == 0 else &"white", 1.12)
		for i in 7:
			_ivy(m, Vector3(face * (0.84 + i * 0.56), h, 0.097))
	elif index <= 8 or lot.seed % 2:
		m.frame = frame
		for i in 4:
			_ivy(m, Vector3(side * (lot.width * 0.48 - 0.25 * i), CityHouse.STOREY - 0.02, 0.073))
	var garden := m.instantiate(host, "Frontage%02d" % index, _finish)
	garden.set_instance_shader_parameter(&"board_axis", Vector2(frame.basis.x.x, frame.basis.x.z))
	_limit_detail(garden, 58.0 if index <= 8 else 32.0)


func _window_box(m: CityMesh, width: float, flower: StringName) -> void:
	var rng := _flora._rng
	m.collider(Vector3.UP * 0.157, Vector3(width, 0.315, 0.43))
	m.box(Vector3.UP * 0.157, Vector3(width - 0.07, 0.26, 0.349), &"soil")
	for sign_x: float in [-1, 1]:
		var x := sign_x * (width * 0.5 - 0.026)
		m.box(Vector3(x, 0.17, 0), Vector3(0.052, 0.29, 0.433), &"oak")
		for z: float in [-0.19, 0.19]:
			m.box(Vector3(x, 0.043, z), Vector3(0.088, 0.099, 0.073), &"walnut")
		m.box(Vector3(0, 0.319, sign_x * 0.19), Vector3(width, 0.039, 0.08), &"cedar")
		m.box(Vector3(x - sign_x * 0.08, 0.17, 0.219), Vector3(0.042, 0.274, 0.021), &"iron")
		for row in 3:
			var y := 0.079 + row * 0.091
			m.box(Vector3(0, y, sign_x * 0.193), Vector3(width - 0.105, 0.087, 0.045), &"oak" if row != 1 else &"wood")
			m.ball(Vector3(x - sign_x * 0.08, y, 0.23), Vector3.ONE * 0.012, &"gold", 5, 3)
	for i in 12:
		var p := Vector3(width * (0.5 - (i + 0.5) / 12.0), 0.28, rng.randf_range(-0.12, 0.12))
		_flora._fan(p, rng.randf_range(0.17, 0.29), 9, &"sorrel" if i % 3 else &"plantain")
		if i % 2 == 0:
			_spray(m, p, flower, rng.randf_range(0.25, 0.4))


func _spray(m: CityMesh, base: Vector3, flower: StringName, size: float) -> void:
	var rng := _flora._rng
	var axis := Vector3(rng.randf_range(-0.42, 0.42), 1.0, rng.randf_range(-0.12, 0.49)).normalized()
	var stem := base + axis * size
	m.cylinder(base, stem, 0.006, 0.003, &"leaf_dark", 4)
	var node := base.lerp(stem, 0.61)
	_flora._fan(node, 0.155, 5, &"bramble")
	_flora._bloom(stem, rng.randf_range(0.05, 0.074), flower)
	_flora._lavender(node, axis.rotated(Vector3.UP, 2.4), 0.17)


func _ivy(m: CityMesh, root: Vector3) -> void:
	var rng := _flora._rng
	var count := rng.randi_range(4, 13)
	var prev := root
	var phase := rng.randf_range(0, TAU)
	for i in count:
		var tip := root + Vector3(0.094 * sin(phase + i * 0.83), -0.123 * (i + 1), 0.082)
		m.cylinder(prev, tip, 0.009, 0.006, &"bark", 3)
		_flora._fan(tip, 0.26 - 0.15 * i / count, 6, &"bramble", true)
		prev = tip


func _limit_detail(batch: MeshInstance3D, distance: float) -> void:
	batch.visibility_range_end = distance
	batch.visibility_range_end_margin = 3.0
	var leaves := batch.get_node("Foliage") as MeshInstance3D
	leaves.visibility_range_end = distance
	leaves.visibility_range_end_margin = 3.0
