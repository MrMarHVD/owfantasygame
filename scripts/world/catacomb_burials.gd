class_name CatacombBurials
extends RefCounted
## Tomb furniture is made in a quadrant frame facing the nearest aisle.
## All solid grave goods share a draw, plus a single batch for actual skulls.

enum Burial { EFFIGY, OPEN, NICHE, URNS, CAIRN }
const TYPES := {
	&"vestibule": [Burial.CAIRN, Burial.URNS, Burial.URNS, Burial.CAIRN],
	&"gallery": [Burial.CAIRN, Burial.EFFIGY, Burial.CAIRN, Burial.URNS],
	&"chapel": [Burial.CAIRN, Burial.CAIRN, Burial.EFFIGY, Burial.EFFIGY],
	&"sanctum": [Burial.EFFIGY, Burial.EFFIGY, Burial.OPEN, Burial.EFFIGY],
	&"crypt": [Burial.EFFIGY, Burial.OPEN],
	&"ossuary": [Burial.NICHE, Burial.NICHE, Burial.URNS, Burial.OPEN],
	&"treasury": [Burial.URNS, Burial.CAIRN, Burial.OPEN],
}
const SKULL := preload("res://assets/models/characters/ossuary_skull.res")
const STONES := [&"cobble_dark", &"slate", &"mortar", &"slate_light"]
const CLAY := [&"umber", &"soil", &"bark"]
const SIDES := [-1.0, 1.0]

static var _material: ShaderMaterial
var _m := CityMesh.new()
var _rng := RandomNumberGenerator.new()
var _skulls: Array[Transform3D] = []
var _stone: StringName


static func build(room: Node3D, site_seed: int, kind: StringName) -> void:
	if TYPES.has(kind):
		var relics := CatacombBurials.new()
		relics._rng.seed = site_seed ^ 0xBE117
		relics._arrange(room, kind)


func _arrange(room: Node3D, kind: StringName) -> void:
	var options: Array = TYPES[kind].duplicate()
	for x: float in SIDES:
		for z: float in SIDES:
			if (kind == &"crypt" and x < 0) or (kind == &"treasury" and x > 0 and z < 0):
				continue
			var tomb: int = options.pop_at(_rng.randi_range(0, options.size() - 1))
			var yaw := -x * PI * .5 if _rng.randf() < .5 else (PI if z > 0 else 0.0)
			var base := Vector3(x * 3.55, 0.0, z * 3.55)
			_m.frame = Transform3D(Basis(Vector3.UP, yaw + _rng.randf_range(-.045, .045)), base)
			_stone = STONES[_rng.randi_range(0, STONES.size() - 1)]
			match tomb:
				Burial.EFFIGY, Burial.OPEN:
					_sarcophagus(tomb == Burial.OPEN)
				Burial.NICHE:
					_ossuary()
				Burial.URNS:
					_offerings()
				Burial.CAIRN:
					if _rng.randf() < .66:
						_cairn()
			_scree()
	if not _material:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://assets/shaders/catacomb_burial.gdshader")
		_material.set_shader_parameter("stone", preload("res://assets/textures/terrain/mossy_rock_diff_2k.jpg"))
		_material.set_shader_parameter("noise_map", preload("res://assets/textures/player/detail_noise.tres"))
	var relics := _m.instantiate(room, "Burials", _material)
	if not _skulls.is_empty():
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = SKULL
		batch.instance_count = _skulls.size()
		for i in _skulls.size():
			batch.set_instance_transform(i, _skulls[i])
		var skulls := MultiMeshInstance3D.new()
		skulls.name = "Skulls"
		skulls.multimesh = batch
		skulls.material_override = _material
		skulls.visibility_range_end = 28.0
		skulls.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		relics.add_child(skulls)


