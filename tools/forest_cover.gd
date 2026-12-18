extends SceneTree
## godot --headless -s res://tools/forest_cover.gd
## Compare the projected footprint of ground plants at four fixed 8 m sites
## under the canopy. Orthographic, looking down at 30°. Flatten root heights
## for a common reference plane. Ignore shrubs, trees, wind and lighting.

const Vegetation := preload("res://scripts/world/vegetation.gd")
const SITES := [Vector2(-56, 280), Vector2(-8, 248), Vector2(40, 264), Vector2(32, 272)]
const RES := 128
const WIDTH := 8 * RES
const HEIGHT := WIDTH / 2
const OUTPUT := "res://screenshots/forest/cover.png"
const SOIL := Color("534535")

class SurveyWorld extends Node3D:
	@warning_ignore("unused_signal")
	signal chunk_loaded(coord: Vector2i, chunk_root: Node3D)
	@warning_ignore("unused_signal")
	signal chunk_unloaded(coord: Vector2i)

var _vegetation := Vegetation.new()
var _grass := GrassField.new()
var _canvas := Image.create_empty(WIDTH, HEIGHT, false, Image.FORMAT_RGB8)
var _depth := PackedFloat32Array()
var _site := Vector2.ZERO


func _initialize() -> void:
	_generate.call_deferred()


func _generate() -> void:
	var world := SurveyWorld.new()
	root.add_child(world)
	_vegetation.world_path = ".."
	world.add_child(_vegetation)
	world.add_child(_grass)
	while not _vegetation._library.is_ready():
		await process_frame
	_vegetation._snapshot_plant_info()
	var page := Image.create_empty(WIDTH * 2, HEIGHT * 2, false, Image.FORMAT_RGB8)
	_depth.resize(WIDTH * HEIGHT)
	for i in SITES.size():
		_site = SITES[i]
		_canvas.fill(SOIL)
		_depth.fill(-INF)
		_grasses()
		var grass := _coverage()
		_plants()
		var combined := _coverage()
		print("XZ %s   grass %.2f%%   combined %.2f%%   nearly bare cells %d/64" %
				[_site, grass.x, combined.x, combined.y])
		page.blit_rect(_canvas, Rect2i(0, 0, WIDTH, HEIGHT), Vector2i((i % 2) * WIDTH, (i / 2) * HEIGHT))
	world.free()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT.get_base_dir()))
	quit(page.save_png(OUTPUT))


## Count all occupied pixels and each 1 m square under 2% cover.
func _coverage() -> Vector2:
	var count := 0
	var bare := 0
	for z in 8:
		for x in 8:
			var pixels := 0
			for row in range(z * RES / 2, (z + 1) * RES / 2):
				for col in range(x * RES, (x + 1) * RES):
					if _depth[row * WIDTH + col] != -INF:
						pixels += 1
			count += pixels
			if pixels < 0.02 * RES * RES / 2:
				bare += 1
	return Vector2(100.0 * count / _depth.size(), bare)


func _grasses() -> void:
	var start := Vector2i(((_site - Vector2.ONE * 5) / _grass.tile_size).floor())
	var end := Vector2i(((_site + Vector2.ONE * 5) / _grass.tile_size).floor())
	for z in range(start.y, end.y + 1):
		for x in range(start.x, end.x + 1):
			var coord := Vector2i(x, z)
			var sedges := PackedFloat32Array()
			var grass := GrassField.build_tile_buffer(coord, _grass.tile_size, _grass.max_density, sedges)
			_blades(coord, sedges, _grass._sedge_high)
			_blades(coord, grass, _grass._high_mesh)


func _blades(coord: Vector2i, buffer: PackedFloat32Array, mesh: ArrayMesh) -> void:
	var origin := Vector2(coord) * _grass.tile_size
	var arrays := mesh.surface_get_arrays(0)
	for i in range(0, buffer.size(), GrassField.FLOATS_PER_INSTANCE):
		var root_xz := origin + Vector2(buffer[i + 3], buffer[i + 11]) - _site
		if root_xz.length_squared() > 50.0:
			continue
		var basis := Basis(Vector3(buffer[i], buffer[i + 4], buffer[i + 8]),
				Vector3(buffer[i + 1], buffer[i + 5], buffer[i + 9]),
				Vector3(buffer[i + 2], buffer[i + 6], buffer[i + 10]))
		_draw(arrays, root_xz, basis, null, buffer[i + 15])


