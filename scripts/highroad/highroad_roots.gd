extends ForestFlora
## Exposed buttresses and their feeder roots follow the local triangle sheet.
## Bake into strips along the bends, keeping individual stems instanced.

const Surface := TreeGenerator.SurfaceArrays
const SINK_RANGE := Vector2(48, 78)
const ROOT := preload("res://assets/shaders/highroad_roots.gdshader")
const SPECIES := ["oak", "ash", "birch"]

var contacts := PackedVector4Array()
var spans: Dictionary[Vector3, Span] = {}
var _trunks := {}
var _grain := {}
var _flutes := {}
var _patches := {}
var _debris := {}
var _tile_spans := {}
var _sprout := RandomNumberGenerator.new()
var _wood: Surface
var _moss := 0.0
var _detailed := false
var _near_road := false


## Each tree owns contiguous vertices in its species' bark and the tile's
## shared litter. Collapse just those triangles when the tree is uprooted.
class Span:
	var wood: ArrayMesh
	var litter: ArrayMesh
	var surface: int
	var first: Vector2i
	var count: Vector2i

	func erase() -> void:
		# Uncompressed position streams store three floats per vertex.
		var blank := PackedByteArray()
		blank.resize(count.x * 12)
		wood.surface_update_vertex_region(surface, first.x * 12, blank)
		if count.y:
			blank.resize(count.y * 12)
			litter.surface_update_vertex_region(0, first.y * 12, blank)


func grow(pose: Transform3D, tree: Dictionary, radius: float, kind: int, setback: float, veteran: bool) -> void:
	if radius < 0.105:
		return
	var origin := pose.origin
	var tile := Vector2i(floori(origin.x / 32.0), floori(origin.z / 32.0))
	if not _patches.has(tile):
		_patches[tile] = {}
		_debris[tile] = Surface.new()
	var species: String = SPECIES[kind / 2]
	if not _patches[tile].has(species):
		_patches[tile][species] = Surface.new()
	_wood = _patches[tile][species]
	_surface = _debris[tile]
	var span := Span.new()
	span.surface = _patches[tile].keys().find(species)
	span.first = Vector2i(_wood.vertices.size(), _surface.vertices.size())
	_tile_spans.get_or_add(tile, []).append(span)
	_rng.seed = hash([HighroadPlan.SEED, origin.x, origin.z])
	_sprout.seed = _rng.seed ^ 0x14fb
	_detailed = veteran or setback < 18.0 or origin.z < 110.0
	_near_road = setback < 12.0
	var soil := HighroadTerrain.visual_ground(origin.x, origin.z)
	origin.y = soil.w
	var downhill := Vector3(soil.x, 0, soil.z)
	if not _trunks.has(kind):
		_cache_stem(tree, kind)
	var scale := 1.0 if kind < 4 else 0.82
	var moisture := HighroadPlan.moisture(origin.x, origin.z)
	# Continue each ridge of the actual trunk, favouring exposed downhill
	# roots. The collars on the uphill side dive into the bank sooner.
	for shoulder: Vector3 in _flutes[kind]:
		var axis := (pose.basis * shoulder).slide(Vector3.UP).normalized()
		var exposure := downhill.dot(axis)
		var start := pose.origin + axis * radius * .45
		var length := minf(3.6, radius * _rng.randf_range(2.85, 5.2) + .21)
		var width := radius * _rng.randf_range(.38, .56) * scale
		var lift := radius * (_rng.randf_range(1.25, 1.91) * scale + .82 * exposure)
		_moss = clampf(_rng.randf_range(.14, .62) + .48 * moisture + .19 * axis.z - .3 * exposure, .16, 1.)
		var first := _wood.vertices.size()
		_ridge(start, axis, length, width, lift, false)
		_match_collar(tree, kind, pose, axis, first)
	if veteran or (_detailed and radius > .22 and _sprout.randf() < .44 * moisture):
		_creeper(tree, kind, pose, origin, veteran)
	span.count = Vector2i(_wood.vertices.size(), _surface.vertices.size()) - span.first
	spans[pose.origin] = span


