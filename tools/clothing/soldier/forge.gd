extends RefCounted
## Millimetre plate profiles and skin weights shared by the soldier pieces.

enum { STEEL, GOLD, LINING, BLUE, MAIL, HIDE, GUNMETAL, ENAMEL, CLOTH, TROUSERS, SASH }
const FORWARD := Vector3.BACK # Rig faces +Z
var positions := PackedVector3Array()
var normals := PackedVector3Array()
var bones := PackedInt32Array()
var weights := PackedFloat32Array()
var colors := PackedColorArray()
var coords := PackedVector2Array()
var indices := PackedInt32Array()
var frame := Transform3D.IDENTITY
var binding := 0
var secondary := 0
var blend := Callable()


func _bind(primary: String, other := "", mix := Callable()) -> void:
	binding = PlayerRig.BONE_ORDER.find(primary)
	secondary = PlayerRig.BONE_ORDER.find(other) if other else binding
	assert(binding >= 0 and secondary >= 0)
	blend = mix
	frame = Transform3D.IDENTITY


## Each plate uses a local frame whose Y axis follows the limb towards
## the body. Turning around +Y from +Z traces the section clockwise.
## A swept plate with elliptical sections. Each row is [height, half width,
## half depth, depth offset, shade, relief]. Open arcs cut the face and joints.
func _shell(finish: int, rows: Array, count := 24, flutes := 0, start := -PI, end := PI,
		shape := Callable()) -> void:
	var closed := is_equal_approx(end - start, TAU)
	var base := positions.size()
	var stride := count + 1
	var arc := float(rows[rows.size() / 2][1]) * (end - start)
	for i in rows.size():
		var r: Array = rows[i]
		for j in stride:
			var u := float(j) / count
			var t := lerpf(start, end, u)
			var relief := 0.0
			if flutes > 0 and r.size() > 5:
				relief = r[5] * (0.5 + 0.5 * cos(t * flutes))
			var point := Vector3((r[1] + relief) * sin(t), r[0], (r[2] + relief) * cos(t) + r[3])
			if shape.is_valid():
				point = shape.call(point, t, i)
			var p := frame * point
			var factor: float = clampf(blend.call(p), 0, 1) if blend.is_valid() else 0.0
			bones.append_array(PackedInt32Array([binding, secondary, 0, 0]))
			weights.append_array(PackedFloat32Array([1.0 - factor, factor, 0.0, 0.0]))
			positions.append(p * 0.001)
			coords.append(Vector2(arc * u, point.y))
			colors.append(Color(finish / 10.0, r[4] if r.size() > 4 else 1.0, 0))
	for i in rows.size():
		for j in stride:
			var k := base + i * stride + j
			var prev := k - 1 if j > 0 else (k + count - 1 if closed else k)
			var next := k + 1 if j < count else (k - count + 1 if closed else k)
			var across := positions[next] - positions[prev]
			var up := positions[k + (stride if i < rows.size() - 1 else 0)] - positions[k - (stride if i else 0)]
			var normal := across.cross(up).normalized()
			assert(normal.is_normalized())
			normals.append(normal)
			if i > 0 and j > 0:
				indices.append_array(PackedInt32Array([k - stride - 1, k - 1, k, k - stride - 1, k, k - stride]))


## Rolled edge with a shadow underneath.
func _roll(y: float, x: float, z: float, center: float, w := 3.0, finish := GOLD,
		start := -PI, end := PI, shape := Callable()) -> void:
	_shell(finish, [[y - w, x - w, z - w, center, 0.34], [y - w * 0.75, x + w, z + w, center, 0.88],
			[y + w * 0.6, x + w, z + w, center], [y + w, x - w, z - w, center, 0.57]],
			32, 0, start, end, shape)


func _stud(center: Vector3, size := 5.0, finish := GOLD) -> void:
	var old := frame
	frame = frame.translated_local(center)
	_shell(finish, [[-size, 0.2, 0.2, 0, 0.4], [-size * 0.6, size * 0.9, size * 0.9, 0, 0.83],
			[size * 0.6, size * 0.9, size * 0.9, 0], [size, 0.2, 0.2, 0]], 7)
	frame = old


func _rivets(y: float, x: float, z: float, center: float, count: int, size := 4.0) -> void:
	for i in count:
		var t := (i + 0.5) * TAU / count
		_stud(Vector3(x * sin(t), y, center + z * cos(t)), size)


func _limb(bone: String) -> Transform3D:
	var axis := PlayerRig.bone_head(bone) - PlayerRig.bone_tail(bone)
	var y := axis.normalized()
	var x := y.cross(FORWARD).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), PlayerRig.bone_head(bone) * 1000)
