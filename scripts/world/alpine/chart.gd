extends "res://scripts/ui/map/map_atlas.gd"
## North-up relief from the same river, ridge and placement surveys as the
## walking terrain. Unloaded valleys need no geometry to reveal their arches.

const KEY := {"Meadow": MEADOW, "Evergreens": FOREST, "Highland": HIGHLAND, "River": LAKE}
const Valley := preload("res://scripts/world/alpine/valley.gd")
const Stone := preload("res://scripts/world/alpine/stone.gd")
const Pine := preload("res://scripts/world/alpine/pine.gd")
const INK := preload("res://assets/textures/map/ink.png")
const MAX_UNITS := {
	&"arch": 8.0, &"peak": 8.0, &"rapids": 3.0, &"spires": 1.8,
	&"pine": .7, &"boulder": .14, &"flower": .12,
}
var _home: Valley
var _stands: Dictionary[Vector2i, PackedVector4Array] = {}


func _init(land := Valley.new()) -> void:
	has_caves = false
	has_ruins = false
	_home = land
	# Partition resident trees like the streamed stands so a minimap
	# refresh never needs to scan the entire starting valley.
	for tree in land.tree_feet:
		var key := Valley.tile_at(tree.x, tree.z)
		if not _stands.has(key):
			_stands[key] = PackedVector4Array()
		_stands[key].append(tree)
	landmarks.append(Survey.Site.new(&"arch", Stone.ARCH_SITE, "Stone Window"))
	for z: float in [-83, -36]:
		landmarks.append(Survey.Site.new(&"rapids", Vector2(land.river_x(z), z),
				"Upper Rapids" if z == -83 else "Lower Rapids"))
	landmarks.append(Survey.Site.new(&"pine", Pine.SITE, "Lookout Pine"))
	# The two dense colonies in Flowers._lookout and Flowers._banks.
	landmarks.append(Survey.Site.new(&"flower", Vector2(-36.42, 63.61), "Lupines"))
	landmarks.append(Survey.Site.new(&"flower", Vector2(land.river_x(0) - land.width(0) - 3.26, -2.4)))
	for summit: Vector4 in Valley.Peaks.SUMMITS:
		landmarks.append(Relief.crest(land, Vector2(summit.x, summit.y)))
	_outcrops(land, landmarks)


## Register only broad rock contacts. A group of adjacent pinnacles is
## represented by a single surveyed point when viewed at valley scale.
static func _outcrops(land: Valley, sites: Array[Survey.Site]) -> void:
	for foot in land.rock_feet:
		if foot.w >= 1.3:
			var p := Vector2(foot.x, foot.z)
			var pinnacle := foot.w > 4.0 and p.distance_to(Stone.ARCH_SITE) < 65
			sites.append(Survey.Site.new(&"spires" if pinnacle else &"boulder", p))


func visible_sites() -> Array[Survey.Site]:
	var candidates := super()
	if not view_bounds.has_area():
		return []
	if view_units <= MAX_UNITS[&"boulder"]:
		for key: Vector2i in _home.neighbours:
			if view_bounds.intersects(Rect2(Valley.bounds(key)).grow(15)):
				_outcrops(_home.neighbours[key], candidates)
	var result: Array[Survey.Site] = []
	var gap := maxf(view_units * 84, 2.0)
	for mark in candidates:
		if not view_bounds.has_point(mark.position) or view_units > MAX_UNITS[mark.kind]:
			continue
		var clear := true
		for other in result:
			if mark.position.distance_squared_to(other.position) < gap * gap:
				clear = false
				break
		if clear:
			result.append(mark)
	return result


func legend_kinds() -> Array[StringName]:
	var kinds: Array[StringName] = []
	for mark in visible_sites():
		if not kinds.has(mark.kind):
			kinds.append(mark.kind)
	return kinds


## The placement index is changed only on the main thread. Stamp the
## engraved trees here so streamed trunks never persist in cached tiles.
func draw(control: Control, rect: Rect2, center: Vector2, span: Vector2, units: float) -> void:
	super(control, rect, center, span, units)
	if units > 1.0:
		return
	var bounds := Rect2(center - span * .5, span)
	var cells := {}
	for key in _stands:
		if bounds.intersects(Rect2(Valley.bounds(key))):
			_trees(control, rect, bounds, units, cells, _stands[key])
	for key: Vector2i in _home.neighbours:
		if bounds.intersects(Rect2(Valley.bounds(key))):
			_trees(control, rect, bounds, units, cells, _home.neighbours[key].tree_feet)


func _trees(control: Control, rect: Rect2, bounds: Rect2, units: float,
		cells: Dictionary, feet: PackedVector4Array) -> void:
	for i in feet.size():
		var tree := feet[i]
		var point := Vector2(tree.x, tree.z)
		if not bounds.has_point(point):
			continue
		var cell := Vector2i((point / (units * 14)).floor())
		if cells.has(cell):
			continue
		cells[cell] = true
		var pos := rect.position + (point - bounds.position) / units
		var frame := Vector2i(i % 8, int(tree.w > .25))
		var src := Rect2i(Tile.TREE_ORIGIN + frame * Tile.TREE_SIZE, Tile.TREE_SIZE)
		control.draw_texture_rect_region(INK, Rect2(pos - Vector2(8, 20), Tile.TREE_SIZE), src)


