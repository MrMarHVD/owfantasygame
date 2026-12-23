extends RefCounted
## The three recessed orders on the promenade carry two open galleries.
## Each bay has its own local axes. +Z faces the observer, +X follows the
## chord, and the span changes around the ellipse while the rise stays fixed.

const Finishes := preload("res://scripts/world/crown_materials.gd")
const Standards := preload("res://scripts/world/crown_banners.gd")
const BAYS := 240
const STEP := TAU / BAYS
const OUTER := 128.0
const INNER := 108.0
const DECK := 71.0
const STOREY := 9.5
const ORDER := 17.0


## Prepare geometry once per order. The physics surface omits the dressings
## so movement across the joints in the wall and paving stays smooth.
class Module extends CityMesh:
	var hull := CityMesh.new()
	var mesh := ArrayMesh.new()
	var faces := PackedVector3Array()

	func finish(material: Material) -> void:
		for i in colors.size():
			colors[i].a = 1.0
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, material)
		for i in hull.indices:
			faces.append(hull.vertices[i])

	func install(parent: Node3D, label: String, frames: Array[Transform3D],
			collision: PackedVector3Array) -> void:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = mesh
		batch.instance_count = frames.size()
		for i in frames.size():
			var placement := frames[i]
			batch.set_instance_transform(i, placement)
			var grade := 0.90 + 0.01 * (absi(hash(placement.origin)) % 11)
			batch.set_instance_color(i, Color(grade, grade, grade))
			if not faces.is_empty():
				collision.append_array(placement * faces)
		var node := MultiMeshInstance3D.new()
		node.name = label
		node.multimesh = batch
		node.set_meta(&"blast_frames", frames)
		parent.add_child(node)


static func build(parent: Node3D) -> void:
	var limestone := Finishes.stone()
	var great := _arcade(true)
	var small := _arcade(false)
	var recess := _recess()
	var gate := Module.new()
	_arch(gate, 7.2, 5.0, 6.15, 13.65, 2.65, 15)
	var rail := _balustrade()
	var pinnacle := _finial()
	for part: Module in [great, small, recess, gate, rail]:
		part.finish(limestone)
	pinnacle.finish(Finishes.gold())
	for sector in 8:
		var group := Node3D.new()
		group.name = "Gallery%d" % sector
		parent.add_child(group)
		var lower: Array[Transform3D] = []
		var upper: Array[Transform3D] = []
		var closed: Array[Transform3D] = []
		var rails: Array[Transform3D] = []
		var tips: Array[Transform3D] = []
		var portals: Array[Transform3D] = []
		var collision := PackedVector3Array()
		for j in 15:
			var angle := (15 * sector + j) * 2.0 * STEP
			for level in 3:
				var pose := _frame(OUTER, angle, 20.0 + ORDER * level, 18.0, STEP)
				lower.append(pose)
				if level == 0 and j == 0:
					# True radial tunnel. Shear the inset alone to meet its
					# perpendicular jambs at the diagonal entrances.
					var radial := Vector3(cos(angle), 0, sin(angle))
					pose.basis.x /= pose.basis.x.dot(Vector3.UP.cross(radial))
					pose.basis.z = radial
					pose.origin -= radial * 0.10
					portals.append(pose)
				else:
					closed.append(pose)
		for j in 30:
			var angle := (30 * sector + j) * STEP
			for r: float in [INNER, OUTER]:
				for level in 3:
					var pose := _frame(r, angle, DECK + level * STOREY, 9.0, STEP * 0.5)
					if level < 2:
						upper.append(pose)
					if level > 0 or r == OUTER:
						rails.append(pose.translated_local(Vector3.FORWARD * 0.72))
					if level == 2 and j % 2 == 0:
						tips.append(pose.translated_local(Vector3(4.5, 0, -0.72)))
		great.install(group, "GreatArches", lower, collision)
		small.install(group, "UpperArches", upper, collision)
		recess.install(group, "Recesses", closed, collision)
		gate.install(group, "PortalInset", portals, collision)
		rail.install(group, "Balustrades", rails, collision)
		pinnacle.install(group, "Finials", tips, collision)
		_decks(group, sector, limestone, collision)
		_physics(group, collision)
	_awnings(parent)
	Standards.build(parent)


