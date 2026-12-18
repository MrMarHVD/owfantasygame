extends FighterSpawner
## Watch one Oreum caster against a mixed patrol, using creative spawns and
## live combat on the starting meadow. The camera is the streaming focus.

const INTRO := 4.0
# A flat, unobstructed stretch of meadow beside the starting ridge.
const MEADOW := Vector2(-45, 19)
const PATROL := [&"shortsword", &"battleaxe", &"longsword", &"shortsword", &"battleaxe"]

@onready var _camera: Camera3D = $Camera3D
@onready var _status: Label = $Overlay/Status
var _caster := AptyneCaster.new()
var _knights: Array[FactionFighter] = []
var _elapsed := 0.0
var _focus := Vector3.ZERO


func _ready() -> void:
	_caster.appearance_seed = 7363
	_caster.position = _ground(0.0, 5.0)
	_caster.rotation.y = PI
	add_child(_caster)
	_focus = _caster.position + Vector3.UP * 1.24
	_camera.position = _focus + Vector3(0.3, 0.18, -3.05)
	_camera.look_at(_focus)
	_status.text = "Oreum Aptyne     ·     Space to skip intro     ·     R to restart"


func _ground(x: float, z: float) -> Vector3:
	x += MEADOW.x
	z += MEADOW.y
	return Vector3(x, WorldGen.get_height(x, z) + 0.08, z)


func _send_patrol() -> void:
	for index in PATROL.size():
		var knight := _fighter(&"knight", 73630 + index) as FactionFighter
		knight.faction = &"knight"
		knight.weapon_kind = PATROL[index]
		var column := index - 2
		knight.position = _ground(column * 1.8, -7.0 + absf(column) * 0.6)
		add_child(knight)
		LOADOUT.outfit(knight)
		_knights.append(knight)


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("rematch"):
		get_tree().reload_current_scene()
		return
	_elapsed += delta
	if _knights.is_empty() and (_elapsed >= INTRO or Input.is_action_just_pressed("jump")):
		_send_patrol()


func _process(delta: float) -> void:
	if _knights.is_empty():
		_camera.position = _focus + Vector3(0, 0.18, -3.05).rotated(Vector3.UP, -0.1 - _elapsed * 0.16)
		_camera.look_at(_focus)
		return
	var alive := is_instance_valid(_caster) and _caster.combatant.action != &"death"
	if not alive:
		_status.text = "Aptyne defeated     ·     R to restart"
		return
	var hp := int(_caster.combatant.sheet.get_stat(&"hp"))
	var mana := int(_caster.combatant.sheet.get_stat(&"mana"))
	var remaining := 0
	var bounds := AABB(_caster.position, Vector3.ZERO)
	for knight in _knights:
		if is_instance_valid(knight) and knight.combatant.action != &"death":
			bounds = bounds.expand(knight.position)
			remaining += 1
	var patrol := "Knights   %d / 5" % remaining if remaining else "Patrol defeated"
	_status.text = "Aptyne   %d HP   %d MP     ·     %s     ·     R to restart" % [hp, mana, patrol]
	# Pull out to frame both ranks, easing closer as the melee closes.
	var follow := 1.0 - exp(-4.0 * delta)
	_focus = _focus.lerp(bounds.get_center() + Vector3.UP * 1.15, follow)
	var distance := 4.2 + bounds.size.length() * 0.66
	var offset := Vector3(0.89, 0.38, -0.25) * distance
	_camera.position = _camera.position.lerp(_focus + offset, follow)
	_camera.look_at(_focus)
