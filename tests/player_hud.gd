extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/player_hud.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)


func _check_controls(hud: Control) -> void:
	var hints: Dictionary = hud._controls()
	var width: float = hud.MIN_COMMAND_GAP * (hints.size() - 1)
	for key: String in hints:
		width += hud._key_hint_width(key, hints[key])
	_check(width + 2 * 180 <= hud.BASE.x + 0.01, "Control hints clear minimap at narrowest layout (%d)" % width)


func _check_frame_rate(counter: Control, hud: Control, view: Vector2) -> void:
	_check(counter.is_visible_in_tree() and counter.size == hud.size, "FPS overlay follows the viewport")
	_check(counter.mouse_filter == Control.MOUSE_FILTER_IGNORE, "FPS overlay passes clicks through")
	_check(counter._fps >= 0, "FPS sampled from the engine")
	var rect: Rect2 = counter._readout_rect(view)
	_check(Rect2(Vector2.ZERO, view).encloses(rect), "FPS fits the viewport")
	_check(view.x - rect.end.x == hud.HUD_MARGIN and rect.position.y <= 35, "FPS anchored top right")
	var width: float = counter._measure("1000 FPS", counter.FONT_SIZE)
	_check(width <= rect.size.x, "FPS fits four digits")
	if not hud._opponents.is_empty():
		var card: Rect2 = hud._card_rect(view, true, 2)
		var title_width: float = hud._measure(hud._title, hud._title_size(card), true)
		_check(card.position.x + title_width + 4 < rect.position.x, "FPS clears the encounter title")
		_check(rect.end.y <= card.position.y + hud.TITLE_HEIGHT, "FPS clears the opponent bars")


func _check_aim(player: CharacterBody3D, hud: Control, view: Vector2, first_person: bool) -> void:
	player.set_first_person(first_person)
	player.target_locked = true
	await process_frame
	await process_frame
	_check(hud._controls().MMB == "Unlock", "Lock command tracks the current target")
	var camera: Camera3D = player.camera
	var ray := camera.project_ray_normal(hud._aim_position(view) * hud._scale_factor())
	var direction := camera.global_position.direction_to(player.spells.lock_point())
	_check(ray.dot(direction) > 0.9999, "Lock reticle points at the spell target")
	player.target_locked = false


func _run() -> void:
	for path in ["main", "dev/longsword_duel", "dev/wolf_pack"]:
		change_scene_to_file("res://scenes/" + path + ".tscn")
		await scene_changed
		await process_frame
		var player := current_scene.get_node("Player")
		var layer := player.get_node("Inventory")
		var hud := layer.get_node("Display")
		var panel := layer.get_node("Panel")
		var counter := layer.get_node("FrameRate")
		var stats: StatsComponent = current_scene.get_node("Player/CharacterSheet").stats
		_check(stats == hud._stats and stats.stat_changed.is_connected(hud._refresh), "Live player stats")
		var count: int = {"main": 0, "dev/longsword_duel": 1, "dev/wolf_pack": 2}[path]
		_check(hud._opponents.size() == count, "Opponent list")
		for member in hud._opponents:
			_check(member.combatant.sheet.stats.stat_changed.is_connected(hud._refresh), "Live opponent stats")
		_check(hud._controls().X == "Heavy" and hud._controls()["LMB → X"] == "Spin", "Orbit sword controls")
		_check_controls(hud)
		if count:
			player.target_locked = true
			await process_frame
			await process_frame
			_check_controls(hud)
			player.target_locked = false
		player.set_first_person(true)
		_check(not hud._controls().has("X") and not hud._controls().has("LMB → X"), "First person omits orbit-only moves")
		player.set_first_person(false)
		_check(player.spells.changed.is_connected(hud.queue_redraw), "Live hand changes")
		_check(player.equip_spell(&"fireball", true), "Equip left hand")
		await process_frame
		_check(player.equip_spell(&"ice_storm", false), "Equip right hand")
		_check(hud._controls().E == "Sword" and not hud._controls().has("RMB"), "Spell controls replace sword hints")
		_check_controls(hud)
		var hands_width: float = hud.COMMAND_GAP
		for left_hand in [true, false]:
			var spell: SpellDef = player.combatant.sheet.database.get_spell(player.spells.spell(left_hand))
			hands_width += hud._key_hint_width("LMB" if left_hand else "RMB", spell.get_display_name())
		_check(hands_width <= hud._card_rect(hud.BASE, false, 3).size.x, "Hand names fit beside mouse bindings")
		for viewport in [Vector2(960, 540), Vector2(1024, 768), Vector2(1920, 1080), Vector2(2560, 1080)]:
			root.size = Vector2i(viewport)
			await process_frame
			await process_frame
			_check(hud.size == viewport and panel.size == viewport, "HUD covers viewport")
			var view: Vector2 = viewport / hud._scale_factor()
			var left: Rect2 = hud._card_rect(view, false, 3)
			_check(left.end.y < view.y * 0.22, "Mana row clears combat feedback")
			_check(hud._aim_position(view).is_equal_approx(view / 2), "Reticle at centre")
			var right: Rect2 = hud._card_rect(view, true, 2)
			_check(left.end.x < right.position.x and right.end.x <= view.x, "Vital cards fit")
			var bottom: float = panel._slot_rect(28).end.y + panel._offset().y / panel._scale_factor()
			_check(bottom < view.y - (hud.HINT_INSET if count else 0), "Belt clears controls")
			if count:
				for first_person in [false, true]:
					await _check_aim(player, hud, view, first_person)
					_check_frame_rate(counter, hud, view)
			else:
				_check_frame_rate(counter, hud, view)
		if path == "main":
			player.spells.press(true)
			for i in 30:
				await process_frame
			_check(hud._cooling, "Fireball shows cooldown")
			for i in 45:
				await process_frame
			_check(not hud._cooling, "Ready hands stop animating cooldown")
		layer._toggle()
		_check(not hud.visible, "Inventory must hide encounter controls")
		_check(counter.is_visible_in_tree() and counter.can_process(), "FPS stays live in the inventory")
		layer._toggle()
		_check(hud.visible, "HUD must return")
		if count:
			var lost := count > 1
			hud.show_result(&"death", lost)
			player.duel_over = true
			await process_frame
			await process_frame
			_check(hud._result == ("Defeat" if lost else "Victory"), "Encounter result matches winning side")
			_check(hud._backdrop.visible and hud._backdrop.size == hud.size, "Result covers the world")
			_check(not panel.visible and not layer.map.visible and counter.visible, "Results hide belt and map only")
		for pool in [&"mana", &"stamina", &"hp"]:
			var maximum := stats.get_value("max_" + pool)
			for fraction in [1.0, 0.432125, 0.015, 0.0]:
				var value: float = maximum * fraction
				stats.set_base_value(pool, value)
				var rect := Rect2(11, 0, 200, 8)
				for reverse in [true, false]:
					var fill: Rect2 = hud._filled(rect, stats.get_fraction(pool), reverse)
					_check(is_equal_approx(fill.size.x, fraction * 200.0), "Fractional pool precision")
					_check(is_equal_approx(fill.end.x, rect.end.x) if reverse else fill.position.x == rect.position.x, "Anchor")
	print("Player HUD ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
