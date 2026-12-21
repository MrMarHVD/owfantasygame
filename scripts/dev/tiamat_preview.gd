extends Node3D
## Repeatable meadow fight. Keep exploration controls so players can switch
## between archery, melee and spells as Tiamat takes off and lands.

const MEADOW := Vector2(-84, -84)
const VANGUARD := [Vector2(-4, -17), Vector2(5, -19), Vector2(-9, -24), Vector2(8, -25)]
const SITE := 66119

@onready var _player := $Player
@onready var _hud := $Player/Inventory/Display

var _queen := Tiamat.new()
var _capture := "--capture-tiamat" in OS.get_cmdline_user_args()
var _observe := "--observe" in OS.get_cmdline_user_args()


func _enter_tree() -> void:
	# Place both actors before World builds the initial collision neighbourhood.
	$Player.position = _ground(Vector2(0, -31))
	$Player.creative_mode = _observe or _capture
	$World/DayNight.hour = 10.5
	$World/DayNight.day_seconds = 0.0
	DragonAudio.prewarm()


func _ready() -> void:
	_queen.name = "Tiamat"
	_queen.fighter_seed = SITE
	_queen.position = _ground(Vector2.ZERO)
	_queen.rotation.y = PI
	add_child(_queen)
	_player.rotate_camera(0.0, deg_to_rad(14))
	if _capture:
		$Player/Inventory.hide()
		var review := preload("res://scripts/dev/tiamat_capture.gd").new()
		add_child(review)
		review.start(_queen, _player)
		return

	_player.combatant.impact.connect(_impact.bind(true))
	_queen.combatant.impact.connect(_impact.bind(false))
	var hint := "Observer   ·   Double Space to fly   ·   R to restart" if _observe else "Enchanted weapons   ·   7 Bow   ·   R Restart"
	$Player/Inventory._tell.call_deferred(hint)
	if not _observe:
		_player.combatant.sheet.tags.add_tag(&"weapon.magical")
		var bag: PlayerInventory = $Player/Inventory.bag
		for slot in PlayerInventory.PACK:
			if bag.item(slot) == "bow":
				bag.move(slot, PlayerInventory.BAR + 6)
				break
		_player.equip_weapon(&"bow")

	for i in VANGUARD.size():
		var kind := &"knight" if i < 2 else &"knight_archer"
		var fighter := FighterSpawner.make_fighter(kind, SITE + i, SITE) as FactionFighter
		fighter.position = _ground(VANGUARD[i])
		fighter.faction = &"knight"
		add_child(fighter)
		ArmorLoadout.outfit(fighter, SITE)
		fighter.combatant.sheet.tags.add_tag(&"weapon.magical")


func _ground(offset: Vector2) -> Vector3:
	var point := MEADOW + offset
	return Vector3(point.x, WorldGen.get_height(point.x, point.y) + 0.08, point.y)


func _impact(kind: StringName, on_player: bool) -> void:
	if kind == &"death" and not _player.duel_over:
		_player.duel_over = true
		# Leave the death animation visible before opening the result screen.
		if not on_player:
			await get_tree().create_timer(3.0).timeout
		$Player/Inventory.show()
		_hud.watch([_queen], "Tiamat")
		_hud.show_result(&"death", on_player)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("rematch"):
		get_tree().reload_current_scene()
