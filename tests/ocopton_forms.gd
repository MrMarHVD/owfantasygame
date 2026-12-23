extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/ocopton_forms.gd
const PLAYER := preload("res://scenes/player/player.tscn")

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _key(key: Key, echo := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		event.echo = echo
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _click(button: MouseButton) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	stage.add_child(ground)
	var player := PLAYER.instantiate() as CharacterBody3D
	stage.add_child(player)
	var ui := player.get_node("Inventory")
	await _frames(3)
	player.set_first_person(true)
	player.combatant.sheet.stats.set_base_value(&"hp", player.combatant.sheet.get_stat(&"max_hp") * .75)
	var belt: Array = ui.bag.snapshot("", &"", &"")
	var layer := player.collision_layer
	_key(KEY_O)
	_check(paused and ui.forms_menu.visible and not ui.panel.visible, "O opens a paused form chooser")
	_key(KEY_ENTER)
	var boss := ui.forms.actor as OcoptonAvatar
	_check(boss and not paused and ui.form_bar.visible and not ui.panel.visible, "Enter replaces the human bar")
	if not boss:
		quit(1)
		return
	await _frames(42)
	_check(player.collision_layer == 0 and not player.model.visible and not player.first_person
			and not player.is_physics_processing(), "Only the Ocopton has control and collision")
	_check(boss.combatant.sheet.get_stat(&"max_hp") == 10400.0, "Playable and AI Ocoptons share the doubled health cap")
	_check(is_equal_approx(boss.combatant.sheet.stats.get_fraction(&"hp"), .75), "Health fraction survives transformation")
	_check(not boss._cast and not boss._tentacles.active and not boss._ward.active, "No autonomous casts")
	_key(KEY_3)
	_key(KEY_3)
	await _frames(3)
	_check(boss.selected_slot == 2 and not boss.aim_valid and not boss._cast, "Chain cannot target empty space")
	_key(KEY_4)
	_key(KEY_4, true)
	await _frames(3)
	_check(boss.selected_slot == 3 and boss.aim_valid and not boss._tentacles.active,
			"First key previews Cleave and key repeat cannot confirm")
	var point := boss.preview.point
	player.rotate_camera(.32, 0.0)
	await _frames(5)
	_check(point.distance_to(boss.preview.point) > .5, "Turning the camera moves the strike")
	_click(MOUSE_BUTTON_RIGHT)
	_check(boss.selected_slot == -1 and boss.cooldown(&"cleave") == 0, "Right click cancels without a cooldown")
	_key(KEY_4)
	await _frames(3)
	var foe := FighterSpawner.make_fighter(&"knight", 319, 8) as FactionFighter
	foe.faction = &"knight"
	foe.position = boss.preview.point
	stage.add_child(foe)
	foe.set_physics_process(false)
	await _frames(3)
	var before := foe.global_position
	var hp := foe.combatant.sheet.get_stat(&"hp")
	var line := boss._tentacles.footprint(boss.preview.point, &"cleave")
	_key(KEY_4)
	await _frames(3)
	_check(boss.selected_slot == -1 and boss.is_active(&"cleave") and boss._tentacles._start.is_equal_approx(line[0]),
			"Confirmation commits the exact preview")
	_check(boss._tentacles._stroke.global_basis.is_equal_approx(Basis.IDENTITY),
			"A rotated caster still projects the blade along its world-space path")
	player.rotate_camera(-.32, 0)
	await _frames(55)
	_check(boss._tentacles._start.is_equal_approx(line[0]) and foe.combatant.sheet.get_stat(&"hp") == hp,
			"The entire warning is safe and stays fixed")
	await _frames(59)
	_check(foe.combatant.sheet.get_stat(&"hp") < hp and before.distance_to(foe.global_position) > 1.0,
			"The confirmed sweep damages and throws the opponent")
	foe.queue_free()
	await _frames(3)
	_key(KEY_7)
	await _frames(3)
	_click(MOUSE_BUTTON_LEFT)
	await _frames(3)
	_check(boss.is_active(&"mass_wither"), "Click confirms the aimed field")
	_key(KEY_0)
	_key(KEY_0)
	await _frames(3)
	_check(boss._ward_right and boss.is_active(&"ward") and boss.is_active(&"mass_wither"),
			"Zero can ward with the free hand")
	_key(KEY_7)
	_check(not boss._wither, "Pressing a channel key again releases it")
	await _frames(102)
	_key(KEY_9)
	await _frames(3)
	_check(boss.aim_valid and boss._summon._seals.is_empty(), "Summon preview is free")
	_key(KEY_9)
	await _frames(130)
	_check(boss._summon._living().size() == 4, "Summon raises four allies")
	Input.action_press("move_forward")
	await _frames(20)
	Input.action_release("move_forward")
	_check(player.global_position == boss.global_position and player.position.length() > .3,
			"The world anchor follows the controlled body")
	_key(KEY_O)
	_key(KEY_ENTER)
	await _frames(3)
	_check(not ui.forms.actor and ui.panel.visible and not ui.form_bar.visible and player.model.visible
			and player.first_person and player.is_physics_processing() and player.collision_layer == layer,
			"Returning restores camera, body, collision, movement and shortcuts")
	_check(belt == ui.bag.snapshot("", &"", &"") and not get_first_node_in_group(&"oreum_summons"),
			"The original inventory survives and summons disperse")
	_key(KEY_O)
	_key(KEY_ENTER)
	boss = ui.forms.actor
	_check(boss.cooldown(&"summon_skeleton") > 0, "Switching cannot reset cooldowns")
	# A rapid camera reversal should turn the avatar progressively.
	var initial := boss.rotation.y
	player.rotate_camera(PI, 0)
	await _frames(4)
	var arc := absf(angle_difference(initial, boss.rotation.y))
	_check(arc > .01 and arc < .5, "Half-turn accelerates without snapping to the camera")
	await _frames(45)
	_check(absf(angle_difference(initial, boss.rotation.y)) > PI - .05, "Half-turn settles facing forward")
	await _offense(stage, boss)
	boss.combatant.sheet.stats.set_base_value(&"hp", 0)
	await _frames(110)
	_check(not ui.forms.actor and player.combatant.action == &"death", "Losing the form is lethal")
	stage.queue_free()
	await process_frame
	await process_frame
	if not _failed:
		print("Ocopton forms passed")
	quit(int(_failed))


## A stationary target at the centre of the camera ray. Let each ability
## release through the actual two-press path before checking its effect.
func _offense(stage: Node3D, boss: OcoptonAvatar) -> void:
	var player := boss.player
	player.rotate_camera(-player._camera_yaw, -.12 - player._camera_pitch)
	var foe := FighterSpawner.make_fighter(&"knight", 762, 12) as FactionFighter
	foe.faction = &"knight"
	foe.position = boss.position + Vector3(1.16, 0, -4.5)
	stage.add_child(foe)
	foe.set_physics_process(false)
	var stats := foe.combatant.sheet.stats
	stats.set_base_value(&"max_hp", 10000)
	stats.set_base_value(&"hp", 10000)
	await _frames(38)
	for key: Key in [KEY_8, KEY_3, KEY_1, KEY_2, KEY_5, KEY_6]:
		var id: StringName = OcoptonLoadout.IDS[key - KEY_1]
		var hp := stats.get_value(&"hp")
		_key(key)
		await _frames(3)
		_check(boss.aim_valid and not boss.is_active(id), "Preview " + id)
		_key(key)
		await _frames(3)
		_check(boss.is_active(id), "Commit " + id)
		await _frames(95)
		_check(stats.get_value(&"hp") < hp, "Hit with " + id)
		if key == KEY_3 or key == KEY_8:
			_key(key)
			_check(not boss.is_active(id), "Release " + id)
		if key == KEY_5:
			_check(OcoptonHold.held(foe), "Bind holds the enemy")
			await _frames(162)
		if key == KEY_6:
			_check(foe.position.distance_to(boss.position) > 6, "Impale pushes down the line")
		await _frames(24)
