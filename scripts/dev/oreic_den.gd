extends Node3D
## Visit a real site using the normal player and streaming system. Only
## the timing, patrol odds and observer's neutrality are preview overrides.

const EVENING_SECONDS := 120.0
const NIGHT_START := 19.0

@export var occupied := true

var site: Dictionary
var _plan: CavePlan
var _origin: Vector3
var _clock_label: Label
var _minute := -1
var _phase := -1


func _enter_tree() -> void:
	var args := OS.get_cmdline_user_args()
	var flag := args.find("--site")
	var number := 1
	if flag >= 0 and flag + 1 < args.size():
		number = maxi(1, int(args[flag + 1]))
	site = select_site(occupied, number)
	if site.is_empty():
		push_error("No suitable cave in the search area")
		$Player.position = Vector3(0, WorldGen.get_height(0, 0) + 1, 0)
		return
	_plan = CavePlan.new(site.seed, occupied, occupied)
	_origin = CavePlan.origin(site)
	$World/Caves.showcase_seed = site.seed
	if occupied:
		$World/DayNight.hour = NIGHT_START - EVENING_SECONDS * 24.0 / $World/DayNight.day_seconds
		$World/DayNight.set_underground(1.0)
		_view(KEY_F5)
	else:
		_view(KEY_F7)


func _ready() -> void:
	$Player.set_first_person(true)
	if site.is_empty() or not occupied:
		return
	var layer := CanvasLayer.new()
	add_child(layer)
	_clock_label = Label.new()
	layer.add_child(_clock_label)
	_clock_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_clock_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_clock_label.position.y = 15
	_clock_label.add_theme_font_size_override("font_size", 15)
	_clock_label.add_theme_constant_override("outline_size", 5)
	_clock_label.add_theme_color_override("font_outline_color", Color(0.04, 0.025, 0.08, 0.94))
	_clock_label.modulate = Color("decfeb")


func _process(_delta: float) -> void:
	if not _clock_label:
		return
	var minutes := int($World/DayNight.hour * 60)
	var cave := $World/Caves.caves.get(WorldGen.chunk_coord_for(_origin)) as OreicDen
	var phase := int(cave.visit.phase) if cave and cave.visit else -1
	if minutes == _minute and phase == _phase:
		return
	_minute = minutes
	_phase = phase
	var stage := "Night watch" if $World/DayNight.is_night() else "Night watch at 19:00"
	match phase:
		PrisonVisit.Phase.APPROACH:
			stage = "Aptyne heading to the jail    ·    F4"
		PrisonVisit.Phase.DRAIN, PrisonVisit.Phase.PAUSE:
			stage = "Jail    ·    F4"
	_clock_label.text = "OREIC DEN    ·    %02d:%02d    ·    %s" % [minutes / 60, minutes % 60, stage]


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.is_action_pressed("rematch"):
		get_tree().reload_current_scene()
	elif not site.is_empty():
		if event.keycode == KEY_N:
			$World/DayNight.hour = 6.5 if $World/DayNight.is_night() else NIGHT_START
		elif event.keycode == KEY_F7 or (occupied and event.keycode in [KEY_F4, KEY_F5, KEY_F6]):
			_view(event.keycode)


func _view(key: Key) -> void:
	var point := _origin + Vector3(1.65, 0, 8)
	var look := _origin
	if key == KEY_F4:
		var jail := _plan.rooms[_plan.jail_index]
		var cave := $World/Caves.caves.get(WorldGen.chunk_coord_for(_origin)) as OreicDen
		var side := 1.0 if cave and cave.visit and cave.visit.cell == 1 else -1.0
		point = _origin + jail * Vector3(-side * 0.85, 0, 2.55)
		look = _origin + jail * Vector3(side * 2.2, 0, -0.05)
	elif key == KEY_F5:
		var lab := _plan.rooms[0]
		point = _origin + lab * Vector3(-0.55, 0, 1.8)
		look = _origin + lab * Vector3(-1.1, 0, -2.4)
	elif key == KEY_F6:
		point = _origin + CavePlan.HALL + Vector3(2.6, 0, 3.65)
		look = _origin + CavePlan.HALL
	else:
		point.y = WorldGen.get_height(point.x, point.z)
	var yaw := atan2(look.x - point.x, look.z - point.z)
	$Player.position = point + Vector3.UP * 0.08
	$Player.velocity = Vector3.ZERO
	$Player/Model.rotation.y = yaw
	if is_node_ready():
		$Player._model_yaw = yaw
		$Player._camera_yaw = yaw + PI
		$Player._camera_pitch = -0.13
		$Player.camera_rig.global_position = point + Vector3.UP * 1.61


static func select_site(den: bool, number: int) -> Dictionary:
	var sites: Array[Dictionary] = []
	for z in range(-40, 40):
		for x in range(-40, 40):
			var found := CaveSites.site(Vector2i(x, z))
			if not found.is_empty() and found.den == den:
				sites.append(found)
	if sites.is_empty():
		return {}
	sites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.center.length_squared() < b.center.length_squared())
	return sites[(number - 1) % sites.size()]