func _new_tile() -> SurveyedTile:
	return Relief.new()


class Relief extends SurveyedTile:
	func paint(key: Vector3i) -> void:
		var land := Valley.new()
		var step := sample_step(key.z)
		var origin := Vector2(key.x, key.y) * SIZE * step
		if step <= 8:
			_survey(land, Rect2(origin, Vector2.ONE * SIZE * step))
		image = Image.create_empty(EDGE, EDGE, false, Image.FORMAT_RGB8)
		var north := PackedFloat32Array()
		north.resize(EDGE)
		var grain := FastNoiseLite.new()
		grain.seed = land.seed
		grain.frequency = .18 / step
		grain.fractal_octaves = 2
		for row in EDGE:
			var z := origin.y + (row - .5) * step
			var west := 0.0
			var lane := Valley.basin(origin.x - step * .5)
			var river := land.river_x(z, lane)
			var radius := land.width(z, lane)
			for column in EDGE:
				var x := origin.x + (column - .5) * step
				if lane != Valley.basin(x):
					lane = Valley.basin(x)
					river = land.river_x(z, lane)
					radius = land.width(z, lane)
				var height := land.height(x, z)
				var bank := absf(x - river) - radius
				var color := LAKE.lerp(SHOAL, smoothstep(-3.0, 0.0, bank))
				var shade := grain.get_noise_2d(x, z) * .095
				if bank > -step:
					var rise := (height * 2 - north[column] - west) / step if row and column else 0.0
					var light := rise / (1.0 + absf(rise) * 3.2)
					var altitude := height - Valley.datum(z)
					var terrain := HIGHLAND.lerp(RIDGE, smoothstep(95, 155, altitude))
					if altitude < 110:
						var forest := MEADOW.lerp(FOREST, land.tree_cover(x, z))
						terrain = forest.lerp(terrain, smoothstep(48, 110, altitude))
					terrain = BEACH.lerp(terrain, smoothstep(0, 4, bank))
					if step <= 2:
						var contour := absf(fposmod(height + 2.5, 5) - 2.5)
						light -= .13 * (1 - smoothstep(0, minf(.24, step * .55), contour))
					color = color.lerp(terrain * (1.0 + light), smoothstep(-step, step, bank))
				image.set_pixel(column, row, color * (1.0 + shade))
				north[column] = height
				west = height

	## Erosion displaces the actual crest from its design coordinates.
	## The search radius sums to less than half a streamed cell, so the
	## same cell always owns the result, including at the finest scale.
	static func crest(land: Valley, peak: Vector2) -> Survey.Site:
		var elevation := land.height(peak.x, peak.y)
		for radius: float in [24, 12, 6, 3, 1, .5]:
			var base := peak
			for i in 8:
				var point := base + Vector2.from_angle(i * TAU / 8) * radius
				var h := land.height(point.x, point.y)
				if h > elevation:
					elevation = h
					peak = point
		return Survey.Site.new(&"peak", peak, "%d m" % roundi(elevation))

	## One owner per symbol, even when the chart and streaming grids cross.
	func _survey(land: Valley, area: Rect2) -> void:
		var start := Valley.tile_at(area.position.x, area.position.y)
		var end := Valley.tile_at(area.end.x, area.end.y)
		var rng := RandomNumberGenerator.new()
		for row in range(start.y, end.y + 1):
			for col in range(start.x, end.x + 1):
				var key := Vector2i(col, row)
				var center := Vector2(Valley.bounds(key).get_center())
				if Valley.HOME.has_point(center):
					continue
				var lane := Valley.basin(center.x)
				if col * Valley.SIZE.x == lane * Valley.DIVIDE:
					var drop := land.chute(row, lane)
					var z := (drop.x + drop.y) * .5
					_mark(area, &"rapids", Vector2(land.river_x(z, lane), z))
				else:
					var ridge := Stone.Ridge.new(land, key, rng)
					if ridge.arch:
						_mark(area, &"arch", center)
					elif ridge.count:
						_mark(area, &"spires", Vector2(ridge.first.x, ridge.first.z))
					# Survey the high divides beyond the original summit range.
					if center.x - lane * Valley.DIVIDE > Valley.DIVIDE * .4 and row % 2 == 0 \
							and area.grow(47).has_point(center) and land.height(center.x, center.y) - Valley.datum(center.y) > 175:
						var peak := crest(land, center)
						if area.has_point(peak.position):
							survey.sites.append(peak)

	func _mark(area: Rect2, kind: StringName, point: Vector2) -> void:
		if area.has_point(point):
			survey.sites.append(Survey.Site.new(kind, point))
