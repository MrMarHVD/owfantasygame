extends "res://scripts/world/vegetation.gd"
## Deterministic isolated targets using the normal chunk and collision path.

func _place_trees(coord: Vector2i, origin: Vector3) -> Dictionary:
	if coord != Vector2i(-1, 0):
		return super._place_trees(coord, origin)
	var trees := {}
	var x := -26.0
	for name in ["birch_a", "ash_a", "oak_a", "spruce_a"]:
		var p := Vector3(x, WorldGen.get_height(x,41.28)-.05, 41.28)
		trees[name] = [Transform3D(Basis.IDENTITY, p - origin)]
		x += 5.0
	return trees


func _place_bushes(_coord: Vector2i, _origin: Vector3, _trees: Dictionary) -> Dictionary:
	return {}


func _place_rocks(_coord: Vector2i, _origin: Vector3) -> Dictionary:
	return {}
