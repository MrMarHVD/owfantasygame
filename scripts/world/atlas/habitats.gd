extends RefCounted
## Additional close-range features of the illustrated world. The terrain,
## common tree stands and grass keep their normal far and near passes.
const RADIUS := 2
const BUDGET_US := 2200
const Magic := preload("res://scripts/world/atlas/magic.gd")
const Elder := preload("res://scripts/world/atlas/elder.gd")
const Glacier := preload("res://scripts/world/atlas/glacier.gd")
const Crags := preload("res://scripts/world/atlas/crags.gd")
const Havens := preload("res://scripts/world/atlas/havens.gd")
const GENERATORS := {
	&"magic": Magic, &"elderwood": Elder, &"frostfall": Glacier,
	&"alpine": Crags, &"highlands": Crags, &"strand": Crags, &"volcano": Crags,
	&"tarn": Havens, &"dead": Havens, &"heath": Havens, &"meadows": Havens,
	&"islet1": Havens, &"islet2": Havens, &"islet3": Havens, &"islet4": Havens, &"islet5": Havens,
}
var _library: Dictionary[Script, RefCounted] = {}
var _center := Vector2i.MAX
var _pending: Array[Vector2i] = []


## A teleport replaces the queue. The world owns the lifetime of the meshes
## and collision shapes, including the extra ring retained across boundaries.
func update(world: Node3D, center: Vector2i) -> void:
	if center != _center:
		_center = center
		_pending.clear()
		for z in range(-RADIUS, RADIUS + 1):
			for x in range(-RADIUS, RADIUS + 1):
				var coord := center + Vector2i(x, z)
				var root: Node3D = world.get_chunk_root(coord)
				if not root or not root.has_meta(&"surveyed"):
					_pending.append(coord)
		_pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return (a - center).length_squared() > (b - center).length_squared())
	if _pending.is_empty():
		return
	var deadline := Time.get_ticks_usec() + BUDGET_US
	while not _pending.is_empty():
		var coord := _pending.back() as Vector2i
		var root: Node3D = world.get_chunk_root(coord)
		if not root:
			return
		_pending.pop_back()
		populate(root, coord)
		if Time.get_ticks_usec() >= deadline:
			return


func populate(root: Node3D, coord: Vector2i) -> void:
	root.set_meta(&"surveyed", true)
	var bounds := Rect2(Vector2(coord) * WorldGen.CHUNK_SIZE, Vector2.ONE * WorldGen.CHUNK_SIZE)
	var center := bounds.get_center()
	if WorldGen.atlas.coast.distance(center.x, center.y) < -bounds.size.length() * .5:
		return
	var used: Array[Script] = []
	for region in WorldGen.atlas.regions.overlapping(bounds):
		var generator: Script = GENERATORS.get(region)
		if not generator or generator in used:
			continue
		used.append(generator)
		if not _library.has(generator):
			_library[generator] = generator.new()
		var layer := Node3D.new()
		layer.name = generator.resource_path.get_file().get_basename().capitalize()
		layer.add_to_group(&"atlas_habitat")
		root.add_child(layer)
		_library[generator].populate(layer, coord)
