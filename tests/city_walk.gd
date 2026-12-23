extends SceneTree
## godot --headless --path . -s res://tests/city_walk.gd -- 7301
## Check the assembled district with a standing player's capsule. All queries
## use the actual static bodies, including door leaves and furniture.

const STOREY := 3.35
const HALL := -1.13
const STATIC := 1 | 2

var _space: PhysicsDirectSpaceState3D
var _body := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _failed := false
var _house: int
var _frame: Transform3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var city := City.new()
	root.add_child(city)
	city.generate(City.DEFAULT_SEED if args.is_empty() else int(args[0]))
	_check(city.has_node("Ground") and city.has_node("Gardens"), "Missing standalone city surroundings")
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.30
	capsule.height = 1.80
	_body.shape = capsule
	_body.collision_mask = STATIC
	_ray.collision_mask = STATIC
	await physics_frame
	await physics_frame
	_space = city.get_world_3d().direct_space_state
	var houses: Array = city.plan.houses
	for i in houses.size():
		_house = i
		var lot: Dictionary = houses[i]
		_frame = lot.frame
		var entry := Vector3(lot.width * (-0.31 if lot.style % 2 == 0 else 0.31), 1.1, 0)
		_check(_blocked(entry), "No closed door")
		_check(_blocked(Vector3(0, 1.1, -0.1)), "Missing front wall")
		_check(_blocked(Vector3(0, 1.1, -lot.depth + 0.1)), "Missing rear wall")
	var doors := 0
	for node in city.find_children("*", "", true, false):
		if node is CityDoorway:
			node.set_open(true, true)
			doors += 1
	_check(doors > 0 and doors == houses.size(), "Expected one doorway per house")
	await physics_frame
	await physics_frame
	for i in houses.size():
		_house = i
		_walk(houses[i])
	if not _failed:
		print("City entry, rooms and stairs passed for %d houses, seed %d" % [doors, city.plan.seed])
	quit(int(_failed))


func _blocked(center: Vector3) -> bool:
	_body.transform = Transform3D(Basis.IDENTITY, _frame * center)
	return not _space.intersect_shape(_body, 1).is_empty()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		push_error("House %d: %s" % [_house, detail])
		_failed = true


## Mirror only the route. Physics queries always use a unit, upright capsule.
func _walk(lot: Dictionary) -> void:
	_frame = lot.frame
	if lot.style % 2 == 1:
		_frame.basis.x *= -1.0
	var left: float = -lot.width * 0.5 + 0.25
	var door: float = -lot.width * 0.31
	var aisle := left + 1.5
	var y := 0.04
	_segment(Vector3(door, y, 1.45), Vector3(door, y, HALL))
	for level in lot.floors:
		var start := door if level == 0 else -left - 0.625
		var entrance := aisle if level == 0 else left + 1.83
		var hall := Vector3(entrance, y, HALL)
		_segment(Vector3(start, y, HALL), hall)
		var inside: float = -lot.depth + 0.90 if level == 0 else -2.80
		_segment(hall, Vector3(entrance, y, inside))
		var back: float = 0.40 - lot.depth
		if level == 0:
			_furnished(left + 0.15, left + 1.0, back, y)
			_furnished(left + 2.0, -left - 2.65, back, y)
		else:
			_furnished(left + 0.15, -left - 2.65, back, y)
		if level + 1 < lot.floors:
			_stairs(hall, -left - 2.5)
		y += STOREY


## A low box inset from the walls must find tangible furnishings.
func _furnished(left: float, right: float, back: float, y: float) -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(right - left, 0.5, -2.3 - back)
	query.shape = box
	query.collision_mask = STATIC
	var center := _frame * Vector3((left + right) * 0.5, y + 0.4, (back - 2.3) * 0.5)
	query.transform = Transform3D(Basis.looking_at(-_frame.basis.z), center)
	_check(not _space.intersect_shape(query, 1).is_empty(), "No furniture near %s" % query.transform.origin)


func _stairs(hall: Vector3, edge: float) -> void:
	var up := Vector3(edge + 0.625, hall.y, -1.95)
	var turn := Vector3(up.x, up.y + STOREY * 0.5, -4.51)
	var landing := Vector3(turn.x, turn.y, -5.14)
	var across := Vector3.RIGHT * 1.25
	var top := up + across + Vector3.UP * STOREY
	_segment(hall, Vector3(up.x, hall.y, HALL))
	_segment(Vector3(up.x, hall.y, HALL), up)
	_segment(up, turn)
	_segment(turn, landing)
	_segment(landing, landing + across)
	_segment(landing + across, turn + across)
	_segment(turn + across, top)
	_segment(top, Vector3(top.x, top.y, HALL))


func _segment(a: Vector3, b: Vector3) -> void:
	var steps := maxi(1, ceili(a.distance_to(b) / 0.15))
	# Probe interval centres to avoid hitting a shared slab edge exactly.
	for i in steps:
		var feet := a.lerp(b, (i + 0.5) / steps)
		_ray.from = _frame * (feet + Vector3.UP * 0.32)
		_ray.to = _frame * (feet - Vector3.UP * 0.15)
		var hit := _space.intersect_ray(_ray)
		if hit.is_empty() or hit.normal.y < cos(deg_to_rad(50.0)):
			_check(false, "Missing walkable surface at %s" % feet)
			return
		# A rounded foot rides up to 6 cm above a sloped stair collider.
		if _blocked(feet + Vector3.UP * 0.99):
			_check(false, "Blocked capsule at %s" % feet)
			return
