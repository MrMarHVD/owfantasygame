class_name FighterGrid
extends RefCounted
## Live horizontal buckets for sight and formation checks. Keep the original
## faction group intact for inspectors, corpses and other non-AI consumers.
const GROUP := &"faction_fighters"
const TRACKED := &"indexed_fighters"
const CELL := 16.0
const SMALL_ROSTER := 16

static var _cells: Dictionary[Vector2i, Array] = {}
var _actor: CharacterBody3D
var _cell := Vector2i.MAX


func _init(actor: CharacterBody3D) -> void:
	_actor = actor
	actor.add_to_group(TRACKED)
	actor.tree_exiting.connect(_leave)
	actor.tree_entered.connect(update)
	actor.combatant.impact.connect(_impact)
	# Local changes arrive immediately, even for a teleport between two
	# scans in one physics tick. Global changes also cover moving parents.
	actor.set_notify_local_transform(true)
	actor.set_notify_transform(true)
	update()


func _impact(kind: StringName) -> void:
	if kind == &"death":
		_leave()


func _leave() -> void:
	if _cell == Vector2i.MAX:
		return
	var occupants := _cells[_cell]
	occupants.erase(_actor)
	if occupants.is_empty():
		_cells.erase(_cell)
	_cell = Vector2i.MAX


func update() -> void:
	if not _actor.is_inside_tree() or _actor.combatant.action == &"death":
		return
	var point := _actor.global_position
	var next := Vector2i(floori(point.x / CELL), floori(point.z / CELL))
	if next != _cell:
		_leave()
		_cell = next
		_cells.get_or_add(next, []).append(_actor)


## A direct group query is cheaper for small encounters. Also support actors
## added solely via the public faction group, without movement notifications.
static func nearby(tree: SceneTree, center: Vector3, radius: float) -> Array[Node]:
	var size := tree.get_node_count_in_group(GROUP)
	if size <= SMALL_ROSTER or size != tree.get_node_count_in_group(TRACKED):
		return tree.get_nodes_in_group(GROUP)
	var buckets: Array[Array] = []
	var count := 0
	var point := Vector2(center.x, center.z)
	# Leave boundary decisions to the original 3D sight and horizontal
	# reach checks, which round differently near the flanking threshold.
	var extent := radius + 0.001
	var lo := Vector2i(((point - Vector2.ONE * extent) / CELL).floor())
	var hi := Vector2i(((point + Vector2.ONE * extent) / CELL).floor())
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var key := Vector2i(x, z)
			if _cells.has(key):
				var occupants := _cells[key]
				count += occupants.size()
				# In a tight melee, sorting the entire crowd would cost
				# more than walking the engine's already ordered group.
				if count > size / 2:
					return tree.get_nodes_in_group(GROUP)
				buckets.append(occupants)
	var result: Array[Node] = []
	for occupants in buckets:
		for actor: CharacterBody3D in occupants:
			var pos := actor.global_position
			if point.distance_squared_to(Vector2(pos.x, pos.z)) <= extent * extent:
				result.append(actor)
	# Sight breaks ties by first encounter. Flanking also uses the first
	# qualifying ally. Preserve scene-tree order across bucket crossings.
	result.sort_custom(func(a: Node, b: Node) -> bool: return b.is_greater_than(a))
	return result
