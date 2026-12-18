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
	if failures:
		push_error("%d treads have missing or overlapping faces" % failures)
	else:
		print("City tread surfaces passed on both flights and both storeys")
	quit(int(failures > 0))


func _coverage(mesh: CityMesh, point: Vector3) -> int:
	var hits := 0
	var span := Vector3.UP * 0.001
	for i in range(0, mesh.indices.size(), 3):
		var a := mesh.vertices[mesh.indices[i]]
		var b := mesh.vertices[mesh.indices[i + 1]]
		var c := mesh.vertices[mesh.indices[i + 2]]
		if Geometry3D.segment_intersects_triangle(point + span, point - span, a, b, c) != null:
			hits += 1
	return hits
