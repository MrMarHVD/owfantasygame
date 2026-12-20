extends "res://scripts/ui/map/map_atlas.gd"
## North-up survey. Use the playable terrain for every tile, including the
## minimap. The five points are proposed sites, not generated settlements.

const Regions := preload("res://scripts/world/atlas/regions.gd")
const TOWNS := {
	"Madaf": Vector2(204, 83),
	"Gumuoros": Vector2(283, 751),
	"Amenge": Vector2(612, 844),
	"Dugilarans": Vector2(1088, 814),
	"Synunros": Vector2(878, 1161),
}
# Area symbols are regional annotations, never stand-ins for local objects.
# Keep a planned suffix until each study is embedded in this terrain.
const DISTRICTS := [
	[&"peak", Vector2(171, 311), "Alpine"],
	[&"giant", Vector2(505, 374), "Elderwood (planned)"],
	[&"wisteria", Vector2(527, 734), "Magic Forest (planned)"],
	[&"glacier", Vector2(1066, 110), "Frostfall (planned)"],
	[&"caldera", Vector2(447, 532), "Mt. Davimishi"],
	[&"peak", Vector2(1090, 318), "Highlands"],
]
const KEY := {"Meadow": MEADOW, "Forest": FOREST, "Highland": HIGHLAND, "Beach": BEACH, "Ocean": OCEAN}
const STEPS := [0.5, 1.0, 2.0, 4.0, 8.0, 16.0, 22.0]
const EXTENT := Rect2(-5000, -5000, 10000, 10000)


var _town_kinds: Array[StringName] = []


static func town_position(label: String) -> Vector2:
	return Regions.world(TOWNS[label])


func install(player: CharacterBody3D) -> void:
	has_ruins = false
	has_caves = false
	for label: String in TOWNS:
		var kind := StringName(label.to_lower())
		_town_kinds.append(kind)
		landmarks.append(Survey.Site.new(kind, town_position(label), label + " (planned)"))
	player.get_node("Inventory/Map").configure(self, "World survey", KEY, STEPS, 1.0, STEPS.size() - 1)


func visible_sites() -> Array[Survey.Site]:
	var sites: Array[Survey.Site] = landmarks.duplicate()
	if view_units >= 1.5:
		for area: Array in DISTRICTS:
			sites.append(Survey.Site.new(area[0], Regions.world(area[1]), area[2]))
	return sites


func legend_kinds() -> Array[StringName]:
	# The town names are already typeset beside their individual crests.
	var kinds: Array[StringName] = []
	for site in visible_sites():
		if view_bounds.has_point(site.position) and site.kind not in kinds and site.kind not in _town_kinds:
			kinds.append(site.kind)
	return kinds


func opening_center(_player: Vector2) -> Vector2:
	# Leave room under the southern island for the legend and scale bar.
	return Vector2(0, 400)


## The entire continent fits in a few tiles at its opening scale.
## Retain the fine coastline instead of rounding 22 m up to 32 m.
func _grid(span: Vector2, units: float) -> int:
	return mini(super(span, units), int(STEPS.back()))


## Unbounded ocean margins on ultrawide displays should never evict a
## land tile from the shared cache. Keep the one-texel filtering skirt.
func _queue(region: Rect2i, spacing: int, center: Vector2) -> void:
	var bounded := region.intersection(_bounds(EXTENT.grow(Tile.sample_step(spacing)), spacing))
	if bounded.has_area():
		super(bounded, spacing, center)


func draw(control: Control, rect: Rect2, center: Vector2, span: Vector2, metres_per_pixel: float) -> void:
	control.draw_rect(rect, Tile.DEEP)
	super(control, rect, center, span, metres_per_pixel)


func _new_tile() -> SurveyedTile:
	return Relief.new()


class Relief extends SurveyedTile:
	func paint(key: Vector3i) -> void:
		# Bypass the default world's procedural cave and ruin census.
		var relief := Tile.new()
		relief.paint(key)
		image = relief.image
