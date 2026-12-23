extends "res://scripts/ui/map/map_atlas.gd"
## The grove generators record only accepted placements. The map and HUD
## read these after generation, without a second scatter pass.

const Land := preload("res://scripts/world/groves/land.gd")
var land: Land
var _features: Array[Survey.Site] = []


func install(player: CharacterBody3D, terrain: RefCounted) -> void:
	land = terrain
	has_ruins = false
	has_caves = false
	var title := "Magic Forest" if land.magic else "Elderwood"
	var legend := {"Trail": MEADOW, "Woodland": FOREST, "Pool": LAKE}
	_survey()
	player.get_node("Inventory/Map").configure(self, title, legend, [0.10, 0.22, 0.40], .48)


func _survey() -> void:
	# The first few marks get priority when several features coincide.
	var trees: Array[Survey.Site] = []
	for i in land.veteran_count:
		var tree := land.tree_feet[i]
		var label := "Wisteria Gate" if land.magic and i == 0 else ""
		var point := Vector2(tree.x, tree.z)
		if point.length() <= Land.STUDY_RADIUS:
			trees.append(Survey.Site.new(&"wisteria" if land.magic else &"giant", point, label))
	if land.magic:
		if not trees.is_empty():
			_features.append(trees.pop_front())
		for point in land.fungi:
			_features.append(Survey.Site.new(&"fungi", point))
	for point in land.fallen_logs:
		_features.append(Survey.Site.new(&"timber", point, "" if land.magic else "Nurse Log"))
	_features.append_array(trees)
	for pool: Vector4 in land.pools:
		var point := Vector2(land.path_x(pool.y) + pool.x, pool.y)
		_features.append(Survey.Site.new(&"pool", point))
	if not land.magic:
		for point in land.fungi:
			_features.append(Survey.Site.new(&"fungi", point))
	for rock in land.rock_feet:
		_features.append(Survey.Site.new(&"boulder", Vector2(rock.x, rock.z)))
	for point in land.flowers:
		_features.append(Survey.Site.new(&"flower", point))


func request(center: Vector2, span: Vector2, metres_per_pixel: float) -> void:
	super(center, span, metres_per_pixel)
	landmarks.clear()
	var gap := lerpf(80, 119, smoothstep(.025, .18, view_units)) * view_units
	if span.x < 200 * view_units:
		gap = 32 * view_units
	for site in _features:
		if not view_bounds.has_point(site.position):
			continue
		if site.kind == &"flower" and metres_per_pixel > .043:
			continue
		if site.kind == &"fungi" and not land.magic and metres_per_pixel > .065:
			continue
		if site.kind == &"boulder" and metres_per_pixel > .14:
			continue
		if site.kind == &"pool" and metres_per_pixel > .22:
			continue
		var clear := true
		for other in landmarks:
			if other.position.distance_squared_to(site.position) < gap * gap:
				clear = false
				break
		if clear:
			landmarks.append(site)


func _new_tile() -> SurveyedTile:
	var relief := Relief.new()
	relief.land = land
	return relief


class Relief extends SurveyedTile:
	const OUTSIDE := Color("343830")
	static var _broadleaf := _crowns()
	var land: Land

	func paint(key: Vector3i) -> void:
		var step := sample_step(key.z)
		image = Image.create_empty(EDGE, EDGE, false, Image.FORMAT_RGB8)
		image.fill(OUTSIDE)
		var start := (Vector2(key.x, key.y) * SIZE - Vector2.ONE * .5) * step
		var nearest := Vector2.ZERO.clamp(start, start + Vector2.ONE * EDGE * step)
		if nearest.length() > Land.STUDY_RADIUS:
			return
		var trees := _tree_marks(start, step)
		for row in EDGE:
			var z := start.y + row * step
			var path_x := land.path_x(z)
			var previous := 0.0
			for col in EDGE:
				var x := start.x + col * step
				var radius := Vector2(x, z).length()
				if radius > Land.STUDY_RADIUS:
					continue
				var ground := land.surface(x, z, x - path_x)
				var color := MEADOW.lerp(FOREST, smoothstep(.83, 1.76, absf(x - path_x)))
				if land.blocked(x, z):
					color = color.darkened(.34)
				if ground.y > 0.0:
					color = SHOAL.lerp(LAKE, smoothstep(0, .22, ground.y))
				var shade := clampf((previous - ground.x) * .25 / step, -.24, .24) if col else 0.0
				var contour := absf(fposmod(ground.x + 1., 2.) - 1.)
				shade -= .12 * (1. - smoothstep(0., .08, contour))
				var mark := trees.get_pixel(col, row)
				color = color.lerp(mark, mark.a)
				if Land.STUDY_RADIUS - radius < step * 1.5:
					color = RIDGE
				image.set_pixel(col, row, color * (1.0 + shade))
				previous = ground.x

	## Use the world's engraved symbols, anchored to individual boles.
	## Include neighbours whose crowns extend across the tile boundary.
	func _tree_marks(start: Vector2, step: float) -> Image:
		var marks := Image.create_empty(EDGE, EDGE, false, Image.FORMAT_RGBA8)
		var area := Rect2(start, Vector2.ONE * EDGE * step).grow(20 * step)
		for i in range(land.veteran_count, land.tree_feet.size()):
			var tree := land.tree_feet[i]
			var point := Vector2(tree.x, tree.z)
			if not area.has_point(point) or point.length() > Land.STUDY_RADIUS:
				continue
			var root := Vector2i(((point - start) / step).round())
			var frame := Vector2i(i % 8, int(tree.w > .25))
			var fir := land.spruces.has(point)
			var origin := TREE_ORIGIN if fir else Vector2i.ZERO
			var src := Rect2i(origin + frame * TREE_SIZE, TREE_SIZE)
			marks.blend_rect(_ink if fir else _broadleaf, src, root - Vector2i(8, 20))
		return marks

	## Layer irregular, rim-lit crowns over the trunk and ground shadow
	## from the original ink plate. This leaves the firs to true conifers.
	static func _crowns() -> Image:
		var sheet := _ink.get_region(Rect2i(TREE_ORIGIN, TREE_SIZE * Vector2i(8, 2)))
		var rng := RandomNumberGenerator.new()
		rng.seed = 4614
		for row in 2:
			for variant in 8:
				var origin := Vector2i(variant, row) * TREE_SIZE
				var sunlit := Color("9da86a").lerp(Color("708e5e"), rng.randf())
				for y in 17:
					for x in 16:
						var p := Vector2(x - 7.5, y - 11. + row * 2.) / (1. + row * .23)
						var rim := minf(p.distance_to(Vector2(0, -2)), minf(
								p.distance_to(Vector2(-2.4, 1)), p.distance_to(Vector2(2.4, 1))))
						rim += rng.randf_range(-.52, .52)
						var shade := clampf(.5 - .12 * p.x - .07 * p.y + rng.randf_range(-.2, .2), 0., 1.)
						var fill := Color("2e4936").lerp(sunlit, shade)
						var ink := fill.lerp(Color("322e23"), smoothstep(2.1, 3., rim))
						ink.a = 1. - smoothstep(3., 3.8, rim)
						sheet.set_pixelv(origin + Vector2i(x, y), ink)
		return sheet
