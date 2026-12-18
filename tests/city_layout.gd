extends SceneTree
## godot --headless --path . -s res://tests/city_layout.gd
## Check actual floor polygons independently of CityPlan's rectangle fitter.

var _failed := false
var _seed: int


func _initialize() -> void:
	for i in range(-16, 16):
		_seed = i
		var plan := CityPlan.generate(i)
		_check(plan == CityPlan.generate(i), "Plan must be deterministic")
		_check(plan.houses != CityPlan.generate(i + 1).houses, "Seed must affect houses")
		_check(plan.houses.size() >= 25, "Sparse quarter")
		_check_access(plan)
		_check_footprints(plan)
	if not _failed:
		print("City layout and access passed for 32 seeds")
	quit(int(_failed))


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error("Seed %d: %s" % [_seed, message])


func _check_access(plan: Dictionary) -> void:
	var reached := {plan.plaza: true}
	for pass_index in plan.streets.size():
		for lane in plan.streets:
			for point in lane:
				if reached.has(point):
					for connected in lane:
						reached[connected] = true
					break
	var distance := INF
	for lane in plan.streets:
		_check(reached.has(lane[0]), "Disconnected street")
		for i in range(1, lane.size()):
			var closest := Geometry3D.get_closest_point_to_segment(plan.spawn, lane[i - 1], lane[i])
			distance = minf(distance, plan.spawn.distance_to(closest))
	_check(distance < plan.street_width * 0.5, "Spawn off street")


func _check_footprints(plan: Dictionary) -> void:
	var roads: Array[PackedVector2Array] = []
	for lane in plan.streets:
		var path := PackedVector2Array()
		for point in lane:
			path.append(Vector2(point.x, point.z))
		roads.append_array(Geometry2D.offset_polyline(path, plan.street_width * 0.5,
			Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND))

	var buildings: Array[PackedVector2Array] = []
	var tower := Transform3D(Basis.IDENTITY, plan.tower + Vector3.BACK * 2.75)
	buildings.append(_outline(tower, 5.5, 5.5))
	for house in plan.houses:
		var outline := _outline(house.frame, house.width, house.depth)
		for other in buildings:
			_check(Geometry2D.intersect_polygons(outline, other).is_empty(), "Overlapping buildings")
		for road in roads:
			_check(Geometry2D.intersect_polygons(outline, road).is_empty(), "House on road")
		buildings.append(outline)
	for tree in plan.trees:
		for building in buildings:
			_check(not Geometry2D.is_point_in_polygon(Vector2(tree.x, tree.z), building), "Indoor tree")


## Include a 25 cm margin for projecting eaves and stonework.
func _outline(frame: Transform3D, width: float, depth: float) -> PackedVector2Array:
	var x := width * 0.5 + 0.25
	var back := -depth - 0.25
	var outline := PackedVector2Array()
	for corner in [Vector3(-x, 0, 0.25), Vector3(x, 0, 0.25), Vector3(x, 0, back), Vector3(-x, 0, back)]:
		var point: Vector3 = frame * corner
		_check(point.length() < 62.0, "Building extends onto the hills")
		outline.append(Vector2(point.x, point.z))
	return outline