## Find the crests of the flared ring by distance from its centre.
## A fixed fan of roots can otherwise emerge between two buttresses.
func _cache_stem(tree: Dictionary, kind: int) -> void:
	var arrays: Array = tree.woods_near.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var stride: int = tree.trunk_stride
	_trunks[kind] = points.slice(0, 9 * stride)
	var repeats: float = arrays[Mesh.ARRAY_TEX_UV][stride - 1].x
	_grain[kind] = Vector3(repeats, repeats / (TAU * tree.trunk_radius), arrays[Mesh.ARRAY_COLOR][0].b)
	var sides := stride - 1
	var center := Vector3.ZERO
	for i in sides:
		center += points[stride + i] / sides
	var flutes := PackedVector3Array()
	for i in sides:
		var p := points[stride + i]
		var r := center.distance_squared_to(p)
		if r > center.distance_squared_to(points[stride + (i + sides - 1) % sides]) \
				and r >= center.distance_squared_to(points[stride + (i + 1) % sides]):
			flutes.append(p)
	_flutes[kind] = flutes


## Project each species' bark scan over the root. Account for trunk lean
## and keep U continuous across the seam of the original bark mesh.
func _match_collar(tree: Dictionary, kind: int, pose: Transform3D, axis: Vector3, first: int) -> void:
	var size := pose.basis.y.length()
	var trunk: PackedVector3Array = _trunks[kind]
	var stride: int = tree.trunk_stride
	var base := Vector3.ZERO
	var upper := Vector3.ZERO
	for i in stride - 1:
		base += trunk[stride + i]
		upper += trunk[2 * stride + i]
	base /= stride - 1
	var up := (upper / (stride - 1) - base).normalized()
	var zero := (trunk[stride] - base).slide(up).normalized()
	var step := (trunk[stride] - trunk[0]).length()
	var grain: Vector3 = _grain[kind]
	var density := maxf(size, 1.0)
	var repeats := roundf(grain.x * density)
	var offset := Vector2(5.7, 11.3) * size + Vector2.ONE * grain.z
	var inverse := pose.affine_inverse()
	var center := (inverse.basis * axis).slide(up).normalized()
	var start := zero.signed_angle_to(center, up)
	for i in range(first, _wood.vertices.size()):
		var p := inverse * _wood.vertices[i]
		var radial := (p - base).slide(up)
		var collar := 1.0 - smoothstep(1.53, 2.29, radial.length() / tree.trunk_radius)
		# Keep UV2 continuous across the last partially blended triangle.
		# Even its zero-weight corner contributes to interpolated UVs.
		var angle := start + center.signed_angle_to(radial, up)
		var along := step + (p - base).dot(up)
		_wood.uv2s[i] = offset + Vector2(angle * repeats / TAU, along * density * grain.y)
		_wood.colors[i].r = collar


