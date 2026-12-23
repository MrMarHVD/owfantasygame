extends "res://scripts/world/wildlife.gd"
## Preview only the authored group. Reuse the normal blood and terrain rules.

@export var hostile_pack := false

@onready var _members := get_children()
@onready var _hud := $"../Player/Inventory/Display"


func _ready() -> void:
	_player.position = Vector3(-26, WorldGen.get_height(-26, 40) + 0.1, 40)
	_player.camera_rig.global_position = _player.position + Vector3.UP * 1.62
	var center := Vector3(-26, 0, 46)
	var coats := {}
	for animal: HerdAnimal in _members:
		animal.position += center
		var seed_value := 1
		while seed_value < 128:
			animal.model.set_coat(seed_value)
			if not coats.has(animal.model.coat_index):
				break
			seed_value += 1
		coats[animal.model.coat_index] = true
		animal.start(center, seed_value, _player)
		animal.rotation.y = PI if hostile_pack else (1.25 if animal.position.x < center.x else -1.25)
		animal._ground()
		animal.combatant.struck.connect(_on_strike)
	if hostile_pack:
		_player.enter_duel(_members[0])
		_player.combatant.struck.connect(_on_strike)
		_hud.watch(_members, "WOLF PACK", "Wolf")
		process_physics_priority = 10


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("rematch"):
		get_tree().reload_current_scene()
		return
	if not hostile_pack or _player.duel_over:
		return
	_player.combatant.sample_blade(_player.animator.blade_segment())
	var nearest: HerdAnimal
	for wolf: HerdAnimal in _members:
		if wolf.state == &"death":
			continue
		if not nearest or wolf.position.distance_squared_to(_player.position) < nearest.position.distance_squared_to(_player.position):
			nearest = wolf
	var lost: bool = _player.combatant.action == &"death"
	if lost or not nearest:
		_player.duel_over = true
		_player.target_locked = false
		_hud.show_result(&"death", lost)
	elif not _player.target_locked or _player.opponent.state == &"death":
		_player.opponent = nearest
