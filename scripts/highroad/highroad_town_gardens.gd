class_name HighroadTownGardens
extends RefCounted
## Garden pockets in the Highroad district. Frontages are in house-local
## space. The planted tree sites are the gaps reserved by CityPlan.

const YARD_TREES := ["ash_a", "birch_a", "birch_b", "ash_b"]
const STONES := [&"limestone", &"cream", &"sand"]

var _flora := CityFlora.new()
var _finish: Material


static func build(host: Node3D, city: City, library: VegetationLibrary, finish: Material) -> void:
	var plan := city.plan
	var garden := HighroadTownGardens.new()
	garden._finish = finish
	var beds := Node3D.new()
	beds.name = "StreetGardens"
	host.add_child(beds)
	garden._forecourt(beds, city)
	garden._gutters(beds, plan)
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
			garden._frontage(city.house(i), lot, i)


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
	_limit_detail(bed, 100.0 if feature else 50.0)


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
	elif index == 4:
		# The end wall faces the approach through the market. Leave space
		# behind the tree bed and between the espalier and service window.
		m.frame = frame.translated_local(Vector3(lot.width * 0.5, 0, -1.46))
		m.frame = m.frame.rotated_local(Vector3.UP, PI * 0.5)
		_trellis(m, &"rose")
	elif index <= 8 or lot.seed % 2:
		m.frame = frame
		for i in 4:
			_ivy(m, Vector3(side * (lot.width * 0.48 - 0.25 * i), CityHouse.STOREY - 0.02, 0.073))
	var garden := m.instantiate(host, "Frontage%02d" % index, _finish)
	garden.set_instance_shader_parameter(&"board_axis", Vector2(frame.basis.x.x, frame.basis.x.z))
	_limit_detail(garden, 116.0 if index <= 8 else 64.0)


func _window_box(m: CityMesh, width: float, flower: StringName, flower_spacing := 2) -> void:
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
		if i % flower_spacing == 0:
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


func _forecourt(host: Node3D, city: City) -> void:
	_flora._rng.seed = city.plan.seed ^ 0x46C8
	# The road looks onto the west house's end wall and the east house's
	# rear. Dress only the bay nearest the gate, away from the front doors.
	for i in city.plan.houses.size():
		var lot: Dictionary = city.plan.houses[i]
		var frame: Transform3D = lot.frame
		if frame.origin.z < 46.0 or absf(frame.origin.x) > 18.0:
			continue
		var m := CityMesh.new()
		_flora._m = m
		var side := signf(frame.origin.x)
		var bay: Transform3D
		if side < 0:
			bay = frame.translated_local(Vector3(-lot.width * 0.5, 0, -lot.depth * 0.5))
			bay = bay.rotated_local(Vector3.UP, -PI * 0.5)
		else:
			bay = frame.translated_local(Vector3(lot.width * 0.23, 0, -lot.depth))
			bay = bay.rotated_local(Vector3.UP, PI)
		m.frame = bay.translated_local(Vector3(-1.64, 0, 0))
		_trellis(m, &"pink" if side > 0 else &"white")
		for level in 2:
			m.frame = bay.translated_local(Vector3(0, 0.54 + level * CityHouse.STOREY, 0.235))
			for x: float in [-0.4, 0.4]:
				m.beam(Vector3(x, -0.25, -0.23), Vector3(x, 0.064, 0.14), 0.068, 0.078, &"iron")
			_window_box(m, 1.24, &"pink" if level == 0 else &"white", 4)

		_limit_detail(m.instantiate(city.house(i), "Trellis", _finish), 112.0)

	var m := CityMesh.new()
	_flora._m = m
	m.frame = Transform3D(Basis.IDENTITY, Vector3(HighroadPlan.road_x(53), 0, 53))
	for side: float in [-1.0, 1.0]:
		_gate_border(m, side)
	var planting := m.instantiate(host, "GateBorders", _finish)
	_limit_detail(planting, 112.0)