## A chipped edge in three layers. A single cut reaches down the side
## and back across the surface, leaving a jagged silhouette in raking light.
func _slab(at: Vector3, w: float, d: float, h: float, mat: StringName,
		taper := 0.0, hollow := false) -> void:
	var edge := [Vector3(-w*.72, 0, d), Vector3(w*.78, 0, d),
			Vector3(w, 0, d*.79), Vector3(w, 0, -d*.67),
			Vector3(w*.68, 0, -d), Vector3(-w*.64, 0, -d),
			Vector3(-w, 0, -d*.83), Vector3(-w, 0, d*.85)]
	var sole := PackedVector3Array()
	var lip := PackedVector3Array()
	var crown := PackedVector3Array()
	var inside := PackedVector3Array()
	for i in edge.size():
		var steps := ceili(edge[i].distance_to(edge[i-1]) / .153)
		for j in steps:
			var p: Vector3 = edge[i-1].lerp(edge[i], float(j)/steps)
			p.x *= 1.0 - taper * (1 + p.z / d) * .5
			var chip := pow(_rng.randf(), 5) * minf(minf(w, d)*.32, minf(.089, h*.36))
			var up := Vector3.UP * h
			sole.append(at + p * _rng.randf_range(.954, 1.0))
			lip.append(at + p * _rng.randf_range(.965, 1.008) + up * .83 - Vector3.UP * chip)
			crown.append(at + p * .954 - p.normalized() * chip + up)
			inside.append(at + p * Vector3(.714, 1, .829) + up)
	for i in sole.size():
		_m.quad(sole[i-1], sole[i], lip[i], lip[i-1], mat)
		_m.quad(lip[i-1], lip[i], crown[i], crown[i-1], mat)
		_m.tri(at, sole[i], sole[i-1], mat)
		if hollow:
			var inset := Vector3.DOWN * (h - .055)
			_m.quad(crown[i-1], crown[i], inside[i], inside[i-1], mat)
			_m.quad(inside[i-1], inside[i], inside[i] + inset, inside[i-1] + inset, &"cobble_dark")
			_m.tri(at + Vector3.UP * .055, inside[i-1] + inset, inside[i] + inset, &"shadow")
		else:
			_m.tri(at + Vector3.UP*h, crown[i-1], crown[i], mat)


func _sarcophagus(opened: bool) -> void:
	var taper := _rng.randf_range(.2, .35)
	_slab(Vector3.ZERO, .739, 1.397, .17, &"cobble_dark", taper)
	_slab(Vector3.UP * .163, .63, 1.285, .603, _stone, taper, true)
	_m.collider(Vector3.UP * .384, Vector3(1.09, .768, 2.51))
	var base := _m.frame
	# The bones sit deep in the trough. All lids have shifted, but some
	# have been prised open on one side by the looters.
	if opened:
		_skull(Vector3(-.24, .218, -.793), _rng.randf_range(.34, 1.28))
		for i in 11:
			_bone(Vector3(_rng.randf_range(-.17, .13), .245 + .022 * (i % 3),
					_rng.randf_range(-.52, .712)), _rng.randf_range(-1.34, 1.24))
	var shift := _rng.randf_range(.38, .51) if opened else _rng.randf_range(-.094, .16)
	var twist := _rng.randf_range(.064, .207) * (-1 if _rng.randf() < .5 else 1)
	_m.frame = base * Transform3D(Basis(Vector3.UP, twist), Vector3(shift, .762, _rng.randf_range(-.09, .085)))
	_slab(Vector3.ZERO, .667, 1.338, .202, _stone, taper)
	_m.collider(Vector3.UP * .127, Vector3(1.11, .258, 2.52))
	if not opened or _rng.randf() < .46:
		_effigy()
		_m.collider(Vector3(0, .281, -.356), Vector3(.64, .244, 1.28))
	_m.frame = base
	if _rng.randf() < .56:
		_urn(Vector3(-1.04, 0, .87), .72)
	else:
		_bone(Vector3(-.84, .025, .711), .43)


