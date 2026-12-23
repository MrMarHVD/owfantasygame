extends RefCounted
## Fixed stops on the same 1,254-unit sheet as the coast. Travel, signposts
## and map symbols all use these positions, never a projected screen label.

const Regions := preload("res://scripts/world/atlas/regions.gd")
const START := "Amenge"
const TOWNS := {
	"Madaf": Vector2(204, 83), "Gumuoros": Vector2(283, 751), "Amenge": Vector2(612, 844),
	"Dugilarans": Vector2(1088, 814), "Synunros": Vector2(878, 1161),
}
const LANDINGS := {
	"Bloom Isle": Vector2(769, 824), "Oak Isle": Vector2(879, 824), "Gull Rock": Vector2(971, 848),
	"Twin Pines": Vector2(831, 905), "Hazel Isle": Vector2(906, 903), "South Landing": Vector2(879, 1037),
}
const DISTRICTS := {
	"Alpine": Vector2(171, 311), "Elderwood": Vector2(505, 374), "Magic Forest": Vector2(511, 736),
	"Frostfall": Vector2(1066, 110), "Mt. Davimishi": Vector2(447, 532), "Highlands": Vector2(1090, 318),
	"Tarnmoor": Vector2(259, 505), "Cinder Strand": Vector2(647, 409), "Windscar Heath": Vector2(777, 151),
	"Deciduous": Vector2(1067, 699), "Meadows": Vector2(1004, 482), "Dead Wood": Vector2(275, 668),
	"Spruce": Vector2(433, 637), "Northern Pass": Vector2(924, 144),
}
const CROSSINGS := [
	["Amenge", "Bloom Isle"], ["Bloom Isle", "Oak Isle"], ["Oak Isle", "Gull Rock"],
	["Gull Rock", "Dugilarans"], ["Bloom Isle", "Twin Pines"], ["Twin Pines", "Hazel Isle"],
	["Hazel Isle", "South Landing"],
]
var stops: Dictionary[String, Vector2] = {}
var ferries: Dictionary[String, Array] = {}


func _init() -> void:
	for group: Dictionary in [TOWNS, LANDINGS, DISTRICTS]:
		for label: String in group:
			stops[label] = Regions.world(group[label])
	for pair: Array in CROSSINGS:
		for i in 2:
			var origin: String = pair[i]
			if not ferries.has(origin):
				ferries[origin] = []
			ferries[origin].append(pair[1 - i])


func nearest(point: Vector2) -> String:
	var best := INF
	var label := ""
	for stop in stops:
		var distance := point.distance_squared_to(stops[stop])
		if distance < best:
			best = distance
			label = stop
	return label
