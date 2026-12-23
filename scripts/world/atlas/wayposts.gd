extends Node3D
## The nameboards face the path and carry identical lettering on the reverse.
## Ferry distances and compass bearings come from the departure points.

const Joinery := preload("res://scripts/city/city_joinery.gd")
const COMPASS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const NAME_HEIGHT := 1.87
const ROW_SPACING := .211
const PANEL_DEPTH := .17

var positions: Dictionary[String, Vector2] = {}
var _face := SystemFont.new()
var _finish := HighroadTown.create_finish()


func configure(stops: Dictionary[String, Vector2], ferries: Dictionary[String, Array],
		_player: CharacterBody3D) -> void:
	_face.font_names = PackedStringArray(["Baskerville", "Georgia", "Liberation Serif", "DejaVu Serif"])
	_face.font_weight = 700
	_face.fallbacks = [ThemeDB.fallback_font]
	for title in stops:
		var stop := stops[title]
		var point := _verge(stop)
		positions[title] = point
		var routes := PackedStringArray()
		for destination: String in ferries.get(title, []):
			var delta := stops[destination] - stop
			var heading := roundi(Vector2.UP.angle_to(delta) * 8.0 / TAU)
			routes.append("%s   ·   %s   ·   %d m" % [COMPASS[posmod(heading, 8)], destination, roundi(delta.length())])
		_build(point, stop, title, routes)


## Prefer a level shoulder on dry ground. Keep the whole board clear of the
## lane, including where two routes fork or a stop lies on a bend.
static func _verge(stop: Vector2) -> Vector2:
	var roads: RefCounted = WorldGen.atlas.get(&"roads")
	var base := WorldGen.get_height(stop.x, stop.y)
	var best := INF
	var point := stop
	for i in 32:
		var at := stop + Vector2.from_angle(i * TAU / 32.0) * 3.5
		var y := WorldGen.get_height(at.x, at.y)
		if y <= WorldGen.SEA_LEVEL + .18:
			continue
		var score := absf(y - base) + 3.0 * (1.0 - WorldGen.get_normal(at.x, at.y).y)
		if roads:
			var distance: float = roads.distance_to(at)
			score += 8.0 * maxf(0.0, 2.8 - distance)
		if score < best:
			best = score
			point = at
	return point


func _build(point: Vector2, stop: Vector2, title: String, routes: PackedStringArray) -> void:
	var m := CityMesh.new()
	var origin := Vector3(point.x, WorldGen.get_height(point.x, point.y), point.y)
	var rng := RandomNumberGenerator.new()
	rng.seed = WorldGen.chunk_seed(WorldGen.chunk_coord_for(origin), 1782)
	var width := clampf(.55 + .082 * title.length(), 1.26, 1.93)
	var ferry := not routes.is_empty()
	_upright(m, rng)
	_board(m, NAME_HEIGHT, width, .327, &"walnut")
	for i in routes.size():
		_board(m, _row(i), 1.58, .193, &"blue")
	_crest(m, ferry)
	var post := m.instantiate(self, title.validate_node_name(), _finish)
	var facing := stop - point
	post.position = origin
	post.rotation.y = atan2(facing.x, facing.y)
	post.visibility_range_end = 150
	post.visibility_range_end_margin = 8
	for side: int in [-1, 1]:
		_letter(post, side, title, NAME_HEIGHT, width - .28, .172)
		for i in routes.size():
			_letter(post, side, routes[i], _row(i), 1.33, .114)


static func _row(i: int) -> float:
	return NAME_HEIGHT - .293 - ROW_SPACING * i


func _letter(post: Node3D, side: int, text: String, y: float, max_width: float, height: float) -> void:
	const SIZE := 96
	var label := Label3D.new()
	label.font = _face
	label.font_size = SIZE
	label.pixel_size = minf(height / SIZE, max_width / _face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, SIZE).x)
	label.text = text
	label.modulate = Color("ffe6af")
	label.outline_modulate = Color("271b12")
	label.outline_size = 4
	label.shaded = true
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.visibility_range_end = 38
	label.position = Vector3(0, y, side * (PANEL_DEPTH + .003))
	if side < 0:
		label.rotation.y = PI
	post.add_child(label)


