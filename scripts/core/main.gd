extends Node3D
## Entry scene: places the player on the ground at the world origin.

@onready var player: Node3D = $Player


func _ready() -> void:
	var spawn_height := WorldGen.get_height(0.0, 0.0)
	player.global_position = Vector3(0.0, spawn_height + 1.0, 0.0)


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("rematch") and player.combatant.action == &"death":
		get_tree().reload_current_scene()
