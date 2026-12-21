extends RefCounted
## Optional geographic constraints for the normal streamed world. All distances
## and relief are in metres. Only this scene owns an instance of the atlas.

const SUMMIT: Vector2 = preload("res://scripts/world/atlas/itinerary.gd").DISTRICTS["Mt. Davimishi"]
const Regions := preload("res://scripts/world/atlas/regions.gd")
const Coast := preload("res://scripts/world/atlas/coast.gd")
var summit := Regions.world(SUMMIT)
var basins: Dictionary[Vector2i, Vector4] = {}
var coast := Coast.new()
var regions := Regions.new()
var roads := preload("res://scripts/world/atlas/roads.gd").new()


## Retain the normal seed's forest openings within the larger mapped stands.
func forest_weight(x: float, z: float, noise: float) -> float:
	var cover := regions.cover(x, z)
	if cover == 0.0:
		return 0.0
	return smoothstep(0.37, 0.56, cover + noise * 0.62) * smoothstep(8.0, 34.0, coast.distance(x, z))


## Coast distance fixes the sign at every scale. The first few metres of
## dry sand share the seabed gradient. Hills appear behind the beach.
func elevation(x: float, z: float, distance: float, hills: float, ridge: float) -> float:
	var shore := 0.105 * minf(distance, 145.0)
	if distance <= 6.0:
		return shore
	var inland := smoothstep(6.0, 245.0, distance)
	var ground := maxf(4.0, 23.0 + 0.78 * hills)
	var p := Vector2(x, z) / Regions.METRES + Vector2.ONE * Regions.HALF
	var range_height := 0.0
	if p.x < 340.0:
		# The north-west ridge runs down the long axis of the peninsula.
		var axis := 146.0 + 0.19 * (p.y - 194.0)
		range_height = 158.0 * _dome((p.x - axis) / 132.0, (p.y - 275.0) / 240.0)
	elif p.x > 960.0:
		var axis := 1090.0 + 0.22 * (p.y - 318.0)
		range_height = 270.0 * _dome((p.x - axis) / 113.0, (p.y - 344.0) / 272.0)
	elif p.y > 420.0 and p.y < 653.0:
		# Low, broken caldera rim around the summit trail.
		var radius := p.distance_to(SUMMIT)
		var cone := 1.0 - smoothstep(0.0, 110.0, radius)
		# The floor is a broad ash bed. Keep the small undulations, but
		# postpone the steep inner lip until beyond the summit landing.
		range_height = lerpf(154.0, 206.0 * cone, smoothstep(5.5, 16.0, radius))
		ridge = lerpf(0.74, ridge, smoothstep(5.5, 11.0, radius))
	ground += range_height * (0.76 + 0.30 * ridge)
	return lerpf(shore, ground, inland)


func _dome(x: float, y: float) -> float:
	var weight := maxf(0.0, 1.0 - x * x - y * y)
	return weight * weight


## One basin per water cell at most. Fit the whole feather inside the region
## and clear the graded roads before any terrain or foliage jobs are started.
func plan_basins(seed_value: int, spacing: float, feather: float, terrain: Callable) -> void:
	basins.clear()
	var rng := RandomNumberGenerator.new()
	var extent := ceili(5000.0 / spacing)
	for z in range(-extent, extent):
		for x in range(-extent, extent):
			var cell := Vector2i(x, z)
			var corner := Vector2(cell) * spacing
			rng.seed = hash([seed_value, x, z, 8137])
			for attempt in 4:
				var p := corner + Vector2(rng.randf_range(.27, .73), rng.randf_range(.27, .73)) * spacing
				var region := regions.region_at(p.x, p.y)
				if region != &"tarn" and (attempt > 0 or region not in [&"alpine", &"frostfall"]):
					continue
				var radius := rng.randf_range(27., 52.) if region == &"tarn" else rng.randf_range(21., 42.)
				var buffer := radius + feather
				if coast.distance(p.x, p.y) <= buffer + 24.:
					continue
				var area := Rect2(p, Vector2.ZERO).grow(buffer)
				if regions.overlapping(area).size() != 1 or _road_near(area):
					continue
				var level: float = terrain.call(p.x, p.y) - 1.4
				var steep := false
				for k in 8:
					var q := p + Vector2.from_angle(TAU * k / 8.) * radius
					if absf(terrain.call(q.x, q.y) - level) > 7.:
						steep = true
						break
				if not steep:
					basins[cell] = Vector4(p.x, p.y, radius, level)
					break


func _road_near(area: Rect2) -> bool:
	var lo := Vector2i((area.position / roads.CELL).floor())
	var hi := Vector2i((area.end / roads.CELL).floor())
	for z in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			if roads.intersects_chunk(Vector2i(x, z)):
				return true
	return false
