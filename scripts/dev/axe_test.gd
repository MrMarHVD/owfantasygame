extends Node3D


func _ready() -> void:
	$Player.position = Vector3(-26, WorldGen.get_height(-26,40)+.1, 40)
	$Player.camera_rig.global_position = $Player.position + Vector3.UP*1.62
	$Player.equip_weapon(&"axe")


func _physics_process(_dt: float) -> void:
	if Input.is_action_just_pressed("rematch"):
		get_tree().reload_current_scene()
