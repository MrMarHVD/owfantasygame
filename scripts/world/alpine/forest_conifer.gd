extends TreeGenerator
## Keep the full crown and its branch origins in both meshes. The forest
## simplifier only reduces the radial and longitudinal samples on thin wood.

func _emit_tube(surface: SurfaceArrays, branch: Branch, radius: float, _woods: bool) -> void:
	super._emit_tube(surface, branch, radius, true)


## Leave the low boughs intact. Where several sprays nearly coincide,
## keep one per pocket above the player, using the original twig positions,
## orientation, colour and wind. Isolated needles survive on the silhouette.
func _emit_leaf_card(surface: SurfaceArrays, attachment: Dictionary, occupied: Dictionary, spacing: float) -> void:
	if spacing == 0.0:
		if _lod == Lod.FAR:
			spacing = .54
		elif attachment.position.y > 4.0:
			spacing = .27
	super._emit_leaf_card(surface, attachment, occupied, spacing)


## Young shoots spiral up the exposed leader between the last whorls.
## Shorten the sprays toward the growing tip to keep a fine silhouette.
func _collect_leaf_attachments() -> Array[Dictionary]:
	var shoots := super._collect_leaf_attachments()
	var stem := _branches[0]
	var count := 94 if _lod == Lod.NEAR else 46
	for i in count:
		var u := (i + _rng.randf()) / count
		var t := lerpf(0.71, 0.997, u)
		var sample := _sample_branch(stem, t)
		var angle := GOLDEN_ANGLE * i
		var tip := Vector3(cos(angle), 0.33 + u * 1.3, sin(angle)).normalized()
		shoots.append({
			"position": sample.position, "tangent": tip, "sway": 0.18,
			"phase": stem.phase,
			"size": lerpf(1.06, 0.32, u) * _rng.randf_range(0.68, 1.21),
		})
	return shoots


## The entire fan is instanced in the plane tangent to the soil. Lateral
## forks curl down and re-enter the bank beyond the raised root knuckles.
func root_fan(material: Material) -> ArrayMesh:
	_rng.seed = 8675
	_params = TreeSpecies.SPRUCE
	_height = 16.0
	_crown_center = Vector3.UP * 8.0
	_crown_radii = Vector3(3, 7, 3)
	_lod = Lod.NEAR
	var wood := SurfaceArrays.new()
	for i in 6:
		var angle := TAU * (i + _rng.randf_range(-0.26, 0.26)) / 6.0
		var axis := Vector3(cos(angle), 0, sin(angle))
		var side := axis.cross(Vector3.UP)
		var length := _rng.randf_range(1.11, 1.72)
		var bend := _rng.randf_range(-0.34, 0.34)
		var girth := _rng.randf_range(0.135, 0.195)
		var joint := axis * (0.52 * length) + side * bend
		_root(wood, [
			axis * 0.085 + Vector3.UP * 0.58,
			axis * 0.24 + Vector3.UP * 0.34,
			axis * 0.39 + side * bend * 0.26 + Vector3.UP * 0.13,
			joint + Vector3.UP * 0.024,
			axis * (0.76 * length) + side * bend * 0.64,
			axis * length + Vector3.DOWN * 0.34
		], girth)
		var fork := axis.rotated(Vector3.UP, _rng.randf_range(0.6, 1.1) * signf(-bend))
		_root(wood, [
			joint - axis * 0.06,
			joint + fork * 0.21 + Vector3.UP * 0.021,
			joint + fork * 0.43 + side * 0.06,
			joint + fork * 0.76 + Vector3.DOWN * 0.26
		], girth * 0.47)
	return build_mesh({"bark": wood.to_mesh_arrays(), "leaves": SurfaceArrays.new().to_mesh_arrays()}, material, null)


func _root(wood: SurfaceArrays, path: PackedVector3Array, radius: float) -> void:
	var root := Branch.new()
	root.depth = 1
	root.points = path
	root.phase = _rng.randf()
	for i in path.size():
		root.radii.append(radius * (1.0 - 0.9 * i / path.size()))
		root.sway.append(0.0)
	super._emit_tube(wood, root, radius, false)


## Beyond the player, group overlapping sprays into larger tufts on
## the same branches. Keep the trunk, wind weights and alpha cutouts.
func shadow() -> Dictionary:
	var bark := SurfaceArrays.new()
	var leaves := SurfaceArrays.new()
	var occupied := {}
	for branch in _branches:
		if branch.depth == 0:
			_emit_tube(bark, branch, branch.radii[0], true)
	for shoot in _collect_leaf_attachments():
		shoot.size *= 1.23
		_emit_leaf_card(leaves, shoot, occupied, .72)
	return {"bark": bark.to_mesh_arrays(), "leaves": leaves.to_mesh_arrays()}
