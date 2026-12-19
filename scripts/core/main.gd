extends Node3D
## Entry scene: places the player on the ground at the world origin.

@onready var player: Node3D = $Player
@onready var _sun: DirectionalLight3D = $World/Sun
@onready var _bounce: OmniLight3D = $PlayerBounce
@onready var _rig: Node3D = $Player/CameraRig
@onready var _orbit: Camera3D = $Player/CameraRig/Pitch/Shoulder/SpringArm3D/Camera3D


func _ready() -> void:
	var spawn_height := WorldGen.get_height(0.0, 0.0)
	player.global_position = Vector3(0.0, spawn_height + 1.0, 0.0)
	_bounce.light_cull_mask = PlayerAppearance.HEAD_LAYER | PlayerAppearance.BODY_LAYER | PlayerAppearance.HAND_LAYER


## Approximate diffuse daylight returning from the open side of the canopy.
## Keep its direction tied to the sun as the camera orbits. The world clock
## fades sunlight in caves and caps moonlight at 0.29.
func _process(_delta: float) -> void:
	var daylight := smoothstep(0.30, 1.95, _sun.light_energy)
	var distance := _orbit.global_position.distance_to(_rig.global_position)
	var close := 1.0 - smoothstep(1.8, 3.4, distance)
	_bounce.visible = _orbit.current and _sun.visible and daylight * close > 0.001
	if not _bounce.visible:
		return
	var away := -_sun.global_basis.z
	away.y = 0.0
	var offset := away.normalized().rotated(Vector3.UP, 0.56) * 1.18
	_bounce.global_position = _rig.global_position + offset + Vector3.UP * 0.52
	_bounce.light_energy = 0.59 * daylight * close


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("rematch") and player.combatant.action == &"death":
		get_tree().reload_current_scene()
