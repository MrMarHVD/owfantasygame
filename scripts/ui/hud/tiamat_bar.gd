extends "res://scripts/ui/components/vitals.gd"
## Share one display between summons. Show the nearest engaged queen.
const ELEMENT := {&"red": "Fire", &"black": "Acid", &"green": "Poison", &"white": "Cold", &"blue": "Lightning"}
const COLORS := {&"red": Color("ff9767"), &"black": Color("e0e97b"), &"green": Color("8cdd91"),
	&"white": Color("d8f5ff"), &"blue": Color("82bcff")}
var _queen: CharacterBody3D
var _scan_in := 0.0


func _process(delta: float) -> void:
	_scan_in -= delta
	if _scan_in <= 0:
		_scan_in = 0.25
		var player := get_tree().get_first_node_in_group(&"player")
		_queen = null
		var closest := 125.0
		if player and player.combatant.action != &"death":
			for queen in get_tree().get_nodes_in_group(&"dragon_queens"):
				var distance: float = player.global_position.distance_to(queen.global_position)
				if distance < closest and (queen.target or queen.attack != &"idle" or distance <= 45):
					closest = distance
					_queen = queen
		queue_redraw()
	if is_instance_valid(_queen):
		queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_queen):
		return
	var view := _begin_layout()
	var center := view.x * 0.5
	var track := Rect2(center - 185, 86, 370, 6)
	var stats: StatsComponent = _queen.combatant.sheet.stats
	var caption := "Tiamat"
	var color := GOLD
	match _queen.attack:
		&"breath", &"bite":
			caption += "   ·   " + ELEMENT[_queen.active_head] + (" breath" if _queen.attack == &"breath" else " bite")
			color = COLORS[_queen.active_head]
		&"presence": caption += "   ·   Frightful Presence"
		&"word": caption += "   ·   Divine Word"
		&"tail": caption += "   ·   Tail strike"
		&"claw_left", &"claw_right": caption += "   ·   Claw"
		&"death": caption += "   ·   Banished"
	_serif(caption, center - 210, 78, 420, 21, color, HORIZONTAL_ALIGNMENT_CENTER, true)
	_strip(track.grow(1), GOLD, Color("865e40"))
	_strip(track, INK, Color.BLACK)
	if stats.get_fraction(&"hp") > 0:
		_strip(_filled(track, stats.get_fraction(&"hp"), false), HEALTH, Color("9d2523"))
	for side in [-1, 1]:
		_diamond(Vector2(center + side * 194, 89), 4.0, GOLD)
	if _queen._response.advice > 0.0:
		_text("Immune   ·   Cast Rally to enchant your weapons", center - 220, 114, 440, 15, PAPER, HORIZONTAL_ALIGNMENT_CENTER)
