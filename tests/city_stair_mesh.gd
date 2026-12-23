extends SceneTree
## godot --headless --path . -s res://tests/city_stair_mesh.gd
## Collision uses smooth ramps, so probe the rendered triangles independently.

const SPAN := CityStair.WIDTH * 0.5
const RISE := CityStair.HALF / CityStair.STEPS
# Stay away from tread edges, the rail and the triangles' shared diagonal.
const SAMPLES := [Vector2(0.23, 0.39), Vector2(0.51, 0.73), Vector2(0.82, 0.27)]


func _initialize() -> void:
	var mesh := CityMesh.new()
	var lot := {"width": 8.0, "depth": 7.0, "seed": 7301, "floors": 3}
	CityStair.build(mesh, lot)
	var left: float = lot.width * 0.5 - 0.25 - CityStair.WIDTH
	var failures := 0
	for flight: int in (lot.floors - 1) * 2:
		var returning := flight % 2 == 1
		var start := CityStair.TURN if returning else CityStair.FRONT
		var end := CityStair.FRONT if returning else CityStair.TURN
		var x := left + (SPAN if returning else 0.0)
		for step in CityStair.STEPS:
			var y := flight * CityStair.HALF + (step + 1) * RISE
			for sample: Vector2 in SAMPLES:
				var z := lerpf(start, end, (step + sample.y) / CityStair.STEPS)
				var count := _coverage(mesh, Vector3(x + sample.x * SPAN, y, z))
				if count != 1:
					if failures == 0:
						push_error("Flight %d tread %d has %d surfaces at %s" % [flight, step, count, sample])
					failures += 1
					break
	for mirrored in [false, true]:
		for floors in [2, 3]:
			if not _landing_clear(mirrored, floors):
				failures += 1
	if failures:
		push_error("%d stair surface checks failed" % failures)
	else:
		print("City treads and enclosed half-landings passed in both orientations")
	quit(int(failures > 0))


## The landing must stay concealed behind the plaster in the adjacent room.
## Each exterior probe must hit just the wall, even at the return corner.
func _landing_clear(mirrored: bool, floors: int) -> bool:
	var mesh := CityMesh.new()
	var lot := {"width": 7.0 if mirrored else 9.2, "depth": 6.1 if mirrored else 8.9,
			"seed": 47, "floors": floors, "style": 1 if mirrored else 0,
			"frame": Transform3D(Basis(Vector3.UP, 0.87), Vector3(-36, 0, 52))}
	var frame := CityInterior.floor_frame(lot, 0)
	mesh.frame = frame
	CityStair.build(mesh, lot)
	var left: float = lot.width * 0.5 - 0.25 - CityStair.WIDTH
	for level in range(1, floors):
		var top := level * CityStair.HEIGHT - CityStair.HALF
		var y := top - CityStair.SLAB * 0.41
		for depth: float in [0.47, 1.18, 0.031]:
			var side := Vector3(left, y, CityStair.BACK + depth)
			var back := Vector3(left + depth, y, CityStair.BACK)
			if _coverage(mesh, frame * side, frame.basis.x * 0.002) != 1 \
					or _coverage(mesh, frame * back, frame.basis.z * 0.002) != 1:
				push_error("Half-landing breaks through the partition on level %d at %.3f m" % [level, depth])
				return false
		for x: float in [left + 0.39, left + SPAN + 0.42]:
			var landing := Vector3(x, top, CityStair.BACK + 0.68)
			if _coverage(mesh, frame * landing) != 1:
				push_error("Missing or overlapping half-landing on level %d" % level)
				return false
	return true


func _coverage(mesh: CityMesh, point: Vector3, span := Vector3.UP * 0.001) -> int:
	var hits := 0
	for i in range(0, mesh.indices.size(), 3):
		var a := mesh.vertices[mesh.indices[i]]
		var b := mesh.vertices[mesh.indices[i + 1]]
		var c := mesh.vertices[mesh.indices[i + 2]]
		if Geometry3D.segment_intersects_triangle(point + span, point - span, a, b, c) != null:
			hits += 1
	return hits
