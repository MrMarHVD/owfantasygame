extends "res://scripts/ui/map/map_atlas.gd"
## One geographic transform for the pen drawing, ground survey and live sites.
## The three-times drawing has a 167 px margin of sea on each side.

const Icons := preload("res://scripts/ui/map/landmark_icons.gd")
const Regions := preload("res://scripts/world/atlas/regions.gd")
const Itinerary := preload("res://scripts/world/atlas/itinerary.gd")
const LocalSites := preload("res://scripts/world/atlas/local_sites.gd")
const Roads := preload("res://scripts/world/atlas/roads.gd")
const SHEET := preload("res://assets/textures/map/world.webp")
const STEPS := [0.5, 1.0, 2.0, 4.0, 8.0, 16.0, 19.5]
const EXTENT := Rect2(-5000, -5000, 10000, 10000)
const MARGIN_METRES := 167.0 * Regions.METRES / 3.0
const KEY := {"Road": Color("ffe2a3"), "Ferry": Color("8cdde4")}
const ANGLES := {"Windscar Heath": -19, "Cinder Strand": -66, "Highlands": 66, "Meadows": 54, "Tarnmoor": -9}
var route: Itinerary
var posts: Dictionary[String, Vector2] = {}
var _local: LocalSites
var _player: CharacterBody3D
var _italic := SystemFont.new()
var _paths: Array[PackedVector2Array] = []
var _path_bounds: Array[Rect2] = []
var _town_labels: Dictionary[String, Rect2] = {}


static func town_position(label: String) -> Vector2:
	return Regions.world(Itinerary.TOWNS[label])


func install(player: CharacterBody3D, itinerary := Itinerary.new()) -> void:
	live_objects = true
	route = itinerary
	_player = player
	_italic.font_names = PackedStringArray(["Baskerville", "Georgia", "Liberation Serif", "DejaVu Serif"])
	_italic.font_italic = true
	if WorldGen.atlas:
		_paths = WorldGen.atlas.roads.paths
		for path in _paths:
			var area := Rect2(path[0], Vector2.ZERO)
			for p in path:
				area = area.expand(p)
			_path_bounds.append(area.grow(3.0))
	for label: String in Itinerary.TOWNS:
		landmarks.append(Survey.Site.new(StringName(label.to_lower()), route.stops[label], label))
	for label: String in Itinerary.LANDINGS:
		landmarks.append(Survey.Site.new(&"ferry", route.stops[label]))
	player.get_node("Inventory/Map").configure(self, "World map", KEY, STEPS, 1.0, STEPS.size() - 1)


func _ready() -> void:
	super()
	if _player.has_node("../World"):
		_local = LocalSites.new(_player)
		_local.changed.connect(changed.emit)


func visible_sites() -> Array[Survey.Site]:
	var sites: Array[Survey.Site] = []
	if view_units > 1.0:
		for site in landmarks:
			if site.kind == &"ferry" and view_units <= 8.0:
				sites.append(Survey.Site.new(site.kind, site.position, route.nearest(site.position)))
			else:
				sites.append(site)
	else:
		for label in posts:
			if view_bounds.has_point(posts[label]):
				var kind := &"ferry" if label in route.ferries else &"waypost"
				sites.append(Survey.Site.new(kind, posts[label], label))
		for lake in WorldGen.lakes_in_rect(view_bounds):
			if view_bounds.has_point(lake.center):
				sites.append(Survey.Site.new(&"pool", lake.center))
		if _local:
			sites.append_array(_local.visible_sites(view_bounds, view_units))
	return sites


func legend_kinds() -> Array[StringName]:
	var kinds: Array[StringName] = []
	if view_units <= 1.0:
		for site in visible_sites():
			if site.kind != &"ferry" and site.kind not in kinds:
				kinds.append(site.kind)
	return kinds


func opening_center(_player_position: Vector2) -> Vector2:
	return Vector2(0, 525)


func request(center: Vector2, span: Vector2, units: float) -> void:
	_town_labels.clear()
	tile_opacity = 1.0 - smoothstep(1.0, 3.6, units)
	if tile_opacity > 0:
		super(center, span, units)
		return
	# Keep the minimap resident and finish any active jobs while reading
	# the continent. Never queue terrain work for the illustrated view.
	view_units = units
	view_bounds = Rect2(center - span * .5, span)
	_pending.clear()
	_region = Rect2i()


## The local tiles already carry contours and grain. Two screen pixels
## per terrain sample keep the full screen responsive during continuous zoom.
func _grid(span: Vector2, units: float) -> int:
	return super(span, units * 2.0 if span.x / units > 200 else units)


func _queue(region: Rect2i, spacing: int, center: Vector2) -> void:
	var bounded := region.intersection(_bounds(EXTENT.grow(Tile.sample_step(spacing)), spacing))
	if bounded.has_area():
		super(bounded, spacing, center)


