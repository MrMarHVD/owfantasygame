class_name TreeGenerator
extends RefCounted
## Procedural tree and bush meshes.
##
## A plant is grown as a hierarchy of curved branches (trunk -> limbs ->
## branches -> twigs) from a species parameter set (see `TreeSpecies`) and a
## seed, then turned into two surfaces:
##   * bark: tapered tubes with a root flare, UVs wrapping around the stem
##   * leaves: folded leaf-cluster cards at the twigs, with normals bent away
##     from the crown centre so the canopy shades like a soft volume.
## Vertex colours / UV2 carry the wind weights described in
## `assets/shaders/foliage_wind.gdshaderinc`.
##
## `generate()` only builds packed arrays (safe on a worker thread);
## `build_mesh()` turns them into an ArrayMesh.

## Detail level: LOD_NEAR is the full mesh, LOD_FAR drops the finest twigs,
## uses fewer ring segments and fewer, larger leaf cards.
enum Lod { NEAR, FAR }

const GOLDEN_ANGLE := 2.39996
## Far-LOD bark skips branches thinner than this at their base (metres).
const FAR_MIN_BRANCH_RADIUS := 0.02
## Alpha extents of leaf_cluster_*.png, padded by at least 2% for mipmaps.
## Each entry gives minimum U, maximum U and minimum V. The sprig stems
## always reach V=1. Verified against source PNGs by tests/woods_meshes.gd.
const LEAF_BOUNDS := {
	"oak": Vector3(0.21, 0.80, 0.11),
	"ash": Vector3(0.11, 0.76, 0.08),
	"birch": Vector3(0.28, 0.87, 0.17),
	"shrub": Vector3(0.23, 0.75, 0.11),
	"hazel": Vector3(0.08, 0.72, 0.09),
	"conifer": Vector3(0.11, 0.83, 0.0),
}


class Branch:
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	var sway := PackedFloat32Array()
	var depth := 0
	var length := 0.0
	var phase := 0.0


## Packed arrays for one mesh surface.
class SurfaceArrays:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	## Optional per-vertex CUSTOM0 (RG float); bark uses it, leaves do not.
	var custom0 := PackedFloat32Array()

	func add_vertex(position: Vector3, normal: Vector3, tangent: Vector3, uv: Vector2, uv2: Vector2, color: Color) -> int:
		vertices.append(position)
		normals.append(normal)
		tangents.append_array([tangent.x, tangent.y, tangent.z, 1.0])
		uvs.append(uv)
		uv2s.append(uv2)
		colors.append(color)
		return vertices.size() - 1

	func to_mesh_arrays() -> Array:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		if not custom0.is_empty():
			arrays[Mesh.ARRAY_CUSTOM0] = custom0
		return arrays


## Optional minimum circumference detail for close-up, single-stem trees.
var near_trunk_segments := 0
var _params: Dictionary
var _rng := RandomNumberGenerator.new()
var _lod: Lod = Lod.NEAR
var _height := 10.0
var _branches: Array[Branch] = []
var _crown_center := Vector3.ZERO
var _crown_radii := Vector3.ONE


## Build both woodland distances from one growth pass. The live crown and
## the shadow caster keep the same shoot directions, phases and pigmentation.
func generate_pair(params: Dictionary, seed_value: int, with_woods := false) -> Dictionary:
	var near := _grow(params, seed_value, with_woods)
	return {"near": near, "far": _simplify(near)}


func generate(params: Dictionary, seed_value: int, lod: Lod, with_woods := false) -> Dictionary:
	var near := _grow(params, seed_value, with_woods)
	return near if lod == Lod.NEAR else _simplify(near)


func _simplify(near: Dictionary) -> Dictionary:
	_lod = Lod.FAR
	var far := _distant(near, false)
	far["height"] = near.height
	far["trunk_stride"] = _ring_segments(0, near.trunk_radius) + 1
	far["trunk_radius"] = near.trunk_radius
	far["crown_radius"] = near.crown_radius
	if near.has("woods"):
		far["woods"] = _distant(near.woods, true)
	return far


func _distant(source: Dictionary, woods: bool) -> Dictionary:
	var bark := _branch_surface(_branches[0].radii[0], woods)
	var leaves := _reduce_crown(source, _pocket_size(woods))
	return {"bark": bark.to_mesh_arrays(), "leaves": leaves.to_mesh_arrays()}


## The open tiers of spruce and birch have more isolated shoots. Use
## species-specific spacing to keep their previous far triangle budgets.
func _pocket_size(woods: bool) -> float:
	if _params.get("flat_leaves", false):
		return .72
	if _params.leaf == "birch":
		return .955 if woods else .905
	var spacing: float = _params.leaf_size * (.90 if woods else .84)
	return spacing * .84 if _params.has("stems") else spacing


class Tuft:
	var first: int
	var row: int
	var largest := 0.0
	var area := 0.0