func _trellis(m: CityMesh, flower: StringName) -> void:
	for x: float in [-0.65, 0.65]:
		m.box(Vector3(x, 1.66, 0.183), Vector3(0.083, 3.42, 0.085), &"walnut")
		m.ball(Vector3(x, 3.41, 0.183), Vector3.ONE * 0.073, &"oak")
		for y: float in [0.37, 2.93]:
			m.box(Vector3(x, y, 0.127), Vector3(0.096, 0.087, 0.23), &"iron")
		for i in 5:
			var y := 0.31 + 0.57 * i
			var z := 0.163 + 0.021 * signf(x)
			m.beam(Vector3(x, y, z), Vector3(-x, y + 0.6, z), 0.03, 0.037, &"oak")
	m.box(Vector3(0, 3.27, 0.181), Vector3(1.56, 0.085, 0.094), &"oak")
	_flora._trail(PackedVector3Array([
		Vector3(-0.22, 0.0, 0.30), Vector3(0.31, 0.95, 0.23),
		Vector3(-0.39, 1.53, 0.215), Vector3(-0.36, 2.33, 0.238),
		Vector3(0.56, 2.89, 0.226), Vector3(0.25, 3.31, 0.212),
		Vector3(-0.71, 3.29, 0.235)
	]), flower, 0.94)
	_ivy(m, Vector3(0.57, 3.3, 0.23))
	for i in 5:
		var p := Vector3(0.24 * (i - 2), -0.05, 0.357)
		_flora._fan(p, 0.51, 9, &"fern" if i % 2 else &"plantain")


func _gate_border(m: CityMesh, side: float) -> void:
	var rng := _flora._rng
	var flower: StringName = &"white" if side > 0 else &"pink"
	# Follow the angle of the forecourt, narrowing the planting at the lane.
	# Only the raised borders collide. Loose grasses feather into the verge.
	var start := Vector3(3.65 * side, 0, 3.64)
	var end := Vector3(8.84 * side, 0, 1.96)
	var axis := start.direction_to(end)
	var out := axis.cross(Vector3.UP) * side
	var basis := Basis(Vector3.UP.cross(out), Vector3.UP, out)
	var center := (start + end) * 0.5
	var span := start.distance_to(end)
	m.box(center + Vector3.UP * 0.062, Vector3(span, 0.26, 0.97), &"soil", basis)
	m.collider(center + Vector3.UP * 0.088, Vector3(span + 0.12, 0.315, 1.11), basis)
	for s: float in [-1, 1]:
		var corner := center + out * s * 0.51 - axis * span * 0.5
		for i in 11:
			var p := corner + axis * span * (i + 0.5) / 11.0
			var size := Vector3(span / 11.0 - 0.015, rng.randf_range(0.31, 0.38), 0.19)
			m.box(p + Vector3.UP * 0.106, size, STONES[rng.randi() % 3], basis)
			# Worn overhanging coping stones and trailing growth soften the
			# line where the dry stone bed meets the apron of the gate.
			var edge := axis * size.x * 0.5
			var band := out * 0.116
			var top := p + Vector3.UP * (0.096 + size.y * 0.5)
			CityStreets._stone(m, rng, top - edge - band, top - edge + band,
					top + edge + band, top + edge - band, &"sand", .055)
			if s > 0 and rng.randf() < .42:
				_flora._fan(top + Vector3.UP * .041, .25, 8, &"bramble", true)
				_flora._fan(p + out * .163 - Vector3.UP * .059, .25, 9, &"fern")
		var cap := center + axis * s * (span * 0.5 + 0.082)
		for j in 6:
			var toe := cap + axis * s * .14 + out * rng.randf_range(-.67, .67)
			_flora._fan(toe - Vector3.UP * .06, rng.randf_range(.17, .34), 7, &"sorrel")
		m.box(cap + Vector3.UP * 0.116, Vector3(0.154, 0.37, 1.21), &"trim", basis)
	for i in 33:
		var t := (i + rng.randf()) / 33.0
		var p := start.lerp(end, t) + out * rng.randf_range(-0.34, 0.35) + Vector3.UP * 0.19
		var size := rng.randf_range(0.36, 0.75) * (0.74 + t * 0.56)
		_flora._fan(p, size, 9, &"fern" if i % 3 == 0 else &"bramble")
		if i % 4 == 0:
			_spray(m, p, flower, size * 1.24)
		elif i % 3 == 1:
			_flora._lavender(p, (Vector3.UP + out * rng.randf_range(-0.36, 0.54)).normalized(), size * 1.11)
	for i in 54:
		var p := start.lerp(end, rng.randf())
		p += out * (0.67 + pow(rng.randf(), 2) * 2.44)
		_flora._fan(p - Vector3.UP * 0.055, rng.randf_range(0.12, 0.32), 6,
				&"plantain" if i % 3 else &"fern")


