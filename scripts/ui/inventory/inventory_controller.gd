extends CanvasLayer
## Local player's inventory. This layer stays interactive while gameplay is paused.

const BAR := PlayerInventory.BAR
const WEAPONS := {"longsword": &"sword", "axe": &"axe"}
const DIRECTIONS := {
	KEY_LEFT: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT,
	KEY_UP: Vector2i.UP, KEY_DOWN: Vector2i.DOWN,
}

@onready var player: CharacterBody3D = get_parent()
@onready var panel: Control = $Panel
var bag := PlayerInventory.new()
var opened := false
var selected := 0
var _weapon := ""
var _previous_mouse := Input.MOUSE_MODE_VISIBLE
var _message := ""
var _remaining := 0.0


func _ready() -> void:
	bag.stock()
	bag.changed.connect(_bag_changed)
	panel.focused.connect(_focus)
	panel.clicked.connect(_click)
	panel.activated.connect(_use.bind(MOUSE_BUTTON_RIGHT))
	panel.moved.connect(_move)
	# Opponents and equipment are assigned after the player's children are ready.
	_start.call_deferred()


func _start() -> void:
	if not is_inside_tree():
		return
	player.spells.changed.connect(_refresh)
	player.spells.notice.connect(_tell)
	$Display.setup(player)
	if player.opponent:
		panel.set_bottom_inset(panel.HINT_INSET)
	_refresh()


func _weapon_id() -> String:
	if player.spells.equipped():
		return ""
	if player.opponent:
		return "longsword"
	if player.sword_drawn:
		return "axe" if player.combatant.using_axe else "longsword"
	return ""


func _process(delta: float) -> void:
	if _remaining > 0.0:
		_remaining -= delta
		if _remaining <= 0.0:
			_message = ""
			_refresh()
	# Also reflect direct E/Q draws, cutscenes and duel setup.
	if _weapon != _weapon_id():
		_refresh()


## Spell assignments refer to pack items, just like shortcuts.
func _bag_changed() -> void:
	for left in [true, false]:
		var id: StringName = player.spells.spell(left)
		if id != &"" and bag.quantity(id) == 0:
			player.equip_spell(&"", left)
	_refresh()


func _refresh() -> void:
	_weapon = _weapon_id()
	var active := -1
	if _weapon != "":
		for index in range(BAR, PlayerInventory.SLOTS):
			if bag.item(index) == _weapon:
				active = index
				break
	var slots := bag.snapshot(_weapon, player.spells.spell(true), player.spells.spell(false))
	if bag.is_spell(selected):
		var spell: SpellDef = player.combatant.sheet.database.get_spell(slots[selected].id)
		slots[selected].category = "Spell  ·  %d mana" % spell.costs[&"mana"]
	panel.render(slots, selected, opened, active, _message)


func _tell(message: String) -> void:
	_message = message
	_remaining = 1.8
	_refresh()


func _focus(index: int) -> void:
	if opened and selected != index:
		selected = index
		_refresh()


func _move(source: int, destination: int) -> void:
	if not opened:
		return
	if bag.move(source, destination):
		_focus(destination)
	else:
		_tell("That item does not fit here")


func _click(index: int) -> void:
	_focus(index)
	if bag.is_spell(index):
		_use(index, MOUSE_BUTTON_LEFT)


