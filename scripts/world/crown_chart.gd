extends "res://scripts/ui/map/map_atlas.gd"
## The Crown Isle survey uses the same graded paths, shore and woodland as
## the walking terrain. Show the vaults in section under the three stands.

const Plan := preload("res://scripts/world/crown_plan.gd")
const Landing := preload("res://scripts/world/crown_landing.gd")
const Icons := preload("res://scripts/ui/map/landmark_icons.gd")
const EXTENT := Rect2(-Plan.HALF_X, -Plan.HALF_Z, Plan.HALF_X * 2, Plan.HALF_Z * 2)
const ROAD := Color("ffe2a3")
const SAND := Color("e3b671")
const KEY := {"Meadow": MEADOW, "Forest": FOREST, "Beach": BEACH, "Road": ROAD, "Sand": SAND}
const GATES := ["East", "Southeast", "South", "Southwest", "West", "Northwest", "North", "Northeast"]
const DISTRICTS := {
	"The Great Arena": Vector2.ZERO,
	"West Wood": Vector2(-682, 24),
	"East Meadow": Vector2(661, 88),
	"Crown Forest": Vector2(28, -531),
	"Crescent Beach": Vector2(413, 624),
}


func install(player: Node3D, _land: RefCounted) -> void:
	var display := player.get_node("Inventory/Map")
	has_caves = false
	has_ruins = false
	for i in 8:
		var portal := Vector2(384, 320) * Vector2.from_angle(i * TAU / 8)
		landmarks.append(Survey.Site.new(&"gate", portal, GATES[i] + " Gate"))
	landmarks.append(Survey.Site.new(&"peak", Vector2(-415, -491), "North Bluff"))
	display.configure(self, "Crown Isle", KEY, [.25, .5, 1.0, 2.0, 3.45], 1.0, 4)


func opening_center(_player: Vector2) -> Vector2:
	# Frame the coastline between the heading and the key.
	return Vector2(0, 139)


func _queue(region: Rect2i, spacing: int, center: Vector2) -> void:
	var area := region.intersection(_bounds(EXTENT, spacing))
	if area.has_area():
		super(area, spacing, center)


func draw(control: Control, rect: Rect2, center: Vector2, span: Vector2, units: float) -> void:
	control.draw_rect(rect, Tile.DEEP)
	super(control, rect, center, span, units)


## On the island view reserve the text for regions. Zooming in switches to
## the HUD's standard markers and leader lines naming individual portals.
func draw_labels(display: Control, frame: Rect2, player: Vector2) -> bool:
	var origin := frame.get_center() - view_bounds.get_center() / view_units
	var pier := origin + Vector2(0, Landing.SILL + 71) / view_units
	if frame.has_point(pier):
		_name(display, frame, player, pier + Vector2(-82 - 10 / view_units, 0), "South Pier", 19)
	if view_units <= 1.25:
		return false
	for site in landmarks:
		var point := origin + site.position / view_units
		if not frame.grow(-20).has_point(point) or point.y < 82 or point.y > 529:
			continue
		if point.distance_to(player) > 33:
			Icons.draw(display, site.kind, point, 21 if site.kind == &"gate" else 32)
		if site.kind == &"peak":
			_name(display, frame, player, point + Vector2(-98, 0), site.label, 21)
	for district: String in DISTRICTS:
		var point: Vector2 = origin + DISTRICTS[district] / view_units
		_name(display, frame, player, point, district, 22 if district == "The Great Arena" else 19)
	return true


static func _name(display: Control, frame: Rect2, player: Vector2, point: Vector2, label: String, size: int) -> void:
	var face: Font = display._font(true, label == "The Great Arena")
	var width := face.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var area := Rect2(point.x - width * .5, point.y - 14, width, 28)
	if area.grow(26).has_point(player):
		area.position.y += 43 if point.y >= player.y and point.y < 477 else -43
	if not frame.grow(-20).encloses(area) or area.position.y < 85 or area.end.y > 548:
		return
	if area.intersects(display.TITLE_AREA) or area.intersects(display.COMPASS_AREA):
		return
	var at := area.position + Vector2(0, 14 + size * .32)
	display.draw_string_outline(face, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color("23160fe9"))
	display.draw_string(face, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("fff5d9"))


func _new_tile() -> SurveyedTile:
	return Relief.new()


