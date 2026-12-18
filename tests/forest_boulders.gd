extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/forest_boulders.gd

const Vegetation := preload("res://scripts/world/vegetation.gd")

var _failed := false
var _vegetation := Vegetation.new()
var _vertices := {}
var _formations := 0
var _crossings := 0
var _boulders := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _run() -> void:
	var world := preload("res://scenes/world/world.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	_vegetation.world_path = NodePath("../World")
	root.add_child(_vegetation)
	_vegetation.set_process(false)
	for model in Vegetation.LARGE_ROCKS:
		var mesh: Mesh = _vegetation._library.rocks[model].mesh
		_vertices[model] = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var clearings := 0
	for x in range(-60, 61):
		for z in range(-60, 61):
			var coord := Vector2i(x, z)
			for centre in WorldGen.get_clearings(coord):
				clearings += 1
				_check_clearing(coord, centre)
	_check(_formations > clearings * 0.35 and _formations < clearings * 0.5, "Outcrop frequency")
	_check(_crossings > 0, "Sample includes formations straddling a seam")
	print("Outcrops in ", _formations, "/", clearings, " clearings, ", _boulders,
		" boulders, ", _crossings, " groups across chunk boundaries")
	quit(1 if _failed else 0)


func _check_clearing(owner: Vector2i, centre: Vector2) -> void:
	var chosen := Vegetation.clearing_has_boulders(centre)
	# Rebuild from the middle of a temporary chunk, so no rocks are clipped.
	var origin := Vector3(centre.x, 0.0, centre.y) - Vegetation.CHUNK_CENTER
	var group := {}
	if chosen:
		_formations += 1
		_vegetation._place_outcrop(group, origin, centre)
	var actual := {}
	var count := 0
	for x in range(-1, 2):
		for z in range(-1, 2):
			var coord := owner + Vector2i(x, z)
			var corner := WorldGen.chunk_origin(coord)
			var bounds := Rect2(Vector2(corner.x, corner.z), Vector2.ONE * WorldGen.CHUNK_SIZE)
			if not bounds.grow(6.0).has_point(centre):
				continue
			var rocks := _vegetation._place_rocks(coord, corner)
			actual[coord] = rocks
			for model in Vegetation.LARGE_ROCKS:
				for transform: Transform3D in rocks.get(model, []):
					var position := corner + transform.origin
					if Vector2(position.x, position.z).distance_to(centre) < 6.0:
						count += 1
	_check((count >= 1 and count <= 3) if chosen else count == 0, "Wrong boulder count at %s" % centre)
	var crosses := false
	for model in group:
		for transform: Transform3D in group[model]:
			transform.origin += origin
			var coord := WorldGen.chunk_coord_for(transform.origin)
			crosses = crosses or coord != owner
			var found := false
			for piece: Transform3D in actual[coord].get(model, []):
				piece.origin += WorldGen.chunk_origin(coord)
				if piece.origin.distance_to(transform.origin) < 0.001 and piece.basis.is_equal_approx(transform.basis):
					found = true
					break
			_check(found, "Missing %s at %s" % [model, transform.origin])
			if model in Vegetation.LARGE_ROCKS:
				_check_grounding(model, transform)
	_crossings += int(crosses)


func _check_grounding(model: String, placement: Transform3D) -> void:
	_boulders += 1
	var radius: float = _vegetation._rock_info[model].radius * placement.basis.get_scale().x
	_check(radius >= Vegetation.LARGE_ROCK_RADIUS, "Undersized outcrop loses collision")
	var vertices: PackedVector3Array = _vertices[model]
	var low := INF
	var high := -INF
	for i in range(0, vertices.size(), 20):
		var point := placement * vertices[i]
		var depth := point.y - WorldGen.get_height(point.x, point.z)
		low = minf(low, depth)
		high = maxf(high, depth)
	_check(low < -0.05 and high > 0.05, "Floating or buried %s at %s" % [model, placement.origin])
