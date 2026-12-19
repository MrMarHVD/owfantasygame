extends "res://scripts/ui/map/map_atlas.gd"
## North-up relief from the local valley. The stream and forest margins
## follow the same metre coordinates as the player's position and compass.

const KEY := {"Meadow": MEADOW, "Evergreens": FOREST, "Highland": HIGHLAND, "River": LAKE}
const Valley := preload("res://scripts/world/alpine/valley.gd")


func _init() -> void:
	has_caves = false
	has_ruins = false


func _new_tile() -> SurveyedTile:
	return Relief.new()


class Relief extends SurveyedTile:
	func paint(key: Vector3i) -> void:
		var land := Valley.new()
		image = Image.create(EDGE, EDGE, false, Image.FORMAT_RGB8)
		var north := PackedFloat32Array()
		north.resize(EDGE)
		for row in EDGE:
			var z := (key.y * SIZE + row - .5) * key.z
			var west := 0.0
			for column in EDGE:
				var x := (key.x * SIZE + column - .5) * key.z
				var height := land.height(x, z)
				var bank := land.bank(x, z)
				var color := LAKE
				if bank > -1:
					var shade := 0.0
					if row and column:
						shade = clampf((north[column] - west) * .28 / key.z, -.32, .28)
					color = MEADOW.lerp(FOREST, land.tree_cover(x, z))
					color = color.lerp(HIGHLAND, smoothstep(48, 96, height - Valley.datum(z)))
					color = BEACH.lerp(color, smoothstep(0, 4, bank))
					color = color.lightened(shade) if shade > 0 else color.darkened(-shade)
					color = LAKE.lerp(color, smoothstep(-1, 1, bank))
				image.set_pixel(column, row, color)
				north[column] = height
				west = height
