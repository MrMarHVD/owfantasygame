extends Node3D
## The same actor as the creative spawn flies above an open meadow. The
## camera follows the torso so the head and trailing tail can move freely.

const MEADOW := Vector2(-84.0, -84.0)

@onready var _camera: Camera3D = $Camera3D
var _dragon := RedDragon.new()
var _auto := true
var _yaw := 0.65
var _pitch := 0.07
var _radius := 16.0
var _focus := Vector3.ZERO
var _clock := 0.0


func _enter_tree() -> void:
	# The world builds its first collision neighborhood around the camera.
	_dragon.position = Vector3(MEADOW.x, WorldGen.get_height(MEADOW.x, MEADOW.y) + 0.08, MEADOW.y)
	$Camera3D.position = _dragon.position + Vector3.UP * 5
	$World/DayNight.hour = 8.5
	$World/DayNight.day_seconds = 0.0
	DragonAudio.prewarm()


func _ready() -> void:
	add_child(_dragon)
	_focus = _dragon.position + Vector3(0, 5.6, 8)
	_process(0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("rematch"):
		get_tree().reload_current_scene()
	elif event.is_action_pressed("jump"):
		_auto = true
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		$Overlay.visible = not $Overlay.visible
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_auto = false
		_yaw -= event.relative.x * 0.005
		_pitch = clampf(_pitch + event.relative.y * 0.005, -0.35, 1.39)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_auto = false
			_radius = clampf(_radius * (0.89 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.12),
					8.0, 165.0)


func _process(delta: float) -> void:
	_clock += delta
	var root := _dragon.get_global_transform_interpolated()
	var forward := root.basis.z
	var opening := 1.0 - smoothstep(0.65, 4.3, _clock)
	var in_air := 0.0
	match _dragon.state:
		&"walk": in_air = smoothstep(2.5, 4.0, _dragon.state_time)
		&"takeoff", &"flight": in_air = 1.0
		&"landing": in_air = 1.0 - smoothstep(1.45, 3.0, _dragon.state_time)
	var fire := 0.0
	if _dragon.state == &"breath":
		fire = 1.0 - smoothstep(3.45, 5.6, _dragon.state_time)
	elif _dragon.state == &"walk":
		# The preview walks after exhaling. Finish the dolly over its first strides.
		fire = 1.0 - smoothstep(3.45, 5.6, RedDragon.ATTACK_DURATION + _dragon.state_time)
	elif _dragon.state == &"flight":
		var strike := _dragon.state_time - RedDragon.AIR_ATTACK
		fire = smoothstep(-1.3, 1.05, strike) * (1.0 - smoothstep(3.45, 5.6, strike))
	elif _dragon.state == &"idle":
		fire = smoothstep(1.75, 4.0, _dragon.state_time)
	var lead := lerpf(-7.0, DragonFire.RANGE * 0.48, fire)
	var height := lerpf(4.8 + 1.9 * in_air, 3.3, fire)
	if _auto:
		# Open on the face, then leave room in front of the snout for the jet.
		var azimuth := atan2(forward.x, forward.z) + 1.13 + sin(_clock * 0.34) * 0.17 + 0.30 * fire
		_yaw = lerp_angle(_yaw, azimuth - opening * 0.48, 1.0 - exp(-3.5 * delta))
		_pitch = lerpf(_pitch, 0.13 + in_air * 0.23, 1.0 - exp(-3.0 * delta))
		var radius := lerpf(43.0 + 5.0 * in_air, DragonFire.RANGE + 28.0, fire)
		var viewport := get_viewport().get_visible_rect().size
		radius *= maxf(1.0, 1.6 * viewport.y / viewport.x)
		_radius = lerpf(_radius, lerpf(radius, 16.0, opening), 1.0 - exp(-4.0 * delta))
		lead = lerpf(lead, 8.0, opening)
	else:
		lead = -2.0
	_focus = _focus.lerp(root.origin + forward * lead + Vector3.UP * height, 1.0 - exp(-5.0 * delta))
	var offset := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	var eye := _focus + offset * _radius
	eye.y = maxf(eye.y, WorldGen.get_height(eye.x, eye.z) + 1.6)
	_camera.position = eye
	_camera.look_at(_focus)
