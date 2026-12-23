extends RefCounted
## Survey streamed objects on the main thread. A live root represents one
## tree, independent of camera culling, shadow batches and LOD overlap.
signal changed

const Survey := preload("res://scripts/ui/map/landmark_survey.gd")
const World := preload("res://scripts/world/world.gd")
const RANGE := 130.0
const MINI_CELL := WorldGen.CHUNK_SIZE * .5
const PRIORITY := {&"ruin": 3, &"cave": 3, &"den": 3, &"boulder": 2,
	&"wisteria": 2, &"fungi": 2, &"giant": 2, &"glacier": 2, &"timber": 2, &"pool": 2,
	&"spires": 3, &"arch": 3, &"caldera": 3, &"peak": 3, &"spruce": 1, &"broadleaf": 1, &"flower": 0}


## A page lives as long as its chunk. Batch counts and promoted trees
## are enough to track edits without reading MultiMesh data from the GPU.
class Page:
	var children := 0
	var flowers: Dictionary[MultiMeshInstance3D, int] = {}
	var trees: Array[FellingTree] = []
	var sites: Array[Survey.Site] = []
	var mini: Dictionary[Vector2i, Survey.Site] = {}

	func current(chunk: Node3D) -> bool:
		if chunk.get_child_count() != children:
			return false
		for batch in flowers:
			if not is_instance_valid(batch) or batch.multimesh.visible_instance_count != flowers[batch]:
				return false
		for tree in trees:
			if not is_instance_valid(tree) or tree.progress.felled:
				return false
		return true

	func add(kind: StringName, pos: Vector3) -> void:
		var point := Vector2(pos.x, pos.z)
		sites.append(Survey.Site.new(kind, point))


var _pages: Dictionary[Vector2i, Page] = {}
var _player: CharacterBody3D
var _world: World
var _window := Rect2()
var _spacing := 0.0
var _active := Rect2i()
var _marks: Dictionary[Vector2i, Survey.Site] = {}
var _trees: Dictionary[StringName, StringName] = {}


func _init(player: CharacterBody3D) -> void:
	_player = player
	_world = player.get_node("../World")
	_world.chunk_unloaded.connect(_forget)
	for variant: Dictionary in TreeSpecies.TREE_VARIANTS:
		var kind := &"spruce" if variant.species.leaf == "conifer" else &"broadleaf"
		_trees[variant.name + "_near"] = kind
	# Loading, felling and gathering can change the survey even while idle.
	# Pause the clock with gameplay when the full chart is open.
	var clock := Timer.new()
	clock.wait_time = .5
	clock.autostart = true
	clock.timeout.connect(_poll)
	if player.is_node_ready() or not player.is_inside_tree():
		player.add_child(clock)
	else:
		player.ready.connect(player.add_child.bind(clock), CONNECT_ONE_SHOT)


func _forget(coord: Vector2i) -> void:
	if _pages.erase(coord) and _active.has_point(coord):
		_expire()


func _poll() -> void:
	if not _window.has_area():
		return
	for z in range(_active.position.y, _active.end.y):
		for x in range(_active.position.x, _active.end.x):
			var coord := Vector2i(x, z)
			var chunk := _world.get_chunk_root(coord)
			if chunk and (not _pages.has(coord) or not _pages[coord].current(chunk)):
				_expire()
				return


func _expire() -> void:
	if _window.has_area():
		_window = Rect2()
		changed.emit()


func visible_sites(bounds: Rect2, units: float) -> Array[Survey.Site]:
	var result: Array[Survey.Site] = []
	if units > 1.0 or not bounds.has_area():
		return result
	var pos := _player.global_position
	var view := bounds.intersection(Rect2(Vector2(pos.x, pos.z), Vector2.ZERO).grow(RANGE))
	if not view.has_area():
		return result
	# Bins stay attached to world coordinates when panning. Leave a margin
	# around the lens so small player movements use the cached selection.
	var spacing := MINI_CELL if bounds.size.x / units < 200.0 else units * 89.0
	if _spacing != spacing or not _window.encloses(view):
		_spacing = spacing
		_window = view.grow(minf(24.0, spacing))
		_scan()
	for mark in _marks.values():
		if view.has_point(mark.position):
			result.append(mark)
	return result