static func _point(r: float, a: float, y: float) -> Vector3:
	return Vector3((256.0 + r) * cos(a), y, (192.0 + r) * sin(a))


static func _frame(r: float, a: float, y: float, width: float, half_step: float) -> Transform3D:
	var left := _point(r, a - half_step, y)
	var right := _point(r, a + half_step, y)
	var x := (right - left) / width
	if r == OUTER:
		x = -x
	return Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP).normalized()), (left + right) * 0.5)


static func _physics(parent: Node3D, faces: PackedVector3Array) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	parent.add_child(body)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)


## Jambs and spandrels share an intrados. The crown is one continuous
## surface behind the individually projecting wedge stones.
static func _arch(m: Module, edge: float, radius: float, spring: float,
		top: float, depth: float, parts: int) -> void:
	var sill := Vector3.FORWARD * depth
	var center := Vector3.UP * spring
	for side: float in [-1.0, 1.0]:
		var p := Vector3((edge + radius) * 0.5 * side, top * 0.5, -depth * 0.5)
		var size := Vector3(edge - radius, top, depth)
		m.box(p, size, &"cream")
		m.hull.box(p, size, &"cream")
	var previous := center + Vector3.RIGHT * radius
	var contact := previous
	for i in parts:
		var t := PI * (i + 1) / parts
		var next := center + Vector3(cos(t), sin(t), 0) * radius
		var cap_a := Vector3(previous.x, top, 0)
		var cap_b := Vector3(next.x, top, 0)
		m.quad(previous, cap_a, cap_b, next, &"cream")
		m.quad(next + sill, cap_b + sill, cap_a + sill, previous + sill, &"limestone")
		m.quad(previous, next, next + sill, previous + sill, &"sand")
		if i % 2 == 1 or i == parts - 1:
			var top_edge := Vector3(contact.x, top, 0)
			m.hull.quad(contact, top_edge, cap_b, next, &"cream")
			m.hull.quad(next + sill, cap_b + sill, top_edge + sill, contact + sill, &"cream")
			m.hull.quad(contact, next, next + sill, contact + sill, &"cream")
			contact = next
		previous = next


