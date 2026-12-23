extends SceneTree
## Run godot --headless -s res://tests/map_atlas.gd [-- --preview].
## Sample the actual cartography, including async loading while the map is open.

const Atlas := preload("res://scripts/ui/map/map_atlas.gd")
const Tile := Atlas.Tile
const SIZE := Tile.SIZE
const MINI := Vector2(130, 130)
# For the default seed the shoreline crosses this 3 m tile west of spawn.
const SHORE := Vector3i(-827, 0, -32)

var _failed := false
var _atlas := Atlas.new()
var _redraws := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _run() -> void:
	TerrainSurface.warm_up()
	_check_pixels()
	_check_symbols()
	_check_seams()
	if "--preview" in OS.get_cmdline_user_args():
		_preview()
	root.add_child(_atlas)
	_atlas.changed.connect(func() -> void: _redraws += 1)
	await _check_cache()
	print("Atlas ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)


func _check_pixels() -> void:
	# Include both sides of the origin, partly submerged coastal land and
	# inland lakes. Colour channels distinguish water from the whole land ramp.
	var samples := { "ocean": 0, "lake": 0, "forest": 0, "meadow": 0 }
	var tile := Tile.new()
	for key: Vector3i in [Vector3i(-1, -1, 4), Vector3i(0, 0, 4), Vector3i(-1, -1, 32), Vector3i(0, 0, 32), SHORE]:
		tile.paint(key)
		var step := Tile.sample_step(key.z)
		var wet := false
		var dry := false
		for z in range(0, SIZE, 3):
			for x in range(0, SIZE, 3):
				var wx := (key.x * SIZE + x + 0.5) * step
				var wz := (key.y * SIZE + z + 0.5) * step
				var water := WorldGen.get_water_level(wx, wz)
				var color := tile.image.get_pixel(x + 1, z + 1)
				var blue := color.b > color.r and color.b > color.g * 0.85
				if is_finite(water):
					wet = true
					samples["ocean" if water == WorldGen.SEA_LEVEL else "lake"] += 1
					_check(blue, "Water missing at %s" % Vector2(wx, wz))
				elif WorldGen.get_canopy(wx, wz) < 0.01:
					dry = true
					samples.meadow += 1
					_check(not blue, "Meadow flooded on map at %s" % Vector2(wx, wz))
				elif WorldGen.get_canopy(wx, wz) > 0.99 and color.g > color.r:
					samples.forest += 1
					_check(color.b < color.g, "Forest colour missing")
		if key == SHORE:
			_check(wet and dry, "Deep zoom must resolve both sides of a 3 m shore tile")
	print("Map samples ", samples)
	for kind in samples:
		_check(samples[kind] > 0, "Missing " + kind)


func _check_symbols() -> void:
	# Default seed has a ridge east of spawn and a forest to the north-west.
	var ridge := Tile._symbols(Vector2i.ZERO, 1)
	var forest := Tile._symbols(Vector2i(-560, -280), 1)
	var snow := 0
	var needles := 0
	for y in Tile.EDGE:
		for x in Tile.EDGE:
			var rock := ridge.get_pixel(x, y)
			var tree := forest.get_pixel(x, y)
			if rock.a > 0.9 and rock.r > 0.9 and rock.g > 0.85:
				snow += 1
			if tree.a > 0.9 and tree.g > tree.r:
				needles += 1
	_check(snow > 0 and needles > 0, "Expected snow caps and firs on the starting chart")
	_check(Tile._symbols(Vector2i.ZERO, 1).get_data() == ridge.get_data(), "Symbols moved on redraw")


func _check_seams() -> void:
	# Interior and filtering skirt should match byte for byte.
	var a := Tile.new()
	var b := Tile.new()
	for key: Vector3i in [
			Vector3i(-1, -1, 1), Vector3i(-1, -1, 16), Vector3i(0, 0, 1), Vector3i(0, 0, 2),
			Vector3i(0, 0, 4), Vector3i(0, 0, 8), Vector3i(0, 0, 16), Vector3i(0, 0, 64), SHORE, Vector3i(11, -15, -8)]:
		a.paint(key)
		b.paint(key + Vector3i(1, 0, 0))
		for i in Tile.EDGE:
			for j in 2:
				_check(a.image.get_pixel(SIZE + j, i) == b.image.get_pixel(j, i), "Horizontal seam")
		b.paint(key + Vector3i(0, 1, 0))
		for i in Tile.EDGE:
			for j in 2:
				_check(a.image.get_pixel(i, SIZE + j) == b.image.get_pixel(i, j), "Vertical seam")


func _settle() -> void:
	var end := Time.get_ticks_msec() + 15000
	while _atlas.has_pending():
		if Time.get_ticks_msec() > end:
			_check(false, "Atlas did not settle")
			return
		await process_frame
		OS.delay_msec(1)


func _check_cache() -> void:
	_atlas.request(Vector2.ZERO, MINI, 1)
	await _settle()
	_check(_redraws > 0 and _atlas._cache.size() == 4, "Minimap straddles four tiles")
	var previous := _redraws
	_atlas.request(Vector2.ZERO, MINI, 1)
	await process_frame
	_check(not _atlas.has_pending() and previous == _redraws, "Stationary map should be idle")
	paused = true
	_atlas.request(Vector2.ZERO, Vector2(1280, 720) * 16, 16)
	await process_frame
	await process_frame
	# Replace a pending view while its preview is still being painted.
	var point := Vector2(-600, 300)
	_atlas.request(point, Vector2(384, 192) * 2, 2)
	await _settle()
	var key := Vector3i(floori(point.x / (SIZE * 2)), floori(point.y / (SIZE * 2)), 2)
	_check(_atlas._cache.has(key) and _atlas._cache.size() <= Atlas.CAPACITY, "Paused pan did not settle")
	_check(_atlas._cache.has(Vector3i(-1, 0, 8)), "Missing regional preview")
	# Switch grids while paused. A den on the boundary of negative-Z tiles
	# must remain present exactly once, even during sub-metre surveys.
	var den := Vector2(429, -339)
	var view := Vector2(1280, 720) * .02
	_atlas.request(den, view, .02)
	await _settle()
	_check(_atlas._spacing == -32 and _atlas._cache.has(Vector3i(143, -113, -32)), "Missing detail tile")
	_check(_atlas._cache.has(Vector3i(35, -29, -8)), "Missing sub-metre preview")
	var matches := 0
	for site in _atlas.visible_sites():
		if site.position == den:
			matches += 1
	_check(matches == 1 and &"den" in _atlas.legend_kinds(), "Detail survey lost or repeated a landmark")
	_atlas.request(den, view * 1.01, .0202)
	_check(not _atlas.has_pending(), "Small pinches should reuse the grid")
	_check(_atlas.view_units == .0202 and _atlas.view_bounds.get_center().is_equal_approx(den), "Stale precise chart bounds")
	_atlas.request(den, Vector2(4800, 1440) * .03125, .03125)
	_check(_atlas._pending.size() < Atlas.CAPACITY, "Oversized view would evict visible tiles")
	var seed := WorldGen.world_seed
	WorldGen.world_seed += 1
	_atlas.request(Vector2.ZERO, MINI, 1)
	_check(_atlas._cache.is_empty(), "Stale tiles survived a seed change")
	await process_frame
	await process_frame
	_atlas.free()
	WorldGen.world_seed = seed
	paused = false


func _preview() -> void:
	var directory := "res://screenshots/map/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var tile := Tile.new()
	for step in [1, 4, 16]:
		var page := Image.create_empty(12 * SIZE, 6 * SIZE, false, Image.FORMAT_RGB8)
		for z in 6:
			for x in 12:
				tile.paint(Vector3i(x - 6, z - 3, step))
				page.blit_rect(tile.image, Rect2i(1, 1, SIZE, SIZE), Vector2i(x, z) * SIZE)
		_check(page.save_png(directory + "chart_%d.png" % step) == OK, "Could not save preview")
