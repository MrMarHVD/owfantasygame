extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/wild_wolves.gd
## Exercise a real streamed pack with exploration controls and no duel logic.

var _failed := false
var _blocks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, reason: String) -> void:
	if not condition:
		push_error(reason)
		_failed = true


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var player := current_scene.get_node("Player")
	var world := current_scene.get_node("World")
	for i in 40:
		await physics_frame
	var wolves: Array = world.get_chunk_root(Vector2i(-1, -1)).get_children().filter(
			func(child: Node) -> bool: return child.is_in_group("wolves"))
	_check(wolves.size() >= 2, "Starter pack missing")
	var wolf: HerdAnimal = wolves[0]
	var other: HerdAnimal = wolves[1]
	_check(not wolf._hunting and not other._hunting, "Distant pack should patrol")
	# Bring just one member onto the open ground in front of the player.
	wolf.global_position = player.global_position + Vector3.BACK * 7
	wolf._ground()
	wolf.rotation.y = PI
	player.combatant.impact.connect(func(kind: StringName) -> void:
		if kind == &"block":
			_blocks += 1)
	var draw := InputEventAction.new()
	draw.action = "toggle_sword"
	draw.pressed = true
	player._unhandled_input(draw)
	Input.action_press("guard")
	for i in 250:
		await physics_frame
		if _blocks:
			break
	Input.action_release("guard")
	_check(not player.opponent and wolf._hunting, "Exploration wolf should pursue without provocation")
	_check(_blocks > 0 and player.combatant.sheet.get_stat(&"hp") == 1000.0, "Player must be able to block a bite")
	for i in 210:
		await physics_frame
		if player.combatant.sheet.get_stat(&"hp") < 1000.0:
			break
	_check(player.combatant.sheet.get_stat(&"hp") < 1000.0, "Unblocked bite should damage the player")
	wolf.global_position = player.global_position + Vector3.BACK * 40
	wolf._ground()
	await physics_frame
	await physics_frame
	_check(not wolf._hunting, "Escaping should end pursuit")
	wolf.global_position = player.global_position + Vector3.BACK * 22
	other.global_position = wolf.global_position + Vector3.RIGHT * 4
	wolf._ground()
	other._ground()
	var source := player.get_node("Combatant") as Combatant
	SpellRules.hit(source.sheet, wolf.combatant, source.sheet.database.get_spell(&"ice_storm"))
	await physics_frame
	await physics_frame
	_check(wolf._hunting and other._hunting, "Attack should alert the pack outside notice range")
	player.combatant.sheet.stats.set_base_value(&"hp", 0)
	await physics_frame
	await physics_frame
	_check(not wolf._hunting and not other._hunting, "Dead players cannot be pursued")
	quit(int(_failed))
