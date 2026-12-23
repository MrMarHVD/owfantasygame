class_name HighroadPlan
extends RefCounted
## A fixed series of bends and overlooks, with a common height field for
## the road, forest, foundations and map. Travel from south to north (-Z).

const SEED := 32671
const START := 286.0
const STATIONS := [
	# Northing (Z), lateral offset (X), finished road elevation (Y)
	Vector3(42, 0.78, 0), Vector3(60, 0.78, 0), Vector3(84, -2.5, 1.7),
	Vector3(110, -9, 5), Vector3(137, -4, 7.6), Vector3(158, 6, 6.3),
	Vector3(180, 14, 3.0), Vector3(206, 7, -1.1), Vector3(228, -6.5, -3.7),
	Vector3(247, -11.5, -6.1), Vector3(266, -6, -8.1), Vector3(288, 1, -9.8),
	Vector3(316, 0, -10.6), Vector3(340, -7, -11)
]


## Cubic Hermite interpolation with derivatives in metres, even for uneven
## station spacing.
static func _profile(z: float, axis: int) -> float:
	if z <= STATIONS[1].x:
		return STATIONS[1][axis]
	for i in range(1, STATIONS.size() - 1):
		var a: Vector3 = STATIONS[i]
		var b: Vector3 = STATIONS[i + 1]
		if z > b.x:
			continue
		var prev: Vector3 = STATIONS[i - 1]
		var after: Vector3 = STATIONS[mini(i + 2, STATIONS.size() - 1)]
		var t := (z - a.x) / (b.x - a.x)
		var ma := 0.0 if i == 1 else (b[axis] - prev[axis]) / (b.x - prev.x)
		var mb := 0.0 if after == b else (after[axis] - a[axis]) / (after.x - a.x)
		return lerpf(a[axis], b[axis], t*t*(3.0 - 2.0*t)) + (b.x-a.x)*t*(1.0-t)*lerpf(ma, -mb, t)
	return STATIONS[-1][axis]


static func road_x(z: float) -> float:
	return _profile(z, 1)


static func grade(z: float) -> float:
	return _profile(z, 2)


static func heading(z: float) -> Vector3:
	return Vector3(road_x(z - 0.5) - road_x(z + 0.5), 0.0, -1.0).normalized()


static func height(x: float, z: float) -> float:
	var radius := sqrt(x*x + z*z)
	if radius <= 62.0:
		return 0.0
	var d := absf(x - road_x(z))
	var cut := smoothstep(3.45, 14.5, d) if z > 40.0 else 1.0
	cut = lerpf(cut, 1.0, smoothstep(320.0, 340.0, z))
	var crown := 0.055 * (1.0 - smoothstep(0.2, 3.2, d)) if z > 62.0 else 0.0
	var surface := grade(z) + crown + HighroadTerrain.relief(x,z) * cut
	# The flagstones outside the tomb rest on a narrow level shelf.
	var lip := CatacombMouth.LIP
	if absf(z - lip.z) < 6.0 and x > lip.x - 7.0 and x < lip.x + 5.0:
		var blend := smoothstep(-7.0, -3.8, x - lip.x) * smoothstep(5.0, 0.0, x - lip.x)
		surface = lerpf(surface, lip.y, blend * smoothstep(6.0, 3.0, absf(z - lip.z)))
	return surface * smoothstep(62.0, 76.0, radius)


## Reserve light wells at the mountain prospect and the final turn. A band
## of trees on the far side of the road still frames the open view.
static func canopy(x: float, z: float) -> float:
	var dx := x - road_x(z)
	var density := smoothstep(63.0, 91.0, z) * (1.0 - smoothstep(318.0, 359.0, z))
	density *= 1.0 - smoothstep(65.0, 102.0, absf(x))
	var opening := smoothstep(118.0, 144.0, z) * (1.0 - smoothstep(152.0, 186.0, z))
	density *= 1.0 - opening * smoothstep(-9.0, 6.0, dx)
	var glade := Vector2(dx + 15.0, z - 232.0).length()
	density *= lerpf(0.09, 1.0, smoothstep(4.0, 21.0, glade))
	return density


## Retained water after a shower. Sheltered hollows stay damp as the
## exposed saddle dries. Coordinate the vegetation, road and soil in metres.
static func moisture(x: float, z: float) -> float:
	var shade := canopy(x, z)
	var low := 1.0 - smoothstep(0.0, 9.0, grade(z))
	var hollow := maxf(1.0 - smoothstep(2.0, 15.0, absf(z - 229.0)),
			1.0 - smoothstep(1.0, 11.0, absf(z - 261.0)))
	var pockets := sin(0.43 * x + 0.18 * z + sin(0.31 * z)) * cos(0.49 * z - 0.17 * x)
	return clampf(0.14 + 0.15 * low + shade * (0.21 + 0.29 * hollow) + pockets * 0.15, 0.0, 1.0)
