extends PlayerAppearance
## The inventory supplies the tunic. Keep the baked clothes underneath and
## skip the adventurer's tunic and cape.

func _default_garments() -> Array[String]:
	return []


## Set the base layers after fitting the body, before the inventory snapshots them.
func dress_for_work() -> void:
	$Skeleton3D/LegsCloth.mesh = preload("res://assets/models/clothing/villager_basics/trousers.res")
	$Skeleton3D/FeetCloth.mesh = preload("res://assets/models/clothing/villager_basics/shoes.res")
