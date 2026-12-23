extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/town_crater.gd
## Straddle the seam of four paving batches on the main street in both maps.

const HIT := Vector3(0, 0, 20)
const RADIUS := 3.4
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _run() -> void:
	await _district(true)
	await _district(false)
	if not _failed:
		print("Town and Highroad paving, overlap and crater collision passed")
	quit(int(_failed))


func _district(standalone: bool) -> void:
	var terrain := HighroadTerrain.new()
	if not standalone:
		root.add_child(terrain)
		terrain.build()
	var city := City.new()
	root.add_child(city)
	city.generate_plan(CityPlan.generate(City.DEFAULT_SEED), standalone)
	await physics_frame
	await physics_frame
	var streets := city._streets
	_check(streets.is_in_group(&"blast_terrain"), "Missing street handler")
	_check(not streets.excavate(HIT + Vector3.UP * 2, RADIUS), "Airburst tore paving")
	_check(not streets.excavate(HIT + Vector3.LEFT * 72, RADIUS), "Street hit outside town")
	var all := 0
	var before := {}
	for node in streets._tiles:
		_check(node.is_in_group(&"blast_managed"), "Generic cutter would run twice")
		before[node] = node.mesh
		all += streets._tiles[node].centers.size()
	var start := Time.get_ticks_usec()
	_check(WorldImpact._excavate(city, HIT, RADIUS) == &"stone", "Incorrect surface material")
	print("%s paving blast %.2f ms" % ["Town" if standalone else "Highroad", (Time.get_ticks_usec() - start) * .001])
	await physics_frame
	await physics_frame
	var remaining := 0
	var changed := 0
	for node in streets._tiles:
		if node.mesh != before[node]:
			changed += 1
		remaining += streets._tiles[node].centers.size()
		for p in streets._tiles[node].centers:
			_check(p.distance_to(Vector2(HIT.x, HIT.z)) >= RADIUS, "Floating paving")
	_check(changed == 4 and all - remaining > 50 and all - remaining < 500, "Wrong tiles lifted %s, %s" % [changed, all - remaining])
	var depth := _height(HIT)
	_check(absf(depth + RADIUS * .33) < .01, "Wrong depth %f" % depth)
	_check(is_zero_approx(_height(HIT + Vector3.BACK * 6)), "Blast extended past rim")
	var next := HIT + Vector3.BACK * 2
	next.y = _height(next)
	_check(streets.excavate(next, RADIUS), "Overlap missed")
	await physics_frame
	await physics_frame
	_check(is_equal_approx(_height(HIT), depth), "Changed original depth")
	_check(absf(_height(next) - depth) < .01, "Overlap collision missing")
	for z in range(-10, 15):
		for x in range(-10, 11):
			var y := _height(HIT + Vector3(x, 0, z) * .4)
			_check(y >= depth - .01 and y <= .01, "Hole in ground")
	city.free()
	terrain.free()


func _height(point: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(point + 3 * Vector3.UP, point - 4 * Vector3.UP, 1)
	return root.world_3d.direct_space_state.intersect_ray(ray).get("position", Vector3.INF).y
