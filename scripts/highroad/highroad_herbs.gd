extends ForestFlora
## The woodland atlas includes bare petioles. Start each blade at the crown
## above the soil and extend a dark stem down through it.

func build() -> Dictionary:
	_rng.seed = HighroadPlan.SEED + 88
	_lancewort()
	var rosette := _finish(44.0)
	_fronds(true)
	var bracken := _finish(52.0)
	_fronds(false)
	var fern := _finish(56.0)
	_canes()
	return {"plantain": rosette, "bracken": bracken, "fern": fern, "bramble": _finish(58.0)}


## A compact crown keeps the stems on the same patch of soil. Start each
## leaf at a node on its stem so the widest part clears the ground.
func flower(kind: String, material: Material) -> ArrayMesh:
	var species: Dictionary = FloraGenerator.SPECIES[kind]
	var heights: Vector2 = species.height
	var stalks := TreeGenerator.SurfaceArrays.new()
	for i in 4:
		var outward := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var base := outward * (.029 * i) + Vector3.DOWN * .028
		var height := _rng.randf_range(heights.x, heights.y)
		var top := base + Vector3.UP * height + outward * .032 * i
		var phase := _rng.randf()
		FloraGenerator._add_stem(stalks, base, top, phase, height)
		for j in 3:
			var node := base.lerp(top, .16 + .078 * j)
			FloraGenerator._add_leaf(stalks, _rng, node, height, phase)
		FloraGenerator._add_head(stalks, _rng, species, top, (Vector3.UP + outward * .35).normalized(), phase, height)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, stalks.to_mesh_arrays())
	mesh.surface_set_material(0, material)
	return mesh


## A sheath wraps the base of each shoot. Shared phase and flexibility
## at the seam keep the leaf attached in gusts.
func _sheath(point: Vector3, outward: Vector3, width: float, phase: float) -> void:
	var bottom := Vector3(point.x, -.046, point.z) - outward * .022
	var side := outward.cross(Vector3.UP)
	var tint := Color(.57, .64, .34)
	_stem(bottom, point, side, width * 1.65, width, phase, tint)
	_stem(bottom, point, outward, width, width * .7, phase, tint)


func _lancewort() -> void:
	for i in 8:
		var age := i / 7.0
		var tile := PLANTAIN
		if i % 2:
			tile.position.x += 256
		var direction := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4 + _rng.randf_range(-.31, .31))
		var length := _rng.randf_range(.22, .39)
		var width := length * _rng.randf_range(.082, .15)
		var start := .19 + .57 * age
		var twist := _rng.randf_range(-.55, .55)
		var phase := _rng.randf()
		var pigment := Color(.77, .94, .83).lerp(Color(.66, .65, .37), age)
		var point := direction * (.013 + age * .021) + Vector3.UP * .021
		_sheath(point, direction, .003, phase)
		for j in 4:
			var t := j / 3.0
			var inclination := start + t * 1.16
			var axis := direction * sin(inclination) + Vector3.UP * cos(inclination)
			var side := direction.cross(Vector3.UP).rotated(axis, t * twist)
			if j > 0:
				point += (direction * sin(inclination - .193) + Vector3.UP * cos(inclination - .193)) * length / 3.0
			var tint := Color(pigment * lerpf(.37, 1.0, t), lerpf(.31, .96, t))
			var wind := Vector2(phase, .23 * t) if j else _wind(point, phase)
			_row(point, axis, side, width, .34 - .26 * t, tile, t, tint, wind)


## Two fans of bracken rise from a creeping rhizome. The shorter wood
## fern unfurls from one tight crown, with older fronds bending lower.
func _fronds(bracken: bool) -> void:
	for i in 9:
		var age := i / 8.0
		var forward := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4 + _rng.randf_range(-.28, .28))
		var point := forward * .029 + Vector3.UP * .043
		if bracken:
			point.x += .086 if i % 2 else -.086
		var length := _rng.randf_range(.61, 1.05) if bracken else _rng.randf_range(.47, .71)
		var bend := lerpf(1.15, 1.90, age)
		var lean := .20 + .25 * age
		var twist := _rng.randf_range(-.58, .58)
		var phase := _rng.randf()
		var leaf := Color(.93, 1.0, .69).lerp(Color(.41, .59, .72), age)
		if i == 8 and bracken:
			leaf = Color(.96, .39, .16)
		_sheath(point, forward, .005, phase)
		var sections := 5 if bracken else 4
		for j in sections + 1:
			var t := float(j) / sections
			var angle := lean + t * bend
			var axis := forward * sin(angle) + Vector3.UP * cos(angle)
			var side := forward.cross(Vector3.UP).rotated(axis, twist * t)
			if j > 0:
				var mid := angle - .5 * bend / sections
				point += (forward * sin(mid) + Vector3.UP * cos(mid)) * length / sections
			var tint := Color(leaf * lerpf(.46, 1.0, t), lerpf(.44, .94, t))
			var wind := Vector2(phase, .66 * t) if j else _wind(point, phase)
			_strip(point, axis, side, .145 * length, FERN, t, tint, wind)


## Lift low bramble forks above the soil and angle sprays outwards
## gradually so their lower leaflets cannot slice into an uphill bank.
func _canes() -> void:
	var base := Vector3(0, -.04, 0)
	var fork := Vector3(.053, .30, -.063)
	var phase := _rng.randf()
	for side: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		_stem(base, fork, side, .022, .008, phase, Color(.62, .57, .48))
	for i in 7:
		var age := i / 6.0
		var point := base.lerp(fork, 1.0 - age * .60)
		var forward := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4 + _rng.randf_range(-.23, .23))
		var length := _rng.randf_range(.38, .55) + .08 * age
		var pigment := Color(.98, 1.0, .74).lerp(Color(.58, .78, .64), age)
		for j in 3:
			var t := j * .5
			var lift := .25 + .67 * age + t * .70
			var axis := forward * sin(lift) + Vector3.UP * cos(lift)
			var side := forward.cross(Vector3.UP).rotated(axis, t * .42)
			if j:
				point += (forward * sin(lift - .175) + Vector3.UP * cos(lift - .175)) * length * .5
			var tint := Color(pigment * lerpf(.49, 1.0, t), lerpf(.52, .98, t))
			_strip(point, axis, side, length * .39, BRAMBLE, t, tint, _wind(point, phase))
