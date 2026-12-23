extends CanvasLayer
## Local player's inventory. This layer stays interactive while gameplay is paused.

const FormsMenu := preload("res://scripts/ui/inventory/forms_menu.gd")
const FormBar := preload("res://scripts/ui/hud/ocopton_bar.gd")
const Pages := preload("res://scripts/ui/spellbook/spellbook_pages.gd")
const FighterPanel := preload("res://scripts/ui/creative/fighter_panel.gd")
const CreativePanel := preload("res://scripts/ui/creative/creative_panel.gd")
const Spawner := preload("res://scripts/creative/fighter_spawner.gd")
const Loadout := preload("res://scripts/equipment/armor_loadout.gd")
const BAR := PlayerInventory.BAR
const WEAPONS := {
	"longsword": &"sword", "axe": &"axe", "shortsword": &"shortsword",
	"battleaxe": &"battleaxe", "bow": &"bow",
}
const DIRECTIONS := {
	KEY_LEFT: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT,
	KEY_UP: Vector2i.UP, KEY_DOWN: Vector2i.DOWN,
}

@onready var player: CharacterBody3D = get_parent()
@onready var panel: Control = $Panel
@onready var book: Control = $Spellbook
@onready var map: Control = $Map
var forms := PlayerForms.new()
var forms_menu := FormsMenu.new()
var form_bar := FormBar.new()
var inspector: FighterPanel
var creative: CreativePanel
var bag := PlayerInventory.new()
var opened := false
var selected := 0
var _weapon := ""
var _previous_mouse := Input.MOUSE_MODE_VISIBLE
var _message := ""
var _remaining := 0.0
var _hint_delay := 0.0
var _controls_visible := false
var _showing_result := false


func _ready() -> void:
	forms_menu.name = "CharacterForms"
	form_bar.name = "OcoptonBar"
	for control: Control in [forms_menu, form_bar]:
		control.hide()
		add_child(control)
		control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(form_bar, map.get_index())
	forms_menu.form_requested.connect(_change_form)
	forms_menu.close_requested.connect(_show_menu.bind(null))
	if player.creative_mode:
		creative = CreativePanel.new()
		creative.name = "Creative"
		creative.visible = false
		add_child(creative)
		creative.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		creative.item_requested.connect(_give_item)
		creative.remove_requested.connect(_remove_item)
		creative.clear_requested.connect(func(): _tell(Spawner.clear(player)))
		creative.inventory_requested.connect(_show_menu.bind(panel))
		creative.close_requested.connect(_show_menu.bind(null))
		inspector = FighterPanel.new()
		inspector.name = "FighterPanel"
		inspector.visible = false
		add_child(inspector)
		inspector.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inspector.close_requested.connect(_show_menu.bind(null))
	bag.stock()
	bag.changed.connect(_bag_changed)
	panel.focused.connect(_focus)
	panel.close_requested.connect(_show_menu.bind(null))
	panel.clicked.connect(_click)
	panel.activated.connect(_use.bind(MOUSE_BUTTON_RIGHT))
	panel.moved.connect(_move)
	panel.spellbook_requested.connect(_show_menu.bind(book))
	book.close_requested.connect(_show_menu.bind(null))
	book.inventory_requested.connect(func(tab: int):
		selected = PlayerInventory.PACK if tab == 1 else 0
		_show_menu(panel))
	book.bind_requested.connect(_bind_spell)
	book.clear_requested.connect(_clear_spell)
	map.open_requested.connect(_show_menu.bind(map))
	map.close_requested.connect(_show_menu.bind(null))
	# Opponents and equipment are assigned after the player's children are ready.
	_start.call_deferred()


func _start() -> void:
	if not is_inside_tree():
		return
	player.spells.changed.connect(_refresh)
	player.spells.notice.connect(_tell)
	Loadout.watch(player.model, bag)
	$Display.setup(player)
	_refresh()


