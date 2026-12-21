extends RefCounted
## Optional geographic constraints for the normal streamed world. All distances
## and relief are in metres. Only this scene owns an instance of the atlas.

const Regions := preload("res://scripts/world/atlas/regions.gd")
const Coast := preload("res://scripts/world/atlas/coast.gd")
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
		# Low, broken caldera rim under the future volcanic region.
		var radius := p.distance_to(Vector2(447, 532))
		var cone := 1.0 - smoothstep(0.0, 110.0, radius)
		range_height = 206.0 * cone - 52.0 * (1.0 - smoothstep(0.0, 16.0, radius))
	ground += range_height * (0.76 + 0.30 * ridge)
	return lerpf(shore, ground, inland)


func _dome(x: float, y: float) -> float:
	var weight := maxf(0.0, 1.0 - x * x - y * y)
	return weight * weight
