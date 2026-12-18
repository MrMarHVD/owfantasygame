class_name RuinChest
extends Node3D
## Treasure belongs to the ruin, so streaming a chest out never rerolls it.

const Coffer := preload("res://scripts/world/ruin_coffer.gd")
const WEAPONS := ["longsword", "shortsword", "battleaxe", "bow"]
const ARMOR := ["knight", "soldier", "rust"]
const SLOTS := ["helm", "cuirass", "greaves", "boots"]
const OPEN_ANGLE := -1.82
const REACH_SQUARED := 2.5 * 2.5

var _state: Dictionary
var _lid: Node3D
var _prompt: Label3D
var _player: Node3D


func setup(loot_seed: int, state: Dictionary) -> void:
	_state = state
	if not state.has("remaining"):
		state.remaining = loot(loot_seed)
		state.opened = false


static func loot(loot_seed: int) -> Array[String]:
	var rng := RandomNumberGenerator.new()
	rng.seed = loot_seed
	var items: Array[String] = []
	var roll := rng.randi_range(0, 9)
	if roll < 7:
		items.append(WEAPONS[rng.randi_range(0, WEAPONS.size() - 1)])
	if roll >= 2:
		var style: String = ARMOR[rng.randi_range(0, ARMOR.size() - 1)]
		items.append(style + "_" + SLOTS[rng.randi_range(0, SLOTS.size() - 1)])
	return items


func _ready() -> void:
	_lid = Coffer.build(self)
	set_physics_process(false)
	if _state.opened:
		_lid.rotation.x = OPEN_ANGLE
	if _state.remaining.is_empty():
		return

	add_to_group("inventory_pickups")
	_prompt = Label3D.new()
	_prompt.position = Vector3(0, 1.02, 0.29)
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.font_size = 32
	_prompt.outline_size = 8
	_prompt.pixel_size = 0.0015
	_prompt.fixed_size = true
	_prompt.modulate = Color("ffdfa0")
	_prompt.text = "G   Take treasure" if _state.opened else "G   Open chest"
	_prompt.hide()
	add_child(_prompt)
	_player = get_tree().get_first_node_in_group("player") as Node3D
	set_physics_process(_player != null)


func _physics_process(_delta: float) -> void:
	_prompt.visible = is_instance_valid(_player) and global_position.distance_squared_to(_player.global_position) <= REACH_SQUARED


## Transfer only what fits. A partly emptied coffer stays open and interactive.
func collect(bag: PlayerInventory) -> String:
	var items: Array = _state.remaining
	if items.is_empty():
		return "Chest empty"
	if not _state.opened:
		_state.opened = true
		var swing := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		swing.tween_property(_lid, "rotation:x", OPEN_ANGLE, 0.55)
	var taken := PackedStringArray()
	while not items.is_empty() and bag.add(items.front()):
		taken.append(ItemCatalog.ITEMS[items.pop_front()].name)
	if not items.is_empty():
		_prompt.text = "G   Take treasure"
		if taken.is_empty():
			return "Pack full · " + ItemCatalog.ITEMS[items.front()].name
		return "+ " + taken[0] + " · Pack full"
	remove_from_group("inventory_pickups")
	set_physics_process(false)
	_prompt.hide()
	return "+ " + "  ·  ".join(taken)