## Stone relief of a shrouded sentinel. A flattened pleated robe grows
## directly out of the lid, with the sword held under the folded arms.
func _effigy() -> void:
	var base := _m.frame
	_m.frame = base.translated_local(Vector3.UP * .204)
	var stone := _stone
	var phase := _rng.randf_range(0, TAU)
	var erosion := _rng.randf_range(.55, .98)
	var prev := PackedVector3Array()
	for row in [[-1.11, .11, .07], [-.99, .21, .12], [-.72, .23, .15], [-.53, .39, .15],
			[-.32, .35, .19], [-.05, .29, .13], [.06, .28, .14], [.49, .305, .10], [.97, .35, .081], [1.07, .31, .016]]:
		var line := PackedVector3Array()
		for i in 23:
			var f := float(i) / 11 - 1
			var fold := .022 * sin(20*f + .84*row[0] + phase) + _rng.randf_range(-.024, .017)
			line.append(Vector3(f * row[1], (row[2] + fold) * sqrt(1 - f*f) - .009, row[0] + _rng.randf_range(-.014, .014)))
			if i and not prev.is_empty():
				_m.quad(prev[i-1], line[i-1], line[i], prev[i], stone)
		if prev.is_empty() or row[0] > 1.06:
			for i in range(1, line.size()):
				var a := line[i-1]
				var b := line[i]
				var lo := Vector3(a.x, -.01, a.z)
				var hi := Vector3(b.x, -.01, b.z)
				if row[0] > 1.06:
					_m.quad(lo, hi, b, a, stone)
				else:
					_m.quad(a, b, hi, lo, stone)
		prev = line
	# Brow ridge, recessed eye slits, long nasal and tapering cheek pieces.
	_m.ball(Vector3(0, .137, -.838), Vector3(.165, .123, .196), stone, 11, 7)
	for s: float in SIDES:
		if _rng.randf() > .23:
			_m.beam(Vector3(0, .258, -.81), Vector3(s*.137, .207, -.87), .04, .043, stone)
		_m.beam(Vector3(s*.028, .245, -.785), Vector3(s*.117, .214, -.818), .018, .019, &"shadow")
		_m.beam(Vector3(s*.126, .199, -.78), Vector3(s*.064, .222, -.664), .066, .056, stone)
		_m.ball(Vector3(s*.254, .10, -.464), Vector3(.136, .113, .144), stone, 10)
		_m.cylinder(Vector3(.27*s, .11, -.42), Vector3(.31*s, .12, -.13), .091, .081, stone)
		_m.cylinder(Vector3(.31*s, .12, -.13), Vector3(.059*s, .224, -.249), .082, .055, stone)
		_m.ball(Vector3(.046*s, .221, -.255), Vector3(.065, .063, .073), stone)
	if erosion > .64:
		_m.beam(Vector3(0, .26, -.914), Vector3(0, .279, -.71), .039, .034, stone)
	_m.cylinder(Vector3(0, .21, -.448), Vector3(0, .21, -.074), .028, .024, stone)
	_m.ball(Vector3(0, .215, -.445), Vector3(.06, .046, .066), stone)
	_m.box(Vector3(0, .204, -.072), Vector3(.38, .052, .045), stone)
	var ridge := Vector3(0, .238, -.061)
	var tip := Vector3(.008, .081, .965 * erosion)
	var left := Vector3(-.073, .18, -.061)
	var right := Vector3(.073, .18, -.061)
	_m.tri(ridge, tip, right, stone)
	_m.tri(ridge, left, tip, &"slate_light")
	_m.tri(left, right, tip, &"slate")
	_m.frame = base


func _ossuary() -> void:
	# Stacks of rough stone under the arched wall niches. Missing
	# partitions and collapsed top courses leave irregular voids.
	var base := _m.frame
	_m.frame = base.translated_local(Vector3(0, 0, -.58))
	_slab(Vector3.ZERO, 1.46, .54, .19, _stone)
	_m.collider(Vector3(0, .68, 0), Vector3(2.68, 1.36, .88))
	for j in 3:
		var y := .19 + j * .406
		for col in 6:
			var x := (col - 2.5) * .515
			if col in [0, 5] or _rng.randf() < .86:
				_slab(Vector3(x, y, 0), .083, .394, .328, _stone)
			if col == 5:
				continue
			var at := Vector3(x + .257, y, 0)
			_m.box(at + Vector3(0, .157, -.297), Vector3(.437, .32, .13), &"shadow")
			if _rng.randf() < .79:
				var centre := at + Vector3(_rng.randf_range(-.071, .071), 0, _rng.randf_range(-.088, .152))
				_skull(centre, _rng.randf_range(-1.84, 1.71))
			if _rng.randf() < .48:
				_bone(at + Vector3(0, .021, .305), _rng.randf_range(1.07, 2.04))
		_slab(Vector3.UP * (y + .326), 1.399, .454, .08, &"cobble_dark")
	for i in 5:
		_shard(Vector3(_rng.randf_range(-1.14, 1.14), 1.408, _rng.randf_range(-.12, .15)),
				_rng.randf_range(.072, .24), _stone)
	_m.frame = base
	_urn(Vector3(.91, 0, .36), .83)
	_skull(Vector3(-1.05, 0, .025), .957)
	for i in 7:
		_bone(Vector3(-.52+.155*i, .017, .12+_rng.randf()*.81), _rng.randf_range(-1, 1))


func _skull(at: Vector3, yaw: float) -> void:
	_skulls.append(_m.frame * Transform3D(Basis(Vector3.UP, yaw), at))


