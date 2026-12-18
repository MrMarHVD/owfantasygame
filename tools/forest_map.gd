extends SceneTree
## godot --headless -s res://tools/forest_map.gd [-- x z [seed]]
## Two views of the same placements. The default site is the --forest clearing.
## Leaf clusters are projected as opaque marks. This is a distribution study,
## not a simulation of visible canopy opacity or illumination in the game.

const Vegetation := preload("res://scripts/world/vegetation.gd")
const Preview := preload("res://scripts/dev/forest.gd")
const OUTPUT := "res://screenshots/forest/map.png"
const INK := Color("193a32")
const PAPER := Color("f6f2e7")
const FOREST := Color("4c6f56")
const MEADOW := Color("e1ce8b")
const ROCK := Color("798394")
const BUSH := Color("357155")
const TRUNK := Color("412b20")
const FERN := Color("89ba3a")
const SORREL := Color("fbefe0")
const LITTER := Color("be7934")
const PLANTAIN := Color("bfc657")
const BRAMBLE := Color("449c96")
const TINT := {
	"oak": Color("597f43"), "ash": Color("327259"),
	"birch": Color("91a844"), "spruce": Color("20594e"),
}

class SurveyWorld extends Node3D:
	@warning_ignore("unused_signal")
	signal chunk_loaded(coord: Vector2i, chunk_root: Node3D)
	@warning_ignore("unused_signal")
	signal chunk_unloaded(coord: Vector2i)


var _site := Vector2(29, 210)
var _vegetation := Vegetation.new()
var _overview := Image.create_empty(1280, 960, false, Image.FORMAT_RGB8)
var _detail := Image.create_empty(640, 640, false, Image.FORMAT_RGB8)
var _page := Image.create_empty(2040, 1160, false, Image.FORMAT_RGB8)
var _trees := 0
var _counts := {"Trunks": 0, "Shrubs": 0, "Rocks": 0, "Ferns": 0, "Wood sorrel": 0,
	"Leaf litter": 0, "Plantain": 0, "Bramble": 0}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() in [2, 3]:
		_site = Vector2(float(args[0]), float(args[1]))
		if args.size() == 3:
			WorldGen.world_seed = int(args[2])
	elif not args.is_empty():
		push_error("Expected x z [seed]")
		_vegetation.free()
		quit(1)
		return
	_generate.call_deferred()


func _generate() -> void:
	# Initialise the same worker inputs as the game, without streaming a scene.
	var world := SurveyWorld.new()
	root.add_child(world)
	_vegetation.world_path = ".."
	world.add_child(_vegetation)
	while not _vegetation._library.is_ready():
		await process_frame
	_vegetation._snapshot_plant_info()
	_draw_ground(_overview, 4)
	_draw_ground(_detail, 10)
	_plot()
	_compose()
	world.free()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT.get_base_dir()))
	var result := _page.save_png(OUTPUT)
	print(OUTPUT, "   trees ", _trees, "   detail ", _counts)
	quit(result)


func _draw_ground(image: Image, scale: int) -> void:
	var corner := _site - Vector2(image.get_size()) / (2 * scale)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.32
	for y in image.get_height():
		var z := corner.y + float(y) / scale
		for x in image.get_width():
			var wx := corner.x + float(x) / scale
			var weight := WorldGen.get_canopy(wx, z)
			var ground := MEADOW.lerp(FOREST if image == _overview else Color("968860"), weight)
			var slope := WorldGen.get_height(wx + 1, z + 1) - WorldGen.get_height(wx - 1, z - 1)
			var value := 1.0 + 0.12 * noise.get_noise_2d(wx, z) + clampf(slope * 0.22, -0.22, 0.22)
			image.set_pixel(x, y, ground * value)


