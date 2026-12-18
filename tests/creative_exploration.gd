extends SceneTree
## ./run --creative --headless --fixed-fps 60 -s res://tests/creative_exploration.gd
## Without the launch flag, verify that the same controls stay unavailable.

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	# Keep the real spawn terrain and collision. Skip distant streaming.
	current_scene.get_node("World").set_process(false)
	current_scene.get_node("Vegetation").set_process(false)
	var player: CharacterBody3D = current_scene.get_node("Player")
	var bag: PlayerInventory = player.get_node("Inventory").bag
	for i in 45:
		await physics_frame
	var creative := "--creative" in OS.get_cmdline_user_args()
	_tap(KEY_P)
	_check(paused == creative, "Only creative mode opens the selector")
	if creative and paused:
		for code in [KEY_7, KEY_RIGHT, KEY_8, KEY_P]:
			_tap(code)
		_check(not paused, "Return to gameplay")
		_check(bag.item(PlayerInventory.BAR + 6) == "spawn_knight", "Bind knight")
		_check(bag.item(PlayerInventory.BAR + 7) == "spawn_skeleton", "Bind skeleton")
		if not _failed:
			await _spawn_pair(player, bag)
	if not paused:
		var start := player.position.y
		_tap(KEY_SPACE)
		for i in 5:
			await physics_frame
		_key(KEY_SPACE, true)
		for i in 30:
			await physics_frame
		_key(KEY_SPACE, false)
		_check(player.flying == creative and (player.position.y > start + 2.0) == creative,
				"Only creative mode flies on double Space")
	print("Creative exploration (creative=", creative, ") ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)


func _spawn_pair(player: CharacterBody3D, bag: PlayerInventory) -> void:
	# Aim up to inspect the first fighter, then use the same spot for the other.
	_tap(KEY_7)
	for i in 12:
		await physics_frame
	var knight := get_first_node_in_group(&"faction_fighters") as CharacterBody3D
	_check(knight and knight.faction == &"knight", "Spawn knight from shortcut")
	if not knight:
		return
	await _inspect(player, knight)
	if paused:
		return
	_tap(KEY_8)
	for i in 3:
		await physics_frame
	var fighters := get_nodes_in_group(&"faction_fighters")
	_check(fighters.size() == 2, "Spawn skeleton from shortcut beside knight")
	if fighters.size() != 2:
		return
	for i in 2:
		var fighter: CharacterBody3D = fighters[i]
		var faction := &"knight" if i == 0 else &"skeleton"
		_check(fighter.faction == faction and bag.quantity("spawn_" + String(faction)) == 1,
				"Spawn command is reusable")
		var inventory: PlayerInventory = fighter.get_meta("inventory")
		var model: PlayerAppearance = fighter.get_node("Model")
		var helmet := model.get_equipped(PlayerAppearance.Slot.HELMET)
		var id := "knight_helm" if i == 0 else "rust_helm"
		_check(inventory and inventory.item(PlayerInventory.PACK) == id and helmet and helmet.mesh
				and helmet.is_visible_in_tree(), "Visible equipped " + id)
		_check(model.skeleton.get_node("SwordHand/Longsword").is_visible_in_tree(), "Drawn sword")
	for i in 600:
		await physics_frame
		for fighter in fighters:
			if fighter.combatant.sheet.stats.get_fraction(&"hp") < 1.0:
				return
	_check(false, "Opposing fighters must engage and inflict damage")


func _inspect(player: CharacterBody3D, knight: CharacterBody3D) -> void:
	var inventory: PlayerInventory = knight.get_meta("inventory")
	var model: PlayerAppearance = knight.get_node("Model")
	var helmet := model.get_equipped(PlayerAppearance.Slot.HELMET)
	var pivot: Vector3 = player.shoulder.global_position
	var pitch: float = asin(pivot.direction_to(knight.global_position + Vector3.UP).y) - player.camera_pitch.rotation.x
	player.rotate_camera(0.0, pitch)
	for i in 3:
		await physics_frame
	_tap(KEY_T)
	_check(paused, "Inspect fighter under crosshair")
	if paused:
		_tap(KEY_ENTER)
		_check(inventory and inventory.item(PlayerInventory.PACK) == "" and inventory.quantity("knight_helm") == 1
				and helmet and not helmet.is_visible_in_tree(), "Inspector moves helm to knight's pack")
		_tap(KEY_ENTER)
		_tap(KEY_ESCAPE)
		_check(not paused, "Resume after re-equipping helm")
	player.rotate_camera(0.0, -pitch)
	for i in 3:
		await physics_frame
