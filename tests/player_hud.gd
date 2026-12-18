extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/player_hud.gd

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)


func _run() -> void:
	for path in ["main", "dev/longsword_duel", "dev/wolf_pack"]:
		change_scene_to_file("res://scenes/" + path + ".tscn")
		await scene_changed
		await process_frame
		var layer := current_scene.get_node("Player/Inventory")
		var hud := layer.get_node("Display")
		var panel := layer.get_node("Panel")
		var stats: StatsComponent = current_scene.get_node("Player/CharacterSheet").stats
		_check(stats == hud._stats and stats.stat_changed.is_connected(hud._refresh), "Live player stats")
		var count: int = {"main": 0, "dev/longsword_duel": 1, "dev/wolf_pack": 2}[path]
		_check(hud._opponents.size() == count, "Opponent list")
		for member in hud._opponents:
			_check(member.combatant.sheet.stats.stat_changed.is_connected(hud._refresh), "Live opponent stats")
		for viewport in [Vector2(1024, 768), Vector2(1920, 1080), Vector2(2560, 1080)]:
			hud.size = viewport
			panel.size = viewport
			var view: Vector2 = viewport / hud._scale_factor()
			var left: Rect2 = hud._card_rect(view, false, 2)
			var right: Rect2 = hud._card_rect(view, true, 2)
			_check(left.end.x < right.position.x and right.end.x <= view.x, "Vital cards fit")
			var bottom: float = panel._slot_rect(28).end.y + panel._offset().y / panel._scale_factor()
			_check(bottom < view.y - (hud.HINT_INSET if count else 0), "Belt clears controls")
		layer._toggle()
		_check(not hud.visible, "Inventory must hide encounter controls")
		layer._toggle()
		_check(hud.visible, "HUD must return")
		for pool in [&"stamina", &"hp"]:
			for value in [1000.0, 432.125, 15.0, 0.0]:
				stats.set_base_value(pool, value)
				var rect := Rect2(11, 0, 200, 8)
				for reverse in [true, false]:
					var fill: Rect2 = hud._filled(rect, stats.get_fraction(pool), reverse)
					_check(is_equal_approx(fill.size.x, value * 0.2), "Fractional pool precision")
					_check(is_equal_approx(fill.end.x, rect.end.x) if reverse else fill.position.x == rect.position.x, "Anchor")
	print("Player HUD ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
