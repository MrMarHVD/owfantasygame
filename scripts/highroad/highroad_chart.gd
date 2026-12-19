class_name HighroadChart
extends "res://scripts/ui/map/map_atlas.gd"
## The illustrated pass spans a fixed survey. The district, trees along the
## road, stone outcrops, gate and road follow their gameplay plans at all zooms.

const Underground := preload("res://scripts/highroad/catacomb_chart.gd")
const TERRAIN := preload("res://assets/textures/map/highroad.webp")
const District := preload("res://scripts/dev/city_map.gd")
const Gate := preload("res://scripts/highroad/highroad_town_gate.gd")
const KEY := {
	"Meadow": District.KEY.Garden, "Forest": District.KEY.Tree, "Rock": Color("817561"),
	"Road": District.KEY.Street, "House": District.KEY.House, "Tower": District.KEY.Tower,
}
const RANGE := Rect2(-456, -608, 912, 1216)
const TOWN := Rect2(-62, -62, 124, 124)
const ROAD := Rect2(-36, 45, 72, HighroadLane.END - 45)

var _floor: Underground
var _below := false
var _surface_marks: Array[Survey.Site]
var _map: Control
var _district: District
var _road: ImageTexture


func _init(plan: Dictionary) -> void:
	_district = District.new(plan)
	add_child(_district)
	_road = ImageTexture.create_from_image(_trace())
	landmarks.append(Survey.Site.new(&"gate", Vector2(HighroadPlan.road_x(53), 53), "South Gate"))
	landmarks.append(Survey.Site.new(&"town", District._xz(plan.plaza)))
	landmarks.append_array(_district.landmarks)
	var shrine := HighroadWalls._bed(212, 1)
	landmarks.append(Survey.Site.new(&"shrine", Vector2(shrine.x, shrine.z), "Sun Shrine"))

	var lip := CatacombMouth.frame().origin
	landmarks.append(Survey.Site.new(&"cave", Vector2(lip.x, lip.z), "Highroad Catacomb"))


func bind_depth(display: Control, plan: CatacombPlan) -> void:
	_map = display
	_floor = Underground.new(plan)
	_surface_marks = landmarks.duplicate()
	_map.configure(self, "The Highroad", KEY, [0.15, 0.68, 0.8], 0.65)


func underground(value: bool) -> void:
	if _below == value:
		return
	_below = value
	if value:
		landmarks.clear()
		var lip := CatacombMouth.frame().origin
		landmarks.append(Survey.Site.new(&"cave", Vector2(lip.x, lip.z), "To the Highroad"))
		_map.configure(self, "Highroad Catacomb", Underground.KEY, [.09, .21, .34], .32)
	else:
		landmarks.assign(_surface_marks)
		_map.configure(self, "The Highroad", KEY, [0.15, 0.68, 0.8], 0.65)
	changed.emit()


## Show both ends of the pass at the default scale. Follow the player out
## of this framing when flying past either end or over the mountains.
func opening_center(player: Vector2) -> Vector2:
	if _below:
		return _floor.bounds.get_center() + Vector2(0, 7)
	if absf(player.x) <= 120 and player.y >= -45 and player.y <= 310:
		return Vector2(0, 147)
	return player


static func _trace() -> Image:
	var size := Vector2i(ROAD.size * District.RESOLUTION)
	var path := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for row in size.y:
		var z := ROAD.position.y + (row + 0.5) / District.RESOLUTION
		var x := roundi((HighroadPlan.road_x(z) - ROAD.position.x) * District.RESOLUTION)
		var radius := roundi(2.3 * District.RESOLUTION / absf(HighroadPlan.heading(z).z))
		path.fill_rect(Rect2i(x - radius - 5, row, radius * 2 + 10, 1), District.CURB)
		path.fill_rect(Rect2i(x - radius, row, radius * 2, 1), KEY.Road)
		path.fill_rect(Rect2i(x - radius + 5, row, radius * 2 - 10, 1), Color("ffebbb"))
	# City symbols are measured from the district's upper left corner.
	var offset := -ROAD.position - District.ORIGIN
	for crag: Vector4 in HighroadRocks.CRAGS:
		var foot := Vector2(HighroadPlan.road_x(crag.y) + crag.x, crag.y) + offset
		District._disc(path, foot, crag.z, KEY.Rock.darkened(0.25))
		District._disc(path, foot - District.SUN * crag.z * 0.23, crag.z * 0.8, KEY.Rock.lightened(0.12))
	for oak: Vector4 in HighroadForest.VETERANS:
		var crown := Vector2(HighroadPlan.road_x(oak.y) + oak.x, oak.y) + offset
		District._disc(path, crown, 1.65 * oak.w, KEY.Forest.darkened(0.2))
		District._disc(path, crown - District.SUN * 0.46, 1.24 * oak.w, Color("50855a"))
	for side in [-1, 1]:
		var tower := Vector2(HighroadPlan.road_x(53.0) + Gate.TOWER_X * side, 53) + offset
		District._disc(path, tower, 3.2, District.OUTLINE)
		District._disc(path, tower, 2.65, KEY.Tower)
		District._disc(path, tower - District.SUN * 0.32, 0.9, Color("ffe49e"))
	path.generate_mipmaps()
	return path


func request(_center: Vector2, _span: Vector2, _metres_per_pixel: float) -> void:
	# The whole pass is resident, including areas behind the current view.
	pass


func draw(control: Control, rect: Rect2, center: Vector2, span: Vector2, metres_per_pixel: float) -> void:
	var view := Rect2(center - span * 0.5, span)
	var scale := rect.size / span
	if _below:
		_layer(control, rect, view, scale, _floor.bounds, _floor.texture)
		return
	_layer(control, rect, view, scale, RANGE, TERRAIN)
	var town := view.intersection(TOWN)
	if town.has_area():
		var target := Rect2(rect.position + (town.position - view.position) * scale, town.size * scale)
		_district.draw(control, target, town.get_center(), town.size, metres_per_pixel)
	_layer(control, rect, view, scale, ROAD, _road)


static func _layer(control: Control, rect: Rect2, view: Rect2, scale: Vector2, bounds: Rect2, texture: Texture2D) -> void:
	var area := view.intersection(bounds)
	if not area.has_area():
		return
	var pixels := texture.get_size() / bounds.size
	var target := Rect2(rect.position + (area.position - view.position) * scale, area.size * scale)
	var source := Rect2((area.position - bounds.position) * pixels, area.size * pixels)
	control.draw_texture_rect_region(texture, target, source)