## The market sweepers keep the centre clear. Petals, moss and small chips
## collect on the sheltered side of the kerb, especially under the arch.
func _gutters(host: Node3D, plan: Dictionary) -> void:
	var m := CityMesh.new()
	_flora._m = m
	var rng := _flora._rng
	rng.seed = plan.seed ^ 0xD7A11
	var path: PackedVector3Array = plan.streets[0]
	var district := CityPlan.new()
	for side: float in [-1.0, 1.0]:
		# The formal gutter breaks up among the verges outside the gate.
		var z := 47.7
		while z < 60.5:
			var next := z + rng.randf_range(.38, .73)
			var erosion := smoothstep(54., 60.5, z)
			var x := HighroadPlan.road_x(z)
			var inner := x + (2.39 + rng.randf_range(-.025, .025)) * side
			var outer := x + (2.76 + rng.randf_range(-.08, .05)) * side
			if rng.randf() > erosion * .69:
				var stone: StringName = CityStreets.FLAGS[rng.randi() % CityStreets.FLAGS.size()]
				CityStreets._stone(m, rng, Vector3(inner, 0., z), Vector3(outer, 0., z),
						Vector3(outer, 0., next), Vector3(inner, 0., next), stone, .043 - .032 * erosion)
			if rng.randf() < .62 + erosion * .25:
				var p := Vector3(outer, -.045, z)
				_flora._fan(p, rng.randf_range(.14, .32), 8, &"sorrel" if rng.randf() < .6 else &"plantain")
				_sweepings(m, p + Vector3(.075 * side, .0, .07), &"white" if side < 0 else &"rose")
			z = next
		var along := 5.4
		while along < 33.:
			var center := district._sample(path, along)
			var right := center.direction_to(district._sample(path, along + .12)).cross(Vector3.UP)
			var foot := center + right * (side * 2.08)
			if rng.randf() < .55:
				_flora._fan(foot - Vector3.UP * .011, rng.randf_range(.076, .16), 6, &"sorrel")
			_sweepings(m, foot, &"pink" if along < 22. else &"white")
			along += rng.randf_range(.42, 1.74)
	var node := m.instantiate(host, "Gutters", _finish)
	_limit_detail(node, 92.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _sweepings(m: CityMesh, foot: Vector3, petals: StringName) -> void:
	var rng := _flora._rng
	var drift := rng.randf() < .38
	for i in rng.randi_range(5, 13):
		var p := foot + Vector3(rng.randfn(0, .054), -.003, rng.randfn(0, .25))
		var w := rng.randf_range(.009, .032)
		if drift and rng.randf() < .76:
			var radial := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * w
			var axis := radial.cross(Vector3.UP)
			var mid := p + Vector3.UP * .014
			var rise := Vector3.UP * (.35 * w)
			m.tri(mid - axis, mid + radial + rise, mid + axis, petals)
			m.tri(mid + axis, mid - radial + rise, mid - axis, petals)
		else:
			m.ball(p, Vector3(w, w * .62, w * .84), &"soil" if i % 2 else &"slate_light", 5, 2)