## Young runners climb from root to trunk. Interpolate on the same triangle
## diagonal as TreeGenerator so the stems follow irregular flutes and lean.
func _creeper(tree: Dictionary, kind: int, pose: Transform3D, foot: Vector3, veteran: bool) -> void:
	var stride: int = tree.trunk_stride
	var trunk: PackedVector3Array = _trunks[kind]
	var base := _sprout.randf() * TAU
	var height := _sprout.randf_range(1.9, 3.15) if veteran else _sprout.randf_range(.84, 1.86)
	var bend := _sprout.randf_range(1.35, 2.75) * (-1.0 if kind % 2 else 1.0)
	var step := trunk[0].distance_to(trunk[stride])
	var count := ceili(height / .113)
	var previous := foot - Vector3.UP * .035
	for i in count:
		var t := float(i) / count
		var angle := base + bend * t + .13 * sin(11.0 * t + base)
		var col := fposmod(angle, TAU) * (stride - 1) / TAU
		var row := clampf((.6 + (foot.y - pose.origin.y + height * t) / pose.basis.y.length()) / step, .0, 7.99)
		var a := floori(row) * stride + floori(col)
		var x := col - floorf(col)
		var y := row - floorf(row)
		var b := a + (1 if x > y else stride)
		var p := trunk[a] * (1.0 - maxf(x, y)) + trunk[b] * absf(x - y) + trunk[a + stride + 1] * minf(x, y)
		var n := (pose.basis * p.slide(Vector3.UP)).normalized()
		var side := n.cross(Vector3.UP) * (-1.0 if i % 2 else 1.0)
		var axis := (side * _sprout.randf_range(.12, 1.35) + n * .44 + Vector3.UP).normalized()
		var length := _sprout.randf_range(.24, .39) * (1.0 - .45 * t * t * t)
		var tint := Color(.62, .70, .55, .78).lerp(Color(.9, .87, .49, .94), _sprout.randf())
		var node := pose * p + n * .007
		_stem(previous, node, side, .006, .005, .0, Color(.46, .49, .28))
		_sprig(node, axis, n.cross(axis).normalized(), length, tint)
		previous = node


func _ridge(start: Vector3, axis: Vector3, length: float, girth: float, lift: float, fork: bool) -> void:
	var side := Vector3.UP.cross(axis)
	var bend := _rng.randf_range(-.15, .15)
	var wave := _rng.randf_range(-.05, .05)
	var phase := _rng.randf() * TAU
	var steps := maxi(7, ceili(length / .15)) if _detailed else 6
	var sides := (10 if girth > .125 else 6) if _detailed else 4
	var split := _rng.randi_range(steps / 3, steps * 2 / 3)
	var fork_start := Vector3.ZERO
	var uv_start := Vector2(_rng.randf(), _rng.randf())
	var first := _wood.vertices.size()
	var distance := 0.0
	var previous := Vector3.ZERO
	for row in steps + 1:
		var t := float(row) / steps
		# Keep the shoulder plumb, then let the exposed knuckle wander.
		var curl := bend * sin(PI * t) + wave * sin(TAU * t)
		var point := start + (axis * t + side * curl * t) * length
		var skew := curl + t * (PI * bend * cos(PI * t) + TAU * wave * cos(TAU * t))
		var across := (side - axis * skew).normalized()
		var width := girth * pow(1.0 - .88 * t, 1.2) * (1.0 + .09 * sin(17 * t + phase))
		width *= .46 + .54 * smoothstep(.0, .14, t)
		# A tall shoulder above the soil gradually rolls over into an exposed
		# knuckle, then the finer end disappears below the humus.
		var height := width * (.69 + .26 * sin(13 * t + phase)) + lift * exp(-4.75 * t)
		# Expose islands of bark between buried sections. Each fork starts
		# within the parent and vanishes into the soil at its own pace.
		var burial := .09 * smoothstep(.75, 1.0, t)
		burial += girth * .32 * smoothstep(.32, .58, t) * smoothstep(.12, .97, sin(12 * t + phase))
		if fork and row == 0:
			burial += height + .012
		if _near_road:
			# Go underground before the road cut. Measure normal clearance
			# across the entire row so no raised corner cuts through paving.
			var gap := absf(point.x - HighroadPlan.road_x(point.z)) - width
			burial += (height + .12) * (1.0 - smoothstep(3.6, 4.92, gap))
		if row == split:
			fork_start = point
		# Along a raised shoulder the bark runs much farther than its
		# projection on the ground. Keep its photographic grain in scale.
		var spine := Vector3(point.x, HighroadTerrain.visual_height(point.x, point.z) + height - burial, point.z)
		if row > 0:
			distance += previous.distance_to(spine)
		previous = spine
		for j in sides + 1:
			var u := float(j) / sides
			var theta := PI * (u - .5)
			var crest := pow(maxf(.0, cos(theta)), 1.55)
			var v := point + across * (width * sin(theta))
			var ground := HighroadTerrain.visual_height(v.x, v.z)
			if j == sides / 2 and height > burial and width > .035:
				contacts.append(Vector4(v.x, ground, v.z, width))
			var flute := .94 + .06 * sin(16 * u + 3 * t + phase)
			v.y = ground + crest * height * flute - .068 * (1.0 - crest) - burial
			var uv := uv_start + Vector2((u - .5) * 4.8 * (width * .72 + girth * .28), distance / .63)
			var color := Color(.0, _moss, clampf(v.y - ground, 0., 1.), .42 + .57 * crest)
			var d := _wood.add_vertex(v, Vector3.UP, across, uv, Vector2.ZERO, color)
			if j and row:
				var a := d - sides - 2
				_wood.indices.append_array([a, d, d - 1, a, a + 1, d])
	_normals(first, steps, sides)
	if _detailed and not fork:
		_deposit(first, steps, sides, girth)
	if not fork and _detailed and girth > .075:
		var turn := _rng.randf_range(.50, 1.15) * (-1. if bend < 0 else 1.)
		_ridge(fork_start, axis.rotated(Vector3.UP, turn), length * _rng.randf_range(.32, .6),
				girth * .42, .0, true)
		if girth > .17 and _rng.randf() < .76:
			var joint := first + (split - 1) * (sides + 1) + sides / 2
			_ridge(_wood.vertices[joint], axis.rotated(Vector3.UP, -turn * .84),
					length * _rng.randf_range(.38, .67), girth * .33, .0, true)


