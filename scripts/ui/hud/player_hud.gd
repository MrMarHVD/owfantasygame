extends "res://scripts/ui/components/vitals.gd"
## Player, opponent and encounter overlays share one viewport and scale.
const FEEDBACK := {&"guard_break": "Guard broken", &"block": "Blocked", &"parry": "Parried", &"hit": "Hit"}
const CONTROLS := "LMB  Attack     RMB  Guard     F  Parry     Alt  Dodge     MMB  Lock     Space  Jump     Shift  Sprint     R  Restart"

var _player: CharacterBody3D
var _stats: StatsComponent
var _opponents: Array = []
var _title: String
var _member_label: String
var _target: CharacterBody3D
var _result := ""
var _remaining := 0.0


func setup(player: CharacterBody3D) -> void:
	_player = player
	_stats = player.combatant.sheet.stats
	_stats.stat_changed.connect(_refresh)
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
	if not _player or _opponents.is_empty():
		return
	var current: CharacterBody3D = _player.opponent if _player.target_locked else null
	if current != _target:
		_target = current
		queue_redraw()
	if _remaining > 0.0:
		_remaining -= delta
		if _remaining <= 0.0:
			_result = ""
			queue_redraw()


func _draw() -> void:
	if not _stats:
		return
	var view := _begin_layout()
	_fighter(view, _stats, "YOU")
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
	_banner(Rect2(view.x / 2 - 510, view.y - HINT_INSET, 1020, HINT_HEIGHT), CONTROLS)