static func _arcade(exterior: bool) -> Module:
	var m := Module.new()
	var half := 9.0 if exterior else 4.5
	var height := ORDER if exterior else STOREY
	var depth := 4.3 if exterior else 1.65
	var radius := 5.85 if exterior else 3.32
	var spring := 7.5 if exterior else 4.45
	var scale := 1.85 if exterior else 1.0
	var count := 15 if exterior else 11
	_arch(m, half, radius, spring, height - 0.6 * scale, depth, count)
	# The keystone is taller and prouder than the rest of the ring.
	for i in count:
		var key := i * 2 + 1 == count
		var a := PI * i / count + 0.003
		var b := PI * (i + 1) / count - 0.003
		var reach := radius + (0.84 if key else 0.53) * scale
		var z := (0.34 if key else 0.16 + 0.022 * (i % 3)) * scale
		var p := Vector3.UP * spring
		var v := Vector3(cos(a), sin(a), 0)
		var w := Vector3(cos(b), sin(b), 0)
		var front := Vector3.BACK * z
		var tint: StringName = &"white" if key else (&"trim" if i % 3 else &"limestone")
		var corners := [p + v * radius, p + v * reach, p + w * reach, p + w * radius]
		m.quad(corners[0] + front, corners[1] + front, corners[2] + front, corners[3] + front, tint)
		for j in 4:
			var x: Vector3 = corners[j - 1]
			var y: Vector3 = corners[j]
			m.quad(x, y, y + front, x + front, &"limestone")
	# Layered fascia and a projecting drip edge over the frieze.
	m.box(Vector3(0, height - 0.51 * scale, -depth * 0.5),
		Vector3(half * 2.0 + 0.03, 0.31 * scale, depth + 0.4), &"sand")
	m.box(Vector3(0, height - 0.33 * scale, -depth * 0.5),
		Vector3(half * 2.0 + 0.05, 0.20 * scale, depth + 0.71), &"trim")
	m.box(Vector3(0, height - 0.14 * scale, -depth * 0.5),
		Vector3(half * 2.0 + 0.07, 0.27 * scale, depth + 1.12), &"white")
	if exterior:
		m.hull.box(Vector3(0, height - 0.54, -depth * 0.5), Vector3(18, 1.08, depth + 1.08), &"cream")
	# A shared engaged column covers the change in angle between bays.
	var foot := Vector3(half, 0, 0.09)
	m.box(foot + Vector3.UP * 0.24 * scale, Vector3(1.66, 0.48, 1.37) * scale, &"trim")
	m.lathe(foot, [
		Vector2(0.76, 0.48) * scale, Vector2(0.73, 0.67) * scale,
		Vector2(0.56, 0.81) * scale, Vector2(0.51 * scale, spring - 0.91 * scale),
		Vector2(0.62 * scale, spring - 0.85 * scale), Vector2(0.59 * scale, spring - 0.73 * scale),
		Vector2(0.78 * scale, spring - 0.32 * scale)
	], &"marble", 10, {1: &"trim", 4: &"limestone"})
	m.box(foot + Vector3.UP * (spring - 0.17 * scale), Vector3(1.93, 0.34, 1.66) * scale, &"white")
	m.hull.box(foot + Vector3.UP * spring * 0.5, Vector3(1.2 * scale, spring, 1.15 * scale), &"cream")
	# Carry the projecting plinth of the next column back into the pier.
	var head := Vector3(half, height, 0)
	m.box(head + Vector3(0, -0.14, 0.41 * scale), Vector3(1.86 * scale, 0.26, 0.97 * scale), &"trim")
	m.box(head + Vector3(0, -0.35, 0.33 * scale), Vector3(1.56 * scale, 0.22, 0.86 * scale), &"cream")
	if exterior:
		for side: float in [-1.0, 1.0]:
			var knee := head + Vector3(0.86 * side, -0.38, 1.03)
			m.beam(knee, knee + Vector3(0, -2.46, -1.08), 0.78, 0.73, &"limestone")
		_sunburst(m, Vector3(half, 11.3, -0.07))
	else:
		# Bases and capitals along the inside of the two covered walks.
		var back := Vector3(half, 0, -depth)
		m.box(back + Vector3.UP * 0.18, Vector3(2.31, 0.36, 0.53), &"limestone")
		m.box(back + Vector3.UP * 0.42, Vector3(2.15, 0.12, 0.36), &"marble")
		m.box(back + Vector3.UP * (spring - 0.32), Vector3(2.19, 0.18, 0.34), &"trim")
		m.box(back + Vector3.UP * (spring - 0.11), Vector3(2.51, 0.24, 0.59), &"marble")
	return m


## A shallow carved sun between the arches echoes the lion at the gate.
static func _sunburst(m: Module, center: Vector3) -> void:
	var high := center + Vector3.BACK * 0.72
	var previous := Vector3.RIGHT
	for j in 24:
		var angle := TAU * (j + 1) / 24.0
		var next := Vector3(cos(angle), sin(angle), 0)
		var outer_a := center + previous * 1.91
		var outer_b := center + next * 1.91
		var inner_a := center + previous * 1.57
		var inner_b := center + next * 1.57
		inner_a.z += 0.45 if j % 2 else 0.22
		inner_b.z += 0.22 if j % 2 else 0.45
		m.quad(outer_a, outer_b, inner_b, inner_a, &"marble")
		m.tri(inner_a, inner_b, high, &"cream" if j % 2 else &"sand")
		previous = next


