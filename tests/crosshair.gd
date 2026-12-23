extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/crosshair.gd


## Observe the actual draw pass without needing a graphics device.
class DisplayProbe extends "res://scripts/ui/hud/player_hud.gd":
	var center := Vector2.INF
	var hints: Array[bool] = []
	var draw_power := -1.0
	var clipped: Array[String] = []
	var captions: Array[String] = []

	func _crosshair(point: Vector2) -> void:
		center = point * _scale_factor()
		super(point)

	func _draw_bow_sight(point: Vector2, unit: float) -> void:
		draw_power = _bow_power
		super(point, unit)

	func _creative_controls(card: Rect2) -> void:
		hints.append(_flying)
		super(card)

	func _line_text(face: Font, value: String, x: float, y: float, width: float, px: int,
			color: Color, align: HorizontalAlignment) -> void:
		captions.append(value)
		if face.get_string_size(value, align, -1, px).x > width:
			clipped.append(value)
		super(face, value, x, y, width, px, color, align)


var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)


func _check_bow(player: CharacterBody3D, hud: Control) -> void:
	var panel := player.get_node("Inventory/Panel")
	var rest: Rect2 = panel._slot_rect(PlayerInventory.BAR)
	player.equip_weapon(&"bow")
	await process_frame
	await process_frame
	var raised: Rect2 = panel._slot_rect(PlayerInventory.BAR)
	_check(is_equal_approx(rest.end.y - raised.end.y, hud.HINT_INSET), "Belt makes room for archery controls")
	_check(hud._controls().LMB == "Hold to draw", "Equipping bow shows draw controls")
	_check(not hud._controls().has("MMB"), "No lock command without an opponent")
	player.bow.press()
	await process_frame
	await process_frame
	_check(hud.draw_power == 0 and hud._controls().LMB == "Release to shoot", "Nocking opens sight")
	for tick in 70:
		player.bow.advance(1.0 / 60)
	await process_frame
	await process_frame
	_check(hud.draw_power == 1 and hud._controls().RMB == "Cancel", "Full draw closes sight")
	player.bow.cancel()
	player.equip_weapon(&"")
	await process_frame
	await process_frame
	_check(not hud._archery and hud._bow_power < 0.0, "Sheathing clears archery hints")
	_check(panel._slot_rect(PlayerInventory.BAR) == rest, "Sheathing restores belt position")


func _run() -> void:
	var player: CharacterBody3D = load("res://scenes/player/player.tscn").instantiate()
	var layer := player.get_node("Inventory")
	var hud := layer.get_node("Display")
	hud.set_script(DisplayProbe)
	player.creative_mode = false
	root.add_child(player)
	player.set_physics_process(false)
	for size in [Vector2i(960, 540), Vector2i(2561, 1081)]:
		root.size = size
		for eyes in [false, true]:
			player.set_first_person(eyes)
			hud.center = Vector2.INF
			hud.queue_redraw()
			await process_frame
			await process_frame
			_check(hud.center.is_equal_approx(Vector2(size) / 2.0), "Crosshair centred in either camera")
			var camera: Camera3D = player.camera
			_check(camera.project_ray_normal(hud.center).dot(-camera.global_basis.z) > 0.9999, "Optical axis")
	_check(hud.hints.is_empty(), "No creative hint in normal play")
	_check(hud.captions.has("Health") and hud.captions.has("Stamina"), "Resource bars retain labels")
	_check(not hud.captions.has("Mana"), "Unarmed exploration hides mana")
	_check(player.equip_spell(&"fireball", true), "Equip a spell to reveal mana")
	await process_frame
	await process_frame
	_check(hud.captions.has("Mana"), "Magic displays the mana label")
	for caption: String in hud.captions:
		_check(not caption.is_valid_int(), "Resource bars omit numeric readouts")
	await _check_bow(player, hud)
	player.creative_mode = true
	hud.queue_redraw()
	await process_frame
	await process_frame
	_check(hud.hints.has(false), "Creative selector hint on foot")
	player.flying = true
	await process_frame
	await process_frame
	_check(hud.hints.has(true), "Flight hint changes on takeoff")
	_check(hud.clipped.is_empty(), "HUD text fits its allocated space %s" % [hud.clipped])
	layer._toggle()
	_check(not hud.is_visible_in_tree(), "Menus hide crosshair and flight controls")
	layer._toggle()
	_check(hud.is_visible_in_tree(), "Crosshair returns with gameplay")
	print("Crosshair and creative controls ", "failed" if _failed else "passed")
	quit(1 if _failed else 0)
