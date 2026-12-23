extends "res://scripts/ui/components/vitals.gd"
## Player, opponent and encounter overlays share one viewport and scale.
const FEEDBACK := {&"guard_break": "Guard broken", &"block": "Blocked", &"parry": "Parried", &"hit": "Hit"}
const COMMAND_GAP := 19.0
const MIN_COMMAND_GAP := 3.0

var _player: CharacterBody3D
var _stats: StatsComponent
var _opponents: Array = []
var _title: String
var _member_label: String
var _target: CharacterBody3D
var _result := ""
var _remaining := 0.0
var _first_person := false
var _cooling := false
var _flying := false
var _archery := false
var _falloff := GradientTexture2D.new()
var _backdrop: ColorRect
var _bow_power := -1.0  # Zero is nocking. Negative means the bow is idle.


func _ready() -> void:
	_falloff.fill = GradientTexture2D.FILL_RADIAL
	_falloff.fill_from = Vector2(0.5, 0.5)
	_falloff.fill_to = Vector2(1, 0.5)
	_falloff.gradient = Gradient.new()
	_falloff.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var blur := ShaderMaterial.new()
	blur.shader = preload("res://scripts/ui/hud/outcome.gdshader")
	_backdrop = ColorRect.new()
	_backdrop.material = blur
	_backdrop.show_behind_parent = true
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.hide()
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func setup(player: CharacterBody3D) -> void:
	_player = player
	_stats = player.combatant.sheet.stats
	_stats.stat_changed.connect(_refresh)
	_player.spells.changed.connect(queue_redraw)
	_player.combatant.impact.connect(_group_feedback)
	queue_redraw()


func watch(opponents: Array, title: String, member_label := "") -> void:
	_title = title.capitalize()
	_member_label = member_label
	_opponents = opponents
	for member in _opponents:
		member.combatant.sheet.stats.stat_changed.connect(_refresh)
	queue_redraw()


func _group_feedback(kind: StringName) -> void:
	if not _member_label.is_empty() and kind != &"death":
		show_result(kind, true)


func _refresh(_id: StringName, _old: float, _new: float) -> void:
	queue_redraw()


func show_result(kind: StringName, on_player: bool) -> void:
	if is_inf(_remaining):
		return
	if kind == &"death":
		_result = "Defeat" if on_player else "Victory"
		_remaining = INF
	else:
		_result = ("You    ·    " if on_player else "Rival    ·    ") + FEEDBACK.get(kind, "")
		_remaining = 0.5
	queue_redraw()


func _process(delta: float) -> void:
	if not _player:
		return
	var finished: bool = is_inf(_remaining) or (_opponents.is_empty() and _player.combatant.action == &"death")
	if finished != _backdrop.visible:
		_backdrop.visible = finished
		queue_redraw()
	if finished:
		return
	var power: float = _player.bow.power() if _player.bow and _player.bow.drawing() else -1.0
	if power != _bow_power or _archery != (_player.bow != null):
		_archery = _player.bow != null
		_bow_power = power
		queue_redraw()
	if _flying != _player.flying:
		_flying = _player.flying
		queue_redraw()
	if _cooling or (_target and not _player.duel_over and _player.spells.equipped()):
		queue_redraw()
	if _opponents.is_empty():
		return
	var current: CharacterBody3D = _player.opponent if _player.target_locked else null
	if current != _target or _first_person != _player.first_person:
		_target = current
		_first_person = _player.first_person
		queue_redraw()
	if _remaining > 0.0:
		_remaining -= delta
		if _remaining <= 0.0:
			_result = ""
			queue_redraw()


func _controls() -> Dictionary:
	var hints := {}
	if _archery:
		hints.LMB = "Release to shoot" if _bow_power >= 0 else "Hold to draw"
		hints.RMB = "Cancel"
	elif _player.spells.equipped():
		# Hand keycaps are already beside the equipped spells.
		hints.E = "Sword"
	else:
		hints.LMB = "Attack"
		if not _player.first_person:
			hints.X = "Heavy"
			hints["LMB → X"] = "Spin"
		hints.RMB = "Guard"
		hints.F = "Parry"
	hints.Alt = "Dodge"
	if _player.opponent:
		hints.MMB = "Unlock" if _target else "Lock"
	hints.Space = "Jump"
	hints.Shift = "Sprint"
	if _player.opponent:
		hints.R = "Restart"
	return hints