func _scan() -> void:
	_marks.clear()
	var start := Vector2i((_window.position / WorldGen.CHUNK_SIZE).floor())
	var end := Vector2i((_window.end / WorldGen.CHUNK_SIZE).ceil())
	_active = Rect2i(start, end - start)
	for z in range(start.y, end.y):
		for x in range(start.x, end.x):
			var coord := Vector2i(x, z)
			var chunk := _world.get_chunk_root(coord)
			if not chunk:
				continue
			var page := _pages.get(coord) as Page
			if not page or not page.current(chunk):
				page = _scan_chunk(chunk)
				_pages[coord] = page
			# Two cells across a chunk on the minimap; their edges
			# coincide with chunk boundaries even at negative X and Z.
			if _spacing == MINI_CELL:
				if page.mini.is_empty():
					for site in page.sites:
						_record(page.mini, site)
				_marks.merge(page.mini)
			else:
				for site in page.sites:
					if _window.has_point(site.position):
						_record(_marks, site)


func _scan_chunk(chunk: Node3D) -> Page:
	var page := Page.new()
	page.children = chunk.get_child_count()
	for node in chunk.get_children():
		if node.is_in_group(&"atlas_habitat"):
			var marks: Dictionary = node.get_meta(&"atlas_marks", {})
			for kind: StringName in marks:
				for local: Vector3 in marks[kind]:
					page.add(kind, node.to_global(local))
			for item in node.get_children():
				if item.has_meta(&"atlas_kind"):
					page.add(item.get_meta(&"atlas_kind"), item.global_position)
			continue
		match node.name:
			&"ForestRuin":
				page.add(&"ruin", node.global_position)
			&"Cave":
				page.add(&"cave", node.global_position)
			&"OreicDen":
				page.add(&"den", node.global_position)
			&"VegetationCollision":
				for shape: CollisionShape3D in node.get_children():
					if shape.shape is ConvexPolygonShape3D:
						page.add(&"boulder", shape.global_position)
			_:
				if node is ForestBatch and _trees.has(node.name):
					var origin: Vector3 = node.global_position
					var kind := _trees[node.name]
					for local in node._roots:
						if local.is_finite():
							page.add(kind, origin + local)
				elif node.is_in_group(&"flower_batches"):
					_flowers(page, node)
				elif node is FellingTree and not node.progress.felled:
					# A struck tree leaves its batch before the final cut.
					page.trees.append(node)
					for data: Dictionary in chunk.get_meta("promoted", []):
						if data.position == node.position:
							page.add(_trees[data.species + "_near"], node.global_position)
							break
	return page


func _flowers(page: Page, batch: MultiMeshInstance3D) -> void:
	# Gathering swaps the last visible flower into the vacated slot.
	var buffer: PackedFloat32Array = batch.get_meta("flower_buffer")
	var stride := FlowerPickup._stride(batch)
	var origin := batch.global_position
	page.flowers[batch] = batch.multimesh.visible_instance_count
	for i in page.flowers[batch]:
		page.add(&"flower", origin + FlowerPickup._origin(buffer, i, stride))


## Prefer persistent landmarks, then obstacles, then a plant near the bin
## sample point. A little stable jitter avoids neat rows in dense woods.
func _record(marks: Dictionary[Vector2i, Survey.Site], site: Survey.Site) -> void:
	var point := site.position
	var kind := site.kind
	var cell := Vector2i((point / _spacing).floor())
	if marks.has(cell):
		var previous := marks[cell]
		if PRIORITY[previous.kind] > PRIORITY[kind]:
			return
		if PRIORITY[previous.kind] == PRIORITY[kind]:
			var bits := hash(cell)
			var bias := Vector2(bits & 255, (bits >> 8) & 255) / 255.0
			var center := (Vector2(cell) + bias * .54 + Vector2.ONE * .23) * _spacing
			if center.distance_squared_to(previous.position) <= center.distance_squared_to(point):
				return
	marks[cell] = site