func draw(control: Control, rect: Rect2, center: Vector2, span: Vector2, units: float) -> void:
	control.draw_rect(rect, Color("253c51"))
	var view := Rect2(center - span * .5, span)
	_layer(control, rect, view, rect.size / span, EXTENT.grow(MARGIN_METRES), SHEET)
	if tile_opacity > 0:
		super(control, rect, center, span, units)
	_routes(control, rect.get_center(), center, units, view)


func _routes(control: Control, origin: Vector2, center: Vector2, units: float, view: Rect2) -> void:
	var width := maxf(1.25, Roads.HALF_WIDTH * 2.0 / units)
	for i in _paths.size():
		if not _path_bounds[i].intersects(view):
			continue
		var points := PackedVector2Array()
		for point in _paths[i]:
			points.append(origin + (point - center) / units)
		control.draw_polyline(points, Color("412a1fbf"), width + 1.6, true)
		control.draw_polyline(points, Color("ffe2a3cf"), width, true)
	for pair: Array in Itinerary.CROSSINGS:
		var a := route.stops[pair[0]]
		var b := route.stops[pair[1]]
		var cut := view.grow(1.0).intersects(Rect2(a, b - a).abs(), true)
		if not cut:
			continue
		var start := origin + (a - center) / units
		var end := origin + (b - center) / units
		control.draw_dashed_line(start, end, Color("8cdde4"), 1.7, maxf(4, 5.0 / units))


## A crest may be offset from its stop to make room for the player needle.
func stop_at(point: Vector2) -> String:
	for label in _town_labels:
		if _town_labels[label].has_point(point):
			return label
	return route.nearest(point)


func draw_labels(display: Control, frame: Rect2, player: Vector2) -> bool:
	_town_labels.clear()
	if view_units <= 1.0:
		return false
	var size_px := clampi(roundi(280 / view_units), 16, 27)
	var pixel_scale: float = display._scale_factor()
	var offset: Vector2 = display._offset()
	for stop: String in route.stops:
		if stop in Itinerary.TOWNS or (stop in Itinerary.LANDINGS and stop != "South Landing"):
			continue
		if stop == "Northern Pass" and view_units > 8.0:
			continue
		var pos := frame.get_center() + (route.stops[stop] - view_bounds.get_center()) / view_units
		if not frame.grow(-20).has_point(pos) or pos.y < 84 or pos.y > 566:
			continue
		if stop == "South Landing" and view_units <= 8.0:
			continue
		var text := "Deciduous" if stop == "South Landing" else stop
		var width := _italic.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		if pos.distance_to(player) < width * .5 + 18:
			pos.y += 31 if pos.y < player.y + 2 else -31
		display.draw_set_transform(offset + pos * pixel_scale, deg_to_rad(ANGLES.get(text, 0)), Vector2.ONE * pixel_scale)
		var baseline := Vector2(-width * .5, size_px * .32)
		display.draw_string_outline(_italic, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 4, Color("23160fe9"))
		display.draw_string(_italic, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color("fff5d9"))
	display.draw_set_transform(offset, 0.0, Vector2.ONE * pixel_scale)
	if view_units <= 8.0:
		return false
	# On the full plate, keep the silhouettes legible on the five
	# small islands. Show their sails on zoom, with crests at the towns here.
	for label: String in Itinerary.TOWNS:
		var pos := frame.get_center() + (route.stops[label] - view_bounds.get_center()) / view_units
		if not frame.grow(-18).has_point(pos) or pos.y < 74 or pos.y > 570:
			continue
		var direction := -1 if label in ["Gumuoros", "Amenge"] else 1
		if player.distance_to(pos) < 40:
			var away := pos + Vector2(direction * 43.0, 0)
			if away.distance_to(player) < 37:
				direction *= -1
				away = pos + Vector2(direction * 43.0, 0)
			display.draw_line(pos, away, Color("f5d796"), 1.3, true)
			pos = away
		Icons.draw(display, StringName(label.to_lower()), pos, 30)
		var face: Font = display._font(true, true)
		var width := face.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		var x: float = pos.x + 18 if direction == 1 else pos.x - 18 - width
		var corner := Vector2(minf(x, pos.x - 15), pos.y - 15)
		_town_labels[label] = Rect2(view_bounds.position + (corner - frame.position) * view_units,
				Vector2(width + 33, 30) * view_units)
		var at := Vector2(x, pos.y + 6)
		display.draw_string_outline(face, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, 5, Color("10100eee"))
		display.draw_string(face, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("ffe2a3"))
	return true


func _new_tile() -> SurveyedTile:
	return Relief.new()


class Relief extends SurveyedTile:
	func paint(key: Vector3i) -> void:
		var relief := Tile.new()
		relief.illustrate = false
		relief.paint(key)
		image = relief.image