## Blind bays set the line of the outside wall back behind the colonnade.
## The grille sits inside a second, smaller arch in the shaded stone.
static func _recess() -> Module:
	var m := Module.new()
	m.box(Vector3(0, 8.0, -4.26), Vector3(18, 16.0, 0.42), &"mortar")
	m.hull.box(Vector3(0, 8.0, -4.26), Vector3(18, 16.0, 0.42), &"mortar")
	var bottom := Vector3(0, 2.0, -4.02)
	var crown := bottom + Vector3.UP * 6.0
	m.box(bottom + Vector3.UP * 3.0, Vector3(5, 6, 0.04), &"shadow")
	for i in 13:
		var a := PI * i / 13
		var b := PI * (i + 1) / 13
		var p := Vector3(cos(a), sin(a), 0)
		var q := Vector3(cos(b), sin(b), 0)
		m.tri(crown, crown + p * 2.55, crown + q * 2.55, &"shadow")
		m.beam(crown + p * 2.75, crown + q * 2.75, 0.43, 0.43, &"limestone")
	for side: float in [-1.0, 1.0]:
		m.box(bottom + Vector3(2.72 * side, 3, 0), Vector3(0.46, 6.2, 0.44), &"limestone")
	m.box(bottom, Vector3(6.6, 0.45, 0.82), &"trim")
	for i in range(-4, 5):
		var x := i * 0.54
		var h := 6.0 + sqrt(6.25 - x * x)
		m.box(bottom + Vector3(x, h * 0.5, 0.14), Vector3(0.12, h, 0.12), &"iron")
	for i in 3:
		m.box(bottom + Vector3(0, 1.0 + 2.5 * i, 0.20), Vector3(5.2, 0.16, 0.14), &"iron")
	return m


static func _balustrade() -> Module:
	var m := Module.new()
	m.box(Vector3(0, 0.19, 0), Vector3(9.08, 0.38, 0.85), &"limestone")
	m.box(Vector3(0, 1.24, 0), Vector3(9.08, 0.29, 0.88), &"trim")
	m.box(Vector3(4.5, 0.82, 0), Vector3(1.18, 1.64, 1.15), &"cream")
	m.box(Vector3(4.5, 1.68, 0), Vector3(1.41, 0.22, 1.38), &"white")
	for j in range(-4, 5):
		m.box(Vector3(j * 0.85, 0.71, 0), Vector3(0.31, 0.81, 0.4), &"cream")
	m.hull.box(Vector3(0, 0.69, 0), Vector3(9, 1.38, 0.77), &"cream")
	return m


static func _finial() -> Module:
	var m := Module.new()
	m.lathe(Vector3.UP * 1.78, [
		Vector2(0.44, 0), Vector2(0.38, 0.18), Vector2(0.21, 0.21),
		Vector2(0.15, 0.51), Vector2(0.36, 0.75), Vector2(0.19, 1.0),
		Vector2(0.13, 1.06), Vector2(0, 1.59)
	], &"white", 8, {0: &"sand", 3: &"gold"})
	return m


## Deck edges follow the same chords as the arcades. The slight overlap
## at 107.94 m covers the last stair even where it uses a shorter chord.
static func _decks(parent: Node3D, sector: int, material: Material, collision: PackedVector3Array) -> void:
	var m := CityMesh.new()
	for j in 30:
		var a := (sector * 30 + j - 0.5) * STEP
		var b := a + STEP
		for level in 3:
			var y := DECK + STOREY * level
			var inside := 107.94 if level == 0 else 107.45
			var p := _point(inside, a, y)
			var q := _point(inside, b, y)
			var r := _point(128.58, b, y)
			var s := _point(128.58, a, y)
			var drop := Vector3.DOWN * 0.56
			_paving(m, p, q, r, s, j)
			m.quad(s + drop, r + drop, q + drop, p + drop, &"sand")
			m.quad(p + drop, q + drop, q, p, &"cream")
			m.quad(r + drop, s + drop, s, r, &"cream")
			collision.append_array(PackedVector3Array([p, r, q, p, s, r,
				s + drop, q + drop, r + drop, s + drop, p + drop, q + drop]))
			if level == 0:
				continue
			# Deep cross ribs land on the backs of the pier capitals.
			m.beam(p.lerp(s, 0.07) + Vector3.DOWN * 0.74, p.lerp(s, 0.93) + Vector3.DOWN * 0.74,
				1.16, 0.61, &"limestone")
			m.beam(p.lerp(s, 0.07) + Vector3.DOWN, p.lerp(s, 0.93) + Vector3.DOWN,
				0.85, 0.28, &"trim")
	m.instantiate(parent, "Decks", material)