## The full third-person sword moveset shares the row with the map key.
func _commands(view: Vector2) -> void:
	var hints := _controls()
	var width := 0.0
	for key: String in hints:
		width += _key_hint_width(key, hints[key])
	var gaps := hints.size() - 1
	var gap := clampf((view.x - 2 * 180 - width) / gaps, MIN_COMMAND_GAP, COMMAND_GAP)
	var at := Vector2((view.x - width - gaps * gap) * 0.5, view.y - 32)
	for key: String in hints:
		at.x += _key_hint(key, hints[key], at) + gap


## Each hand refills over its spell's cooldown, even if both hold it.
func _hand(at: Vector2, left: bool) -> float:
	var id: StringName = _player.spells.spell(left)
	var key := "LMB" if left else "RMB"
	if id == &"":
		return _key_hint(key, "—", at, HORIZONTAL_ALIGNMENT_LEFT, SILVER)
	var spell: SpellDef = _player.combatant.sheet.database.get_spell(id)
	var remaining: float = _player.spells.cooldown(id)
	var color := PAPER if remaining <= 0.0 else SILVER
	if _stats.get_value(&"mana") < spell.costs.get(&"mana", 0.0):
		color = HEALTH
	var width := _key_hint(key, spell.get_display_name(), at, HORIZONTAL_ALIGNMENT_LEFT, color)
	if remaining > 0.0:
		_cooling = true
		var track := Rect2(at.x, at.y + 15, width, 2)
		draw_rect(track, RULE)
		draw_rect(_filled(track, 1.0 - remaining / spell.cooldown, false), VIOLET)
	return width


## Free casts use the optical centre. Lock projects the actual aim point
## through the current camera, including third-person shoulder offset.
func _aim_position(view: Vector2) -> Vector2:
	if not _target:
		return view * 0.5
	var point: Vector3 = _player.spells.lock_point()
	var camera: Camera3D = _player.camera
	if camera.is_position_behind(point):
		return Vector2.INF
	return camera.unproject_position(point) / _scale_factor()


## The dot stays on the optical axis of either camera. Leave an open gap
## before each tick so the outline stays readable against sky and foliage.
func _crosshair(center: Vector2) -> void:
	# Keep the inner stroke legible in smaller windows.
	var unit := maxf(1.0, 1.0 / _scale_factor())
	draw_circle(center, unit * 2.4, INK, true, -1, true)
	draw_circle(center, unit * 1.35, PAPER, true, -1, true)
	if _bow_power >= 0.0:
		_draw_bow_sight(center, unit)
		return
	for axis: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var step := axis * unit
		draw_line(center + step * 4, center + step * 10, INK, unit * 3.4, true)
		draw_line(center + step * 5, center + step * 9, PAPER, unit * 1.6, true)


## Two limbs close around the aim point. A complete gold ring marks full draw.
func _draw_bow_sight(center: Vector2, unit: float) -> void:
	var radius := unit * lerpf(21.0, 12.7, _bow_power)
	if _bow_power >= 1.0:
		draw_circle(center, radius, INK, false, unit * 3.4, true)
		draw_circle(center, radius, GOLD, false, unit * 1.4, true)
		for axis: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(center + axis * unit * 9, center + axis * unit * 19, INK, unit * 3, true)
			draw_line(center + axis * unit * 9, center + axis * unit * 19, GOLD, unit * 1.3, true)
		return
	var half_arc := lerpf(PI * 0.12, PI * 0.42, _bow_power)
	for side: float in [0.0, PI]:
		draw_arc(center, radius, side - half_arc, side + half_arc, 24, INK, unit * 3.4, true)
		draw_arc(center, radius, side - half_arc, side + half_arc, 24, PAPER, unit * 1.6, true)


func _creative_controls(card: Rect2) -> void:
	var at := Vector2(card.position.x, card.end.y + 31)
	_caps("Creative · Flying" if _flying else "Creative", at.x, at.y, card.size.x, 12, GOLD)
	at.y += 23
	at.x += _key_hint("P", "Items", at) + 15
	at.x += _key_hint("T", "Inspect", at) + 15
	_key_hint("Space ×2", "Stop" if _flying else "Fly", at)
	if _flying:
		at = Vector2(card.position.x, at.y + 30)
		at.x += _key_hint("Space", "Rise", at) + 15
		at.x += _key_hint("Ctrl", "Lower", at) + 15
		_key_hint("Shift", "Boost", at)


func _lock_marker(aim: Vector2) -> void:
	for axis: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var corner := aim + axis * 9
		var points := PackedVector2Array([corner + axis.orthogonal() * 7, aim + axis * 16,
				corner - axis.orthogonal() * 7])
		draw_polyline(points, INK, 3, true)
		draw_polyline(points, GOLD, 1.3, true)
	_diamond(aim, 5, INK)
	_diamond(aim, 3.6, PAPER)


