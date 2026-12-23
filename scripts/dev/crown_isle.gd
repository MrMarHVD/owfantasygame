extends "res://scripts/dev/landscape_study.gd"
## Standalone island with an open arena floor and walkable tiered galleries.

const Plan := preload("res://scripts/world/crown_plan.gd")
const Chart := preload("res://scripts/world/crown_chart.gd")
const Strand := preload("res://scripts/world/crown_strand.gd")
const Ground := preload("res://scripts/world/crown_ground.gd")
const Flora := preload("res://scripts/world/crown_flora.gd")
const BUILDERS := {
	"Mainland": preload("res://scripts/world/crown_skyline.gd"),
	"Land": Ground,
	"Tunnels": preload("res://scripts/world/crown_gates.gd"),
	"Stands": preload("res://scripts/world/crown_stands.gd"),
	"Arcades": preload("res://scripts/world/crown_gallery.gd"),
	"Promenade": preload("res://scripts/world/crown_avenue.gd"),
	"Landing": preload("res://scripts/world/crown_landing.gd"),
	"Headlands": preload("res://scripts/world/crown_rocks.gd"),
}
const FAR := 6000.0
const SEA_LEVEL := 0.0
const STATIONS := ["pier", "entrance", "sand", "stands", "bluff", "wood", "beach", "meadow"]
# X, Z, yaw, pitch. The pier and south aisle have elevated walking surfaces.
const VIEWS := [
	Vector4(0, 680, 0, 5),
	Vector4(0, 357, 0, 23),
	Vector4(0, 183, -7, 5), # Keep the arrival view within level-aim spawning range.
	Vector4(0, 221, 0, -10),
	Vector4(-415, -491, -140, -14),
	Vector4(-673, 128, -68, -7),
	Vector4(351, 695, 85, -7),
	Vector4(600, 129, -45, -7),
]
var _previous_culling: bool
var _ground: Ground


func _ready() -> void:
	_previous_culling = get_viewport().use_occlusion_culling
	get_viewport().use_occlusion_culling = true
	Plan.prepare()
	var light := HighroadLight.new()
	light.canopy_query = Plan.canopy
	light.height_query = Plan.get_height
	add_child(light)
	light.build(false)
	light.environment.fog_depth_begin = 60
	light.environment.fog_depth_end = 1690
	light.environment.fog_depth_curve = 1.65
	# Long evening light reaches over the 72 m rim and through both arcades.
	var sunward := Vector3(.81, .34, .49).normalized()
	light.sun.basis = Basis.looking_at(-sunward)
	light.environment.sky.sky_material.set_shader_parameter("sun_direction", sunward)
	light.environment.ambient_light_energy = .57
	light.environment.tonemap_exposure = .97
	light.sun.shadow_bias = .16
	light.sun.shadow_normal_bias = 2.1
	# Keep the high gallery casting onto the sand even behind the camera.
	light.sun.directional_shadow_pancake_size = 285
	light.sun.directional_shadow_max_distance = 625
	_rendering(light.sun, 550)
	for label in BUILDERS:
		var part := Node3D.new()
		part.name = label
		add_child(part)
		BUILDERS[label].build(part)
	_ground = $Land/Survey
	preload("res://scripts/world/crown_destruction.gd").install(self)
	_ground.excavated.connect(Strand.settle.bind($Headlands/Outcrops, _ground))
	var ocean := WaterSurface.new()
	ocean.ocean_only_level = SEA_LEVEL
	ocean.ocean_radius = FAR
	add_child(ocean)
	_start(Chart, Plan.new(), "crown_isle", STATIONS, FAR)
	var forest := Flora.new()
	forest.name = "Woodland"
	add_child(forest)
	forest.setup(camera if camera else player, _ground)


func _exit_tree() -> void:
	get_viewport().use_occlusion_culling = _previous_culling


func _visit(index: int) -> void:
	var view: Vector4 = VIEWS[index]
	var h := _ground.height(view.x, view.y)
	if index == 0:
		h = 2
	elif index == 3:
		h = 37.25
	_place(Vector3(view.x, h, view.y), 1.67, view.z, view.w, 46 if index == 3 else 63)


func _unhandled_key_input(event: InputEvent) -> void:
	# F8 belongs to the shared render scale control.
	if event is InputEventKey and event.keycode == KEY_F8:
		return
	if event is InputEventKey and event.keycode == KEY_F9 and event.pressed and not event.echo:
		_visit(7)
		get_viewport().set_input_as_handled()
	else:
		super(event)


func _water(x: float, z: float) -> float:
	# Swimming and creative placement share WorldGen's dry-ground sentinel.
	return SEA_LEVEL if _ground.height(x, z) < SEA_LEVEL else -INF


func _physics_process(_delta: float) -> void:
	var point := player.position
	if absf(point.x) > Plan.HALF_X + 160 or absf(point.z) > Plan.HALF_Z + 160 or point.y < Plan.SEA_BED:
		_visit(0)