func _weapon_id() -> String:
	if player.spells.equipped():
		return ""
	if player.opponent:
		return "longsword"
	if player.sword_drawn:
		return "axe" if player.combatant.using_axe else String(player.combatant.weapon_kind)
	return ""


func _process(delta: float) -> void:
	if forms.actor:
		return
	if not opened:
		var result: bool = player.duel_over or player.combatant.action == &"death"
		# Let scene-specific HUD toggles stand between result transitions.
		if result != _showing_result:
			_showing_result = result
			panel.visible = not result
			map.visible = not result
		var hints: bool = player.opponent != null or player.bow != null
		if hints != _controls_visible:
			_controls_visible = hints
			panel.set_bottom_inset(panel.HINT_INSET if hints else 0.0)
		_hint_delay -= delta
		if not result and _hint_delay <= 0.0 and not get_tree().paused:
			_hint_delay = 0.20
			var pickup := _nearest_pickup(false)
			panel.set_pickup_hint(pickup.pickup_id() if pickup else "")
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


func _refresh(open_book := false) -> void:
	_weapon = _weapon_id()
	if forms_menu.visible or forms.actor or map.expanded or (inspector and inspector.visible):
		return
	var active := -1
	if _weapon != "":
		for index in range(BAR, PlayerInventory.SLOTS):
			if bag.item(index) == _weapon:
				active = index
				break
	var slots := bag.snapshot(_weapon, player.spells.spell(true), player.spells.spell(false))
	if creative and creative.visible:
		creative.render(slots, _message)
		return
	if book.visible:
		var pages := Pages.build(player.combatant.sheet, bag)
		book.render(pages, slots, _message)
		if open_book:
			book.open_page(Pages.first_available(pages))
		return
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
	if destination >= BAR and bag.is_spell(destination) and not bag.is_spell(source):
		_tell("Unequip the spell with Del before assigning an item")
	elif destination >= BAR and bag.is_spell(source) and not _can_bind(bag.item(source)):
		return
	elif bag.move(source, destination):
		_focus(destination)
	else:
		_tell("That item does not fit here")


func _can_bind(id: String) -> bool:
	var sheet: CharacterSheet = player.combatant.sheet
	var reason := Pages.binding_error(sheet, bag, sheet.database.get_spell(id))
	if not reason.is_empty():
		_tell(reason)
		return false
	return true


func _bind_spell(id: String, index: int) -> void:
	if book.visible and _can_bind(id) and bag.bind_spell(id, index):
		_tell("%s bound to %d" % [PlayerInventory.ITEMS[id].name, (index - BAR + 1) % 10])


func _clear_spell(index: int) -> void:
	if index >= BAR and bag.is_spell(index):
		bag.clear_shortcut(index)
		_tell("Slot %d available for items" % ((index - BAR + 1) % 10))


func _clear_selected_spell() -> void:
	var id: String = book.selected_spell()
	if id.is_empty():
		return
	for i in range(BAR, PlayerInventory.SLOTS):
		if bag.item(i) == id:
			_clear_spell(i)
			return


## Use the existing copy for binding, even in a full pack. Check access and
## spell locks first so a refused shortcut never creates an unwanted item.
func _give_item(id: String, shortcut: int) -> void:
	if not player.creative_mode or not creative.visible:
		return
	var definition: Dictionary = ItemCatalog.ITEMS[id]
	var owned := bag.quantity(id) > 0
	if shortcut >= BAR:
		if bag.is_spell(shortcut) and bag.item(shortcut) != id:
			_tell("Unequip the spell in the spellbook before assigning an item")
			return
		if definition.has("default_left") and not _can_bind(id):
			return
	elif owned and not definition.has("max"):
		_tell("%s already owned. Click a slot to assign it." % definition.name)
		return
	if (not owned or shortcut < BAR) and not bag.add(id):
		_tell("Pack full. Equip armor or remove an item first.")
		return
	if shortcut < BAR:
		_tell("Added %s" % definition.name)
		return
	for source in BAR:
		if bag.item(source) == id:
			if bag.move(source, shortcut):
				_tell("%s assigned to %d" % [definition.name, (shortcut - BAR + 1) % 10])
			return


