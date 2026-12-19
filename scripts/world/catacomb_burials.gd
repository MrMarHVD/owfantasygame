class_name CatacombBurials
extends RefCounted
## Tomb furniture is made in a quadrant frame facing the nearest aisle.
## All solid grave goods share a draw, plus a single batch for actual skulls.

enum Burial { EFFIGY, VIOLATED, NICHE, URNS, STELE }
const TYPES := {
	&"vestibule": [Burial.STELE, Burial.URNS, Burial.URNS, Burial.STELE],
	&"gallery": [Burial.STELE, Burial.EFFIGY, Burial.STELE, Burial.URNS],
	&"chapel": [Burial.STELE, Burial.STELE, Burial.EFFIGY, Burial.EFFIGY],
	&"sanctum": [Burial.EFFIGY, Burial.EFFIGY, Burial.VIOLATED, Burial.EFFIGY],
	&"crypt": [Burial.EFFIGY, Burial.VIOLATED],
	&"ossuary": [Burial.NICHE, Burial.NICHE, Burial.URNS, Burial.VIOLATED],
	&"treasury": [Burial.URNS, Burial.STELE, Burial.VIOLATED],
}
const SKULL := preload("res://assets/models/characters/ossuary_skull.res")
const STONES := [&"cobble_dark", &"mountain", &"mortar", &"slate_light"]
const GLAZES := [&"celadon", &"umber", &"ink", &"terracotta", &"indigo"]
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
				Burial.EFFIGY, Burial.VIOLATED:
					_sarcophagus(tomb == Burial.VIOLATED)
				Burial.NICHE:
					_ossuary()
				Burial.URNS:
					_offerings()
				Burial.STELE:
					_stele()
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


## Clipped corners and an inset bevel catch torchlight along a cut edge.
func _course(at: Vector3, w: float, d: float, h: float, mat: StringName) -> void:
	var bevel := minf(.028, h * .23)
	var corner := minf(w, d) * .29
	var edge := [Vector3(-w + corner, 0, d), Vector3(w - corner, 0, d),
			Vector3(w, 0, d - corner), Vector3(w, 0, -d + corner),
			Vector3(w - corner, 0, -d), Vector3(-w + corner, 0, -d),
			Vector3(-w, 0, -d + corner), Vector3(-w, 0, d - corner)]
	var crown := at + Vector3.UP * h
	var inset := Vector3(1 - bevel / w, 1, 1 - bevel / d)
	for i in 8:
		var a: Vector3 = edge[i - 1]
		var b: Vector3 = edge[i]
		var lip := Vector3.UP * (h - bevel)
		_m.quad(at + a, at + b, at + b + lip, at + a + lip, mat)
		_m.quad(at + a + lip, at + b + lip, crown + b * inset, crown + a * inset, mat)
		_m.tri(crown, crown + a * inset, crown + b * inset, mat)
		_m.tri(at, at + b, at + a, mat)


func _sarcophagus(violated: bool) -> void:
	_course(Vector3.ZERO, .73, 1.42, .13, &"slate")
	_course(Vector3.UP * .13, .67, 1.35, .12, _stone)
	_course(Vector3.UP * .25, .59, 1.27, .39, _stone)
	_course(Vector3.UP * .64, .63, 1.31, .067, &"cobble_dark")
	_m.collider(Vector3.UP * .46, Vector3(1.27, .92, 2.63))
	var base := _m.frame
	for side: float in SIDES:
		_m.frame = base * Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(side * .59, .45, 0))
		for j in range(-4, 5):
			var x := j * .232
			_m.box(Vector3(x, 0, .008), Vector3(.173, .173, .035), &"slate", Basis(Vector3.BACK, PI / 4))
			_m.box(Vector3(x, 0, .031), Vector3(.13, .13, .025), _stone, Basis(Vector3.BACK, PI / 4))
			if abs(j) == 3:
				_m.cylinder(Vector3(x, .058, .03), Vector3(x, .058, .124), .047, .025, &"gold")
				_ring(Vector3(x, -.016, .083), .092, .015, &"gold")
			else:
				_rune(Vector3(x, 0, .047), .055)
		_m.frame = base * Transform3D(Basis(Vector3.UP, PI if side < 0 else 0.0), Vector3(0, .447, side*1.27))
		_ring(Vector3(0, 0, .025), .146, .019, &"slate")
		_ring(Vector3(0, 0, .038), .108, .01, &"gold")
		_rune(Vector3(0, 0, .012), .081)
		for s: float in SIDES:
			var tip := Vector3(s*.35, 0, .013)
			_m.beam(tip, Vector3(s*.159, .108, .02), .029, .032, &"cobble")
			_m.beam(tip, Vector3(s*.159, -.108, .02), .029, .032, &"cobble")
	_m.frame = base
	if violated:
		# Lifted lid rests across both end walls. The sunken burial bed is dark.
		_m.box(Vector3(0, .71, 0), Vector3(.99, .03, 2.35), &"shadow")
		for s: float in SIDES:
			_m.box(Vector3(.55*s, .79, 0), Vector3(.13, .17, 2.52), _stone)
			_m.box(Vector3(0, .79, 1.21*s), Vector3(.97, .17, .13), _stone)
		_skull(Vector3(-.29, .718, -.78), .36)
		for i in 6:
			_bone(Vector3(-.23, .745 + .023 * (i % 3), .76 - .22 * i), _rng.randf_range(-.84, .84))
		_m.frame = base * Transform3D(Basis(Vector3.UP, .127), Vector3(.55, .875, .032))
		_m.collider(Vector3.UP * .077, Vector3(1.22, .16, 2.56))
	else:
		_course(Vector3.UP * .707, .61, 1.28, .168, _stone)
		_m.frame = base.translated_local(Vector3.UP * .875)
	_course(Vector3.ZERO, .66, 1.33, .10, &"slate")
	_course(Vector3.UP * .10, .58, 1.26, .111, _stone)
	_effigy()
	_m.collider(Vector3.UP * .21, Vector3(.94, .42, 2.4))
	_m.frame = base
	_urn(Vector3(-1.04, 0, .87), .72)
	_wax(Vector3(-.99, 0, .51))


