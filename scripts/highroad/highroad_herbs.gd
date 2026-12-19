extends ForestFlora
## Plants on the banks use the woodland atlas. Give the leaves actual camber
## and change the age profile as they spread away from the parent colony.

func build() -> Dictionary:
	_rng.seed = HighroadPlan.SEED + 88
	_lancewort()
	var rosette := _finish(22.0)
	_bracken()
	var bracken := _finish(26.0)
	return {"plantain": rosette, "bracken": bracken}


func _lancewort() -> void:
	for i in 8:
		var age := i / 7.0
		var tile := PLANTAIN
		if i % 2:
			tile.position.x += 256
		var direction := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4 + _rng.randf_range(-0.31, 0.31))
		var length := _rng.randf_range(0.22, 0.41)
		var width := length * _rng.randf_range(0.082, 0.15)
		var start := 0.19 + 0.95 * age
		var twist := _rng.randf_range(-0.67, 0.67)
		var phase := _rng.randf()
		var pigment := Color(.77, .94, .83).lerp(Color(.63, .65, .42), age)
		var point := direction * age * 0.046 + Vector3.DOWN * 0.025
		for j in 4:
			var t := j / 3.0
			var inclination := start + t * 1.11
			var axis := direction * sin(inclination) + Vector3.UP * cos(inclination)
			var side := direction.cross(Vector3.UP).rotated(axis, t * twist)
			if j > 0:
				point += (direction * sin(inclination - .185) + Vector3.UP * cos(inclination - .185)) * length / 3.0
			var tint := Color(pigment * lerpf(.37, 1.0, t), lerpf(.31, .96, t))
			_row(point, axis, side, width, .34 - .26 * t, tile, t, tint, Vector2(phase, .23 * t))


## On shaded slopes fronds drape over the bank. Two fans emerging a little
## apart give these plants a spreading habit distinct from a central rosette.
func _bracken() -> void:
	for i in 9:
		var age := i / 8.0
		var forward := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4 + _rng.randf_range(-.28, .28))
		var point := Vector3(.11 if i % 2 else -.11, -.054, 0)
		var length := _rng.randf_range(.61, 1.14)
		var bend := lerpf(1.15, 1.97, age)
		var lean := .23 + .31 * age
		var twist := _rng.randf_range(-.58, .58)
		var phase := _rng.randf()
		var leaf := Color(.93, 1.0, .69).lerp(Color(.41, .59, .72), age)
		if i == 8:
			leaf = Color(.96, .39, .16)
		for j in 6:
			var t := j / 5.0
			var angle := lean + t * bend
			var axis := forward * sin(angle) + Vector3.UP * cos(angle)
			var side := forward.cross(Vector3.UP).rotated(axis, twist * t)
			if j > 0:
				var mid := angle - .1 * bend
				point += (forward * sin(mid) + Vector3.UP * cos(mid)) * length * .2
			var tint := Color(leaf * lerpf(.46, 1.0, t), lerpf(.44, .94, t))
			_strip(point, axis, side, .145 * length, FERN, t, tint, Vector2(phase, .66 * t))