## Preserve isolated sprays and favour the largest leaf card in each
## overlapping group. Scale it about its centre to keep the tier in place.
func _reduce_crown(crown: Dictionary, spacing: float, max_scale := 1.60) -> SurfaceArrays:
	var source: Array = crown.leaves
	var limit: int = crown.crown_vertices
	var points: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = source[Mesh.ARRAY_INDEX]
	var tangent: PackedFloat32Array = source[Mesh.ARRAY_TANGENT]
	var pockets: Dictionary[Vector3i, Tuft] = {}
	var i := 0
	while i < indices.size() and indices[i] < limit:
		var first := indices[i]
		# Each row of a folded card has a third vertex at its crease.
		var row := indices[i + 1] - first
		var last := first + row * 2 - 1
		var centre := (points[first] + points[last]) * .5
		var cell := Vector3i((centre / spacing).floor())
		# Relative area, since a species uses a single cutout aspect ratio.
		var area := points[first].distance_squared_to(points[first + row])
		if not pockets.has(cell):
			pockets[cell] = Tuft.new()
		var group := pockets[cell]
		group.area += area
		if area > group.largest:
			group.first = first
			group.row = row
			group.largest = area
		i += (row - 1) * 6

	var leaves := SurfaceArrays.new()
	for group: Tuft in pockets.values():
		var first := group.first
		var row := group.row
		var centre := (points[first] + points[first + row * 2 - 1]) * .5
		var scale := minf(max_scale, sqrt(group.area / group.largest))
		var start := leaves.vertices.size()
		for k: int in [first, first + row - 1, first + row, first + row * 2 - 1]:
			var p := points[k] + (points[k] - centre) * (scale - 1.0)
			var t := k * 4
			leaves.add_vertex(p, source[Mesh.ARRAY_NORMAL][k], Vector3(tangent[t], tangent[t + 1], tangent[t + 2]),
					source[Mesh.ARRAY_TEX_UV][k], source[Mesh.ARRAY_TEX_UV2][k], source[Mesh.ARRAY_COLOR][k])
			leaves.tangents[-1] = tangent[t + 3]
		leaves.indices.append_array([start, start + 2, start + 3, start, start + 3, start + 1])
	return leaves


## Grows one plant. Returns { "bark": Array, "leaves": Array (mesh arrays),
## "height": float, "trunk_radius": float, "crown_radius": float }.
func _grow(params: Dictionary, seed_value: int, with_woods: bool) -> Dictionary:
	_params = params
	_lod = Lod.NEAR
	_rng.seed = seed_value
	_branches.clear()
	var height_range: Vector2 = params["height"]
	_height = _rng.randf_range(height_range.x, height_range.y)
	var trunk_radius_range: Vector2 = params["trunk_radius"]
	var trunk_radius := _rng.randf_range(trunk_radius_range.x, trunk_radius_range.y)

	var stem_count: int = params.get("stems", 1)
	for stem_index in stem_count:
		var direction := Vector3.UP
		if stem_count > 1:
			var spread := deg_to_rad(params.get("stem_spread_degrees", 30.0) * _rng.randf_range(0.5, 1.1))
			var azimuth := TAU * (stem_index + _rng.randf_range(-0.3, 0.3)) / stem_count
			direction = Vector3(sin(spread) * cos(azimuth), cos(spread), sin(spread) * sin(azimuth))
		var lean: Vector3 = Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * float(params.get("trunk_lean", 0.04))
		var stem_length := _height * (1.0 if stem_count == 1 else _rng.randf_range(0.75, 1.0))
		var start := Vector3(0, -0.6, 0) if stem_count == 1 else Vector3(_rng.randf_range(-0.1, 0.1), -0.1, _rng.randf_range(-0.1, 0.1))
		var stem := _grow_branch(start, (direction + lean).normalized(), stem_length + absf(start.y), trunk_radius, trunk_radius * 0.12, 0, 0.0, _rng.randf())
		_branches.append(stem)
		_spawn_children(stem)

	var leaf_attachments := _collect_leaf_attachments()
	_compute_crown(leaf_attachments)

	var state := _rng.state
	var data := _surfaces(leaf_attachments, trunk_radius, false)
	data["height"] = _height
	data["trunk_stride"] = _ring_segments(0, trunk_radius) + 1
	data["trunk_radius"] = trunk_radius
	data["crown_radius"] = maxf(_crown_radii.x, _crown_radii.z)
	if with_woods and not params.get("flat_leaves", false):
		# Reuse growth, twig sites and card orientations for both environments.
		_rng.state = state
		data["woods"] = _surfaces(leaf_attachments, trunk_radius, true)
	return data


func _branch_surface(trunk_radius: float, woods: bool) -> SurfaceArrays:
	var bark := SurfaceArrays.new()
	for branch in _branches:
		# Far away, thin branches disappear inside the leaf clusters.
		if _lod == Lod.FAR and branch.depth > 0:
			if branch.depth > 2 or branch.radii[0] < FAR_MIN_BRANCH_RADIUS:
				continue
			if woods and branch.depth > 1 and branch.radii[0] < 0.053:
				continue
		_emit_tube(bark, branch, trunk_radius, woods)
	return bark


func _surfaces(attachments: Array[Dictionary], trunk_radius: float, woods: bool) -> Dictionary:
	var bark := _branch_surface(trunk_radius, woods)
	var leaves := SurfaceArrays.new()
	var occupied := {}
	var spacing: float = _params["leaf_size"] * 0.40
	for attachment in attachments:
		_emit_leaf_card(leaves, attachment, occupied, spacing if woods else 0.0)
	# Stop before the trunk ivy, which belongs to the near mesh only.
	var crown_vertices := leaves.vertices.size()
	var roots := Vector4i.ZERO
	if trunk_radius >= 0.3 and _params["leaf"] in ["oak", "ash"]:
		var start := Vector2i(bark.vertices.size(), bark.indices.size())
		_emit_roots(bark, trunk_radius)
		roots = Vector4i(start.x, start.y, bark.vertices.size(), bark.indices.size())
	# Colonise only a subset of mature broadleaves. The trunk phase is a
	# stable random draw shared by both meshes, independent of leaf thinning.
	if trunk_radius > 0.36 and _branches[0].phase < 0.35 \
			and _params["leaf"] in ["oak", "ash"]:
		_emit_ivy(bark, leaves, trunk_radius)
	return {"bark": bark.to_mesh_arrays(), "leaves": leaves.to_mesh_arrays(), "roots": roots, "crown_vertices": crown_vertices}


