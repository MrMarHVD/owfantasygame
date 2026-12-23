class_name CatacombMouth
extends RefCounted
## The buried stair turns east from the saddle in the pass.

const LIP := Vector3(16, 7, 154)
const LENGTH := 36.0
const DROP := 16.0


static func frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -PI / 2), LIP)


static func build(parent: Node3D, site_seed: int) -> void:
	var stair := Stair.new()
	stair._rng.seed = hash([site_seed, &"barrow"])
	stair._origin = parent.global_position
	stair._generate_throat()
	stair.install(parent, true)


## Keep the faulted outer rock, scree, fern beds and open lip of the
## wilderness caves. The tunnel below has been quarried out for a stair.
class Stair extends CaveMouth:
	const FLIGHTS := 4
	const PITCH := CatacombMouth.LENGTH / FLIGHTS
	const FALL := CatacombMouth.DROP / FLIGHTS
	const RUN := PITCH - 1.0
	const TREADS := 22
	const PALETTE := [&"mountain", &"cobble_dark", &"slate_light", &"slate_light"]
	const Flame := preload("res://scripts/world/oreic_torch.gd")
	const SIDES_X := [-1.0, 1.0]
	var _masonry := CityMesh.new()
	var _iron := CityMesh.new()
	var _stones := CityMesh.new()


	func _height(x: float, z: float) -> float:
		return HighroadTerrain.visual_height(_origin.x - z, _origin.z + x) - _origin.y


	## Short level landings break up the descent every four metres of drop.
	func _floor_at(distance: float) -> float:
		var flight := clampi(floori(distance / PITCH), 0, FLIGHTS - 1)
		var progress := clampf((distance - PITCH * flight - .5) / RUN, 0, 1)
		return -FALL * (flight + progress)


	func _tunnel(surface: SurfaceTool) -> PackedVector3Array:
		var lip := PackedVector3Array()
		var prev := PackedVector3Array()
		var phase := _rng.randf() * TAU
		for row in int(CatacombMouth.LENGTH * 2) + 1:
			var d := row * .5
			var y := _floor_at(d)
			var taper := smoothstep(CatacombMouth.LENGTH - 4.0, CatacombMouth.LENGTH, d)
			var roughness := smoothstep(.0, 2.5, d) * (1.0 - taper)
			var ring := PackedVector3Array()
			for i in LAST + 1:
				var v := minf(1.0, float(mini(i, LAST - i)) / SIDES)
				var u := clampf(float(i - SIDES) / SPAN, 0.0, 1.0)
				var grain := .13 * sin(phase + i * .5 + d * .84) + _rng.randf_range(-.11, .11)
				var corner := smoothstep(.65, 1.0, v) * smoothstep(.28, .0, minf(u, 1.0 - u))
				var relief := roughness * (grain - .24 * corner)
				var x := (u * 2.0 - 1.0) * (lerpf(2.12, 1.70, taper) + relief)
				var crown := lerpf(4.03, 3.30, taper) + relief
				var h := lerpf(-.35 * (1.0 - taper), crown, v)
				ring.append(Vector3(x, y + h, -d))
			if row == 0:
				lip = ring
			else:
				_bridge(surface, prev, ring)
			prev = ring
			if d > 2 and d < 32:
				var side: float = SIDES_X[row % 2]
				for chip in 4:
					var r := _rng.randf_range(.028, .19)
					var x := side * _rng.randf_range(1.28 + r, 2.0)
					_slab(_scree, Vector3(x, y, -d + _rng.randf_range(-.16, .16)), Vector3(r, r * .67, r))
		_straws()
		return lip


	func _ramp(parent: Node3D) -> void:
		# Ramp colliders pass through tread centres so stair edges never
		# catch the capsule or interrupt the walk cycle.
		for flight in FLIGHTS:
			var start := Vector3(0, -FALL * flight, -PITCH * flight - .5)
			var pitch := Basis(Vector3.RIGHT, -atan(FALL / RUN))
			var mid := start + Vector3(0, -FALL * .5, -RUN * .5)
			CatacombVault.bedding(_stones, mid - pitch.y * .145, 4.94, 9.2, &"shadow", pitch)
			_stones.collider(mid - pitch.y * .2, Vector3(4.94, .4, Vector2(FALL, RUN).length()), pitch)
			for step in TREADS:
				var d := (step + .5) * RUN / TREADS
				_flags(start + Vector3(0, -FALL * d / RUN, -d), RUN / TREADS, .30)
		for i in FLIGHTS + 1:
			var p := Vector3(0, -FALL * i, -PITCH * i)
			var size := .5 if i == FLIGHTS or i == 0 else 1.0
			var center := p + Vector3.BACK * (.25 if i == FLIGHTS else (-.25 if i == 0 else 0.0))
			_stones.collider(center + Vector3.DOWN * .2, Vector3(4.94, .4, size))
			CatacombVault.bedding(_stones, center + Vector3.DOWN * .13, 4.94, size, &"shadow")
			_flags(center, size, .25)
			if i > 0 and i < FLIGHTS:
				if i != 2:
					_arch(p, .87, .6)
				var side := 1.0 if i % 2 == 0 else -1.0
				_brazier(parent, p + Vector3(1.52 * side, .08, .36), .61)
		# The last section is kept flat to meet the existing path on
		# the road side. Its threshold marks the start of the descent.
		for i in 4:
			_flags(Vector3(0, .015, .375 + .75 * i), .75, .25)
		_arch(Vector3(0, 0, 2.08), 1.0, 2.26)
		for side: float in SIDES_X:
			var base := Vector3(2.17 * side, 0, 2.97)
			_brazier(parent, base, 1.0)
			for i in 7:
				var radius := _rng.randf_range(.39, .96)
				var p := Vector3(side * (2.65 + .4 * i), 0, _rng.randf_range(1.65, 2.3))
				p.y = _height(p.x, p.z) + radius * .27
				_slab(_scree, p, Vector3(radius, radius * _rng.randf_range(.61, 1.45), radius))
		_roots()
		_veins()
		_finish(_scree)
		var stair := _stones.instantiate(parent, "WornStair", CatacombVault.material(), 1)
		preload("res://scripts/world/underground_blast.gd").install(stair)
		_masonry.instantiate(parent, "WeatheredPortal", CatacombVault.material())
		_iron.instantiate(parent, "GraveLamps", OreicFurnishings.material())


	## Layered outcrops of the host rock break through the cut faces.
	## Strata run almost level as the stair drops past them.
	func _veins() -> void:
		for side: float in SIDES_X:
			for i in 16:
				var d := _rng.randf_range(2.0, 31.0)
				var level := _floor_at(d) + _rng.randf_range(.52, 2.90)
				var dip := _rng.randf_range(-.24, .23)
				var span := _rng.randf_range(.45, 1.10)
				for j in 4:
					var seam := span * (j - 1.5)
					var p := Vector3(side * 2.18, level + dip * seam, -d + seam)
					var r := _rng.randf_range(.35, .55)
					_slab(_scree, p, Vector3(r, r * _rng.randf_range(.38, .90), span * .83))


	func _flags(center: Vector3, depth: float, height: float) -> void:
		var seam := _rng.randf_range(-.52, .52)
		var x := -2.50
		for edge: float in [seam, 2.50]:
			var stone: StringName = PALETTE[_rng.randi_range(0, 3)]
			var h := center.y + _rng.randf_range(-.009, .009)
			# Tapered flagstones with chips on the downhill edge.
			var z := center.z - depth * .5
			var chip := _rng.randf_range(.03, .11)
			var crack := lerpf(x, edge, _rng.randf_range(.24, .73))
			var rim := PackedVector3Array([
				Vector3(x, h, z + chip), Vector3(x + chip, h, z),
				Vector3(crack - chip, h, z), Vector3(crack, h - chip * .23, z + chip * .41),
				Vector3(crack + chip * .75, h, z), Vector3(edge - .038, h, z),
				Vector3(edge, h, z + .04), Vector3(edge, h, z + depth), Vector3(x, h, z + depth)])
			var c := Vector3((x + edge) * .5, h, center.z)
			for j in rim.size():
				var a := rim[j]
				var b := rim[j - 1]
				var u := a.lerp(c, .022)
				var v := b.lerp(c, .022)
				a.y -= .029
				b.y -= .029
				_stones.tri(c, u, v, stone)
				_stones.quad(u, a, b, v, stone)
				_stones.quad(a, a + Vector3.DOWN * height, b + Vector3.DOWN * height, b, stone)
			x = edge


	## A narrow opening hewn from the face in one piece. The cut falls
	## inward toward the crown. Strata that run across it delaminate at
	## different depths, leaving broad hammer facets and deep fissures.
	func _arch(foot: Vector3, scale_factor: float, depth: float) -> void:
		var m := _masonry
		var outer := depth > 1.0
		var joints := [8, 24, 29, 38, 49]
		var stroke := Vector3.ZERO
		var prev := PackedVector3Array()
		var inset := [-depth, -.72 * depth, -.26, -.06, .0]
		const WIDTHS := [1.26, .06, -.02, .036, .116, .31, .59, .87, 1.18, 1.52]
		for i in 57:
			var side := -1.0 if i < 28 else 1.0
			var u := 1.0 - absf(i - 28) / 28.0
			var curl := pow(u, 1.55) * PI * .5
			var x := side * scale_factor * (1.63 - 1.63 * pow(1.0 - cos(curl), 1.26))
			var h := -.40 + 3.99 * sin(u * PI * .5) * (.86 + .14 * scale_factor)
			var at := foot + Vector3(x, h, 0)
			var out := Vector3(x, maxf(0.0, h - 1.96), 0).normalized()
			var fault := _rng.randf_range(-.081, .079)
			var opening := .026 * sin(i * .62) + fault * .49
			var front := .14 * sin(i * .53) + fault
			var fracture := joints.has(i)
			var ring := PackedVector3Array()
			for j in 10:
				var t := j / 9.0
				var length: float = WIDTHS[j] + opening + _rng.randf_range(-.034, .034)
				var lip: float = inset[j] if j < 5 else .01 - 1.63 * pow(t, 3.0) + _rng.randf_range(-.14, .11)
				var split := .07 * sin(PI * t) if fracture else 0.0
				if j > 4 and outer:
					length += t * .67
				var p := at + out * (length + split) + Vector3.BACK * (lip + front - split)
				p.y += _rng.randf_range(-.041, .041)
				ring.append(p)
				if j == 0 or i == 0:
					continue
				m.quad(prev[j - 1], prev[j], ring[j], ring[j - 1], &"cobble_dark")
				if fracture and j >= 4 and j < 9:
					var width := _rng.randf_range(.041, .15)
					var a := ring[j] + Vector3.BACK * .004
					var b := ring[j - 1] + Vector3.BACK * .004
					m.quad(b, b.lerp(prev[j - 1], width), a.lerp(prev[j], width), a, &"shadow")
			if i > 0:
				var a := (prev[2] + ring[2]) * .5 + out * .26 + Vector3.FORWARD * depth * .42
				if i % 2 == 1:
					stroke = a
				else:
					var tangent := a - stroke
					var z_axis := Vector3.BACK
					var basis := Basis(tangent.cross(z_axis).normalized(), tangent.slide(z_axis).normalized(), z_axis)
					m.collider(a.lerp(stroke, .5), Vector3(.47, tangent.length() + .29, depth), basis)
			prev = ring


	## The torch is fuelled with loose coals in a beaten iron bowl.
	func _brazier(parent: Node3D, foot: Vector3, scale_factor: float) -> void:
		var m := _iron
		m.frame = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_factor), foot)
		m.lathe(Vector3.ZERO, [Vector2(.02, .95), Vector2(.27, 1.01), Vector2(.4, 1.12),
				Vector2(.46, 1.32), Vector2(.47, 1.355), Vector2(.426, 1.375),
				Vector2(.4, 1.22), Vector2(.01, 1.21)], &"iron", 21, {6: &"shadow"})
		for i in 3:
			var dir := Vector3.BACK.rotated(Vector3.UP, TAU * i / 3)
			var base := dir * .39 + Vector3.DOWN * .17
			var elbow := dir * .29 + Vector3.UP * .93
			m.cylinder(base, elbow, .063, .043, &"iron", 7)
			m.cylinder(elbow, dir * .452 + Vector3.UP * 1.29, .052, .026, &"iron", 7)
			m.ball(dir * .441 + Vector3.UP * 1.20, Vector3.ONE * .054, &"iron")
		for i in 18:
			var angle := i * TAU / 18
			var p := Vector3.BACK.rotated(Vector3.UP, angle) * (.31 if i % 2 else .17)
			m.ball(p + Vector3.UP * 1.30, Vector3(.13, _rng.randf_range(.064, .121), .119), &"shadow", 6, 3)
		m.collider(Vector3.UP * .62, Vector3(.61, 1.40, .61))
		var light := Flame.new()
		parent.add_child(light)
		light.install(m.frame * (Vector3.UP * 1.54), _rng.randf() * TAU, true)
		light.light_color = Color("ffb275")
		light.omni_range = 5.8 if scale_factor == 1.0 else 7.8
		m.frame = Transform3D.IDENTITY


	func _roots() -> void:
		var decay := CatacombDecay.new()
		decay._m = _iron
		decay._rng = _rng
		for i in 16:
			var z := 1.67 if i < 4 else -_rng.randf_range(.4, 20.0)
			var x := _rng.randf_range(-1.55, 1.55)
			var height := 3.87 if z > 0 else _floor_at(-z) + 4.35
			var length := _rng.randf_range(.74, 1.26) + .3 * absf(x)
			for j in 6:
				var p := Vector3(x + _rng.randf_range(-.38, .38), height, z)
				var drift := Vector3(_rng.randf_range(-.31, .31), 0, _rng.randf_range(-.12, .12))
				decay._tendril(p, drift, length * _rng.randf_range(.6, 1.0), .023, true)