func _plants() -> void:
	var coord := Vector2i((_site / WorldGen.CHUNK_SIZE).floor())
	var origin := WorldGen.chunk_origin(coord)
	var trees := _vegetation._place_trees(coord, origin)
	var plants := _vegetation._place_forest_plants(coord, origin, trees)
	for key: String in plants:
		var mesh: ArrayMesh = _vegetation._library.forest_plants[key]
		var material := mesh.surface_get_material(0) as ShaderMaterial
		var texture := material.get_shader_parameter("leaves") as Texture2D
		var atlas := texture.get_image()
		if atlas.is_compressed():
			atlas.decompress()
		var arrays := mesh.surface_get_arrays(0)
		for transform: Transform3D in plants[key]:
			var p := origin + transform.origin
			var root_xz := Vector2(p.x, p.z) - _site
			if root_xz.length_squared() <= 72.0:
				_draw(arrays, root_xz, transform.basis, atlas, 0.0)


## Project the static near meshes. The camera
## looks along +Z. At 30° an upright metre projects over √3 metres of soil.
## Use the highest surface as depth, with card alpha cut out before writing.
func _draw(arrays: Array, root_xz: Vector2, basis: Basis, atlas: Image, flags: float) -> void:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR].duplicate()
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV].duplicate()
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in pos.size():
		var p := basis * pos[i]
		if atlas:
			uv[i] *= Vector2(atlas.get_size())
		else:
			var kind := colors[i].g
			var weed_hidden := kind > 0.75 and fmod(flags, 0.5) < 0.24
			var stalk_hidden := kind > 0.25 and kind < 0.75 and flags < 0.49
			if weed_hidden or stalk_hidden:
				p = Vector3.ZERO
			colors[i] = Color("334723").lerp(Color("87963f"), uv[i].y) * (0.72 + 0.36 * colors[i].r)
		pos[i] = Vector3((4 + root_xz.x + p.x) * RES, (4 + root_xz.y + p.z - p.y * sqrt(3)) * RES / 2, p.y)
	for i in range(0, ids.size(), 3):
		var a := ids[i]
		var b := ids[i + 1]
		var c := ids[i + 2]
		var p := Vector2(pos[a].x, pos[a].y)
		var u := Vector2(pos[b].x, pos[b].y) - p
		var v := Vector2(pos[c].x, pos[c].y) - p
		var det := u.cross(v)
		if absf(det) < 0.00001:
			continue
		var low := pos[a].min(pos[b]).min(pos[c]).floor()
		var high := pos[a].max(pos[b]).max(pos[c]).ceil()
		for y in range(maxi(0, int(low.y)), mini(HEIGHT, int(high.y))):
			for x in range(maxi(0, int(low.x)), mini(WIDTH, int(high.x))):
				var r := Vector2(x, y) - p
				var j := r.cross(v) / det
				var k := u.cross(r) / det
				if j < 0 or k < 0 or j + k > 1:
					continue
				var h := 1.0 - j - k
				var height := pos[a].z * h + pos[b].z * j + pos[c].z * k
				if _depth[y * WIDTH + x] > height:
					continue
				var color := colors[a] * h + colors[b] * j + colors[c] * k
				if atlas:
					var pixel := Vector2i(uv[a] * h + uv[b] * j + uv[c] * k)
					var tex := atlas.get_pixelv(pixel.clamp(Vector2i.ZERO, atlas.get_size() - Vector2i.ONE))
					if tex.a < 0.45:
						continue
					color = (tex.srgb_to_linear() * color).linear_to_srgb()
				_depth[y * WIDTH + x] = height
				_canvas.set_pixel(x, y, color)