## Builds an ArrayMesh (surface 0 bark, surface 1 leaves) from `generate()` output.
static func build_mesh(data: Dictionary, bark_material: Material, leaf_material: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var bark_arrays: Array = data["bark"]
	var bark_flags := 0
	if bark_arrays[Mesh.ARRAY_CUSTOM0] != null:
		bark_flags = Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bark_arrays, [], {}, bark_flags)
	mesh.surface_set_material(0, bark_material)
	if data.get("roots", Vector4i.ZERO) != Vector4i.ZERO:
		mesh.set_meta("root_span", data.roots)
	var leaf_arrays: Array = data["leaves"]
	if (leaf_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 0:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaf_arrays)
		mesh.surface_set_material(1, leaf_material)
	return mesh


# --- Skeleton -----------------------------------------------------------------

func _level_value(key: String, depth: int) -> float:
	var values: Array = _params[key]
	return float(values[clampi(depth, 0, values.size() - 1)])


func _grow_branch(start: Vector3, direction: Vector3, length: float, base_radius: float, tip_radius: float,
		depth: int, sway_start: float, phase: float) -> Branch:
	var branch := Branch.new()
	branch.depth = depth
	branch.length = length
	branch.phase = phase
	# Trunk and limbs curve visibly; thinner twigs need fewer rings.
	var segment_length: float
	if depth == 0:
		segment_length = clampf(length / 18.0, 0.25, 0.8)
	elif depth == 1:
		segment_length = clampf(length / 10.0, 0.18, 0.9)
	else:
		segment_length = clampf(length / 5.0, 0.25, 0.9)
	var segment_count := clampi(int(ceil(length / segment_length)), 3, 24)
	var step := length / segment_count
	var wobble := _level_value("wobble", depth)
	var up_attraction := _level_value("up_attraction", depth)
	var gravity := _level_value("gravity", depth) * clampf(length / (_height * 0.4), 0.2, 1.5)
	# Optional upturn of the outer part (spruce limbs dip, then rise at the tip).
	var tip_lift := _level_value("tip_lift", depth) if _params.has("tip_lift") else 0.0
	var taper: float = _params.get("trunk_taper", 1.0) if depth == 0 else 1.0
	var position := start
	var current_direction := direction
	# Each branch bends coherently (a slow random curve) plus small kinks.
	var bend_axis := _random_unit_vector()
	for index in segment_count + 1:
		var t := float(index) / segment_count
		branch.points.append(position)
		var radius := lerpf(base_radius, tip_radius, pow(t, taper))
		branch.radii.append(radius)
		branch.sway.append(clampf(sway_start + (t * length) / (_height * 0.55), 0.0, 1.0) if depth > 0 else 0.0)
		var kink := _random_unit_vector() * wobble
		var curve := bend_axis.cross(current_direction) * wobble * 0.6
		var lift := Vector3.UP * tip_lift * smoothstep(0.5, 1.0, t) * step
		current_direction = (current_direction + kink + curve + Vector3.UP * up_attraction * step - Vector3.UP * gravity * t * step + lift).normalized()
		position += current_direction * step
	return branch


func _spawn_children(parent: Branch) -> void:
	var depth := parent.depth + 1
	var levels: int = _params["levels"]
	if depth > levels:
		return
	var children: Array = _params["children"]
	var base_count: float = children[depth - 1]
	var count := int(round(base_count * _rng.randf_range(0.8, 1.2)))
	if depth >= 2:
		# Short branches carry fewer children.
		var typical_length := _height * _level_value("length_ratio", depth - 1) * 0.7
		count = maxi(1, int(round(count * clampf(parent.length / typical_length, 0.3, 1.3))))
	var start_t: float = _params["branch_start"] if depth == 1 else _level_value("child_start", depth)
	var whorled: bool = _params.get("whorled", false) and depth == 1
	var azimuth := _rng.randf() * TAU
	var whorl_size: int = _params.get("whorl_size", 4)
	for child_index in count:
		var t: float
		if whorled:
			var whorl_count := maxi(1, count / whorl_size)
			var whorl := child_index / whorl_size
			t = lerpf(start_t, 0.97, (whorl + _rng.randf_range(-0.1, 0.1)) / maxf(whorl_count, 1.0))
			azimuth += TAU / whorl_size + _rng.randf_range(-0.4, 0.4)
		else:
			t = lerpf(start_t, 0.97, (child_index + _rng.randf_range(0.0, 0.8)) / count)
			azimuth += GOLDEN_ANGLE + _rng.randf_range(-0.35, 0.35)
		t = clampf(t, 0.0, 0.98)
		var sample := _sample_branch(parent, t)
		var attach_point: Vector3 = sample["position"]
		var tangent: Vector3 = sample["tangent"]
		var parent_radius: float = sample["radius"]
		var side := _perpendicular(tangent).rotated(tangent, azimuth)
		var down_angle := _level_value("down_angle", depth)
		if depth == 1 and _params.has("down_angle_top"):
			# Limbs angle differently near the top (e.g. conifers: drooping
			# low limbs, rising ones toward the leader).
			down_angle = lerpf(down_angle, _params["down_angle_top"], smoothstep(start_t, 1.0, t))
		var angle := deg_to_rad(down_angle + _rng.randf_range(-12.0, 12.0) * _params.get("angle_jitter", 1.0))
		var direction := (tangent * cos(angle) + side * sin(angle)).normalized()
		var length := _child_length(parent, depth, t)
		if depth == 1:
			length = maxf(length, _params.get("min_limb_length", 0.0))
		if length < 0.25:
			continue
		var base_radius := minf(parent_radius * _level_value("radius_ratio", depth), parent_radius * 0.85)
		base_radius = maxf(base_radius, 0.008)
		var phase := _rng.randf() if depth == 1 else fposmod(parent.phase + _rng.randf_range(-0.12, 0.12), 1.0)
		var child := _grow_branch(attach_point, direction, length, base_radius, base_radius * 0.15, depth, parent.sway[int(t * (parent.sway.size() - 1))], phase)
		_branches.append(child)
		_spawn_children(child)


