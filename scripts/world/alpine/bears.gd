extends RefCounted
## Widely spaced patches of fruiting undergrowth support one bear each.

const Bear := preload("res://scenes/characters/brown_bear.tscn")
const Bush := preload("res://scripts/world/alpine/currant.gd")
const Valley := preload("res://scripts/world/alpine/valley.gd")


class Territory extends Node3D:
	var land: Valley
	var player: Node3D
	var rng := RandomNumberGenerator.new()
	var bushes: Array[Bush]
	var resident: HerdAnimal

	func spawn() -> void:
		if resident:
			resident.queue_free()
		resident = Bear.instantiate()
		resident.land = land
		resident.bushes = bushes
		add_child(resident)
		resident.start(global_position, rng.randi(), player)
		resident.combatant.impact.connect(_on_impact)

	func _on_impact(kind: StringName) -> void:
		if kind != &"death":
			return
		arrive_later(rng.randf_range(180, 300))

	func arrive_later(seconds: float) -> void:
		await get_tree().create_timer(seconds, false).timeout
		# Avoid popping in or replacing a carcass near an observer.
		while player.global_position.distance_to(global_position) < 110.0 \
				or (resident and player.global_position.distance_to(resident.global_position) < 110.0):
			await get_tree().create_timer(10.0, false).timeout
		spawn()


func build(layer: Node3D, land: Valley, key := Vector2i.ZERO) -> void:
	var player := layer.get_tree().get_first_node_in_group("player")
	var ranges := PackedVector2Array()
	# The grove viewpoint borders the first feeding ground.
	var away := key != Vector2i.ZERO
	var clearing := Rect2(Valley.bounds(key)).grow(-32)
	for i in (1 if away else 6):
		var rng := RandomNumberGenerator.new()
		rng.seed = WorldGen.chunk_seed(key if away else Vector2i(i, 0), land.seed + 712)
		if away and rng.randf() > .46:
			return
		for attempt in 120:
			var p := Vector2(rng.randf_range(-245, 245), rng.randf_range(-310, 138))
			if away:
				p = clearing.position + clearing.size * Vector2(rng.randf(), rng.randf())
				if land.height(p.x, p.y) - Valley.datum(p.y) > 105:
					continue
			elif i == 0:
				p = Vector2(rng.randf_range(-33, -23), rng.randf_range(-23, -17))
			if not _site(land, p, ranges):
				continue
			var plots := PackedVector2Array()
			for trial in 36:
				var offset := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3.5, 8.0)
				var tip := p + offset
				if not _site(land, tip, plots, 1.45) or not _open(land, p, offset):
					continue
				plots.append(tip)
				if plots.size() == 3:
					break
			if plots.size() < 2:
				continue
			var den := Territory.new()
			den.name = "Range%d" % i
			den.position = Vector3(p.x, land.height(p.x, p.y), p.y)
			den.land = land
			den.player = player
			den.rng = rng
			layer.add_child(den)
			for tip in plots:
				var bush := Bush.new()
				bush.plant(rng.randi())
				den.add_child(bush)
				bush.global_position = Vector3(tip.x, land.height(tip.x, tip.y), tip.y)
				den.bushes.append(bush)
			if (rng.randf() < .56 if away else ranges.size() % 2 == 0):
				den.spawn()
			else:
				den.arrive_later(rng.randf_range(50, 160))
			ranges.append(p)
			break


func _site(land: Valley, p: Vector2, ranges: PackedVector2Array, spacing := 110.0) -> bool:
	for other in ranges:
		if other.distance_to(p) < spacing:
			return false
	return land.tree_cover(p.x, p.y) > .48 and land.slope(p.x, p.y) < .28 \
			and not land.blocked(p.x, p.y)


func _open(land: Valley, p: Vector2, offset: Vector2) -> bool:
	var steps := ceili(offset.length() / .3)
	var side := offset.normalized().orthogonal()
	for i in range(-3, steps + 1):
		var q := p + offset * float(i) / steps
		if land.slope(q.x, q.y) > .42:
			return false
		for w: float in [-.45, -.22, 0, .22, .45]:
			var point := q + side * w
			if land.blocked(point.x, point.y):
				return false
	return true
