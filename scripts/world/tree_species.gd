class_name TreeSpecies
extends RefCounted
## Parameter sets for `TreeGenerator` and the list of deterministic plant
## variants (species + seed) the vegetation system builds at startup.
##
## Per-level arrays are indexed by branch depth (0 = trunk, 1 = limbs, ...).
##   down_angle: degrees between a child and its parent's direction
##   length_ratio: child length as a fraction of tree height (depth 1) or of
##       the parent's length (deeper)
##   up_attraction / gravity: per-metre bending toward / away from the sky
##   leaf_levels_from: shallowest depth that carries leaf cards

const OAK := {
	"height": Vector2(9.0, 12.0), "trunk_radius": Vector2(0.4, 0.55), "trunk_taper": 0.75,
	"trunk_lean": 0.05, "root_flare": 0.55, "root_lobes": 6, "bark_tile": 0.55,
	"levels": 3, "children": [9, 6, 5], "branch_start": 0.28, "child_start": [0.0, 0.0, 0.15, 0.25],
	"profile": "broadleaf",
	"down_angle": [0.0, 55.0, 48.0, 45.0], "length_ratio": [1.0, 0.6, 0.5, 0.42],
	"radius_ratio": [1.0, 0.62, 0.55, 0.5], "up_attraction": [0.02, 0.05, 0.04, 0.02],
	"gravity": [0.0, 0.03, 0.04, 0.02], "wobble": [0.035, 0.12, 0.16, 0.2],
	"leaf_levels_from": 2, "leaf_density": 3.2, "leaf_size": 1.7,
	"leaf": "oak", "bark": "oak",
}

const ASH := {
	"height": Vector2(11.0, 15.0), "trunk_radius": Vector2(0.3, 0.4), "trunk_taper": 0.85,
	"trunk_lean": 0.04, "root_flare": 0.4, "root_lobes": 5, "bark_tile": 0.5,
	"levels": 3, "children": [11, 5, 4], "branch_start": 0.3, "child_start": [0.0, 0.0, 0.2, 0.3],
	"profile": "oval",
	"down_angle": [0.0, 42.0, 45.0, 40.0], "length_ratio": [1.0, 0.42, 0.5, 0.45],
	"radius_ratio": [1.0, 0.55, 0.55, 0.5], "up_attraction": [0.02, 0.07, 0.04, 0.03],
	"gravity": [0.0, 0.02, 0.05, 0.03], "wobble": [0.025, 0.08, 0.12, 0.15],
	"leaf_levels_from": 2, "leaf_density": 3.0, "leaf_size": 1.6,
	"leaf": "ash", "bark": "ash",
}

const BIRCH := {
	"height": Vector2(11.0, 15.0), "trunk_radius": Vector2(0.15, 0.21), "trunk_taper": 1.0,
	"trunk_lean": 0.07, "root_flare": 0.35, "root_lobes": 4, "bark_tile": 0.45,
	"levels": 2, "children": [30, 7], "branch_start": 0.3, "child_start": [0.0, 0.0, 0.2],
	"profile": "oval",
	"down_angle": [0.0, 48.0, 40.0], "length_ratio": [1.0, 0.3, 0.6],
	"radius_ratio": [1.0, 0.35, 0.5], "up_attraction": [0.025, 0.07, 0.0],
	"gravity": [0.0, 0.06, 0.18], "wobble": [0.02, 0.09, 0.12],
	"leaf_levels_from": 1, "leaf_density": 3.6, "leaf_size": 1.25,
	"leaf": "birch", "bark": "birch",
}

const SPRUCE := {
	"height": Vector2(13.0, 18.0), "trunk_radius": Vector2(0.28, 0.36), "trunk_taper": 1.0,
	"trunk_lean": 0.015, "root_flare": 0.5, "root_lobes": 5, "bark_tile": 0.5,
	"levels": 2, "children": [52, 6], "branch_start": 0.12, "child_start": [0.0, 0.0, 0.15],
	"profile": "conical", "whorled": true, "flat_leaves": true,
	"down_angle": [0.0, 78.0, 55.0], "length_ratio": [1.0, 0.25, 0.42],
	"radius_ratio": [1.0, 0.3, 0.5], "up_attraction": [0.03, 0.03, 0.02],
	"gravity": [0.0, 0.14, 0.12], "wobble": [0.01, 0.05, 0.1],
	"leaf_levels_from": 1, "leaf_density": 3.0, "leaf_size": 1.4,
	"leaf": "conifer", "bark": "spruce",
}

const SHRUB := {
	"height": Vector2(1.4, 2.2), "trunk_radius": Vector2(0.025, 0.04), "trunk_taper": 1.0,
	"stems": 9, "stem_spread_degrees": 50.0, "bark_tile": 0.3,
	"levels": 2, "children": [6, 4], "branch_start": 0.15, "child_start": [0.0, 0.0, 0.2],
	"profile": "bush",
	"down_angle": [0.0, 45.0, 40.0], "length_ratio": [1.0, 0.45, 0.5],
	"radius_ratio": [1.0, 0.6, 0.6], "up_attraction": [0.15, 0.1, 0.05],
	"gravity": [0.05, 0.1, 0.1], "wobble": [0.1, 0.15, 0.2],
	"leaf_levels_from": 0, "leaf_density": 4.5, "leaf_size": 0.75,
	"leaf": "shrub", "bark": "ash",
}

const HAZEL := {
	"height": Vector2(2.2, 3.4), "trunk_radius": Vector2(0.03, 0.05), "trunk_taper": 1.0,
	"stems": 10, "stem_spread_degrees": 40.0, "bark_tile": 0.3,
	"levels": 2, "children": [6, 4], "branch_start": 0.2, "child_start": [0.0, 0.0, 0.2],
	"profile": "bush",
	"down_angle": [0.0, 40.0, 40.0], "length_ratio": [1.0, 0.38, 0.5],
	"radius_ratio": [1.0, 0.6, 0.6], "up_attraction": [0.08, 0.06, 0.03],
	"gravity": [0.08, 0.12, 0.12], "wobble": [0.06, 0.12, 0.18],
	"leaf_levels_from": 0, "leaf_density": 3.6, "leaf_size": 0.9,
	"leaf": "hazel", "bark": "oak",
}

## Tree variants: species parameters + seed. Each becomes one MultiMesh per chunk.
const TREE_VARIANTS := [
	{"name": "oak_a", "species": OAK, "seed": 101},
	{"name": "oak_b", "species": OAK, "seed": 202},
	{"name": "ash_a", "species": ASH, "seed": 303},
	{"name": "ash_b", "species": ASH, "seed": 404},
	{"name": "birch_a", "species": BIRCH, "seed": 505},
	{"name": "birch_b", "species": BIRCH, "seed": 606},
	{"name": "spruce_a", "species": SPRUCE, "seed": 707},
]

const BUSH_VARIANTS := [
	{"name": "shrub_a", "species": SHRUB, "seed": 1101},
	{"name": "shrub_b", "species": SHRUB, "seed": 1202},
	{"name": "hazel_a", "species": HAZEL, "seed": 1303},
]