func _child_length(parent: Branch, depth: int, t: float) -> float:
	var ratio := _level_value("length_ratio", depth) * _rng.randf_range(0.8, 1.15)
	if depth > 1:
		# Child branches shorten toward the parent's tip.
		return parent.length * ratio * lerpf(1.0, 0.55, t)
	var start_t: float = _params["branch_start"]
	var u := clampf((t - start_t) / maxf(1.0 - start_t, 0.01), 0.0, 1.0)
	var profile: String = _params.get("profile", "broadleaf")
	var shape := 1.0
	match profile:
		"broadleaf":
			shape = sin(PI * lerpf(0.3, 0.95, u))
		"oval":
			shape = sin(PI * lerpf(0.15, 0.9, u)) * 0.9 + 0.1
		"conical":
			shape = lerpf(1.0, 0.08, pow(u, 0.9))
		"bush":
			shape = lerpf(1.0, 0.6, u)
	return _height * ratio * shape


func _sample_branch(branch: Branch, t: float) -> Dictionary:
	var last := branch.points.size() - 1
	var f := t * last
	var index := mini(int(f), last - 1)
	var local := f - index
	var position := branch.points[index].lerp(branch.points[index + 1], local)
	var tangent := (branch.points[index + 1] - branch.points[index]).normalized()
	var radius := lerpf(branch.radii[index], branch.radii[index + 1], local)
	return {"position": position, "tangent": tangent, "radius": radius}


# --- Leaves -------------------------------------------------------------------

func _collect_leaf_attachments() -> Array[Dictionary]:
	var attachments: Array[Dictionary] = []
	var leaf_from: int = _params["leaf_levels_from"]
	var first_leaf := 0.08 if _params.get("flat_leaves", false) else 0.3
	var density: float = _params["leaf_density"]
	var size: float = _params["leaf_size"]
	for branch in _branches:
		if branch.depth < leaf_from:
			continue
		var count := maxi(1, int(round(branch.length * density * _rng.randf_range(0.8, 1.2))))
		for leaf_index in count:
			var t := lerpf(first_leaf, 1.0, (leaf_index + _rng.randf()) / count)
			if leaf_index == count - 1:
				t = 1.0
			var sample := _sample_branch(branch, minf(t, 0.999))
			# Cards should not overshoot short branches by much.
			var card_size := minf(size * _rng.randf_range(0.8, 1.2), maxf(branch.length * 0.9, size * 0.45))
			attachments.append({
				"position": sample["position"],
				"tangent": sample["tangent"],
				"sway": branch.sway[branch.sway.size() - 1] * t + branch.sway[0] * (1.0 - t),
				"phase": branch.phase,
				"size": card_size,
			})
	# Conifers: foliage along the top of the leader so it does not end bare.
	var leader_fraction: float = _params.get("leader_foliage", 0.0)
	if leader_fraction > 0.0:
		for branch in _branches:
			if branch.depth != 0:
				continue
			var leader_length := branch.length * leader_fraction
			var count := maxi(2, int(round(leader_length * density * 1.5)))
			for leaf_index in count:
				var t := lerpf(1.0 - leader_fraction, 0.995, (leaf_index + _rng.randf()) / count)
				var sample := _sample_branch(branch, t)
				var top_closeness := inverse_lerp(1.0 - leader_fraction, 1.0, t)
				attachments.append({
					"position": sample["position"],
					"tangent": sample["tangent"],
					"sway": 0.3,
					"phase": branch.phase,
					"size": size * lerpf(0.8, 0.4, top_closeness),
					"upright": true,
				})
	return attachments


func _compute_crown(attachments: Array[Dictionary]) -> void:
	if attachments.is_empty():
		_crown_center = Vector3(0, _height * 0.6, 0)
		_crown_radii = Vector3(_height * 0.3, _height * 0.3, _height * 0.3)
		return
	var bounds_min := Vector3(INF, INF, INF)
	var bounds_max := -bounds_min
	for attachment in attachments:
		var position: Vector3 = attachment["position"]
		bounds_min = bounds_min.min(position)
		bounds_max = bounds_max.max(position)
	_crown_center = (bounds_min + bounds_max) * 0.5
	_crown_radii = ((bounds_max - bounds_min) * 0.5).max(Vector3(0.5, 0.5, 0.5))


