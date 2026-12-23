extends SceneTree
## godot --headless --path . -s res://tests/alpine_forest.gd
## Check the original instance transforms against the colour and shadow
## frusta, including motion between CPU updates and turning in place.

const Forest := preload("res://scripts/world/alpine/forest.gd")
const Daylight := preload("res://scripts/world/alpine/daylight.gd")
const Valley := preload("res://scripts/world/alpine/valley.gd")
var _failed := false
var _checks := 0
var _bands := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var forest := Forest.new()
	var library := forest.prepare()
	for variant in 6:
		var close: ArrayMesh = library.close[variant]
		var shadow: ArrayMesh = library.close_shadow[variant]
		_bands[close] = Forest.CLOSE
		_bands[shadow] = Forest.CLOSE_SHADOW
		_bands[library.mid[variant]] = Forest.DETAIL
		_bands[library.mid_shadow[variant]] = Forest.DETAIL_SHADOW
		var caster := shadow.surface_get_arrays(0)
		for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
			var original: Variant = close.surface_get_arrays(0)[channel]
			original.append_array(close.surface_get_arrays(1)[channel])
			_check(caster[channel] == original, "Near shadow geometry changed")
	_check(Forest.CLOSE_SHADOW.z == Forest.DETAIL_SHADOW.x and Forest.CLOSE_SHADOW.w == Forest.DETAIL_SHADOW.y,
			"Near shadow handoff")
	_check(Forest.DETAIL_SHADOW.z == Forest.DISTANT.x and Forest.DETAIL_SHADOW.w == Forest.DISTANT.y,
			"Distant shadow handoff")
	_bands[library.roots] = Forest.ROOTS
	var land := Valley.new()
	var grove := Node3D.new()
	root.add_child(grove)
	forest.attach(grove, library, forest.scatter(land, library.radii, Rect2i(-128, -128, 224, 288)), true)
	_check_clearings(land)
	var downstream := Valley.new()
	forest.scatter(downstream, library.radii, Valley.bounds(Vector2i(-9, 16)))
	_check_clearings(downstream)
	var stands := grove.get_child(0) as Forest.Groves
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 65
	for site: Vector2 in [Vector2(-34.4, -9.7), Vector2(-35, 66), Vector2(-10, 0), Vector2(-48, -16)]:
		var eye := Vector3(site.x, land.height(site.x, site.y) + 1.6, site.y)
		camera.position = eye
		for frame in 12:
			stands._process(0)
		for i in 8:
			camera.position = eye
			camera.rotation_degrees = Vector3(-10, -28.5 + 45 * i, 0)
			stands._process(0)
			_verify(stands, camera)
			camera.position += camera.basis.x * .99
			camera.rotate_y(deg_to_rad(1.99))
			stands._process(0)
			_verify(stands, camera)
	print("Alpine tree coverage checks ", _checks)
	_check(_checks > 10000, "No camera coverage")
	quit(1 if _failed else 0)


## Even sheltered stands need gaps between crowns. Sample local plots so
## an empty hillside cannot hide an impassable thicket in the valley.
func _check_clearings(land: Valley) -> void:
	var plots := {}
	for tree: Vector4 in land.tree_feet:
		_check(land.bank(tree.x, tree.z) >= 6.0, "Conifer in the riverside corridor")
		var plot := Vector2i(floori(tree.x / 32), floori(tree.z / 32))
		plots[plot] = plots.get(plot, 0) + 1
	_check(not plots.is_empty() and plots.values().max() <= 40, "Missing or overcrowded forest")


func _verify(stands: Forest.Groves, camera: Camera3D) -> void:
	var planes := camera.get_frustum()
	var ordinary := 0
	var selected := 0
	for center: Vector3 in stands.batches:
		var tile: Forest.Tile = stands.stands[center]
		for batch: Forest.Stand in stands.batches[center]:
			var mesh := batch.multimesh.mesh
			var band: Vector4 = _bands[mesh]
			var shadow := batch.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var data := tile.roots
			for key in ["close", "mid", "close_shadow", "mid_shadow"]:
				var variant: int = stands.library[key].find(mesh)
				if variant >= 0:
					data = tile.trees[variant]
			for slot in batch._order.size():
				var i := batch._order[slot] * ForestBatch.STRIDE
				var p := center + Vector3(data[i + 3], data[i + 7], data[i + 11])
				var distance := p.distance_to(camera.position)
				if distance < band.x or distance > band.w:
					continue
				_checks += 1
				ordinary += 1
				if slot < batch.multimesh.visible_instance_count:
					selected += 1
					var k := slot * ForestBatch.STRIDE
					_check(batch._buffer.slice(k, k + ForestBatch.STRIDE) == data.slice(i, i + ForestBatch.STRIDE),
							"Submitted wrong tree after culling")
					continue
				var basis := Basis(Vector3(data[i], data[i + 4], data[i + 8]),
						Vector3(data[i + 1], data[i + 5], data[i + 9]),
						Vector3(data[i + 2], data[i + 6], data[i + 10]))
				var box := (Transform3D(basis, p) * mesh.get_aabb()).grow(.7)
				_check(_outside(box, planes, shadow), "Missing tree or shadow at %s" % p)
	_check(selected > 0 and selected < ordinary, "Empty or unculled forest")


## An omitted box must lie entirely beyond at least one plane. Sweep
## its corners along the sunlight to check off-camera casters as well.
func _outside(box: AABB, planes: Array[Plane], shadow: bool) -> bool:
	for plane in planes:
		if shadow and plane.normal.dot(Daylight.SUN_DIRECTION) < 0:
			continue
		var outside := true
		for corner in 8:
			if not plane.is_point_over(box.get_endpoint(corner)):
				outside = false
				break
		if outside:
			return true
	return false


func _check(ok: bool, reason: String) -> void:
	if not ok and not _failed:
		push_error(reason)
		_failed = true
