extends Node3D
## Seed 1337 shorelines in the ordinary exploration world. Face the open water.

@export var spawn: Vector2
@export var heading_degrees := 0.0


func _enter_tree() -> void:
	# World needs the spawn before it builds the first terrain colliders.
	$Player.position = Vector3(spawn.x, WorldGen.get_height(spawn.x, spawn.y) + 0.1, spawn.y)
	$Player/Model.rotation.y = deg_to_rad(heading_degrees)


func _ready() -> void:
	$Player.rotate_camera(0.0, deg_to_rad(3.0))


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("rematch"):
		get_tree().reload_current_scene()