## Stone relief of a shrouded sentinel. A flattened pleated robe grows
## directly out of the lid, with the sword held under the folded arms.
func _effigy() -> void:
	var base := _m.frame
	_m.frame = base.translated_local(Vector3.UP * .204)
	var stone := &"cobble"
	var prev := PackedVector3Array()
	for row in [[-1.11, .11, .07], [-.99, .21, .12], [-.72, .23, .15], [-.53, .39, .15],
			[-.32, .35, .19], [-.05, .29, .13], [.06, .28, .14], [.49, .305, .10], [.97, .35, .081], [1.07, .31, .016]]:
		var line := PackedVector3Array()
		for i in 23:
			var f := float(i) / 11 - 1
			var fold := .022 * sin(20*f + .84*row[0])
			line.append(Vector3(f * row[1], (row[2] + fold) * sqrt(1 - f*f), row[0]))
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
	_m.ball(Vector3(0, .137, -.838), Vector3(.165, .123, .196), &"slate_light", 14, 8)
	for s: float in SIDES:
		_m.beam(Vector3(0, .258, -.81), Vector3(s*.137, .207, -.87), .04, .043, stone)
		_m.beam(Vector3(s*.028, .245, -.785), Vector3(s*.117, .214, -.818), .018, .019, &"shadow")
		_m.beam(Vector3(s*.126, .199, -.78), Vector3(s*.064, .222, -.664), .066, .056, stone)
		_m.ball(Vector3(s*.254, .10, -.464), Vector3(.136, .113, .144), stone, 10)
		_m.cylinder(Vector3(.27*s, .11, -.42), Vector3(.31*s, .12, -.13), .091, .081, stone)
		_m.cylinder(Vector3(.31*s, .12, -.13), Vector3(.059*s, .224, -.249), .082, .055, stone)
		_m.ball(Vector3(.046*s, .221, -.255), Vector3(.065, .063, .073), &"cobble_light")
	_m.beam(Vector3(0, .26, -.914), Vector3(0, .279, -.71), .039, .034, stone)
	_m.cylinder(Vector3(0, .21, -.448), Vector3(0, .21, -.074), .028, .024, &"gold")
	_m.ball(Vector3(0, .215, -.445), Vector3(.06, .046, .066), &"gold")
	_m.box(Vector3(0, .204, -.072), Vector3(.38, .052, .045), &"gold")
	var ridge := Vector3(0, .238, -.061)
	var tip := Vector3(0, .104, .928)
	var left := Vector3(-.073, .18, -.061)
	var right := Vector3(.073, .18, -.061)
	_m.tri(ridge, tip, right, &"cobble_light")
	_m.tri(ridge, left, tip, &"slate_light")
	_m.tri(left, right, tip, &"slate")
	for s: float in SIDES:
		_m.beam(Vector3(s*.45, .011, -.986), Vector3(s*.45, .011, .986), .017, .022, &"slate")
		for end: float in SIDES:
			var corner := Vector3(s*.45, .01, end*.986)
			var inner := corner + Vector3(-s*.157, 0, end*.148)
			_m.beam(corner, inner, .018, .021, &"slate")
			_m.beam(inner, Vector3(0, .01, end*1.134), .018, .021, &"slate")
		for j in 7:
			var a := Vector3(s*.45, .023, .244*j-.732)
			_m.box(a, Vector3(.065, .022, .065), &"gold", Basis(Vector3.UP, PI/4))
	_m.frame = base


