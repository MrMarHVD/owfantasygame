class_name ForestRuin
extends Node3D
## One streamed sanctuary. The masonry and garden belong to the chunk.
## Only its inventory state survives when the chunk unloads.

var _site_seed: int
var _state: Dictionary


func place(chunk: Node3D, site: Dictionary, state: Dictionary) -> void:
	name = "ForestRuin"
	_site_seed = site.seed
	_state = state
	var center: Vector2 = site.center
	var y := WorldGen.get_height(center.x, center.y)
	position = chunk.to_local(Vector3(center.x, y, center.y))
	rotation.y = heading(site)
	chunk.add_child(self)
	RuinKit.prefetch()


## Face across a contour where possible. The entrance has the widest rigid
## footing, so sample its two piers before choosing which way the court opens.
static func heading(site: Dictionary) -> float:
	var start: float = (site.seed & 1023) * TAU / 1024.0
	var best := start
	var smallest := INF
	for i in 8:
		var yaw := start + i * TAU / 8.0
		var gate: Vector2 = site.center + Vector2(sin(yaw), cos(yaw)) * 4.5
		var offset := Vector2(cos(yaw), -sin(yaw)) * 2.93
		var slope := absf(WorldGen.get_height(gate.x + offset.x, gate.y + offset.y)
				- WorldGen.get_height(gate.x - offset.x, gate.y - offset.y))
		if slope < smallest:
			smallest = slope
			best = yaw
	return best


## The aisle is continuous from the gate to a treasure alcove. Broken side
## walls, a colonnade or a side shrine can survive on either side of it.
static func plan(site_seed: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = site_seed
	var result: Array[Dictionary] = []
	var style := rng.randi_range(0, 2)
	var flank := rng.randf_range(6.25 if style == 2 else 5.25, 6.4)
	var sign_x := -1.0 if rng.randi() % 2 else 1.0
	var chest_x := 0.0
	result.append(_piece("gate", 0, 4.5, 0))
	match style:
		0: # Processional court. One or both rows of columns have survived.
			for side in [-1, 1]:
				for row in 3:
					if rng.randf() > 0.24 or row == 0:
						result.append(_piece("pillar", side * 3.45, 1.8 - row * 2.95, rng.randf_range(-0.2, 0.2)))
			result.append(_piece("relic", 0, -7.05, 0))
		1: # The shrine and treasure occupy opposite bays of the rear wall.
			chest_x = sign_x * rng.randf_range(1.9, 2.65)
			result.append(_piece("relic", -chest_x, -5.65, sign_x * 0.37))
			result.append(_piece("wall", chest_x, -6.35, 0))
			result.append(_piece("pillar", 0, -3.15, rng.randf_range(-0.3, 0.3)))
		2: # Collapsed cloister with a votive standing off the central axis.
			chest_x = sign_x * rng.randf_range(0.25, 1.15)
			result.append(_piece("wall", -2.65, -6.65, 0))
			result.append(_piece("wall", 2.65, -6.65, PI))
			result.append(_piece("relic", -sign_x * 3.5, -1.45, sign_x * PI * 0.5))
			result.append(_piece("pillar", sign_x * 3.65, 0.9, 0))
	for side in [-1, 1]:
		var facing: float = -side * PI * 0.5
		if rng.randf() > 0.22:
			result.append(_piece("wall", side * flank, 1.65, facing + rng.randf_range(-0.12, 0.12)))
		if style == 0 or (style == 2 and side == sign_x):
			result.append(_piece("wall", side * flank, -3.55, facing + PI))
		if rng.randf() > 0.45:
			result.append(_piece("pillar", side * rng.randf_range(4.4, 6.8), 6.8, -side * 0.4))
	result.append(_piece("chest", chest_x, rng.randf_range(-3.85, -2.55), -0.12 * chest_x))
	return result


static func _piece(kind: String, x: float, z: float, yaw: float) -> Dictionary:
	return {"kind": kind, "position": Vector3(x, 0, z), "yaw": yaw}


func _process(_delta: float) -> void:
	if not RuinKit.is_ready():
		return
	set_process(false)
	var pieces: Array[Node3D] = []
	for slot in plan(_site_seed):
		var piece: Node3D
		if slot.kind == "chest":
			var chest := RuinChest.new()
			chest.setup(_site_seed, _state)
			piece = chest
		else:
			piece = RuinKit.piece(slot.kind)
		piece.set_meta("kind", slot.kind)
		var p := to_global(slot.position)
		p.y = WorldGen.get_height(p.x, p.z)
		piece.position = to_local(p)
		piece.rotation.y = slot.yaw
		add_child(piece)
		pieces.append(piece)
	RuinGarden.decorate(self, pieces, _site_seed)