func _title_size(rect: Rect2) -> int:
	var px := 21
	while px > 14 and _measure(_title, px, true) > rect.size.x - 80:
		px -= 1
	return px


func _opponent_pools(view: Vector2) -> void:
	var group := not _member_label.is_empty()
	var rect := _card_rect(view, true, _opponents.size() if group else 2)
	_serif(_title, rect.position.x, rect.position.y + 19, rect.size.x - 80, _title_size(rect), GOLD)
	if group:
		for i in _opponents.size():
			var member: CharacterBody3D = _opponents[i]
			var label := "%s %d" % [_member_label, i + 1]
			_pool(rect, i, member.combatant.sheet.stats, &"hp", true, label, member == _target)
			if member == _target:
				_diamond(Vector2(rect.position.x - 10, rect.position.y + TITLE_HEIGHT + (i + 0.5) * ROW_HEIGHT), 3, GOLD)
	else:
		var stats: StatsComponent = _opponents[0].combatant.sheet.stats
		_pool(rect, 0, stats, &"hp", true, "Health", true)
		_pool(rect, 1, stats, &"stamina", true, "Stamina")


func _caption_between_rules(caption: String, at: Vector2) -> void:
	var half := _measure(caption.to_upper(), 13) * 0.5 + caption.length() + 12
	_shade(Rect2(at.x - half - 58, at.y - 5, 58, 1), RULE, false, true)
	_shade(Rect2(at.x + half, at.y - 5, 58, 1), RULE)
	_caps(caption, at.x - 240, at.y, 480, 13, GOLD, HORIZONTAL_ALIGNMENT_CENTER)


func _outcome(view: Vector2) -> void:
	var center := view * 0.5
	var encounter := not _opponents.is_empty()
	var title := _result if encounter else "Defeat"
	_sun(center + Vector2.UP * 89, 30)
	_serif(title, 0, center.y + 24, view.x, 71, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
	if encounter:
		var caption := _title + " defeated" if title == "Victory" else "Defeated by " + _title
		_caption_between_rules(caption, center + Vector2.DOWN * 67)
	var at := center + Vector2.DOWN * (108 if encounter else 70)
	_key_hint("R", "Rematch" if encounter else "Restart session", at, HORIZONTAL_ALIGNMENT_CENTER)


## A small drop shadow keeps labels readable against bright terrain.
func _line_text(face: Font, value: String, x: float, y: float, width: float, px: int,
		color: Color, align: HorizontalAlignment) -> void:
	super(face, value, x, y + 1.25, width, px, Color("010407bb"), align)
	super(face, value, x, y, width, px, color, align)


func _vignette(view: Vector2) -> void:
	var busy: bool = _archery or not _opponents.is_empty() or _player.creative_mode or _player.spells.equipped()
	_shade(Rect2(0, 0, view.x, view.y * 0.22), Color("060a1088" if busy else "060a10ab"), true)
	_shade(Rect2(0, view.y * 0.7, view.x, view.y * 0.3), Color("050a10e8"), true, true)
	if busy:
		draw_texture_rect(_falloff, Rect2(-460, -280, 1080, 660), false, Color("030b11c9"))
		draw_texture_rect(_falloff, Rect2(view.x - 544, -235, 960, 540), false, Color("050c12c9"))
	else:
		draw_texture_rect(_falloff, Rect2(-360, -191, 920, 440), false, Color("060b10a6"))


func _draw() -> void:
	if not _stats:
		return
	var view := _begin_layout()
	_cooling = false
	var encounter := not _opponents.is_empty()
	if _backdrop.visible:
		_outcome(view)
		return
	_vignette(view)
	var magic: bool = _player.spells.equipped()
	if not _player.duel_over:
		_crosshair(view * 0.5)
		if magic and _target:
			var aim := _aim_position(view)
			if Rect2(Vector2.ZERO, view).has_point(aim):
				_lock_marker(aim)
	var card := _player_pools(view, _stats, magic)
	if magic:
		var at := Vector2(card.position.x, card.end.y + 27)
		at.x += _hand(at, true) + COMMAND_GAP
		_hand(at, false)
		card.size.y += 45
	if _player.creative_mode:
		_creative_controls(card)
	if encounter:
		_opponent_pools(view)
	if _target:
		_caption_between_rules("Target locked", Vector2(view.x * 0.5, 54))
	if not _result.is_empty():
		_serif(_result, 0, view.y * 0.22 + 28, view.x, 24, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	if encounter or _archery:
		_commands(view)
