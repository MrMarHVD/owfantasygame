extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/rock_strata.gd

const Vegetation := preload("res://scripts/world/vegetation.gd")
const FLAKE := "rock_stone_b"
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		_failures += 1
		if _failures <= 3:
			push_error(reason)


func _run() -> void:
	var world := preload("res://scenes/world/world.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	var vegetation := Vegetation.new()
	vegetation.world_path = world.get_path()
	root.add_child(vegetation)
	vegetation.set_process(false)
	var mesh: Mesh = vegetation._library.rocks[FLAKE].mesh
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	_check(indices.size() <= 180 * 3 and mesh.get_surface_count() == 1, "Scree budget exceeded")
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var normal := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
		_check(normal.dot(normals[a] + normals[b] + normals[c]) > 0, "Missing or inverted facet")

	var origin := Vector3(-32, 0, -32)
	var sampler := Vegetation.ScatterGround.new(origin)
	var flakes := 0
	var ledges := 0
	for i in 12:
		var seed_value := WorldGen.chunk_seed(Vector2i(i, 0), Vegetation.SALT_ROCKS)
		var group := {}
		vegetation._fractures(group, origin, Vector3.ZERO, 1.9, seed_value, sampler)
		var repeat := {}
		vegetation._fractures(repeat, origin, Vector3.ZERO, 1.9, seed_value, sampler)
		_check(group == repeat, "Unstable fracture layout")
		for placement: Transform3D in group[FLAKE]:
			var size: float = placement.basis.get_scale().x * vegetation._rock_info[FLAKE].radius
			_check(size < Vegetation.LARGE_ROCK_RADIUS, "Uncollidable boulder")
			ledges += int(size > 0.25)
			flakes += int(size < 0.19)
			var low := INF
			var high := -INF
			for vertex in vertices:
				var p := origin + placement * vertex
				var depth := p.y - sampler.get_height(p.x, p.z)
				low = minf(low, depth)
				high = maxf(high, depth)
			_check(low < 0 and high > 0, "Floating or buried flake")
	_check(ledges > 0 and flakes > 0, "Missing size variation")
	print("Rock strata: ", ledges, " ledges, ", flakes, " flakes, ", _failures, " errors")
	quit(int(_failures > 0))
