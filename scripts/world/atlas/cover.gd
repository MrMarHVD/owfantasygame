extends RefCounted
## Regional companions to the larger biome features. These rules apply to
## the shared tree and shrub scatter, before collision and billboard batching.

const BARE := [&"dead", &"frostfall", &"volcano", &"strand", &"islet3"]
const CONIFERS := [&"alpine", &"highlands", &"spruce", &"islet4"]
## Horizontal reach of the seeded near meshes below 3 m, rounded up.
## Reserve only low branches so tall crowns can still arch over the trail.
const LOW_REACH := {
	"oak_a": 4.4, "oak_b": 5.8, "ash_a": 1.8, "ash_b": 1.4,
	"birch_a": 2.4, "birch_b": 3.1, "spruce_a": 5.2, "spruce_b": 6.3,
	"shrub_a": 1.8, "shrub_b": 2.2, "hazel_a": 2.7,
	"GnarledOak": 7.2, "SilverSnag": 1.8, "StormShard": 5.0, "BareAsh": 1.6,
}
const TREE_SHARE := {
	&"magic": 0.16, &"elderwood": 0.11,
	&"heath": 0.07, &"tarn": 0.07, &"meadows": 0.16,
	&"islet1": 0.29, &"islet5": 0.45,
}


## Filter individual roots, including meadow groves crossing a district
## boundary. The additional roll is independent of variant and orientation.
static func tree_scale(region: StringName, x: float, z: float, height: float) -> float:
	if region in BARE:
		return 0.0
	if region == &"alpine" or region == &"highlands":
		var exposure := smoothstep(109., 180., height - WorldGen.SEA_LEVEL)
		var shelter := (WorldGen.chunk_seed(Vector2i(floori(x), floori(z)), 6303) & 1023) / 1024.0
		# Keep glades between stands even below the treeline. Taper the
		# first rows back from bends, where low spruce fans hide the exit.
		if region == &"alpine":
			var distance := WorldGen.atlas.roads.distance_to(Vector2(x, z))
			var share := lerpf(.12, .32, smoothstep(8., 21., distance))
			if shelter >= share * (1.0 - exposure):
				return 0.0
			return lerpf(.82, .49, exposure)
		if shelter < exposure:
			return 0.0
		return lerpf(.91, .49, exposure)
	if TREE_SHARE.has(region):
		var roll := (WorldGen.chunk_seed(Vector2i(floori(x), floori(z)), 6281) & 1023) / 1024.0
		if roll >= TREE_SHARE[region]:
			return 0.0
	match region:
		&"heath":
			return 0.67
		&"tarn", &"islet4":
			return 0.87
		&"spruce":
			return 1.1
	return 1.0


## Leave the two deciduous forests to the normal moisture-dependent mix.
static func species(region: StringName, roll: float) -> String:
	if region in CONIFERS:
		return "spruce"
	match region:
		&"islet2":
			return "oak"
		&"tarn", &"heath":
			return "birch"
		&"elderwood":
			return "spruce" if roll < 0.62 else "ash"
		&"magic":
			return "oak" if roll < 0.70 else "ash"
	return ""


static func above_snow(height: float) -> bool:
	# Both ridges are above the highest lowland, even at the lee edge.
	return height - WorldGen.SEA_LEVEL > 145.0


static func shrub_scale(region: StringName) -> float:
	if region in BARE:
		return 0.0
	if region in CONIFERS or region in [&"heath", &"tarn"]:
		return 0.46
	if region == &"meadows":
		# Keep open grassland sightlines even where woodland thickets spill over.
		return 0.56
	if region == &"magic" or region == &"elderwood":
		# Let the tall trunks and low fungi show through the bracken.
		return 0.65
	return 1.0


## Keep the same gatherable flowers, with more muted palettes in shaded
## or exposed habitats. The existing drift noise still selects each patch.
static func flower(region: StringName, drift: float, fallback: String) -> String:
	match region:
		&"magic", &"islet1":
			return "campion" if drift < 0.5 else "knapweed"
		&"elderwood", &"spruce", &"islet4":
			return "daisy" if drift < 0.56 else "buttercup"
		&"alpine", &"highlands":
			return "cornflower" if drift < 0.48 else "daisy"
		&"heath":
			return "knapweed"
		&"tarn":
			return "buttercup"
	return fallback