## 0 at the crown centre, 1 on its surface (ellipsoidal distance).
func _crown_distance(position: Vector3) -> float:
	return ((position - _crown_center) / _crown_radii).length()


func _crown_outward(position: Vector3) -> Vector3:
	var local := (position - _crown_center) / _crown_radii
	if local.length_squared() < 0.0001:
		return Vector3.UP
	return (local / _crown_radii).normalized()


func _emit_leaf_card(surface: SurfaceArrays, attachment: Dictionary, occupied: Dictionary, spacing: float) -> void:
	var position: Vector3 = attachment["position"]
	var tangent: Vector3 = attachment["tangent"]
	var size: float = attachment["size"]
	var outward := _crown_outward(position)
	# The card grows out of the twig: roughly along the branch, pushed outward
	# and slightly upward, with random roll.
	var up: Vector3
	var side: Vector3
	var card_normal: Vector3
	if _params.get("flat_leaves", false) and not attachment.get("upright", false):
		# Conifer sprays lie roughly flat along their branch, giving tiers.
		up = (tangent + _random_unit_vector() * 0.32 + Vector3.DOWN * 0.27).normalized()
		side = up.cross(Vector3.UP).normalized().rotated(up, _rng.randf_range(-0.95, 0.95))
		card_normal = up.cross(side).normalized()
		if card_normal.y < 0.0:
			card_normal = -card_normal
			side = -side
	else:
		up = (tangent * 0.55 + outward * 0.5 + Vector3.UP * 0.1 + _random_unit_vector() * 0.65).normalized()
		side = _perpendicular(up).rotated(up, _rng.randf() * TAU)
		card_normal = up.cross(side).normalized()
		if card_normal.dot(outward) < 0.0:
			card_normal = -card_normal
			side = -side
	# Distant tufts and fine needle sprays need only a single quad.
	var simple := _lod == Lod.FAR or bool(_params.get("flat_leaves", false))
	var fold := size * 0.12
	var base := position - up * size * 0.06
	# Meadow cards retain an extra border for coarse alpha mip levels. Spruce
	# sprays have a very wide transparent margin, even at distance.
	var bounds := Vector3(0.04, 0.96, 0.03) if _params["leaf"] in LEAF_BOUNDS else Vector3(0, 1, 0)
	if _params["leaf"] == "conifer":
		bounds = LEAF_BOUNDS.conifer
	var flip_u := _rng.randf() < 0.5
	var brightness := _rng.randf()
	var card_random := _rng.randf()
	# Keep one card in each pocket of the crown. The isolated sprays on
	# the silhouette survive without enlarging or reorienting their leaves.
	if spacing > 0.0:
		var cell := Vector3i(((position + up * size * 0.44) / spacing).floor())
		if occupied.has(cell):
			return
		occupied[cell] = true
		bounds = LEAF_BOUNDS.get(_params["leaf"], bounds)
		if _crown_distance(position) < 0.82:
			simple = true
	# The normal map's +X follows +U; mirrored cards need a mirrored tangent.
	var tangent_side := -side if flip_u else side
	var phase: float = attachment["phase"]
	var sway: float = attachment["sway"]
	var first := surface.vertices.size()
	for corner_index in 6:
		if simple and (corner_index == 1 or corner_index == 4):
			continue
		# Trim transparent margins geometrically. Mirroring about the full
		# card centre keeps asymmetric textures on the original twig.
		var is_top := corner_index >= 3
		var u := 0.5 * (corner_index % 3)
		u = clampf(1.0 - u if flip_u else u, bounds.x, bounds.y)
		var uv := Vector2(u, bounds.z if is_top else 1.0)
		var corner := base + tangent_side * ((u - 0.5) * size)
		# The crease is the stem. Fold the sides away from it so the base
		# stays on the twig, then let the outer leaves hang under their weight.
		var blade_normal := card_normal
		if not simple:
			var across := 2.0 * u - 1.0
			corner -= card_normal * (fold * absf(across))
			blade_normal += tangent_side * (0.34 * across)
		if is_top:
			corner += up * (size * (1.0 - uv.y))
			if not simple:
				corner.y -= size * (0.04 + 0.07 * card_random)
		var bent := blade_normal.lerp(_crown_outward(corner), 0.68).normalized()
		# Canopy AO: deep inside the crown and on its underside is darker.
		var ao := clampf(lerpf(0.25, 1.05, smoothstep(0.15, 1.0, _crown_distance(corner))), 0.0, 1.0)
		var crown_height := clampf((corner.y - (_crown_center.y - _crown_radii.y)) / (2.0 * _crown_radii.y), 0.0, 1.0)
		ao *= lerpf(0.7, 1.0, smoothstep(0.0, 0.7, crown_height))
		var vertex_sway := clampf(sway + (0.12 if is_top else 0.0), 0.0, 1.0)
		# The shared shadow mesh distinguishes leaves from bark by this channel.
		var color := Color(vertex_sway, 1.0 if is_top else 0.25, phase * 0.9 + brightness * 0.1, ao)
		# The tangent must stay perpendicular to the bent normal, or the normal
		# map's TBN basis collapses and the card lights up white.
		var vertex_tangent := tangent_side - bent * bent.dot(tangent_side)
		if vertex_tangent.length_squared() < 0.01:
			var card_up := -up if flip_u else up
			vertex_tangent = card_up.cross(bent)
		vertex_tangent = vertex_tangent.normalized()
		surface.add_vertex(corner, bent, vertex_tangent, uv, Vector2(_bend_weight(corner), card_random), color)
		# Flipping U reverses the tangent but not the stem-to-tip direction.
		if flip_u:
			surface.tangents[-1] = -1.0
	if simple:
		surface.indices.append_array([first, first + 2, first + 3, first, first + 3, first + 1])
		return
	# Two folded halves; clockwise winding = front face in Godot.
	for half in 2:
		var bottom_left := first + half
		var bottom_right := first + half + 1
		var top_left := first + half + 3
		var top_right := first + half + 4
		surface.indices.append_array([bottom_left, top_left, top_right, bottom_left, top_right, bottom_right])