## Reconstruct the tangent frame after projection. This lets light catch the
## actual crest on a steep bank and keeps the bark grain running lengthwise.
func _normals(first: int, steps: int, sides: int) -> void:
	var stride := sides + 1
	var points := _wood.vertices
	for row in steps + 1:
		for j in stride:
			var i := first + row * stride + j
			var along := points[i + (stride if row < steps else 0)] - points[i - (stride if row else 0)]
			var across := points[i + (1 if j < sides else 0)] - points[i - (1 if j else 0)]
			var normal := along.cross(across).normalized()
			var tangent := across.normalized()
			_wood.normals[i] = normal
			_wood.tangents[i * 4] = tangent.x
			_wood.tangents[i * 4 + 1] = tangent.y
			_wood.tangents[i * 4 + 2] = tangent.z
			_wood.tangents[i * 4 + 3] = -1.0


## Suckers root at the edge of sheltered buttresses and reach up over
## their backs. Litter catches beside the knuckle on the downhill side.
func _deposit(first: int, steps: int, sides: int, girth: float) -> void:
	var stride := sides + 1
	var colony := girth > .091 and _sprout.randf() < .86 * _moss
	var bank := 1 if _sprout.randf() > .5 else -1
	var elbow := _sprout.randi_range(maxi(steps / 3, 2), steps * 2 / 3)
	for row in range(elbow - 1, elbow + 2):
		var i := first + stride * row + sides / 2
		var axis := (_wood.vertices[i + stride] - _wood.vertices[i - stride]).normalized()
		if colony and _wood.colors[i].b > .04:
			var contact := i + bank * _sprout.randi_range(0, sides / 4)
			var n := _wood.normals[contact]
			var outward := (-axis + n * .72).rotated(n, _sprout.randf_range(-.78, .78)).normalized()
			var width := n.cross(outward).normalized()
			var tint := Color(.63, .72, .47, .70).lerp(Color(.95, .86, .45, .84), _sprout.randf())
			_sprig(_wood.vertices[contact] - n * .009, outward, width, _sprout.randf_range(.18, .39), tint)
		if _sprout.randf() > .76:
			continue
		var edge := _wood.vertices[i - bank * sides / 2]
		for j in _sprout.randi_range(1, 4):
			var angle := _sprout.randf() * TAU
			var sample := edge + Vector3.RIGHT.rotated(Vector3.UP, angle) * _sprout.randf_range(.028, .21)
			var ground := HighroadTerrain.visual_ground(sample.x, sample.z)
			sample.y = ground.w + _sprout.randf_range(.003, .012)
			var up := Vector3(ground.x, ground.y, ground.z)
			var right := Vector3.RIGHT.rotated(Vector3.UP, _sprout.randf() * TAU).slide(up).normalized()
			var oak := _sprout.randf() > .28
			var tint := Color(.9, _sprout.randf_range(.58, .96), .78, 1.) * _sprout.randf_range(.34, .82)
			_card(sample, right.cross(up), right, _sprout.randf_range(.08, .16) * (1. if oak else .61),
					.3 if oak else .48, ForestFlora.OAK if oak else ForestFlora.BIRCH, tint)