func _ring(center: Vector3, radius: float, wire: float, mat: StringName) -> void:
	var prev := center + Vector3.RIGHT * radius
	for i in 14:
		var a := TAU * (i + 1) / 14
		var p := center + Vector3(cos(a), sin(a), 0) * radius
		_m.beam(prev, p, wire * 2.0, wire * 2.0, mat)
		prev = p


## Local alphabet built out of one upright and branching chisel cuts.
func _rune(at: Vector3, scale: float) -> void:
	var y := Vector3.UP * scale
	var x := Vector3.RIGHT * scale * (-.78 if _rng.randf() < .5 else .78)
	var w := scale * .19
	_m.beam(at-y, at+y, w, w, &"gold")
	match _rng.randi_range(0, 4):
		0:
			_m.beam(at-y, at+x, w, w, &"gold")
			_m.beam(at+y, at+x, w, w, &"gold")
		1:
			_m.beam(at-x+y, at+y*.18, w, w, &"gold")
			_m.beam(at+x+y, at+y*.18, w, w, &"gold")
		2:
			_m.beam(at+x+y, at-x-y, w, w, &"gold")
			_m.beam(at-x+y, at+x-y, w, w, &"gold")
		3:
			_m.beam(at+y*.9, at+x*.82+y*.29, w, w, &"gold")
			_m.beam(at+y*.25, at+x*.82-y*.36, w, w, &"gold")
		4:
			_m.beam(at+y, at+x, w, w, &"gold")
			_m.beam(at, at-x + y * _rng.randf_range(-.95, .95), w, w, &"gold")


func _ossuary() -> void:
	# A five-bay wall of ancestral niches. Some shelves have lost their
	# contents and others hold pairs buried together.
	var base := _m.frame
	_m.frame = base.translated_local(Vector3(0, 0, -.69))
	_course(Vector3.ZERO, 1.46, .54, .24, _stone)
	_m.box(Vector3(0, 1.13, -.32), Vector3(2.64, 1.8, .14), &"shadow")
	_m.collider(Vector3(0, 1.14, 0), Vector3(2.78, 2.28, .91))
	for column in 6:
		var x := (column - 2.5) * .526
		_m.box(Vector3(x, 1.14, 0), Vector3(.108, 1.82, .81), _stone)
		for j in 4:
			var y := .24 + j * .448
			_m.box(Vector3(x, y+.204, .404), Vector3(.07, .35, .042), &"slate")
			if column == 5:
				continue
			var pos := Vector3(x+.263, y, .164)
			if _rng.randf() < .75:
				_skull(pos + Vector3.LEFT * .074, _rng.randf_range(-.57, .57))
				if _rng.randf() < .36:
					_skull(pos + Vector3.RIGHT * .099, -.48)
			if _rng.randf() < .6:
				_bone(pos+Vector3(0, .022, .168), PI/2)
			for s: float in SIDES:
				_m.beam(pos + Vector3(s*.21, .25, .194), pos+Vector3(s*.094, .409, .194), .053, .108, _stone)
	for j in range(1, 5):
		_course(Vector3.UP * (.24 + j * .448 - .066), 1.38, .423, .066, &"cobble_dark")
	_course(Vector3.UP * 2.032, 1.45, .47, .132, _stone)
	_course(Vector3.UP * 2.164, 1.36, .398, .081, &"slate")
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


