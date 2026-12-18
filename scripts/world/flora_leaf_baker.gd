extends SceneTree
## Offline tool: composes leaf-cluster card textures (a twig carrying many
## leaves, with alpha) from the CC0 single-leaf scans in
## `assets/textures/vegetation/leaf_sources/`. The output PNGs are what the
## tree and bush leaf cards sample: `<name>.png` (colour + alpha) and
## `<name>_normal.png` (tangent-space normal map).
##
## Realism details baked in: leaves at true scale for the card size used by
## `TreeSpecies` (~5-12 cm), a soft drop shadow under each leaf (depth inside
## the cluster), and per-leaf normals with a random tilt plus edge curl so
## every leaf catches light differently instead of the card shading flat.
##
## Run from the project root:
##   godot --headless --path . --script res://scripts/world/flora_leaf_baker.gd

const SOURCE_DIR := "res://assets/textures/vegetation/leaf_sources/"
const OUTPUT_DIR := "res://assets/textures/vegetation/"
const CANVAS_SIZE := 1024

## Per output texture: source leaf set, direction from leaf base to tip in the
## source image, leaf length in output pixels, leaf count, and twig colour.
const CLUSTERS := [
	{"name": "leaf_cluster_oak", "source": "LeafSet016", "tip_dir": Vector2(0, -1),
		"leaf_length": 92.0, "leaf_count": 150, "twig_color": Color(0.30, 0.24, 0.17), "seed": 11},
	{"name": "leaf_cluster_ash", "source": "LeafSet022", "tip_dir": Vector2(0, -1),
		"leaf_length": 72.0, "leaf_count": 180, "twig_color": Color(0.33, 0.30, 0.22), "seed": 23},
	{"name": "leaf_cluster_birch", "source": "LeafSet024", "tip_dir": Vector2(0, -1),
		"leaf_length": 70.0, "leaf_count": 170, "twig_color": Color(0.26, 0.17, 0.12), "seed": 37},
	{"name": "leaf_cluster_shrub", "source": "LeafSet004", "tip_dir": Vector2(0, -1),
		"leaf_length": 82.0, "leaf_count": 140, "twig_color": Color(0.28, 0.24, 0.16), "seed": 41},
	{"name": "leaf_cluster_hazel", "source": "LeafSet026", "tip_dir": Vector2(1, 0),
		"leaf_length": 105.0, "leaf_count": 95, "twig_color": Color(0.30, 0.22, 0.15), "seed": 53},
	# Spruce sprays are drawn procedurally needle by needle (no scan has a
	# convincing spruce shoot; the old LeafSet019 card read as broad leaves).
	{"name": "leaf_cluster_conifer", "procedural": "spruce", "twig_color": Color(0.36, 0.22, 0.12), "seed": 67},
]

## Spruce spray: the card (about 0.8 m) holds a main shoot with a comb of
## side shoots narrowing toward the tip. Needles are ~1.5-2 cm (12-16 px).
const NEEDLE_COLOR_DARK := Color(0.17, 0.27, 0.16)
const NEEDLE_COLOR_LIGHT := Color(0.25, 0.36, 0.2)
const NEEDLE_COLOR_FRESH := Color(0.42, 0.55, 0.24)
const NEEDLE_SPACING := 2.4

## Offset (pixels) and strength of the drop shadow each leaf casts on the
## leaves and twigs already drawn beneath it.
const SHADOW_OFFSET := Vector2(5, 7)
const SHADOW_STRENGTH := 0.35


class LeafSprite:
	## Pixel bounds of one leaf in the source image.
	var rect: Rect2i


## Placement of one leaf on the canvas.
class LeafStamp:
	var sprite: LeafSprite
	## Direction from leaf base to tip in the source image.
	var source_tip_dir: Vector2
	var base_position: Vector2
	var direction: Vector2
	var length: float
	var brightness: float
	var mirror: bool
	## Whole-leaf normal tilt (canvas x/y components).
	var tilt: Vector2
	## How strongly the leaf halves fold/curl away from the midrib.
	var curl: float


func _init() -> void:
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=")
	for cluster: Dictionary in CLUSTERS:
		if only != "" and cluster["name"] != only:
			continue
		if cluster.has("procedural"):
			_bake_spruce_spray(cluster)
		else:
			_bake_cluster(cluster)
	quit()


