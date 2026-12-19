extends Node
## One shared north-up map for both HUD and paused world view. Workers produce
## CPU images. Only the main thread creates textures and redraws the controls.

signal changed

const Tile := preload("res://scripts/ui/map/map_cartography.gd")
const Survey := preload("res://scripts/ui/map/landmark_survey.gd")
const FOREST := Tile.FOREST
const MEADOW := Tile.MEADOW
const HIGHLAND := Tile.HIGHLAND
const BEACH := Tile.BEACH
const LAKE := Tile.LAKE
const OCEAN := Tile.OCEAN
const CAPACITY := 256
const PREVIEW := 4
const COARSER := [2, PREVIEW]

## Survey in the same worker job as the matching relief. Previews coarser
## than any selectable scale need only the terrain, never a regional census.
class SurveyedTile extends Tile:
	var survey := Survey.new()

	func paint(key: Vector3i) -> void:
		super(key)
		if key.z <= 16:
			var span := Vector2.ONE * SIZE * key.z
			survey.survey(Rect2(Vector2(key.x, key.y) * span, span))


var landmarks: Array[Survey.Site] = []
var has_caves := true
var has_ruins := true
var _surveys: Dictionary[Vector3i, Survey] = {}

# A key stores horizontal tile coordinates and the sample spacing in metres.
var _cache: Dictionary[Vector3i, Texture2D] = {}
var _pending: Array[Vector3i] = []
var _jobs: Dictionary[Vector3i, int] = {}
var _tiles: Dictionary[Vector3i, SurveyedTile] = {}
var _seed := -1
var _region := Rect2i()
var _spacing := 0
var _workers := 1


## Local charts can frame a route on open. Home always centres the player.
func opening_center(player: Vector2) -> Vector2:
	return player


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func _exit_tree() -> void:
	_cancel()


func _cancel() -> void:
	for task: int in _jobs.values():
		WorkerThreadPool.wait_for_task_completion(task)
	_jobs.clear()
	_tiles.clear()
	_pending.clear()
	_region = Rect2i()


func has_pending() -> bool:
	return not _jobs.is_empty() or not _pending.is_empty()


static func _bounds(rect: Rect2, spacing: int) -> Rect2i:
	var size := Tile.SIZE * spacing
	var start := Vector2i((rect.position / size).floor())
	var end := Vector2i((rect.end / size).ceil())
	return Rect2i(start, end - start)


## span is the full extent of the view in metres. The narrow HUD prefetches
## one strip beyond the edge, so running never uncovers a blank border.
func request(center: Vector2, span: Vector2, metres_per_pixel: float) -> void:
	var spacing := maxi(1, roundi(metres_per_pixel))
	var visible := Rect2(center - span * 0.5, span)
	var small := maxf(span.x, span.y) <= Tile.SIZE * spacing * 2
	var margin := 14.0 if small else 28.0
	var region := _bounds(visible.grow(margin * spacing), spacing)
	if _spacing == 0 or _seed != WorldGen.world_seed:
		_cancel()
		_cache.clear()
		_surveys.clear()
		_seed = WorldGen.world_seed
		WorldGen.get_height(center.x, center.y)
	if region == _region and spacing == _spacing:
		return
	_workers = 1 if small else 4
	_spacing = spacing
	_region = region
	_pending.clear()
	# A quick overview appears first when jumping across the map. The
	# highest resolution is drawn as soon as individual tiles finish.
	_queue(region, spacing, center)
	if not small and _pending.size() >= 12:
		_queue(_bounds(visible, spacing * PREVIEW), spacing * PREVIEW, center)
	set_process(has_pending())


func _queue(region: Rect2i, spacing: int, center: Vector2) -> void:
	var missing: Array[Vector3i] = []
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var key := Vector3i(x, z, spacing)
			if _cache.has(key):
				# Dictionary insertion order is the eviction order.
				var tex := _cache[key]
				_cache.erase(key)
				_cache[key] = tex
			elif not _jobs.has(key):
				missing.append(key)
	var focus := center / (spacing * Tile.SIZE) - Vector2.ONE * 0.5
	missing.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		return Vector2(a.x, a.y).distance_squared_to(focus) > Vector2(b.x, b.y).distance_squared_to(focus))
	_pending.append_array(missing)


