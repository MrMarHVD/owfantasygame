class_name HighroadChart
extends "res://scripts/ui/map/map_atlas.gd"
## Layer the survey of the pass, the town's own chart and a fine road trace.
## Both views sample the same three textures at every zoom level.

const District := preload("res://scripts/dev/city_map.gd")
const Gate := preload("res://scripts/highroad/highroad_town_gate.gd")
const KEY := {
	"Meadow": District.KEY.Garden, "Forest": District.KEY.Tree, "Rock": Color("857e72"),
	"Road": District.KEY.Street, "House": District.KEY.House, "Tower": District.KEY.Tower,
}
const RANGE := Rect2(-440, -608, 892, 1200)
const PITCH := 2
const TOWN := Rect2(-62, -62, 124, 124)
const ROAD := Rect2(-36, 45, 72, 255)

var _district: District
var _road: ImageTexture
var _terrain: ImageTexture
var _paper: Image
var _task := -1


func _init(plan: Dictionary) -> void:
	_district = District.new(plan)
	add_child(_district)
	_road = ImageTexture.create_from_image(_trace())


func _ready() -> void:
	super()
	if not _terrain:
		var size := Vector2i(RANGE.size / PITCH)
		_paper = Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
		_task = WorkerThreadPool.add_task(_survey.bind(_paper), false, "Survey the Highroad")
		set_process(true)


func _exit_tree() -> void:
	if has_pending():
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func has_pending() -> bool:
	return _task != -1


func _process(_delta: float) -> void:
	if WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_terrain = ImageTexture.create_from_image(_paper)
		_paper = null
		set_process(false)
		changed.emit()


static func _trace() -> Image:
	var size := Vector2i(ROAD.size * District.RESOLUTION)
	var path := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for row in size.y:
		var z := ROAD.position.y + (row + 0.5) / District.RESOLUTION
		var x := roundi((HighroadPlan.road_x(z) - ROAD.position.x) * District.RESOLUTION)
		var radius := roundi(2.3 * District.RESOLUTION / absf(HighroadPlan.heading(z).z))
		path.fill_rect(Rect2i(x - radius - 3, row, radius * 2 + 6, 1), District.CURB)
		path.fill_rect(Rect2i(x - radius, row, radius * 2, 1), KEY.Road)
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
		District._disc(path, tower, 2.1, District.OUTLINE)
		District._disc(path, tower, 1.65, KEY.Tower)
		District._disc(path, tower - District.SUN * 0.32, 0.9, Color("ffe49e"))
	path.generate_mipmaps()
	return path


static func _elevations(z: float, width: int) -> PackedFloat32Array:
	var row := PackedFloat32Array()
	row.resize(width + 2)
	for i in row.size():
		row[i] = HighroadPlan.height(RANGE.position.x + (i - 0.5) * PITCH, z)
	return row


## Three rolling rows give a Sobel gradient without repeated terrain queries.
## Light the slopes from the northwest and raise the snow line on sunny faces.
static func _survey(image: Image) -> void:
	var north := _elevations(RANGE.position.y - 0.5 * PITCH, image.get_width())
	var row := _elevations(RANGE.position.y + 0.5 * PITCH, image.get_width())
	var grain := RandomNumberGenerator.new()
	grain.seed = HighroadPlan.SEED
	for j in image.get_height():
		var z := RANGE.position.y + (j + 0.5) * PITCH
		var road_x := HighroadPlan.road_x(z)
		var south := _elevations(z + PITCH, image.get_width())
		for i in image.get_width():
			var x := RANGE.position.x + (i + 0.5) * PITCH
			var y := row[i+1]
			var dx := (north[i+2] - north[i] + 2.0 * (row[i+2] - row[i]) + south[i+2] - south[i]) / (8 * PITCH)
			var dz := (south[i] - north[i] + 2.0 * (south[i+1] - north[i+1]) + south[i+2] - north[i+2]) / (8 * PITCH)
			var slope := sqrt(dx*dx + dz*dz)
			var light := (dx + dz) / (1.0 + slope)
			var forest := 0.0
			if y < 34.0:
				forest = HighroadPlan.canopy(x, z) * smoothstep(3.0, 6.5, absf(x - road_x))
			var rock := maxf(smoothstep(18.0, 34.0, y), smoothstep(0.72, 1.6, slope))
			var snow := smoothstep(64.0, 98.0, y - light * 11.0)
			var c := KEY.Meadow.lerp(KEY.Forest, forest).lerp(KEY.Rock, rock).lerp(Color("eeebdb"), snow)
			var shade := clampf(light * 0.45 + grain.randf_range(-0.09, 0.09), -0.52, 0.52)
			c = c.lerp(Color("fbdda3") if shade > 0 else Color("162634"), absf(shade))
			# Fade into the flat garden background along the district boundary.
			var edge := maxf(absf(x), absf(z))
			image.set_pixel(i, j, KEY.Meadow.lerp(c, smoothstep(62.0, 72.0, edge)))
		north = row
		row = south
	image.generate_mipmaps()


func request(_center: Vector2, _span: Vector2, _metres_per_pixel: float) -> void:
	# The whole pass is resident, including areas behind the current view.
	pass


func draw(control: Control, rect: Rect2, center: Vector2, span: Vector2, metres_per_pixel: float) -> void:
	var view := Rect2(center - span * 0.5, span)
	var scale := rect.size / span
	if _terrain:
		_layer(control, rect, view, scale, RANGE, _terrain)
	else:
		control.draw_rect(rect, KEY.Meadow)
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
