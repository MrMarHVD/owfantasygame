extends "res://scripts/ui/map/map_atlas.gd"
## North-up relief from the local valley. The stream and forest margins
## follow the same metre coordinates as the player's position and compass.

const KEY := {"Meadow": MEADOW, "Evergreens": FOREST, "Highland": HIGHLAND, "River": LAKE}
const RANGE := Rect2(-420, -500, 840, 740)
const STEP := 2
var _texture: ImageTexture


func _init(land: RefCounted) -> void:
	has_caves = false
	has_ruins = false
	var size := Vector2i(RANGE.size) / STEP
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var north := PackedFloat32Array()
	north.resize(size.x)
	for row in size.y:
		var z := RANGE.position.y + (row + 0.5) * STEP
		var river: float = land.river_x(z)
		var radius: float = land.width(z)
		var west := 0.0
		for column in size.x:
			var x := RANGE.position.x + (column + 0.5) * STEP
			var height: float = land.height(x, z)
			var bank := absf(x - river) - radius
			var color := LAKE
			if bank > -1:
				var shade := 0.0
				if row and column:
					shade = clampf((north[column] - west) * 0.14, -0.32, 0.28)
				color = MEADOW.lerp(FOREST, land.tree_cover(x, z))
				color = color.lerp(HIGHLAND, smoothstep(48, 96, height))
				color = BEACH.lerp(color, smoothstep(0, 4, bank))
				color = color.lightened(shade) if shade > 0 else color.darkened(-shade)
				color = LAKE.lerp(color, smoothstep(-1, 1, bank))
			image.set_pixel(column, row, color)
			north[column] = height
			west = height
	image.generate_mipmaps()
	_texture = ImageTexture.create_from_image(image)


func request(_center: Vector2, _span: Vector2, _metres_per_pixel: float) -> void:
	# The entire valley fits in one texture.
	pass


func draw(control: Control, rect: Rect2, center: Vector2, span: Vector2, _metres_per_pixel: float) -> void:
	var view := Rect2(center - span * 0.5, span)
	_layer(control, rect, view, rect.size / span, RANGE, _texture)
