class_name CatacombDecay
extends RefCounted
## Rootlets follow the transverse joints of the hipped vault. Stone flakes
## collect against the plinths, away from the shared patrol and combat lanes.

const STONE := [&"slate_light", &"cobble_dark", &"slate", &"mountain", &"mortar"]
const ROOT := [&"shadow", &"walnut", &"ink", &"shadow"]
var _m := CityMesh.new()
var _rng := RandomNumberGenerator.new()


static func build(room: Node3D, site_seed: int, kind: StringName, doors: int) -> void:
	var decay := CatacombDecay.new()
	decay._rng.seed = site_seed ^ 0xDECA7
	var rise := CatacombVault.crown_height(site_seed, kind) + .24 - CatacombVault.SPRING
	var kept := kind in [&"archive", &"lab", &"sanctum"]
	var breached := kind in [&"ossuary", &"gallery", &"vestibule"]
	decay._weather(rise, doors, kept, breached)
	var debris := decay._m.instantiate(room, "Rootfall", OreicFurnishings.material())
	debris.visibility_range_end = 32.0
	debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _weather(rise: float, doors: int, kept: bool, breached: bool) -> void:
	var first := _rng.randi_range(0, 3)
	var count := 1 if kept else (_rng.randi_range(3, 4) if breached else 2)
	for i in 4:
		var side := (first + i) % 4
		_m.frame = Transform3D(Basis(Vector3.UP, -PI * .5 * side), Vector3.ZERO)
		var sign_x := -1 if _rng.randi() & 1 else 1
		for j in (3 if kept else (8 if breached else 6)):
			var length := _rng.randf_range(1.4, 2.19) if breached else _rng.randf_range(1.03, 1.88)
			# Only a few long runners reach human height beside the niches.
			if j == 0 or (not kept and j == 4):
				length += 1.15 + rise * .34
			elif kept:
				length *= .73
			_roots(rise, j, length)
		if i < count:
			_web(rise)
			var x := sign_x * _rng.randf_range(3.0, 4.42)
			_scree(Vector3(x, 0, -5.56), 4 if kept else 11)
			if not kept:
				_fragment(Vector3(-x, .019, -5.54))
		if breached and not (doors & (1 << side)):
			_scree(Vector3(-sign_x * 2.97, 0, -5.58), 8)
		if side < 2 and doors & (1 << side) and not kept:
			# Stay off the corridor's centre seam and its narrow relief pilaster.
			_m.frame = _m.frame.translated_local(Vector3(1.405 * sign_x, 0, -8.5))
			_m.frame = _m.frame.rotated_local(Vector3.UP, PI * .5)
			_scree(Vector3(_rng.randf_range(-1.6, 1.6), 0, 0), 6)


func _roots(rise: float, j: int, length: float) -> void:
	# Follow the radial strips of the vault. Start each cluster within
	# the upper stone to accommodate the broken undersides of the slabs.
	var angle := (3 if j < 5 else 5) * PI / 16
	var span := CatacombVault.SIDE * cos(angle)
	var lateral := .36 * (j - 2) if j < 5 else .48 * (j - 6)
	var seam := Vector3(span * lateral, CatacombVault.SPRING + rise * sin(angle), -span)
	for i in _rng.randi_range(2, 4):
		var foot := seam + Vector3(_rng.randf_range(-.42, .42), .135, _rng.randf_range(-.235, .235))
		var spread := Vector3(_rng.randf_range(-.37,.37), 0, _rng.randf_range(-.29,.29))
		var drop := length * (1.0 if i == 0 else _rng.randf_range(.48,.91))
		_tendril(foot, spread, drop, .061 if i == 0 else .025, i == 0)


