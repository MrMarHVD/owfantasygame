extends Node3D
## Explore the nearest rocky clearing on seed 1337.

const SPAWN := Vector2(23.4, 202.5)


func _enter_tree() -> void:
	# World builds terrain collision around the player in its own _ready().
	var ground := WorldGen.get_height(SPAWN.x, SPAWN.y)
	$Player.position = Vector3(SPAWN.x, ground + 0.1, SPAWN.y)


func _ready() -> void:
	$Player.rotate_camera(0.0, deg_to_rad(3.0))


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("rematch"):
		get_tree().reload_current_scene()