func _plot() -> void:
	# Include nearby roots whose crowns can overhang the map edges.
	var extent := Vector2(170, 130)
	var start := Vector2i(((_site - extent) / WorldGen.CHUNK_SIZE).floor())
	var end := Vector2i(((_site + extent) / WorldGen.CHUNK_SIZE).floor())
	var canopy := {}
	var shrubs := {}
	var rocks := {}
	var herbs := {}
	for z in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			var coord := Vector2i(x, z)
			var origin := WorldGen.chunk_origin(coord)
			var trees := _vegetation._place_trees(coord, origin)
			_collect(canopy, trees, origin)
			_collect(rocks, _vegetation._place_rocks(coord, origin), origin)
			var bounds := Rect2(Vector2(origin.x, origin.z), Vector2.ONE * WorldGen.CHUNK_SIZE)
			if bounds.grow(36).has_point(_site):
				_collect(shrubs, _vegetation._place_bushes(coord, origin, trees), origin)
				_collect(herbs, _vegetation._place_forest_plants(coord, origin, trees), origin)
	var library := _vegetation._library
	var depth := PackedFloat32Array()
	depth.resize(_overview.get_width() * _overview.get_height())
	for species: String in canopy:
		var plant: Dictionary = library.trees[species]
		var mesh: Mesh = plant.near
		var vertices: PackedVector3Array = mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]
		var kind := species.get_slice("_", 0)
		var step := 4 if kind == "spruce" else 6
		var marks := PackedVector3Array()
		for i in range(0, vertices.size(), step):
			marks.append((vertices[i] + vertices[i + step - 1]) * 0.5)
		for tree: Transform3D in canopy[species]:
			if absf(tree.origin.x) < 160 and absf(tree.origin.z) < 120:
				_trees += 1
			_project(_overview, tree, marks, TINT[kind], plant.height, depth)
	for species: String in shrubs:
		var plant: Dictionary = library.bushes[species]
		for shrub: Transform3D in shrubs[species]:
			_mark(shrub, "Shrubs", BUSH, plant.crown_radius * 0.84)
	for species: String in herbs:
		for clump: Transform3D in herbs[species]:
			match species:
				"fern": _mark(clump, "Ferns", FERN, 0.43)
				"wood_sorrel": _mark(clump, "Wood sorrel", SORREL, 0.23)
				"leaf_litter": _mark(clump, "Leaf litter", LITTER, 0.17)
				"plantain": _mark(clump, "Plantain", PLANTAIN, 0.34)
				"bramble": _mark(clump, "Bramble", BRAMBLE, 0.4)
	for species: String in canopy:
		for tree: Transform3D in canopy[species]:
			_mark(tree, "Trunks", TRUNK, maxf(0.35, library.trees[species].trunk_radius))
	var floor_depth := PackedFloat32Array()
	floor_depth.resize(_detail.get_width() * _detail.get_height())
	for species: String in rocks:
		var shape: Dictionary = library.rocks[species]
		var mesh: Mesh = shape.mesh
		var vertices := _rock_samples(mesh)
		for rock: Transform3D in rocks[species]:
			if shape.radius >= 0.55:
				_project(_overview, rock, vertices, ROCK, shape.height, depth)
			var pos := Vector2(rock.origin.x, rock.origin.z).abs()
			if pos.x < 32 and pos.y < 32:
				_counts["Rocks"] += 1
			if pos.x < 38 and pos.y < 38:
				_project(_detail, rock, vertices, ROCK, shape.height, floor_depth)


func _collect(out: Dictionary, placements: Dictionary, origin: Vector3) -> void:
	for species: String in placements:
		if not out.has(species):
			out[species] = []
		for pose: Transform3D in placements[species]:
			pose.origin += origin - Vector3(_site.x, 0, _site.y)
			out[species].append(pose)


## Some boulder faces span a metre. Sample their interiors to avoid holes
## when the inset magnifies them to ten pixels per metre.
func _rock_samples(mesh: Mesh) -> PackedVector3Array:
	var samples: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var triangles := mesh.get_faces()
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		var longest := maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a)))
		var steps := ceili(7 * longest)
		if steps < 2:
			continue
		for row in range(1, steps + 1):
			var start := a.lerp(b, float(row) / steps)
			var end := a.lerp(c, float(row) / steps)
			for j in row + 1:
				samples.append(start.lerp(end, float(j) / row))
	return samples


## Draw the highest leaf group or stone sample at each pixel. Depth is
## relative to each object's own base so terrain never obscures placements.
func _project(image: Image, pose: Transform3D, marks: PackedVector3Array, tint: Color,
		height: float, depth: PackedFloat32Array) -> void:
	var size := image.get_size()
	var scale := 4 if image == _overview else 10
	pose.origin.y = 0
	for vertex in marks:
		var point := pose * vertex
		var x := roundi(size.x * 0.5 + point.x * scale)
		var y := roundi(size.y * 0.5 + point.z * scale)
		if x < 1 or y < 1 or x >= size.x - 1 or y >= size.y - 1:
			continue
		var light := clampf(vertex.y / height - (point.x + point.z - pose.origin.x - pose.origin.z) * 0.06, 0, 1)
		var color := tint * (0.48 + 0.78 * light)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var i := x + dx + (y + dy) * size.x
				if depth[i] < point.y:
					depth[i] = point.y
					image.set_pixel(x + dx, y + dy, color)


func _mark(pose: Transform3D, label: String, color: Color, radius: float) -> void:
	var at := Vector2(_detail.get_size()) * 0.5 + Vector2(pose.origin.x, pose.origin.z) * 10
	if Rect2(Vector2.ZERO, _detail.get_size()).has_point(at):
		_counts[label] += 1
	_disc(_detail, at, radius * pose.basis.get_scale().x * 10, color)


func _disc(image: Image, at: Vector2, radius: float, color: Color) -> void:
	for y in range(maxi(0, floori(at.y - radius - 1)), mini(image.get_height(), ceili(at.y + radius + 1))):
		for x in range(maxi(0, floori(at.x - radius - 1)), mini(image.get_width(), ceili(at.x + radius + 1))):
			var delta := Vector2(x, y) - at
			var t := radius - delta.length()
			if t >= -1.0:
				var light := 1.0 - 0.18 * (delta.x + delta.y) / radius
				var ink := color * light * lerpf(0.62, 1.0, clampf(t, 0.0, 1.0))
				image.set_pixel(x, y, image.get_pixel(x, y).lerp(ink, minf(1, t + 1)))