func _use(index: int, button := MOUSE_BUTTON_NONE) -> void:
	var id := bag.item(index)
	if id == "":
		return
	if player.duel_over or player.combatant.action == &"death":
		_tell("Encounter ended")
		return
	var definition: Dictionary = PlayerInventory.ITEMS[id]
	if bag.is_spell(index):
		var left: bool = definition.default_left if button == MOUSE_BUTTON_NONE else button == MOUSE_BUTTON_LEFT
		if not player.equip_spell(id, left):
			_tell("Cannot change spells right now")
	elif WEAPONS.has(id):
		if player.opponent and (id != "longsword" or not player.spells.equipped()):
			_tell("Weapon fixed for this encounter")
			return
		var draw := _weapon_id() != id
		player.equip_weapon(WEAPONS[id] if draw else &"")
		if (_weapon_id() == id) != draw:
			_tell("Cannot switch weapons right now")
			return
		_refresh()
	elif definition.has("slot"):
		if not bag.toggle_armour(index):
			_tell("Pack full")
		else:
			_tell(("Equipped " if bag.item(definition.slot) == id else "Removed ") + definition.name)
	elif definition.has("pool"):
		var stats: StatsComponent = player.combatant.sheet.stats
		var pool: StringName = definition.pool
		if stats.get_fraction(pool) >= 1.0:
			_tell("Health full" if pool == &"hp" else "Stamina full")
			return
		stats.add_to_base_value(pool, definition.amount)
		bag.remove(index)
		_tell("Used " + definition.name)
	else:
		_tell(definition.name + " · Crafting material")


func _toggle() -> void:
	opened = not opened
	$Display.visible = not opened
	if opened:
		_previous_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		player._attack_pressed = false
		player.spells.cancel_input()
	else:
		Input.mouse_mode = _previous_mouse
	get_tree().paused = opened
	_message = ""
	_remaining = 0.0
	_refresh()


func _exit_tree() -> void:
	if opened:
		get_tree().paused = false
		Input.mouse_mode = _previous_mouse


## Resolve once per key press. Pickups stay in the world on capacity failure.
func _pick_up() -> void:
	if player.duel_over or player.combatant.action == &"death":
		return
	var nearest: Node3D
	var best := 2.5 * 2.5
	get_tree().call_group("pickup_sources", "prepare_pickup", player.global_position)
	for candidate: Node3D in get_tree().get_nodes_in_group("inventory_pickups"):
		if candidate.is_queued_for_deletion() or not candidate.is_visible_in_tree():
			continue
		var distance := player.global_position.distance_squared_to(candidate.global_position)
		if distance <= best:
			best = distance
			nearest = candidate
	if not nearest:
		_tell("Nothing in reach")
		return
	var id: String = nearest.pickup_id()
	var count: int = nearest.pickup_count()
	if bag.add(id, count):
		nearest.collected()
		_tell("+%d  %s" % [count, PlayerInventory.ITEMS[id].name])
	else:
		_tell("Pack full")


func _input(event: InputEvent) -> void:
	if not opened and get_tree().paused:
		return
	if event.is_action_pressed("inventory") or (opened and event.is_action_pressed("toggle_mouse_capture")):
		get_viewport().set_input_as_handled()
		_toggle()
		return
	# Guard polls Input directly. Keep a held menu click from guarding on resume.
	if opened and event.is_action_pressed("guard"):
		Input.action_release("guard")
	if not opened and event.is_action_pressed("pick_up"):
		get_viewport().set_input_as_handled()
		_pick_up()
		return
	if not event is InputEventKey or not event.pressed:
		return
	var key: Key = event.keycode if event.keycode else event.physical_keycode
	if key >= KEY_0 and key <= KEY_9:
		get_viewport().set_input_as_handled()
		if event.echo:
			return
		var index := BAR + (key - KEY_0 + 9) % 10
		if opened:
			if bag.item(selected) != "":
				bag.move(selected, index)
				_tell("Assigned to " + str(key - KEY_0))
		else:
			_use(index)
	elif opened:
		get_viewport().set_input_as_handled()
		if DIRECTIONS.has(key):
			_focus(panel.neighbor(selected, DIRECTIONS[key]))
		elif not event.echo:
			match key:
				KEY_ENTER, KEY_KP_ENTER:
					_use(selected)
				KEY_J, KEY_K:
					if bag.is_spell(selected):
						_use(selected, MOUSE_BUTTON_LEFT if key == KEY_J else MOUSE_BUTTON_RIGHT)
				KEY_DELETE, KEY_BACKSPACE:
					bag.clear_shortcut(selected)