func _remove_item(id: String) -> void:
	if not player.creative_mode or not creative.visible:
		return
	var definition: Dictionary = ItemCatalog.ITEMS[id]
	if definition.has("default_left") or WEAPONS.has(id):
		_tell("Starter weapons and spells stay in the pack")
		return
	for source in PlayerInventory.PACK:
		if bag.item(source) == id:
			bag.remove(source)
			_tell("Removed %s" % definition.name)
			return
	_tell("Unequip the armor first" if bag.quantity(id) else "No copy in your pack")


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
		if not _can_bind(id):
			return
		var left: bool = definition.default_left if button == MOUSE_BUTTON_NONE else button == MOUSE_BUTTON_LEFT
		if not player.equip_spell(id, left):
			_tell("Cannot change spells right now")
	elif definition.has("spawn"):
		if player.creative_mode:
			_tell(Spawner.spawn(player, definition.spawn))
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
	elif id == "oreic_keys":
		_tell("Press G at a matching cell door")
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
	_show_menu(null if opened and panel.visible else panel)


func _change_form(ocopton: bool) -> void:
	if ocopton:
		forms.enter(player)
		forms.actor.dissolved.connect(_change_form.bind(false))
	else:
		forms.leave(player)
	form_bar.setup(forms.actor)
	_show_menu(null)


func _toggle_forms() -> void:
	if forms_menu.visible:
		_show_menu(null)
		return
	var reason := forms.blocked(player)
	if not reason.is_empty():
		if forms.actor:
			forms.actor.notice(reason)
		else:
			_tell(reason)
		return
	_show_menu(forms_menu)


## Switching directly between menus keeps the original mouse mode and pause.
func _show_menu(menu: Control) -> void:
	if not opened and menu:
		_previous_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		player._attack_pressed = false
		player.spells.cancel_input()
		if forms.actor:
			forms.actor.cancel_aim()
	elif opened and not menu:
		Input.mouse_mode = _previous_mouse
	opened = menu != null
	forms_menu.visible = menu == forms_menu
	if forms_menu.visible:
		forms_menu.present(forms.actor != null)
	form_bar.visible = not opened and forms.actor != null
	$Display.visible = not opened and not forms.actor
	book.visible = menu == book
	if creative:
		inspector.visible = menu == inspector
		creative.visible = menu == creative
	panel.visible = (not opened and not _showing_result and not forms.actor) or menu == panel
	map.visible = (not opened and not _showing_result) or menu == map
	map.set_expanded(menu == map)
	get_tree().paused = opened
	_message = ""
	_remaining = 0.0
	if not panel.visible:
		# Reset pack dragging even when switching while holding an item.
		panel.render([], selected, false, -1, "")
	_refresh(book.visible)


func _exit_tree() -> void:
	if opened:
		get_tree().paused = false
		Input.mouse_mode = _previous_mouse


## Resolve once per key press. Pickups stay in the world on capacity failure.
func _pick_up() -> void:
	if player.duel_over or player.combatant.action == &"death":
		return
	var nearest := _nearest_pickup(true)
	if not nearest:
		_tell("Nothing in reach")
		return
	if nearest is OreicKeys:
		return
	if nearest is RuinChest:
		_tell(nearest.collect(bag))
		return
	var id: String = nearest.pickup_id()
	var count: int = nearest.pickup_count()
	if bag.add(id, count):
		nearest.collected()
		panel.set_pickup_hint("")
		_tell("+%d  %s" % [count, PlayerInventory.ITEMS[id].name])
	else:
		_tell("Pack full")