## A mortised post in a hewn socket, with a rain cap and hammered bands.
static func _upright(m: CityMesh, rng: RandomNumberGenerator) -> void:
	m.lathe(Vector3.ZERO, [Vector2(.246, -.37), Vector2(.214, .132), Vector2(.179, .174),
			Vector2(.172, .28), Vector2(.158, .297), Vector2(.094, .297)], &"cobble_dark", 8)
	m.cylinder(Vector3.UP * .265, Vector3.UP * 2.22, .121, .114, &"oak", 10)
	for y: float in [.33, .77, 2.081]:
		m.lathe(Vector3.UP * y, [Vector2(.1, -.042), Vector2(.124, -.042),
				Vector2(.129, -.035), Vector2(.129, .031), Vector2(.121, .042),
				Vector2(.104, .042)], &"iron", 10)
		for i in 5:
			var out := Vector3.BACK.rotated(Vector3.UP, TAU * i / 5.0)
			m.cylinder(Vector3.UP * y + out * .113, Vector3.UP * y + out * .138, .016, .011, &"gold", 6)
	m.lathe(Vector3.UP * 2.175, [Vector2(.104, 0), Vector2(.202, 0), Vector2(.207, .022),
			Vector2(.195, .035), Vector2(.104, .104), Vector2(.052, .139), Vector2(.046, .17),
			Vector2(0, .242)], &"iron", 10, {2: &"gold", 5: &"gold"})
	m.collider(Vector3.UP * 1.19, Vector3(.23, 2.38, .23))
	for i in 9:
		var at := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 9.0) * rng.randf_range(.19, .285)
		var rad := rng.randf_range(.04, .094)
		m.ball(at, Vector3(rad, rad * .83, rad * 1.1), &"slate" if i % 3 else &"mortar", 6, 4)


## Mount the two planks back-to-back. The straps at either end bind the
## vulnerable end grain, with studs proud of the iron and a fine gilt rule.
static func _board(m: CityMesh, y: float, width: float, h: float, wood: StringName) -> void:
	var size := Vector3(width, h, .066)
	var half := width * .5
	for side: int in [-1, 1]:
		var center := Vector3(0, y, side * (PANEL_DEPTH - size.z * .5))
		Joinery.board(m, center, size, wood, .014)
		m.collider(center, size)
		for sign_x: int in [-1, 1]:
			var strap := Vector3(sign_x * (half - .071), y, side * PANEL_DEPTH)
			Joinery.board(m, strap, Vector3(.044, h - .01, .012), &"iron", .004)
			for sign_y: int in [-1, 1]:
				var stud := strap + Vector3.UP * sign_y * (h * .5 - .047)
				m.cylinder(stud, stud + Vector3.BACK * side * .016, .014, .009, &"gold", 7)
			var rule := Vector3(0, y + sign_x * (h * .5 - .029), side * PANEL_DEPTH)
			m.box(rule, Vector3(width - .18, .006, .004), &"gold")


## A gilt sail and clinker hull distinguish ferries even at a distance.
## On inland trails the same roundel carries the map's four-point compass.
static func _crest(m: CityMesh, ferry: bool) -> void:
	for side: int in [-1, 1]:
		m.frame = Transform3D(Basis(Vector3.UP, PI if side < 0 else 0.0), Vector3(0, 2.15, side * .169))
		m.cylinder(Vector3.FORWARD * .055, Vector3.ZERO, .163, .158, &"iron", 20)
		m.cylinder(Vector3.ZERO, Vector3.BACK * .01, .152, .145, &"gold", 20)
		m.cylinder(Vector3.BACK * .01, Vector3.BACK * .014, .134, .133, &"blue" if ferry else &"walnut", 20)
		m.frame.origin.z += side * .016
		if ferry:
			m.box(Vector3(0, .025, 0), Vector3(.009, .155, .009), &"gold")
			m.tri(Vector3(-.012, .096, 0), Vector3(-.09, -.02, 0), Vector3(-.012, -.02, 0), &"gold")
			m.tri(Vector3(.012, .073, 0), Vector3(.012, -.02, 0), Vector3(.077, -.02, 0), &"trim")
			m.quad(Vector3(-.104, -.036, 0), Vector3(-.06, -.081, 0), Vector3(.055, -.081, 0),
					Vector3(.103, -.036, 0), &"gold")
		else:
			for i in 4:
				var axis := Vector3.UP.rotated(Vector3.BACK, i * PI * .5)
				var edge := axis.rotated(Vector3.BACK, PI * .5)
				m.quad(axis * .118, (axis + edge) * .025, Vector3.ZERO, (axis - edge) * .025, &"gold")
	m.frame = Transform3D.IDENTITY