## Irregular, sagging threads catch light between the two corner walls.
func _web(rise: float) -> void:
	var reach := _rng.randf_range(.99,2.02)
	var knot := Vector3(6 - reach*.46, 4.04, -6 + reach*.46)
	var across := Vector3(1,0,1)
	var last := PackedVector3Array()
	for j in 8:
		var a := j * TAU / 7
		var end := Vector3(6 - reach*.5, 4.0, -6 + reach*.5) + across * (.52 * reach * cos(a))
		end.y += .97 * sin(a)
		# The high threads disappear into the vault, lower ones fasten to a wall.
		if end.y < 4.34:
			end += Vector3(1,0,-1) * (6.015 - maxf(end.x, -end.z))
		else:
			var span := maxf(end.x, -end.z) / CatacombVault.SIDE
			end.y = CatacombVault.SPRING + rise * sqrt(maxf(0,1-span*span)) + .05
		var line := PackedVector3Array([knot])
		for k in range(1,7):
			var t := k / 6.0
			var p := knot.lerp(end,t) + Vector3.DOWN * sin(t*PI) * .143
			_thread(line[-1],p)
			line.append(p)
			if j and _rng.randf() < .83:
				var dip := (last[k]+p)*.5 + Vector3.DOWN * .027
				_thread(last[k],dip)
				_thread(dip,p)
		last = line


func _thread(a: Vector3, b: Vector3) -> void:
	var w := (a-b).cross(Vector3(1,0,-1)).normalized() * .0035
	_m.quad(a-w, a+w, b+w, b-w, &"cobble_light")


## A tapered strand branches at the kinks. Joined rings keep the silhouette
## continuous even in front of the bright masonry above a doorway.
func _tendril(start: Vector3, spread: Vector3, drop: float, radius: float, fork: bool) -> void:
	var dye: StringName = ROOT[_rng.randi_range(0, ROOT.size() - 1)]
	var steps := 6 if fork else 4
	var phase := _rng.randf() * TAU
	var lower := PackedVector3Array()
	for j in steps + 1:
		var t := float(j) / steps
		var twist := phase + t * 9.3
		var p := start + Vector3.DOWN * drop * t + spread * sin(t * 1.78)
		p += Vector3(sin(twist), 0, cos(twist * .73)) * (radius * 1.5 * sin(t * PI))
		var r := radius * (1.0 - .96 * t) * _rng.randf_range(.8, 1.18)
		var upper := lower
		lower = PackedVector3Array()
		for k in 3:
			lower.append(p + Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 3 + twist * .23) * r)
		if j:
			for k in 3:
				_m.quad(upper[k-1], lower[k-1], lower[k], upper[k], dye)
		if fork and j in [2, 4]:
			var out := Vector3.RIGHT.rotated(Vector3.UP, twist) * _rng.randf_range(.12,.33)
			_tendril(p, out, drop * _rng.randf_range(.27,.54), r * .53, false)


func _scree(at: Vector3, count: int) -> void:
	for i in count:
		var center := at + Vector3(_rng.randf_range(-.54,.54), -.01, _rng.randf_range(-.113,.113))
		var size := _rng.randf_range(.04, .135)
		var h := _rng.randf_range(.62, 1.12) * size
		var cap := center + Vector3(size * .14, h, -size * .05)
		var tint: StringName = STONE[_rng.randi_range(0, STONE.size()-1)]
		var points := PackedVector3Array()
		for j in 5:
			var distance := size * _rng.randf_range(.63,1.04)
			points.append(Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 5) * distance)
		for j in 5:
			var a := points[j-1]
			var b := points[j]
			var u := cap + a * .68 - Vector3.UP * h * .31
			var v := cap + b * .68 - Vector3.UP * h * .31
			_m.quad(center+a, center+b, v, u, tint)
			_m.tri(u, v, cap, tint)


## A broken long bone, the two condyles at one end and exposed marrow at
## the other. The shaft rests low enough to bed into the flagstone joints.
func _fragment(at: Vector3) -> void:
	var old := _m.frame
	_m.frame = old.translated_local(at).rotated_local(Vector3.UP, _rng.randf_range(-.47,.47))
	_m.frame = _m.frame.rotated_local(Vector3.BACK, -PI * .51)
	var length := _rng.randf_range(.18,.31)
	_m.lathe(Vector3.ZERO, [Vector2(.028, 0), Vector2(.023,.061), Vector2(.016, length*.71),
			Vector2(.02,length), Vector2(.012,length+.002), Vector2(0,length-.011)],
			&"sand", 7, {3: &"limestone", 4: &"shadow"})
	for side: float in [-1., 1.]:
		_m.ball(Vector3(-.006, 0, side * .018), Vector3(.028,.031,.022), &"limestone", 6, 3)
	_m.frame = old