func _new_tile() -> SurveyedTile:
	return SurveyedTile.new()


func _process(_delta: float) -> void:
	var dirty := false
	for key in _jobs.keys():
		var task := _jobs[key]
		if not WorkerThreadPool.is_task_completed(task):
			continue
		WorkerThreadPool.wait_for_task_completion(task)
		_jobs.erase(key)
		if _cache.size() >= CAPACITY:
			var oldest: Vector3i = _cache.keys()[0]
			_cache.erase(oldest)
			_surveys.erase(oldest)
		_surveys[key] = _tiles[key].survey
		_cache[key] = ImageTexture.create_from_image(_tiles[key].image)
		_tiles.erase(key)
		dirty = true
	while _jobs.size() < _workers and not _pending.is_empty():
		var key: Vector3i = _pending.pop_back()
		var tile := _new_tile()
		_tiles[key] = tile
		_jobs[key] = WorkerThreadPool.add_task(tile.paint.bind(key), false, "Chart terrain")
	set_process(has_pending())
	if dirty:
		changed.emit()


## Report the actual type immediately, including dens outside loaded chunks.
func visible_sites() -> Array[Survey.Site]:
	if _spacing == 0:
		return landmarks
	var sites: Array[Survey.Site] = landmarks.duplicate()
	for z in range(_region.position.y, _region.end.y):
		for x in range(_region.position.x, _region.end.x):
			var survey := _surveys.get(Vector3i(x, z, _spacing)) as Survey
			if not survey:
				continue
			for site in survey.sites:
				if site.kind == &"ruin" and not has_ruins:
					continue
				if site.kind in [&"cave", &"den"] and not has_caves:
					continue
				sites.append(site)
	return sites


func legend_kinds() -> Array[StringName]:
	var kinds: Array[StringName] = []
	if _spacing > 0:
		if has_ruins:
			kinds.append(&"ruin")
		if has_caves:
			kinds.append(&"cave")
			kinds.append(&"den")
	for mark in landmarks:
		if mark.kind not in kinds:
			kinds.append(mark.kind)
	return kinds


## Clip texture regions to the exact map frame. Each detail tile temporarily
## borrows its region from a coarser view until its own pixels are ready.
func draw(control: Control, rect: Rect2, center: Vector2, span: Vector2, metres_per_pixel: float) -> void:
	var spacing := maxi(1, roundi(metres_per_pixel))
	var visible := Rect2(center - span * 0.5, span)
	var region := _bounds(visible, spacing)
	var scale := rect.size / span
	var size := Tile.SIZE * spacing
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var key := Vector3i(x, z, spacing)
			for factor: int in COARSER:
				if _cache.has(key):
					break
				key = Vector3i(floori(float(x) / factor), floori(float(z) / factor), spacing * factor)
			if not _cache.has(key):
				continue
			var origin := Vector2(key.x, key.y) * (key.z * Tile.SIZE)
			var area := visible.intersection(Rect2(Vector2(x, z) * size, Vector2.ONE * size))
			var target := Rect2(rect.position + (area.position - visible.position) * scale, area.size * scale)
			var source := Rect2(Vector2.ONE + (area.position - origin) / key.z, area.size / key.z)
			control.draw_texture_rect_region(_cache[key], target, source, Color.WHITE, false, false)


static func _layer(control: Control, rect: Rect2, view: Rect2, scale: Vector2, bounds: Rect2, texture: Texture2D) -> void:
	var area := view.intersection(bounds)
	if not area.has_area():
		return
	var pixels := texture.get_size() / bounds.size
	var target := Rect2(rect.position + (area.position - view.position) * scale, area.size * scale)
	var source := Rect2((area.position - bounds.position) * pixels, area.size * pixels)
	control.draw_texture_rect_region(texture, target, source)