## Continue three buttresses into the soil. The upper crest stays below the
## lowest axe bite, even on a tree scaled up to 1.6 times its original size.
func _emit_roots(bark: SurfaceArrays, radius: float) -> void:
	var stride := _ring_segments(0, radius) + 1
	var trunk := _branches[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(trunk.phase * 100000)
	for i in 3:
		# Find the most prominent flute in each third of the first ground ring.
		var direction := Vector3.ZERO
		for j in range(i * (stride - 1) / 3, (i + 1) * (stride - 1) / 3):
			var delta := (bark.vertices[stride + j] - trunk.points[1]).slide(Vector3.UP)
			if delta.length_squared() > direction.length_squared():
				direction = delta
		var axis := direction.normalized()
		var side := Vector3.UP.cross(axis)
		var shoulder := trunk.points[1].slide(Vector3.UP) + direction * 0.82
		var length := radius * rng.randf_range(1.75, 2.90)
		var bend := rng.randf_range(-0.23, 0.23)
		var girth := radius * rng.randf_range(0.32, 0.46)
		_root_ridge(bark, shoulder, axis, length, girth, bend, false)
		var elbow := shoulder + axis * (length * 0.5) + side * (bend * length)
		var fork := axis.rotated(Vector3.UP, 0.68 if bend > 0.0 else -0.68)
		_root_ridge(bark, elbow, fork, length * 0.78, girth * 0.64, -bend * 0.48, true)


## The underside is buried. The tips dive below the surface to prevent exposed
## ends on slopes, with no colliders or extra draw calls for individual roots.
func _root_ridge(bark: SurfaceArrays, origin: Vector3, axis: Vector3, length: float,
		girth: float, bend: float, fork: bool) -> void:
	var steps := 3 if fork else 4
	var sides := 3 if fork else 4
	var side := Vector3.UP.cross(axis)
	var phase := _branches[0].phase
	for row in steps + 1:
		var t := float(row) / steps
		var center := origin + length * (axis * t + side * bend * sin(t * PI))
		center.y = 0.058 - 0.36 * pow(t, 3.5)
		if fork:
			center.y += 0.056 * sin(PI * t)
		var width := girth * (1.0 - 0.78 * t)
		for j in sides + 1:
			var u := float(j) / sides
			var angle := PI * (u - 0.5)
			var crest := cos(angle)
			var p := center + side * (width * sin(angle))
			p.y += width * crest - 0.19 * (1.0 - crest)
			var tangent := side * crest - Vector3.UP * sin(angle)
			var normal := axis.cross(tangent)
			var uv := Vector2(u * 0.9, t * length / 0.57)
			var color := Color(0.0, 0.0, phase, 0.52 + crest * 0.46)
			var d := bark.add_vertex(p, normal, tangent, uv, Vector2.ZERO, color)
			bark.custom0.append_array([1.0, 0.57])
			if j and row:
				var a := d - sides - 2
				bark.indices.append_array([a, d, d - 1, a, a + 1, d])


# --- Trunk climbers ----------------------------------------------------------

## Old oak and ash forks support a woody climbing stem and a younger runner.
## Use the actual trunk triangles so both follow the bark through lean and
## changes in taper. Below the last grip the tips hang from the crown and
## follow it when felled. No extra surfaces, distant geometry or shadow pass.
func _emit_ivy(bark: SurfaceArrays, leaves: SurfaceArrays, radius: float) -> void:
	var trunk := _branches[0]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(trunk.phase * 1000000)
	var stride := _ring_segments(0, radius) + 1
	var start := rng.randf() * TAU
	var sweep := rng.randf_range(1.6, 2.8) * (-1.0 if rng.randf() < 0.5 else 1.0)
	var fork: float = _height * _params["branch_start"] + 0.94
	for path in 2:
		var stem := Branch.new()
		stem.depth = 2
		stem.phase = rng.randf()
		var top: float = fork - path * 0.62
		var end := rng.randf_range(0.48, 1.10) + path * 0.86
		var steps := ceili((top - end) / 0.134)
		var phase := rng.randf() * TAU
		for i in steps + 1:
			var t := float(i) / steps
			var height := lerpf(top, end, t)
			var angle := start + path * 0.36 + sweep * t * (1.0 if path == 0 else -0.86)
			angle += 0.16 * sin(phase + height * 3.8) + 0.04 * sin(8.1 * height)
			# Find the supporting triangle on the trunk's wrapped ring grid.
			var row := (height + 0.6) * (trunk.points.size() - 1) / trunk.length
			var col := fposmod(angle, TAU) * (stride - 1) / TAU
			var a := floori(row) * stride + floori(col)
			var x := col - floorf(col)
			var y := row - floorf(row)
			var b := a + (1 if x > y else stride)
			var d := a + stride + 1
			var surface := bark.vertices[a] * (1.0 - maxf(x, y)) + bark.vertices[b] * absf(x - y) + bark.vertices[d] * minf(x, y)
			var normal := bark.normals[a].lerp(bark.normals[d], (x + y) * 0.5).normalized()
			var drop := 1.0 - smoothstep(0.75, 2.35, height)
			var point := surface + normal * (-0.025 if i == 0 else 0.009 + 0.066 * drop)
			var thickness := lerpf(0.012 - path * 0.003, 0.003, t)
			stem.points.append(point)
			stem.radii.append(thickness)
			stem.sway.append(0.0)
			if i == 0:
				continue
			var sign_x := 1.0 if i % 2 == 0 else -1.0
			var width := rng.randf_range(0.29, 0.48) * (1.0 - 0.30 * t * t)
			_ivy_sprig(leaves, point, normal, sign_x, width, rng)
			if rng.randf() < 0.85 - 0.28 * t:
				_ivy_sprig(leaves, point, normal, -sign_x, width * 0.90, rng)
		_emit_tube(bark, stem, radius, false)


## Alternate the leaves across the stem, keeping their bases against the wood
## while the tips curl out into the light. Reuse the tree's cutout and veins.
func _ivy_sprig(leaves: SurfaceArrays, point: Vector3, normal: Vector3, side: float,
		size: float, rng: RandomNumberGenerator) -> void:
	var axis := normal.cross(Vector3.UP) * side + Vector3.UP * rng.randf_range(-1.35, 0.55)
	axis = (axis + normal * rng.randf_range(0.21, 0.92)).normalized()
	var across := normal.cross(axis).normalized().rotated(axis, rng.randf_range(-0.48, 0.48))
	var facing := axis.cross(across).normalized()
	var bounds: Vector3 = LEAF_BOUNDS[_params["leaf"]]
	var brightness := rng.randf()
	var phase := rng.randf()
	var first := leaves.vertices.size()
	for i in 4:
		var uv := Vector2(bounds.x if i % 2 == 0 else bounds.y, 1.0 if i < 2 else bounds.z)
		var corner := point + size * (across * (uv.x - 0.5) + axis * (1.0 - uv.y))
		var color := Color(0.0, 0.25 if i < 2 else 0.56, phase, 0.48 if i < 2 else 0.89)
		leaves.add_vertex(corner, facing, across, uv, Vector2(_bend_weight(corner), brightness), color)
	leaves.indices.append_array([first, first + 2, first + 3, first, first + 3, first + 1])


# --- Bark tubes ---------------------------------------------------------------

## Sides per ring, from the branch's base radius (thin twigs are a few
## pixels wide even up close).
func _ring_segments(depth: int, radius: float) -> int:
	var segments: int
	if depth == 0:
		segments = 14 if radius > 0.15 else 10
		if _lod == Lod.NEAR and _params.get("stems", 1) == 1:
			segments = maxi(segments, near_trunk_segments)
	elif radius > 0.05:
		segments = 8
	elif radius > 0.025:
		segments = 6
	elif radius > 0.012:
		segments = 4
	else:
		segments = 3
	if _lod == Lod.FAR:
		segments = maxi(3, segments / 2)
	return segments


func _bend_weight(position: Vector3) -> float:
	var height_fraction := clampf(position.y / _height, 0.0, 1.2)
	return height_fraction * height_fraction * _height * 0.018


func _emit_tube(surface: SurfaceArrays, branch: Branch, trunk_radius: float, woods: bool) -> void:
	var point_count := branch.points.size()
	var segments := _ring_segments(branch.depth, branch.radii[0])
	var step := 2 if _lod == Lod.FAR else 1
	if woods and (branch.depth > 0 or _params.get("stems", 1) > 1):
		# Keep the entire visible trunk including its sculpted root flare.
		# Inside the canopy simplify thin wood along the original curve.
		var radius := branch.radii[0]
		if _lod == Lod.FAR:
			segments = 3
			step = ceili((point_count - 1) * 0.5) if branch.depth == 1 else point_count
		elif radius < 0.025:
			segments = 3
			step = 3
		elif radius < 0.09:
			segments = 4
			step = 2
	var bark_tile: float = _params.get("bark_tile", 0.6)
	var circumference := TAU * branch.radii[0]
	var u_repeats := maxf(1.0, round(circumference / bark_tile))
	var v_scale := u_repeats / maxf(circumference, 0.05)
	var root_flare: float = _params.get("root_flare", 0.0) if branch.depth == 0 and _params.get("stems", 1) == 1 else 0.0
	var root_lobes: int = _params.get("root_lobes", 5)
	var lobe_offset := branch.phase * TAU
	# A collar thickens the branch where it emerges from the parent.
	# Use the same rings and phase in every LOD and consume no new RNG.
	var collar_length := minf(branch.radii[0] * 6.0, branch.length * 0.36) if branch.depth == 1 and branch.radii[0] > 0.04 else 0.0

	# Parallel-transport frame along the branch.
	var tangents: Array[Vector3] = []
	for index in point_count:
		var previous := branch.points[maxi(index - 1, 0)]
		var next := branch.points[mini(index + 1, point_count - 1)]
		tangents.append((next - previous).normalized())
	var normal := _perpendicular(tangents[0])
	var distance_along := 0.0
	var first_vertex := surface.vertices.size()
	# Grow the same skeleton at both distances, then decimate only the
	# rendered rings. Changing growth would shift every later RNG draw.
	var ring_count := 0
	for index in point_count:
		var tangent := tangents[index]
		if index > 0:
			distance_along += branch.points[index].distance_to(branch.points[index - 1])
			var rotation_axis := tangents[index - 1].cross(tangent)
			if rotation_axis.length_squared() > 1e-8:
				normal = normal.rotated(rotation_axis.normalized(), tangents[index - 1].angle_to(tangent))
			normal = (normal - tangent * normal.dot(tangent)).normalized()
		if index % step != 0 and index != point_count - 1:
			continue
		ring_count += 1
		var binormal := tangent.cross(normal)
		var center := branch.points[index]
		# The last ring closes to a point so branch ends are not open tubes.
		var radius := branch.radii[index] if index < point_count - 1 else 0.0
		var flare := root_flare * exp(-maxf(center.y, 0.0) / 0.58) if root_flare > 0.0 else 0.0
		var collar := 1.0 - smoothstep(0.0, collar_length, distance_along) if collar_length > 0.0 else 0.0
		for segment in segments + 1:
			var angle := 0.0 if segment == segments else TAU * segment / segments
			var radial := normal * cos(angle) + binormal * sin(angle)
			var ring_radius := radius
			if root_flare > 0.0:
				# Uneven roots merge into winding flutes on an oval trunk.
				var twist := angle + lobe_offset + 0.09 * center.y
				var lobes := 0.5 + 0.5 * cos(twist * root_lobes + 0.68 * sin(twist * 2.0))
				var oval := 0.055 * cos(2.0 * twist) + 0.023 * sin(3.0 * twist - center.y * 0.37)
				ring_radius *= 1.0 + oval + flare * (0.22 + lobes * (1.14 + 0.32 * sin(twist)))
			elif collar > 0.0:
				ring_radius *= 1.0 + collar * (0.38 - 0.20 * radial.y)
			var position := center + radial * ring_radius
			# Canopy AO fades in smoothly toward the crown base on the trunk
			# (a hard cut-off left a dark band on the stem).
			var canopy_ao := clampf(lerpf(0.4, 1.0, smoothstep(0.2, 1.1, _crown_distance(position))), 0.0, 1.0)
			var crown_base := _crown_center.y - _crown_radii.y
			var canopy_weight := 1.0 if branch.depth > 0 else smoothstep(crown_base - 2.0, crown_base + 2.0, center.y)
			var ao := lerpf(1.0, canopy_ao, canopy_weight) * (1.0 - 0.32 * collar)
			var color := Color(branch.sway[index], 0.0, branch.phase, ao)
			var uv := Vector2(u_repeats * segment / segments, distance_along * v_scale)
			var ring_tangent := (-normal * sin(angle) + binormal * cos(angle)).normalized()
			surface.add_vertex(position, radial, ring_tangent, uv, Vector2(_bend_weight(center), 0.0), color)
			# CUSTOM0: texture repeats around the stem and metres per UV unit,
			# so the bark shader can place markings at true scale and wrap
			# them seamlessly around the stem.
			surface.custom0.append_array([u_repeats, circumference / u_repeats])
	var ring_size := segments + 1
	if root_flare > 0.0 or collar_length > 0.0:
		_shape_normals(surface, first_vertex, ring_size, ring_count)
	for index in ring_count - 1:
		for segment in segments:
			var a := first_vertex + index * ring_size + segment
			var b := a + 1
			var c := a + ring_size
			var d := c + 1
			# Clockwise seen from outside = front face in Godot (the ring angle
			# runs from `normal` toward `binormal`, i.e. clockwise around the
			# tangent), so the outer wall is drawn and the inner one culled.
			if index == ring_count - 2:
				# The final ring has zero radius, so the second triangle has zero area.
				surface.indices.append_array([a, d, b])
			else:
				surface.indices.append_array([a, d, b, a, c, d])


## Use the actual taper and the flanks of each buttress for both diffuse
## lighting and the scanned normal map. Match both sides of the UV seam.
static func _shape_normals(surface: SurfaceArrays, first: int, stride: int, rings: int) -> void:
	var points := surface.vertices
	var sides := stride - 1
	for ring in rings - 1:
		var row := first + ring * stride
		for i in stride:
			var v := row + i
			var across := points[row + (i + 1) % sides] - points[row + (i + sides - 1) % sides]
			var lower := v if ring == 0 else v - stride
			var along := points[v + stride] - points[lower]
			var tangent := across.normalized()
			surface.normals[v] = tangent.cross(along).normalized()
			surface.tangents[v * 4] = tangent.x
			surface.tangents[v * 4 + 1] = tangent.y
			surface.tangents[v * 4 + 2] = tangent.z


# --- Math helpers -------------------------------------------------------------

func _random_unit_vector() -> Vector3:
	var z := _rng.randf_range(-1.0, 1.0)
	var angle := _rng.randf() * TAU
	var r := sqrt(1.0 - z * z)
	return Vector3(r * cos(angle), r * sin(angle), z)


static func _perpendicular(direction: Vector3) -> Vector3:
	var reference := Vector3.UP if absf(direction.y) < 0.9 else Vector3.RIGHT
	return direction.cross(reference).normalized()
