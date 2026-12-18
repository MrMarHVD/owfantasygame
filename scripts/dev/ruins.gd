extends Node3D
## Start on the approach to an actual procedurally placed ruin. The inherited
## main scene handles streaming, collision, pickups and neighbouring biomes.

func _enter_tree() -> void:
	var site := _select_site()
	if site.is_empty():
		push_warning("No nearby forest ruins on this seed. Using the meadow spawn.")
		$Player.position = Vector3(0, WorldGen.get_height(0, 0) + 0.1, 0)
		return
	var yaw := ForestRuin.heading(site)
	var approach: Vector2 = site.center + Vector2(sin(yaw), cos(yaw)) * 11.2
	$Player.position = Vector3(approach.x, WorldGen.get_height(approach.x, approach.y) + 0.1, approach.y)
	$Player/Model.rotation.y = yaw + PI


func _ready() -> void:
	$Player.set_first_person(true)
	$Player.rotate_camera(0.0, deg_to_rad(16.0))


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("rematch"):
		get_tree().reload_current_scene()


## Find nearby real sites in the active world, without changing the world seed.
static func _select_site() -> Dictionary:
	var args := OS.get_cmdline_user_args()
	var flag := args.find("--ruin")
	var number := 1
	if flag >= 0 and flag + 1 < args.size():
		number = maxi(1, int(args[flag + 1]))
	var sites: Array[Dictionary] = []
	for z in range(-32, 32):
		for x in range(-32, 32):
			var site := RuinSites.site(Vector2i(x, z))
			if not site.is_empty():
				sites.append(site)
	if sites.is_empty():
		return {}
	sites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.center.length_squared() < b.center.length_squared())
	return sites[(number - 1) % sites.size()]