func _stele() -> void:
	var base := _m.frame
	_m.frame = base.translated_local(Vector3(0, 0, -.617))
	_course(Vector3.ZERO, 1.04, .65, .19, &"slate")
	_course(Vector3.UP*.19, .854, .56, .25, _stone)
	_course(Vector3.UP*.44, .69, .399, 1.89, _stone)
	_m.collider(Vector3(0, 1.36, 0), Vector3(1.51, 2.72, .945))
	_m.box(Vector3(0, 1.338, .397), Vector3(.834, 1.65, .071), &"slate")
	# A solar disc with a central boss and radiating pierced lozenges.
	var center := Vector3(0, 2.26, .43)
	_m.cylinder(center-Vector3.BACK*.66, center, .88, .84, _stone, 24)
	_m.cylinder(center, center+Vector3.BACK*.052, .734, .66, &"slate", 24)
	_ring(center+Vector3.BACK*.051, .66, .021, &"gold")
	_ring(center+Vector3.BACK*.06, .248, .032, &"gold")
	_m.ball(center, Vector3(.213, .213, .21), &"gold", 14, 8)
	for j in 12:
		var ray := Basis(Vector3.BACK, TAU * j / 12.0)
		for s: float in SIDES:
			var b := center + ray * Vector3(.082*s, .435, .089)
			_m.beam(center+ray*Vector3(0, .273, .075), b, .037, .04, &"cobble_light")
			_m.beam(b, center+ray*Vector3(0, .605, .075), .037, .04, &"cobble_light")
	for s: float in SIDES:
		_m.cylinder(Vector3(s*.51, .435, .35), Vector3(s*.51, 1.72, .35), .111, .085, &"slate", 10)
		for h: float in [.52, .63, 1.45, 1.56]:
			_m.cylinder(Vector3(s*.51, h, .35), Vector3(s*.51, h+.051, .35), .129, .126, &"gold", 12)
	for line in 3:
		for column in 4:
			_rune(Vector3((column-1.5)*.189, .707+.247*line, .444), .088)
	_m.frame = base
	_course(Vector3.BACK*.66, .855, .39, .35, &"slate")
	_course(Vector3(0, .35, .66), .945, .459, .14, _stone)
	_m.collider(Vector3(0, .245, .66), Vector3(1.856, .49, .85))
	_wax(Vector3(-.62, .49, .68))
	_urn(Vector3(.576, .49, .65), .764)
	_skull(Vector3(.024, .49, .827), _rng.randf_range(-.63, .63))


func _offerings() -> void:
	for i in 3:
		var pos := Vector3(i-1, 0, -.89+.29*abs(i-1))
		var h := _rng.randf_range(.53, 1.37)
		_course(pos, .456, .44, .118, &"slate")
		_course(pos + Vector3.UP*.118, .327, .334, h-.234, _stone)
		_course(pos+Vector3.UP*(h-.116), .409, .42, .116, &"slate")
		_m.collider(pos + Vector3.UP*(h+.4)*.5, Vector3(.74, h+.4, .776))
		_urn(pos + Vector3.UP*h, _rng.randf_range(.79, 1.199))
		_rune(pos + Vector3(0, h*.5, .343), .107)
	_urn(Vector3(-.864, 0, .332), .887)
	_wax(Vector3(-.35, 0, .38))
	_skull(Vector3(.725, 0, .387), -.634)
	_bone(Vector3(.608, .022, .64), 1.17)


func _urn(at: Vector3, scale: float) -> void:
	var mat: StringName = GLAZES[_rng.randi_range(0, GLAZES.size()-1)]
	var profile: Array[Vector2] = [
		Vector2(.139, 0), Vector2(.165, .022), Vector2(.156, .06), Vector2(.137, .067),
		Vector2(.16, .114), Vector2(.234, .214), Vector2(.259, .293), Vector2(.255, .345),
		Vector2(.241, .38), Vector2(.22, .401), Vector2(.139, .442), Vector2(.126, .491),
		Vector2(.16, .513), Vector2(.163, .536), Vector2(.18, .55), Vector2(.152, .579),
		Vector2(.046, .6), Vector2(.033, .62), Vector2(.046, .653), Vector2(0, .664)]
	for i in profile.size():
		profile[i] *= scale
	_m.lathe(at, profile, mat, 16, {1:&"gold", 6:&"gold", 8:&"gold", 12:&"gold", 13:&"slate", 16:&"gold", 17:&"gold"})
	for s: float in SIDES:
		_ring(at + Vector3(.226*s, .397, 0)*scale, .077*scale, .018*scale, &"gold")


func _wax(at: Vector3) -> void:
	for i in 3:
		var foot := at + Basis(Vector3.UP, TAU*i/3.0).z * .081
		var wick := foot + Vector3.UP * _rng.randf_range(.094, .29)
		_m.cylinder(foot, wick, .054, .049, &"cream")
		_m.cylinder(wick, wick+Vector3.UP*.021, .007, .005, &"shadow", 5)
		for j in 4:
			var drip := wick + Basis(Vector3.UP, j*PI*.5).z * .048
			_m.cylinder(drip, drip+Vector3.DOWN*_rng.randf_range(.03, .09), .012, .008, &"cream", 5)


func _scree() -> void:
	for i in 18:
		var r := _rng.randf_range(.016, .081)
		var p := Vector3(_rng.randf_range(-1.42, 1.42), .002, _rng.randf_range(1.14, 1.48))
		_m.ball(p, Vector3(r, r*.41, r*.69), _stone, 5, 3)