class Relief extends SurveyedTile:
	const INK := Color("463226")
	const STONE := Color("be976a")

	func paint(key: Vector3i) -> void:
		var step := sample_step(key.z)
		var origin := Vector2i(key.x, key.y) * SIZE - Vector2i.ONE
		var start := (Vector2(origin) + Vector2.ONE * .5) * step
		var trees := _woodland(origin, step) if step >= .5 and step <= 4 else null
		var grain := FastNoiseLite.new()
		grain.seed = 712379
		grain.frequency = .19 / step
		grain.fractal_octaves = 2
		image = Image.create_empty(EDGE, EDGE, false, Image.FORMAT_RGB8)
		var north := PackedFloat32Array()
		north.resize(EDGE)
		for row in EDGE:
			var z := start.y + row * step
			var west := 0.0
			for col in EDGE:
				var x := start.x + col * step
				var h := Plan.get_height(x, z)
				var shade := grain.get_noise_2d(x, z) * .11
				var color: Color
				if x * x / (431 * 431) + z * z / (367 * 367) <= 1.0:
					color = _arena(x, z, step)
				elif h < 0:
					color = _water(-h, false)
					shade *= 1.0 - smoothstep(9, 23, -h)
					# Fine soundings on the shelf and a broken surf line.
					if h > -21 and fposmod(-h, 5) < minf(.6, step * .25):
						shade += .15
				else:
					var rise := (2.0 * h - north[col] - west) / step if row and col else 0.0
					var tree := trees.get_pixel(col, row) if trees else Color.TRANSPARENT
					color = _landscape(x, z, h, rise, tree, step)
				if absf(x) <= 16 and z >= Landing.SILL and z <= Landing.SILL + 128:
					color = _pier(x, z - Landing.SILL, step, color)
				image.set_pixel(col, row, color * (1.0 + shade))
				west = h
				north[col] = h


	static func _landscape(x: float, z: float, h: float, rise: float, tree: Color, step: float) -> Color:
		var land := MEADOW.lerp(FOREST, Plan.canopy(x, z))
		land = land.lerp(HIGHLAND.lerp(RIDGE, smoothstep(98, 190, h)), smoothstep(65, 127, h))
		land = land.lerp(BEACH, Plan.beach(x, z))
		var shade := rise / (1.0 + absf(rise) * 3.0)
		if h > 24 and fposmod(h, 10) < minf(.8, step * .6):
			shade -= .17
		land = (land * (1.0 + shade)).lerp(tree, tree.a)
		# A dark edge separates pale tracks from meadow and sand alike.
		var path := Plan.path(x, z)
		var edge := smoothstep(.02, .28, path)
		if step >= 2 and step <= 4 and path < .28:
			# Keep a one-texel outline when the verge is narrower than
			# the island grid. Never expand the navigable path itself.
			var reach := step * .82
			var across := maxf(Plan.path(x - reach, z), Plan.path(x + reach, z))
			var along := maxf(Plan.path(x, z - reach), Plan.path(x, z + reach))
			edge = maxf(edge, maxf(across, along) * .87)
		land = land.lerp(INK, edge)
		return land.lerp(ROAD, smoothstep(.3, .73, path))


	## Ink trees at survey scale. The halo includes crowns rooted in
	## adjacent tiles, preserving the silhouettes across cache boundaries.
	static func _woodland(origin: Vector2i, step: float) -> Image:
		var marks := Image.create_empty(EDGE, EDGE, false, Image.FORMAT_RGBA8)
		var cells := _cells(Rect2i(origin, Vector2i.ONE * EDGE).grow(20), Vector2(9, 7))
		for z in range(cells.position.y, cells.end.y):
			for x in range(cells.position.x, cells.end.x):
				var bits := WorldGen.chunk_seed(Vector2i(x, z), 7252)
				var root := Vector2i(x * 9 + (bits & 7), z * 7 + ((bits >> 3) % 7))
				var p := (Vector2(root) + Vector2.ONE * .5) * step
				if Plan.canopy(p.x, p.y) <= ((bits >> 8) & 255) / 255.0:
					continue
				var frame := Vector2i((bits >> 17) & 7, int(step <= 2 and (bits & 65536) != 0))
				var source := Rect2i(TREE_ORIGIN + frame * TREE_SIZE, TREE_SIZE)
				marks.blend_rect(_ink, source, root - origin - Vector2i(8, 20))
		return marks


	static func _pier(x: float, z: float, step: float, sea: Color) -> Color:
		if absf(x) > 10:
			for berth: Vector2 in Landing.BERTHS:
				var d := (Vector2(x, z) - berth) / Vector2(2, 5.5)
				if d.length_squared() < 1:
					return INK if d.length_squared() > .58 else RIDGE
			return sea
		if minf(10 - absf(x), minf(z, 128 - z)) < maxf(.38, step * .7):
			return INK
		var spacing := .32 if step < .125 else 4.0
		return Color("ce9a5c") if fposmod(z, spacing) > spacing * .18 else Color("865531")


	## Use the ellipse parameter for aisles. Polar angles measured from
	## the origin would miss the four diagonal tunnels.
	static func _arena(x: float, z: float, step: float) -> Color:
		var r := Plan.offset(x, z)
		if r < 0:
			return SAND.darkened(.08) if r > -20 and fposmod(r, 6) < .9 else SAND
		if r > 128:
			if r > 175 - maxf(.45, step * .6):
				return INK
			return ROAD.darkened(.15) if absf(r - 166) < 1.8 or r < 133 else ROAD
		var angle := atan2(z / (192 + r), x / (256 + r))
		var axis := Vector2.from_angle(snappedf(angle, PI / 4))
		var cross := absf(axis.cross(Vector2(x, z) - axis * Vector2(256, 192)))
		if cross < 5 + step:
			return ROAD if cross < 5 else INK
		if r < 2 or r > 125 or absf(r - 108) < 1.4:
			return INK
		var aisle := absf(wrapf(angle, -PI / 48, PI / 48))
		if r > 108:
			return Color("903e29") if aisle < .017 else RIDGE
		var run := fposmod(r - 8, 36)
		if run > 28 or aisle < .0069:
			return RIDGE
		var pitch := .875 if step < .5 else 7.0
		return STONE.darkened(.36) if fposmod(run, pitch) < pitch * .28 else STONE
