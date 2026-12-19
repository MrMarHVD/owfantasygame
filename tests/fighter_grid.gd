extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/fighter_grid.gd

class Intruder extends CharacterBody3D:
	var combatant := Combatant.new()
	var model := Node3D.new()

	func _ready() -> void:
		add_child(combatant)
		add_child(model)


class Fighter extends CharacterBody3D:
	var fighter_seed := 1
	var faction := &"knight"
	var target: CharacterBody3D
	var combatant := Combatant.new()
	var model := Node3D.new()
	var senses := FighterSenses.new()
	@onready var grid := FighterGrid.new(self)

	func _notification(what: int) -> void:
		if (what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED or what == NOTIFICATION_TRANSFORM_CHANGED) and grid:
			grid.update()

	func _ready() -> void:
		add_child(combatant)
		add_child(model)
		senses.setup(self)


var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)


func _fighter(parent: Node3D, at: Vector3, side := &"knight") -> Fighter:
	var actor := Fighter.new()
	actor.position = at
	actor.faction = side
	parent.add_child(actor)
	return actor


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var knight := _fighter(stage, Vector3.ZERO)
	var right := _fighter(stage, Vector3(4, 0, 0), &"skeleton")
	var left := _fighter(stage, Vector3(-4, 0, 0), &"skeleton")
	_check(FighterGrid._cells.is_empty(), "Small groups skip movement tracking")
	for i in 128:
		_fighter(stage, Vector3(50 + i * 10, 0, 0))
	await physics_frame
	_check(FighterGrid.nearby(self, Vector3.ZERO, 28) == [knight, right, left], "Bounded candidates in tree order")
	_check(knight.senses.update(4) == right, "First foe wins tie across cells")
	stage.move_child(left, 0)
	_check(knight.senses.update(4) == left, "Scene reorder changes tie")
	right.position = Vector3(400, 0, 0)
	left.position = Vector3(0, 0, 28)
	_check(knight.senses.update(4) == left, "Inclusive sight radius")
	left.position.z = 28.1
	_check(knight.senses.update(4) == null, "Outside sight radius")
	right.position = Vector3(-2, 0, 0)
	_check(knight.senses.update(4) == right, "Immediate teleport across cells")
	stage.remove_child(right)
	_check(knight.senses.update(4) == null, "Detached fighter is absent")
	stage.add_child(right)
	_check(knight.senses.update(4) == right, "Reattach restores fighter")
	right.combatant.action = &"death"
	right.combatant.impact.emit(&"death")
	_check(knight.senses.update(4) == null and right.is_in_group(FighterSenses.GROUP), "Death preserves public membership")
	_check(FighterGrid.nearby(self, Vector3.ZERO, 28) == [knight], "Corpses leave local queries")
	var intruder := Intruder.new()
	intruder.position = Vector3.BACK
	stage.add_child(intruder)
	knight.combatant.intruder = intruder.combatant
	_check(knight.senses.update(4) == intruder, "Out-of-group intruder")
	intruder.free()
	var rival := _fighter(stage, Vector3(0, 0, 5))
	rival.target = left
	left.position = Vector3(0, 0, 4)
	knight.combatant.intruder = rival.combatant
	_check(knight.senses.update(4) == rival, "An allied intruder both engages a foe and remains a threat")
	rival.free()
	left.position = Vector3(0, 0, 1.5)
	var ally := _fighter(stage, Vector3(.36, 15, .5))
	ally.target = left
	var tactics := FighterTactics.new()
	_check(tactics._find_flank(knight, left, 1.5, Vector3.BACK, Vector3.RIGHT) < 0.0, "Flanking ignores height")
	stage.position = Vector3(240, 0, 0)
	await physics_frame
	_check(FighterGrid.nearby(self, Vector3.ZERO, 28).is_empty(), "Parent motion updates cells")
	_check(knight.senses.update(4) == left, "Parent motion retains nearby foes")
	for fighter: Fighter in stage.get_children():
		if fighter != knight and fighter != left:
			fighter.free()
	_check(FighterGrid._cells.is_empty() and FighterGrid._alive == 0, "Return to direct queries in a duel")
	_check(knight.senses.update(4) == left, "Duel still sees the same fighter")
	stage.free()
	_check(FighterGrid._members.is_empty(), "No members left after removing the encounter")
	print("Fighter grid ", "FAILED" if failed else "passed")
	quit(1 if failed else 0)