## Alternate courses of ochre and pale stone frame the worn walking lane.
## Diamond inlays pick out the axis of every staircase from the deck.
static func _paving(m: CityMesh, p: Vector3, q: Vector3, r: Vector3, s: Vector3, bay: int) -> void:
	const LINES := [0.0, 0.12, 0.132, 0.155, 0.166, 0.38, 0.62, 0.834, 0.845, 0.868, 0.88, 1.0]
	const TONES := [&"limestone", &"mortar", &"marble", &"mortar", &"cream", &"trim",
		&"cream", &"mortar", &"marble", &"mortar", &"limestone"]
	var left := p
	var right := q
	for i in TONES.size():
		var a := p.lerp(s, LINES[i + 1])
		var b := q.lerp(r, LINES[i + 1])
		if i == 5 and bay % 5 == 0:
			var corners := [left, right, b, a]
			var center := (left + right + a + b) * 0.25
			for j in 4:
				var t: Vector3 = corners[j]
				var prev := t.lerp(corners[j - 1], 0.5)
				var next := t.lerp(corners[(j + 1) % 4], 0.5)
				var u := prev.lerp(center, 0.23)
				var v := next.lerp(center, 0.23)
				m.tri(prev, t, next, &"trim")
				m.quad(prev, next, v, u, &"mortar")
				m.tri(u, v, center, &"terracotta" if j % 2 else &"sand")
		else:
			m.quad(left, right, b, a, TONES[i])
		left = a
		right = b


static func _canvas_point(angle: float, u: int, f: float, y: float, reach: float, sag: float) -> Vector3:
	var across := absf(sin(PI * u / 12.0))
	var tension := 0.16 + f * 0.42 + sag * sin(PI * f)
	var pleat := 0.09 * sin(PI * u * 0.5)
	return _point(INNER - reach * f, angle + (u / 12.0 - 1.5) * STEP,
		y + 0.15 - across * (tension + pleat))


## Awnings bridge three arches between the standards. The sewn panels
## have a shallow lengthwise sag and scallop between the four spars.
static func _awnings(parent: Node3D) -> void:
	var cloth := CityMesh.new()
	var frame := CityMesh.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(Vector2i.ZERO, 82144)
	for i in range(0, 48, 2):
		var angle := 5.0 * STEP * i
		var sag := rng.randf_range(0.8, 1.58)
		var reach := rng.randf_range(8.8, 11.7)
		var drop := rng.randf_range(1.9, 3.1)
		var height := 89.46
		for k in 4:
			var a := angle + (k - 1.5) * STEP
			var tip := _point(INNER - reach, a, height - drop)
			frame.beam(_point(INNER + 0.2, a, height), tip, 0.24, 0.26, &"cream")
			frame.beam(_point(INNER, a, 84.1), tip, 0.15, 0.19, &"sand")
			var tie := Vector3.DOWN * 0.78
			frame.beam(tip, tip + tie, 0.25, 0.25, &"cream")
			if k < 3:
				frame.beam(tip + tie, _point(INNER - reach, a + STEP, tip.y) + tie, 0.24, 0.24, &"cream")
		for u in 36:
			var tint: StringName = &"white" if u % 12 in [0, 11] else &"cream"
			var last_left := Vector3.ZERO
			var last_right := Vector3.ZERO
			for v in 8:
				var f := v / 7.0
				var left := _canvas_point(angle, u, f, height - drop * f, reach, sag)
				var right := _canvas_point(angle, u + 1, f, height - drop * f, reach, sag)
				if v > 0:
					cloth.quad(last_right, last_left, left, right, tint)
				if v == 7:
					var fringe := Vector3.DOWN * (0.29 if u % 2 == 0 else 0.34)
					cloth.quad(left, right, right + fringe, left + fringe, &"limestone")
				last_left = left
				last_right = right
	cloth.instantiate(parent, "Canopies", Finishes.shade())
	frame.instantiate(parent, "Spars", Finishes.timber())
