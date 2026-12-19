extends RefCounted
## Worker-local survey of permanent surface landmarks. Reuse the same site
## queries as chunk streaming so distant map tiles need no loaded scenes.

class Site:
	var kind: StringName
	var position: Vector2
	var label: String

	func _init(type: StringName, point: Vector2, title := "") -> void:
		kind = type
		position = point
		label = title


var sites: Array[Site] = []


func survey(bounds: Rect2) -> void:
	sites = in_rect(bounds)


## Chunks and chart tiles use different grids. A site belongs to its centre's
## half-open tile, even if its owner chunk overlaps two or more tiles.
static func in_rect(bounds: Rect2) -> Array[Site]:
	var result: Array[Site] = []
	var start := Vector2i((bounds.position / WorldGen.CHUNK_SIZE).floor())
	var end := Vector2i((bounds.end / WorldGen.CHUNK_SIZE).ceil())
	for z in range(start.y, end.y):
		for x in range(start.x, end.x):
			var coord := Vector2i(x, z)
			var ruin := RuinSites.site(coord)
			if not ruin.is_empty():
				if bounds.has_point(ruin.center):
					result.append(Site.new(&"ruin", ruin.center, "Forest Ruin"))
				continue
			var cave := CaveSites.site(coord)
			if cave.is_empty() or not bounds.has_point(cave.center):
				continue
			if cave.den:
				result.append(Site.new(&"den", cave.center, "Oreic Den"))
			else:
				result.append(Site.new(&"cave", cave.center, "Cave"))
	return result