## Sample the prompt at low frequency, then recheck on input. Special
## interactions supply their own prompts and only execute on key-down.
func _nearest_pickup(interact: bool) -> Node3D:
	var nearest: Node3D
	var best := 2.5 * 2.5
	get_tree().call_group("pickup_sources", "prepare_pickup", player.global_position)
	for candidate: Node3D in get_tree().get_nodes_in_group("inventory_pickups"):
		if candidate.is_queued_for_deletion() or not candidate.is_visible_in_tree():
			continue
		if candidate is OreicKeys:
			if interact:
				var message: String = candidate.interact()
				if not message.is_empty():
					_tell(message)
					return candidate
			continue
		var distance := player.global_position.distance_squared_to(candidate.global_position)
		if candidate is RuinChest and distance <= RuinChest.REACH_SQUARED:
			return candidate if interact else null
		if distance <= best:
			best = distance
			nearest = candidate
	return nearest


func _input(event: InputEvent) -> void:
	if not opened and get_tree().paused:
		return
	if opened and event.is_action_pressed("toggle_mouse_capture"):
		get_viewport().set_input_as_handled()
		_show_menu(null)
		return
	if event.is_action_pressed("character_forms"):
		get_viewport().set_input_as_handled()
		_toggle_forms()
		return
	if forms_menu.visible:
		if event is InputEventKey:
			get_viewport().set_input_as_handled()
			forms_menu.handle_key(event)
		return
	if forms.actor and not event.is_action_pressed("map"):
		if not opened and forms.actor.handle_input(event):
			get_viewport().set_input_as_handled()
		return
	if inspector and event.is_action_pressed("inspect_fighter"):
		get_viewport().set_input_as_handled()
		if inspector.visible:
			_show_menu(null)
		elif not opened:
			if inspector.inspect(player):
				_show_menu(inspector)
			else:
				_tell("Aim at a fighter within 30 m")
		return
	if creative and event.is_action_pressed("creative_menu"):
		get_viewport().set_input_as_handled()
		_show_menu(null if creative.visible else creative)
		return
	if event.is_action_pressed("map"):
		get_viewport().set_input_as_handled()
		_show_menu(null if map.expanded else map)
		return
	if event.is_action_pressed("spellbook"):
		get_viewport().set_input_as_handled()
		_show_menu(null if book.visible else book)
		return
	if event.is_action_pressed("inventory"):
		get_viewport().set_input_as_handled()
		_toggle()
		return
	# Guard polls Input directly. Keep a held menu click from guarding on resume.
	if opened and event.is_action_pressed("guard"):
		Input.action_release("guard")
	if map.expanded:
		return
	if not opened and event.is_action_pressed("pick_up"):
		get_viewport().set_input_as_handled()
		_pick_up()
		return
	if not event is InputEventKey or not event.pressed:
		return
	var key: Key = event.keycode if event.keycode else event.physical_keycode
	if inspector and inspector.visible:
		get_viewport().set_input_as_handled()
		if DIRECTIONS.has(key):
			inspector.navigate(DIRECTIONS[key])
		elif not event.echo and key in [KEY_ENTER, KEY_KP_ENTER]:
			inspector.activate()
		return
	if creative and creative.visible:
		get_viewport().set_input_as_handled()
		creative.handle_key(key, event.echo)
	elif key >= KEY_0 and key <= KEY_9:
		get_viewport().set_input_as_handled()
		if event.echo:
			return
		var index := BAR + (key - KEY_0 + 9) % 10
		if book.visible:
			book.assign(index)
		elif opened:
			if bag.item(selected) != "":
				_move(selected, index)
		else:
			_use(index)
	elif book.visible:
		get_viewport().set_input_as_handled()
		if DIRECTIONS.has(key):
			book.navigate(DIRECTIONS[key])
		elif not event.echo and key in [KEY_DELETE, KEY_BACKSPACE]:
			_clear_selected_spell()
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
					if bag.is_spell(selected):
						_clear_spell(selected)
					else:
						bag.clear_shortcut(selected)
