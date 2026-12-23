extends SceneTree
## Measure the transformed tips over the road, including the rise of the bank.
const Magic := preload("res://scripts/world/atlas/magic.gd")


# Capture the poses before upload. The headless renderer has no instance buffer.
class Grove extends Magic:
	var transforms := {}

	func _batch(mesh: Mesh, poses: Array[Transform3D]) -> MultiMesh:
		var batch := super(mesh, poses)
		transforms[batch] = poses
		return batch


func _initialize() -> void:
	WorldGen.atlas = WorldGen.AtlasLand.new()
	var roads := WorldGen.atlas.roads
	var grove := Grove.new()
	var lowest := INF
	var count := 0
	# Cover the coastal slope, the bend near the grove and the southern approach.
	for coord: Vector2i in [Vector2i(-5, 1), Vector2i(-4, 3), Vector2i(-17, 12), Vector2i(-5, 22)]:
		var tile := Node3D.new()
		tile.position = WorldGen.chunk_origin(coord)
		grove.populate(tile, coord)
		for host in tile.get_children():
			if not host.has_node("Racemes"):
				continue
			var flowers: MultiMesh = host.get_node("Racemes").multimesh
			var bounds := flowers.mesh.get_aabb().grow(.072)
			for spray: Transform3D in grove.transforms[flowers]:
				var box: AABB = tile.transform * host.transform * spray * bounds
				var p := box.get_center()
				var reach := Vector2(box.size.x, box.size.z).length() * .5
				if roads.distance_to(Vector2(p.x, p.z)) > roads.HALF_WIDTH + .25 + reach:
					continue
				count += 1
				lowest = minf(lowest, box.position.y - WorldGen.get_height(p.x, p.z))
		tile.free()
	WorldGen.atlas = null
	print(count, " roadside sprays, minimum clearance ", lowest, " m")
	if count < 100 or lowest < 3.0:
		push_error("Missing or low wisteria arches over the road")
		quit(1)
	else:
		quit()