func _compose() -> void:
	_page.fill(PAPER)
	_label("Deciduous forest", 40, 65, 45)
	_label("SEED   %d       /       X   %.0f      Z   %.0f       /       +Z   down" % [WorldGen.world_seed, _site.x, _site.y], 1360, 61, 23)
	_label("01     Canopy     /     320 × 240 m", 40, 122, 28)
	_label("02     Forest floor     /     64 × 64 m", 1360, 122, 28)
	_page.blit_rect(_overview, Rect2i(Vector2i.ZERO, _overview.get_size()), Vector2i(40, 142))
	_page.blit_rect(_detail, Rect2i(Vector2i.ZERO, _detail.get_size()), Vector2i(1360, 142))
	var area := Rect2i(552, 494, 256, 256)
	_page.fill_rect(Rect2i(area.position, Vector2i(256, 3)), PAPER)
	_page.fill_rect(Rect2i(area.position, Vector2i(3, 256)), PAPER)
	_page.fill_rect(Rect2i(area.end - Vector2i(256, 3), Vector2i(256, 3)), PAPER)
	_page.fill_rect(Rect2i(area.end - Vector2i(3, 256), Vector2i(3, 256)), PAPER)
	_label("%d trees      /      Leaf projections" % _trees, 40, 1140, 22)
	var legend_x := 475
	for species: String in TINT:
		_disc(_page, Vector2(legend_x, 1131), 10, TINT[species])
		var name := species.capitalize() if species != "spruce" else "Spruce (meadow)"
		_label(name, legend_x + 18, 1140, 21)
		legend_x += 108
	_scale_bar(1030, 1128, 200, 50)
	_scale_bar(1816, 810, 100, 10)
	var spawn := Vector2i(((Preview.SPAWN - _site) * 10).round())
	if WorldGen.world_seed == 1337 and maxi(absi(spawn.x), absi(spawn.y)) < 300:
		_spawn_marker(Vector2i(1680, 462) + spawn)
		_spawn_marker(Vector2i(1373, 812))
		_label("Player start", 1400, 820, 21)
	_label("Ground layer counts", 1360, 868, 27)
	var colors := [TRUNK, BUSH, ROCK, FERN, SORREL, LITTER, PLANTAIN, BRAMBLE]
	var index := 0
	for key: String in _counts:
		var x := 1372 + 312 * (index % 2)
		var y := 921 + 63 * floori(index / 2.0)
		_disc(_page, Vector2(x, y - 9), 12, colors[index])
		_label("%s   %d" % [key, _counts[key]], x + 27, y, 23)
		index += 1


func _spawn_marker(at: Vector2i) -> void:
	for padding: int in [3, 0]:
		var color := PAPER if padding > 0 else Color("be341e")
		for row in range(-padding, 22 + padding * 2):
			var half := 11 - floori(row / 2.0) + padding
			_page.fill_rect(Rect2i(at.x - half, at.y + row - 9, 2 * half + 1, 1), color)


func _scale_bar(x: int, y: int, width: int, metres: int) -> void:
	_page.fill_rect(Rect2i(x, y, width, 3), INK)
	for dx in [0, width - 2]:
		_page.fill_rect(Rect2i(x + dx, y - 6, 2, 10), INK)
	_label("%d m" % metres, x + width + 15, y + 7, 21)


## Headless SVG rasterization has no fonts. Use Godot's bundled glyph atlas.
func _label(caption: String, left: int, baseline: int, size: int) -> void:
	var pos := Vector2i(left, baseline)
	var ts := TextServerManager.get_primary_interface()
	var font := ThemeDB.fallback_font.get_rids()[0]
	var key := Vector2i(size, 0)
	for ch in caption:
		var glyph := ts.font_get_glyph_index(font, size, ch.unicode_at(0), 0)
		ts.font_render_glyph(font, key, glyph)
		var texture := ts.font_get_glyph_texture_idx(font, key, glyph)
		if texture >= 0:
			var atlas := ts.font_get_texture_image(font, key, texture)
			var uv := Rect2i(ts.font_get_glyph_uv_rect(font, key, glyph))
			var offset := pos + Vector2i(ts.font_get_glyph_offset(font, key, glyph))
			for y in uv.size.y:
				for x in uv.size.x:
					var alpha := atlas.get_pixel(uv.position.x + x, uv.position.y + y).a
					var dest := offset + Vector2i(x, y)
					if Rect2i(Vector2i.ZERO, _page.get_size()).has_point(dest):
						_page.set_pixelv(dest, _page.get_pixelv(dest).lerp(INK, alpha))
		pos.x += roundi(ts.font_get_glyph_advance(font, size, glyph).x)