## A short petiole separates the broad leaf from its parent stem or root.
func _sprig(base: Vector3, axis: Vector3, side: Vector3, length: float, tint: Color) -> void:
	var node := base + axis * (.19 * length)
	_stem(base, node + axis * .018, side, .004, .0025, .0, Color(.51, .62, .28))
	_card(node, axis, side, length * .84, .51, ForestFlora.BRAMBLE, tint)


func _card(base: Vector3, axis: Vector3, across: Vector3, length: float, width: float,
		tile: Rect2, tint: Color) -> void:
	var up := axis.cross(across)
	for row in 2:
		for column in range(-1, 2):
			var p := base + (axis * row + across * width * column + up * absf(column) * .054) * length
			var uv := (tile.position + tile.size * Vector2(.5 + .5 * column, 1 - row)) / ForestFlora.ATLAS.get_size()
			var normal := (up - across * column * .18).normalized()
			var i := _surface.add_vertex(p, normal, across, uv, Vector2.ZERO, tint)
			if row and column >= 0:
				_surface.indices.append_array([i - 4, i, i - 1, i - 4, i - 3, i])


func finish(host: Node3D) -> void:
	var materials := {}
	for species in SPECIES:
		var bark := VegetationLibrary.bark_material(species, ROOT)
		bark.set_shader_parameter("sink_range", SINK_RANGE)
		bark.set_shader_parameter("moss", HighroadTerrain.GROUND.get_shader_parameter("grass_albedo"))
		bark.set_shader_parameter("duff", HighroadTerrain.GROUND.get_shader_parameter("dirt_albedo"))
		materials[species] = bark
	var debris := ShaderMaterial.new()
	debris.shader = ForestFlora.SHADER
	debris.set_shader_parameter("leaves", ForestFlora.ATLAS)
	debris.set_shader_parameter("fallen", true)
	debris.set_shader_parameter("fade_end", 1e6)
	for key in _patches:
		var mesh := ArrayMesh.new()
		for species in _patches[key]:
			var patch: Surface = _patches[key][species]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, patch.to_mesh_arrays(),
					[], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
			mesh.surface_set_material(mesh.get_surface_count() - 1, materials[species])
		var roots := MeshInstance3D.new()
		roots.name = "Buttresses%d_%d" % [key.x, key.y]
		roots.mesh = mesh
		roots.visibility_range_end = SINK_RANGE.y + mesh.get_aabb().size.length() * .5
		host.add_child(roots)
		var leaves: Surface = _debris[key]
		var litter_mesh := ArrayMesh.new()
		if not leaves.vertices.is_empty():
			var litter := MeshInstance3D.new()
			litter.name = "RootLitter%d_%d" % [key.x, key.y]
			litter.mesh = litter_mesh
			litter_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaves.to_mesh_arrays(),
					[], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
			litter.mesh.surface_set_material(0, debris)
			litter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			litter.visibility_range_end = 56.0
			host.add_child(litter)
		for span: Span in _tile_spans[key]:
			span.wood = mesh
			span.litter = litter_mesh