func _bone(at: Vector3, yaw: float) -> void:
	var arm := Basis(Vector3.UP, yaw).z * _rng.randf_range(.135, .177)
	_m.cylinder(at - arm, at + arm, .011, .014, &"sand", 6)
	for s: float in SIDES:
		_m.ball(at + arm * s, Vector3(.023, .02, .022), &"sand", 6, 3)


func _cairn() -> void:
	_slab(Vector3.ZERO, .689, 1.19, .117, _stone, .289)
	for i in 22:
		var x := _rng.randf_range(-.399, .399)
		var z := _rng.randf_range(-.929, .929)
		_shard(Vector3(x, .108, z), _rng.randf_range(.17, .363), _stone)
	_slab(Vector3(-.07, .118, -.844), .32, .139, _rng.randf_range(.56, .831), &"cobble_dark", .32)
	_m.collider(Vector3(0, .197, 0), Vector3(1.13, .39, 2.22))
	_m.collider(Vector3(-.07, .517, -.844), Vector3(.49, .424, .257))
	_skull(Vector3(-.736, 0, -.626), _rng.randf_range(-2, 2))


func _offerings() -> void:
	_urn(Vector3(-.52, 0, -.53), _rng.randf_range(.88, 1.31))
	_urn(Vector3(.054, 0, -.862), .68)
	_urn(Vector3(.628, 0, -.593), .91)
	for i in 24:
		_shard(Vector3(_rng.randf_range(-.89, .89), .009, _rng.randf_range(-.443, .74)),
				_rng.randf_range(.021, .104), &"umber")
	_skull(Vector3(.867, 0, .543), _rng.randf_range(-1.45, .7))
	_bone(Vector3(.608, .022, .79), 1.17)


## Broken pottery retains a worn lip on one side. Follow both the inner
## and outer faces right up to the zigzag fracture.
func _urn(at: Vector3, scale: float) -> void:
	var mat: StringName = CLAY[_rng.randi_range(0, CLAY.size()-1)]
	var offset := _rng.randf_range(-PI, PI)
	var top := _rng.randf_range(.208, .461)
	var columns: Array[PackedVector3Array] = []
	for i in 24:
		var a := i * TAU / 24
		var radial := Vector3(sin(a), 0, cos(a))
		var rim := clampf(top - cos(a-offset)*.213 + _rng.randf_range(-.097, .093), .105, .552)
		var column := PackedVector3Array()
		for j in 9:
			var h := j * rim * .125
			var r := .112 + .133 * sin(PI*h/.541) + .014 * sin(h*24.0) + .004 * sin(a*5.0)
			var p := at + (radial * r + Vector3.UP*h) * scale
			column.append(p)
			column.append(p - radial * .021*scale)
		columns.append(column)
	for i in columns.size():
		var left := columns[i-1]
		var right := columns[i]
		for j in range(0, 16, 2):
			_m.quad(left[j], right[j], right[j+2], left[j+2], mat)
			_m.quad(left[j+1], left[j+3], right[j+3], right[j+1], &"shadow")
		_m.quad(left[16], right[16], right[17], left[17], &"soil")
		_m.tri(at+Vector3.UP*.01, left[1], right[1], &"shadow")


func _shard(at: Vector3, r: float, mat: StringName) -> void:
	var height := _rng.randf_range(.24, .74) * r
	var top := at + Vector3.UP * height
	var low := at - Vector3.UP*.012
	var aspect := _rng.randf_range(.36, .89)
	var start := _rng.randf() * TAU
	var edge := PackedVector3Array()
	var flank := PackedVector3Array()
	for j in 7:
		var a := start + j * TAU / 7
		var p := Vector3(sin(a), 0, cos(a)*aspect) * _rng.randf_range(.64, 1.079) * r
		edge.append(at + p - Vector3.UP * .008)
		flank.append(at + p * _rng.randf_range(.42, .91) + Vector3.UP * height * _rng.randf_range(.27, 1.03))
	for j in 7:
		_m.quad(edge[j-1], edge[j], flank[j], flank[j-1], mat)
		_m.tri(flank[j-1], flank[j], top, mat)
		_m.tri(edge[j], edge[j-1], low, mat)


func _scree() -> void:
	for i in 4:
		var at := Vector3(_rng.randf_range(-1.065, 1.065), .004, _rng.randf_range(-1.1, 1.1))
		for j in 13:
			var p := at + Vector3(_rng.randf_range(-.28, .28), 0, _rng.randf_range(-.28, .28))
			_shard(p, _rng.randf_range(.02, .131), STONES[_rng.randi_range(0, STONES.size()-1)])