## Draws a spruce shoot system needle by needle (colour + alpha and a
## per-needle cylindrical normal), base at the bottom centre of the card.
func _bake_spruce_spray(cluster: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = cluster["seed"]
	var canvas := Image.create(CANVAS_SIZE, CANVAS_SIZE, false, Image.FORMAT_RGBA8)
	var fill := NEEDLE_COLOR_DARK.lerp(NEEDLE_COLOR_LIGHT, 0.5)
	canvas.fill(Color(fill.r, fill.g, fill.b, 0.0))
	var normal_canvas := Image.create(CANVAS_SIZE, CANVAS_SIZE, false, Image.FORMAT_RGB8)
	normal_canvas.fill(Color(0.5, 0.5, 1.0))
	var twig_color: Color = cluster["twig_color"]

	# Main shoot, gently curved.
	var start := Vector2(CANVAS_SIZE * 0.5, CANVAS_SIZE - 6.0)
	var end := Vector2(CANVAS_SIZE * 0.5 + rng.randf_range(-40, 40), 40.0)
	var bend := Vector2(rng.randf_range(-50, 50), 0)
	var main_points := _curve_points(start, end, bend, 48)
	var shoots: Array[Dictionary] = []
	# Side shoots alternate left/right, long near the base, short at the tip.
	var side_count := 22
	for side_index in side_count:
		var t := lerpf(0.06, 0.93, (side_index + rng.randf_range(-0.2, 0.2)) / (side_count - 1))
		var point_index := int(t * (main_points.size() - 1))
		var origin := main_points[point_index]
		var tangent := _polyline_tangent(main_points, point_index)
		var side_sign := -1.0 if side_index % 2 == 0 else 1.0
		var direction := tangent.rotated(side_sign * rng.randf_range(0.75, 1.0))
		var length := lerpf(470.0, 110.0, t) * rng.randf_range(0.85, 1.1)
		var side_points := _curve_points(origin, origin + direction * length, direction.orthogonal() * side_sign * length * 0.08, 16)
		shoots.append({"points": side_points, "width": 4.0, "needle_scale": lerpf(1.0, 0.85, t)})
		# Short third-order shoots along the longer side shoots.
		if length > 180.0:
			var tertiary_count := int(length / 55.0)
			for tertiary_index in tertiary_count:
				var s := lerpf(0.25, 0.8, (tertiary_index + 0.5) / tertiary_count)
				var tertiary_origin := side_points[int(s * (side_points.size() - 1))]
				var tertiary_sign := -1.0 if tertiary_index % 2 == 0 else 1.0
				var tertiary_direction := direction.rotated(tertiary_sign * rng.randf_range(0.6, 0.9))
				var tertiary_length := length * (1.0 - s) * rng.randf_range(0.45, 0.65)
				shoots.append({"points": _curve_points(tertiary_origin, tertiary_origin + tertiary_direction * tertiary_length, Vector2.ZERO, 6),
					"width": 2.4, "needle_scale": 0.85})
	shoots.append({"points": main_points, "width": 7.0, "needle_scale": 1.1})

	for shoot: Dictionary in shoots:
		_draw_polyline(canvas, shoot["points"], shoot["width"], shoot["width"] * 0.5, twig_color)
	for shoot: Dictionary in shoots:
		_draw_needles(canvas, normal_canvas, rng, shoot["points"], shoot["needle_scale"])

	var output_path := ProjectSettings.globalize_path(OUTPUT_DIR + cluster["name"] + ".png")
	var error := canvas.save_png(output_path)
	var normal_path := ProjectSettings.globalize_path(OUTPUT_DIR + cluster["name"] + "_normal.png")
	var normal_error := normal_canvas.save_png(normal_path)
	print("baked ", output_path, " (procedural spruce, error ", error, "/", normal_error, ")")


func _curve_points(from: Vector2, to: Vector2, bend: Vector2, steps: int) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for step in steps + 1:
		var t := float(step) / steps
		points.append(from.lerp(to, t) + bend * sin(t * PI))
	return points


func _polyline_tangent(points: Array[Vector2], index: int) -> Vector2:
	var last := points.size() - 1
	return (points[mini(index + 1, last)] - points[maxi(index - 1, 0)]).normalized()


## Needles on both flanks of a shoot, angled forward, plus short ones lying
## over the shoot so the twig mostly hides. The last part of each shoot is
## this year's lighter growth.
func _draw_needles(canvas: Image, normal_canvas: Image, rng: RandomNumberGenerator, points: Array[Vector2], needle_scale: float) -> void:
	var total_length := 0.0
	for index in points.size() - 1:
		total_length += points[index].distance_to(points[index + 1])
	var needle_count := int(total_length / NEEDLE_SPACING)
	for needle_index in needle_count:
		var t := (needle_index + rng.randf()) / needle_count
		var point_index := mini(int(t * (points.size() - 1)), points.size() - 2)
		var local := t * (points.size() - 1) - point_index
		var base := points[point_index].lerp(points[point_index + 1], local)
		var tangent := _polyline_tangent(points, point_index)
		var freshness := smoothstep(0.84, 0.98, t) * 0.6
		var tip_shrink := lerpf(1.0, 0.6, smoothstep(0.85, 1.0, t))
		for side_sign: float in [-1.0, 1.0]:
			# Two ranks per flank (needles stand all round the shoot).
			for rank in 2:
				var angle := side_sign * rng.randf_range(0.55, 1.3)
				var direction := tangent.rotated(angle)
				var length := rng.randf_range(14.0, 21.0) * needle_scale * tip_shrink
				_draw_needle(canvas, normal_canvas, rng, base, direction, length, freshness)
		if rng.randf() < 0.6:
			var over_direction := tangent.rotated(rng.randf_range(-0.35, 0.35))
			_draw_needle(canvas, normal_canvas, rng, base, over_direction, rng.randf_range(8.0, 12.0) * needle_scale * tip_shrink, freshness)


## One needle: a tapered line, darker at the base, with a cylindrical normal.
func _draw_needle(canvas: Image, normal_canvas: Image, rng: RandomNumberGenerator, base: Vector2, direction: Vector2,
		length: float, freshness: float) -> void:
	var color := NEEDLE_COLOR_DARK.lerp(NEEDLE_COLOR_LIGHT, rng.randf())
	color = color.lerp(NEEDLE_COLOR_FRESH, freshness * rng.randf_range(0.6, 1.0))
	var side := direction.orthogonal()
	var tilt := rng.randf_range(-0.35, 0.35)
	var samples := int(ceil(length * 2.0))
	for sample in samples + 1:
		var s := float(sample) / samples
		var center := base + direction * length * s
		var radius := lerpf(1.15, 0.55, s)
		var shade := lerpf(0.72, 1.08, s)
		var reach := 2
		for y in range(int(center.y) - reach, int(center.y) + reach + 1):
			for x in range(int(center.x) - reach, int(center.x) + reach + 1):
				if x < 0 or y < 0 or x >= CANVAS_SIZE or y >= CANVAS_SIZE:
					continue
				var offset := Vector2(x + 0.5, y + 0.5) - center
				var distance := offset.length()
				var coverage := clampf(radius + 0.5 - distance, 0.0, 1.0)
				if coverage <= 0.0:
					continue
				var existing := canvas.get_pixel(x, y)
				var blended := existing.lerp(Color(color.r * shade, color.g * shade, color.b * shade), coverage)
				blended.a = maxf(existing.a, coverage)
				canvas.set_pixel(x, y, blended)
				var across := clampf(offset.dot(side) / maxf(radius, 0.5), -1.0, 1.0)
				var slope := side * across * 0.8 + direction * tilt
				var normal := Vector3(slope.x, slope.y, 1.0).normalized()
				var encoded := Color(normal.x * 0.5 + 0.5, -normal.y * 0.5 + 0.5, normal.z * 0.5 + 0.5)
				normal_canvas.set_pixel(x, y, normal_canvas.get_pixel(x, y).lerp(encoded, coverage))


func _bake_cluster(cluster: Dictionary) -> void:
	var color_image := Image.load_from_file(ProjectSettings.globalize_path(SOURCE_DIR + cluster["source"] + "_1K_Color.jpg"))
	var opacity_image := Image.load_from_file(ProjectSettings.globalize_path(SOURCE_DIR + cluster["source"] + "_1K_Opacity.jpg"))
	color_image.convert(Image.FORMAT_RGB8)
	opacity_image.convert(Image.FORMAT_L8)
	var sprites := _find_leaf_sprites(opacity_image)
	if sprites.is_empty():
		push_error("No leaves found in " + cluster["source"])
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = cluster["seed"]
	var average_color := _average_leaf_color(color_image, opacity_image)
	var canvas := Image.create(CANVAS_SIZE, CANVAS_SIZE, false, Image.FORMAT_RGBA8)
	# Transparent texels carry the average leaf colour so mipmaps do not bleed
	# a dark or white fringe into the card edges.
	canvas.fill(Color(average_color.r, average_color.g, average_color.b, 0.0))
	# Flat (0, 0, 1) normal everywhere until leaves are stamped.
	var normal_canvas := Image.create(CANVAS_SIZE, CANVAS_SIZE, false, Image.FORMAT_RGB8)
	normal_canvas.fill(Color(0.5, 0.5, 1.0))

	var attach_points := _draw_twigs(canvas, rng, cluster)
	var leaf_count: int = cluster["leaf_count"]
	for leaf_index in leaf_count:
		var attach: Dictionary = attach_points[rng.randi_range(0, attach_points.size() - 1)]
		var base_position: Vector2 = attach["position"]
		var outward: Vector2 = attach["outward"]
		var direction := outward.rotated(rng.randf_range(-0.55, 0.55))
		var length: float = cluster["leaf_length"] * rng.randf_range(0.75, 1.15)
		var brightness := rng.randf_range(0.82, 1.08)
		var sprite: LeafSprite = sprites[rng.randi_range(0, sprites.size() - 1)]
		var tilt := Vector2(rng.randf_range(-0.45, 0.45), rng.randf_range(-0.45, 0.45))
		var stamp := LeafStamp.new()
		stamp.sprite = sprite
		stamp.source_tip_dir = cluster["tip_dir"]
		stamp.base_position = base_position
		stamp.direction = direction
		stamp.length = length
		stamp.brightness = brightness
		stamp.mirror = rng.randf() < 0.5
		stamp.tilt = tilt
		stamp.curl = rng.randf_range(0.25, 0.6)
		_stamp_leaf(canvas, normal_canvas, color_image, opacity_image, stamp, true)
		_stamp_leaf(canvas, normal_canvas, color_image, opacity_image, stamp, false)

	var output_path := ProjectSettings.globalize_path(OUTPUT_DIR + cluster["name"] + ".png")
	var error := canvas.save_png(output_path)
	var normal_path := ProjectSettings.globalize_path(OUTPUT_DIR + cluster["name"] + "_normal.png")
	var normal_error := normal_canvas.save_png(normal_path)
	print("baked ", output_path, " (", sprites.size(), " source leaves, error ", error, "/", normal_error, ")")


## Finds connected opaque regions (individual leaves) via flood fill on a
## downsampled opacity mask.
func _find_leaf_sprites(opacity_image: Image) -> Array[LeafSprite]:
	var grid_size := 128
	var cell := opacity_image.get_width() / grid_size
	var small := opacity_image.duplicate() as Image
	small.resize(grid_size, grid_size, Image.INTERPOLATE_BILINEAR)
	var visited := PackedByteArray()
	visited.resize(grid_size * grid_size)
	var sprites: Array[LeafSprite] = []
	for start_y in grid_size:
		for start_x in grid_size:
			var start_index := start_y * grid_size + start_x
			if visited[start_index] == 1 or small.get_pixel(start_x, start_y).r < 0.5:
				continue
			var min_point := Vector2i(start_x, start_y)
			var max_point := Vector2i(start_x, start_y)
			var stack: Array[Vector2i] = [Vector2i(start_x, start_y)]
			visited[start_index] = 1
			var area := 0
			while not stack.is_empty():
				var point: Vector2i = stack.pop_back()
				area += 1
				min_point = min_point.min(point)
				max_point = max_point.max(point)
				for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var next: Vector2i = point + offset
					if next.x < 0 or next.y < 0 or next.x >= grid_size or next.y >= grid_size:
						continue
					var next_index := next.y * grid_size + next.x
					if visited[next_index] == 1 or small.get_pixel(next.x, next.y).r < 0.5:
						continue
					visited[next_index] = 1
					stack.append(next)
			if area < 60:
				continue
			var sprite := LeafSprite.new()
			var padding := 2
			var top_left := (min_point - Vector2i(padding, padding)).max(Vector2i.ZERO) * cell
			var bottom_right := (max_point + Vector2i(padding + 1, padding + 1)).min(Vector2i(grid_size, grid_size)) * cell
			sprite.rect = Rect2i(top_left, bottom_right - top_left)
			sprites.append(sprite)
	# Drop fragments: keep only regions at least 40% the size of the largest.
	var largest_area := 0
	for sprite in sprites:
		largest_area = maxi(largest_area, sprite.rect.get_area())
	var kept: Array[LeafSprite] = []
	for sprite in sprites:
		if sprite.rect.get_area() >= largest_area * 0.4:
			kept.append(sprite)
	return kept


func _average_leaf_color(color_image: Image, opacity_image: Image) -> Color:
	var total := Color(0, 0, 0)
	var count := 0
	for y in range(0, color_image.get_height(), 8):
		for x in range(0, color_image.get_width(), 8):
			if opacity_image.get_pixel(x, y).r > 0.9:
				total += color_image.get_pixel(x, y)
				count += 1
	if count == 0:
		return Color(0.2, 0.3, 0.1)
	return Color(total.r / count, total.g / count, total.b / count)


## Draws a main twig with alternating side twigs; returns leaf attach points
## (position + outward direction) along them.
func _draw_twigs(canvas: Image, rng: RandomNumberGenerator, cluster: Dictionary) -> Array[Dictionary]:
	var attach_points: Array[Dictionary] = []
	var twig_color: Color = cluster["twig_color"]
	var is_conifer: bool = cluster["name"].ends_with("conifer")
	var start := Vector2(CANVAS_SIZE * 0.5, CANVAS_SIZE - 8.0)
	var end := Vector2(CANVAS_SIZE * 0.5 + rng.randf_range(-60, 60), CANVAS_SIZE * 0.26)
	var bend := Vector2(rng.randf_range(-90, 90), 0)
	var main_points: Array[Vector2] = []
	var steps := 40
	for step in steps + 1:
		var t := float(step) / steps
		main_points.append(start.lerp(end, t) + bend * sin(t * PI))
	_draw_polyline(canvas, main_points, 9.0, 3.0, twig_color)

	var side_count := 7 if not is_conifer else 9
	for side_index in side_count:
		var t := lerpf(0.22, 0.9, float(side_index) / (side_count - 1))
		var point_index := int(t * steps)
		var origin := main_points[point_index]
		var tangent := (main_points[mini(point_index + 1, steps)] - main_points[maxi(point_index - 1, 0)]).normalized()
		var side_sign := -1.0 if side_index % 2 == 0 else 1.0
		var side_direction := tangent.rotated(side_sign * rng.randf_range(0.6, 1.0))
		var side_length := lerpf(330.0, 150.0, t) * rng.randf_range(0.8, 1.2)
		var side_points: Array[Vector2] = []
		for step in 11:
			var s := step / 10.0
			var droop := side_direction.rotated(side_sign * s * 0.4)
			side_points.append(origin + droop * side_length * s)
		_draw_polyline(canvas, side_points, 4.5, 1.6, twig_color)
		for leaf_slot in 8:
			var s := lerpf(0.25, 1.0, leaf_slot / 7.0)
			var position := origin + side_direction * side_length * s
			var outward := side_direction.rotated(side_sign * 0.5 * (1.0 if leaf_slot % 2 == 0 else -1.0))
			attach_points.append({"position": position, "outward": outward})
	# Leaves along the upper main twig and at its tip.
	for leaf_slot in 10:
		var t := lerpf(0.4, 1.0, leaf_slot / 9.0)
		var point_index := int(t * steps)
		var tangent := (main_points[mini(point_index + 1, steps)] - main_points[maxi(point_index - 1, 0)]).normalized()
		var side_sign := -1.0 if leaf_slot % 2 == 0 else 1.0
		attach_points.append({"position": main_points[point_index], "outward": tangent.rotated(side_sign * 0.7 * (1.0 - t))})
	return attach_points


func _draw_polyline(canvas: Image, points: Array[Vector2], start_width: float, end_width: float, color: Color) -> void:
	for index in points.size() - 1:
		var t := float(index) / (points.size() - 1)
		var width := lerpf(start_width, end_width, t)
		var from := points[index]
		var to := points[index + 1]
		var samples := int(ceil(from.distance_to(to)))
		for sample in samples + 1:
			var center := from.lerp(to, float(sample) / maxi(samples, 1))
			_draw_disc(canvas, center, width * 0.5, color)


func _draw_disc(canvas: Image, center: Vector2, radius: float, color: Color) -> void:
	var reach := int(ceil(radius)) + 1
	for y in range(int(center.y) - reach, int(center.y) + reach + 1):
		for x in range(int(center.x) - reach, int(center.x) + reach + 1):
			if x < 0 or y < 0 or x >= CANVAS_SIZE or y >= CANVAS_SIZE:
				continue
			var distance := Vector2(x + 0.5, y + 0.5).distance_to(center)
			if distance > radius + 0.5:
				continue
			# Simple cylindrical shading across the twig.
			var shade := 1.0 - 0.45 * clampf(distance / maxf(radius, 0.01), 0.0, 1.0)
			var coverage := clampf(radius + 0.5 - distance, 0.0, 1.0)
			var existing := canvas.get_pixel(x, y)
			if existing.a >= coverage:
				continue
			canvas.set_pixel(x, y, Color(color.r * shade, color.g * shade, color.b * shade, coverage))


## Copies one source leaf onto the canvas, rotated so its base sits at
## `base_position` and its tip points along `direction`. With `shadow_pass`
## it only darkens what is already drawn under the (offset) leaf silhouette.
func _stamp_leaf(canvas: Image, normal_canvas: Image, color_image: Image, opacity_image: Image,
		stamp: LeafStamp, shadow_pass: bool) -> void:
	var rect := stamp.sprite.rect
	var source_tip_dir := stamp.source_tip_dir
	var direction := stamp.direction
	var length := stamp.length
	var source_center := Vector2(rect.position) + Vector2(rect.size) * 0.5
	# Leaf extent along its own axis in source pixels.
	var source_length := absf(source_tip_dir.x) * rect.size.x + absf(source_tip_dir.y) * rect.size.y
	var source_width := absf(source_tip_dir.y) * rect.size.x + absf(source_tip_dir.x) * rect.size.y
	var scale := length / source_length
	var source_side := Vector2(-source_tip_dir.y, source_tip_dir.x)
	var destination_side := Vector2(-direction.y, direction.x)
	if stamp.mirror:
		destination_side = -destination_side
	var destination_center := stamp.base_position + direction * length * 0.5
	if shadow_pass:
		destination_center += SHADOW_OFFSET
	var half_extent := Vector2(length, source_width * scale).length() * 0.5 + 2.0
	var half_width_pixels := maxf(source_width * scale * 0.5, 1.0)
	for y in range(int(destination_center.y - half_extent), int(destination_center.y + half_extent)):
		if y < 0 or y >= CANVAS_SIZE:
			continue
		for x in range(int(destination_center.x - half_extent), int(destination_center.x + half_extent)):
			if x < 0 or x >= CANVAS_SIZE:
				continue
			var offset := Vector2(x + 0.5, y + 0.5) - destination_center
			var along := offset.dot(direction) / scale
			var across := offset.dot(destination_side) / scale
			var source_point := source_center + source_tip_dir * along + source_side * across
			var source_x := int(source_point.x)
			var source_y := int(source_point.y)
			if source_x < rect.position.x or source_y < rect.position.y or source_x >= rect.end.x or source_y >= rect.end.y:
				continue
			var alpha := opacity_image.get_pixel(source_x, source_y).r
			if alpha < 0.02:
				continue
			var existing := canvas.get_pixel(x, y)
			if shadow_pass:
				if existing.a > 0.0:
					var shade := 1.0 - SHADOW_STRENGTH * alpha
					canvas.set_pixel(x, y, Color(existing.r * shade, existing.g * shade, existing.b * shade, existing.a))
				continue
			var leaf_color := color_image.get_pixel(source_x, source_y) * stamp.brightness
			var blended := existing.lerp(leaf_color, alpha)
			blended.a = maxf(existing.a, alpha)
			canvas.set_pixel(x, y, blended)
			# Normal: whole-leaf tilt, halves curling away from the midrib, tip
			# drooping slightly.
			var across_fraction := clampf(offset.dot(destination_side) / half_width_pixels, -1.0, 1.0)
			var along_fraction := clampf(offset.dot(direction) / (length * 0.5), -1.0, 1.0)
			var slope := stamp.tilt + destination_side * (across_fraction * stamp.curl) + direction * (along_fraction * 0.2)
			var normal := Vector3(slope.x, slope.y, 1.0).normalized()
			# Canvas y points down; OpenGL-style normal maps store +Y as up.
			var encoded := Color(normal.x * 0.5 + 0.5, -normal.y * 0.5 + 0.5, normal.z * 0.5 + 0.5)
			normal_canvas.set_pixel(x, y, normal_canvas.get_pixel(x, y).lerp(encoded, alpha))
