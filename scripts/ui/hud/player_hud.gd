extends "res://scripts/ui/components/vitals.gd"
## Player, opponent and encounter overlays share one viewport and scale.
const FEEDBACK := {&"guard_break": "Guard broken", &"block": "Blocked", &"parry": "Parried", &"hit": "Hit"}
const MOVEMENT := "Alt  Dodge     MMB  Lock     Space  Jump     Shift  Sprint     R  Restart"
const HAND_WIDTH := 120.0
const BINDING_WIDTH := 40.0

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


func setup(player: CharacterBody3D) -> void:
	_player = player
	_stats = player.combatant.sheet.stats
	_stats.stat_changed.connect(_refresh)
	_player.spells.changed.connect(queue_redraw)
	_player.combatant.impact.connect(_group_feedback)
	queue_redraw()


func watch(opponents: Array, title: String, member_label := "") -> void:
	_title = title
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
	if kind == &"death":
		_result = "Defeat    ·    R  Rematch" if on_player else "Victory    ·    R  Rematch"
		_remaining = INF
	else:
		_result = ("You    ·    " if on_player else "Rival    ·    ") + FEEDBACK.get(kind, "")
		_remaining = 0.5
	queue_redraw()


func _process(delta: float) -> void:
	if not _player:
		return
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


func _controls() -> String:
	if _player.spells.equipped():
		return "LMB  Left hand     RMB  Right hand     E  Sword     " + MOVEMENT
	var heavy := "" if _player.first_person else "X  Heavy     LMB → X  Spin     "
	return "LMB  Attack     " + heavy + "RMB  Guard     F  Parry     " + MOVEMENT


## The two hands share the title row above the resource bars. Each line
## refills over that spell's cooldown, even if both hands hold it.
func _hand(card: Rect2, left: bool) -> void:
	var id: StringName = _player.spells.spell(left)
	var x := card.position.x + 94.0 if left else card.end.x - HAND_WIDTH - 14.0
	var y := card.position.y + 24.0
	var key := "LMB" if left else "RMB"
	if id == &"":
		_text(key + "  —", x, y, HAND_WIDTH, CAPTION, SILVER)
		return
	var spell: SpellDef = _player.combatant.sheet.database.get_spell(id)
	var remaining: float = _player.spells.cooldown(id)
	var color := PAPER if remaining <= 0.0 else SILVER
	if _stats.get_value(&"mana") < spell.costs.get(&"mana", 0.0):
		color = HEALTH
	_text(key, x, y, 34, CAPTION, MANA)
	_text(spell.get_display_name(), x + BINDING_WIDTH, y, HAND_WIDTH - BINDING_WIDTH, CAPTION, color)
	if remaining > 0.0:
		_cooling = true
		var track := Rect2(x, y + 4, HAND_WIDTH, 2)
		draw_rect(track, RULE)
		draw_rect(_filled(track, 1.0 - remaining / spell.cooldown, false), MANA)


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


func _draw() -> void:
	if not _stats:
		return
	var view := _begin_layout()
	_cooling = false
	var magic: bool = _player.spells.equipped()
	if magic and not _player.duel_over:
		var aim := _aim_position(view)
		if Rect2(Vector2.ZERO, view).has_point(aim):
			_diamond(aim, 7.5, INK)
			_crest(aim, 6, MINT if _target else PAPER)
	var card := _fighter(view, _stats, "YOU", false, false, magic)
	if magic:
		_hand(card, true)
		_hand(card, false)
	if _opponents.is_empty():
		return
	if _member_label.is_empty():
		_fighter(view, _opponents[0].combatant.sheet.stats, _title, true, _target != null)
	else:
		var rect := _card_rect(view, true, _opponents.size())
		_card(rect, _title, _target != null)
		for i in _opponents.size():
			var member: CharacterBody3D = _opponents[i]
			_pool(rect, i, member.combatant.sheet.stats, &"hp", true, "%s %d" % [_member_label, i + 1], member == _target)
	if _target:
		_banner(Rect2(view.x / 2 - 88, MARGIN, 176, HINT_HEIGHT), "TARGET LOCKED", MINT, CAPTION)
	if not _result.is_empty():
		_banner(Rect2(view.x / 2 - 180, view.y * 0.22, 360, 48), _result, GOLD, 23)
	var controls := _controls()
	var width := ThemeDB.fallback_font.get_string_size(controls, HORIZONTAL_ALIGNMENT_LEFT, -1, BODY).x + 2 * MARGIN
	_banner(Rect2((view.x - width) / 2, view.y - HINT_INSET, width, HINT_HEIGHT), controls)
