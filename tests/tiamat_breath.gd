extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/tiamat_breath.gd

class Actor extends CharacterBody3D:
	var creative_mode := false
	var combatant := Combatant.new()

	func _ready() -> void:
		var sheet := CharacterSheet.new()
		add_child(sheet)
		combatant.name = "Combatant"
		add_child(combatant)
		combatant.setup(sheet)
		sheet.stats.set_base_value(&"max_hp", 12000.0)
		sheet.stats.set_base_value(&"hp", 12000.0)

	func hp() -> float:
		return combatant.sheet.get_stat(&"hp")


var _stage := Node3D.new()
var _bad := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_bad = true


func _actor(x: float, z: float) -> Actor:
	var actor := Actor.new()
	actor.position = Vector3(x, 0, z)
	actor.collision_layer = 8
	for height: float in [.8, 1.2]:
		var part := CollisionShape3D.new()
		part.position.y = height
		part.shape = SphereShape3D.new()
		actor.add_child(part)
	_stage.add_child(actor)
	return actor


func _wall(x: float, z: float, width: float) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.collision_layer = 2
	wall.position = Vector3(x, 1, z)
	var part := CollisionShape3D.new()
	part.shape = BoxShape3D.new()
	part.shape.size = Vector3(width, 3, .2)
	wall.add_child(part)
	_stage.add_child(wall)
	return wall


func _run() -> void:
	root.add_child(_stage)
	_stage.position = Vector3(18, 7, -11)
	var dragon := RedDragon.new()
	_stage.add_child(dragon)
	dragon.set_physics_process(false)
	var breath := TiamatBreath.new()
	dragon.add_child(breath)
	breath.setup(dragon)
	var mouth := _stage.to_global(Vector3.UP)
	var victim := _actor(0, 10)
	var saved := _actor(1.5, 13)
	var shielded := _actor(-1.45, 12)
	var wide := _actor(4.8, 10)
	var miss := _actor(-5.5, 10)
	var behind := _actor(0, 23)
	var far := _actor(0, 36.5)
	var beyond := _actor(0, 37.5)
	var dodge := _actor(.35, 7)
	var observer := _actor(0, 10)
	observer.add_to_group(&"player")
	observer.collision_layer = 4
	observer.creative_mode = true
	_wall(-.73, 6, .31)
	var gate := _wall(0, 17, 8)
	await physics_frame
	await physics_frame
	var plume := breath._plume
	_check(DragonFire.VOLUME.get_shader_uniform_list().size() >= 10, "Volume shader compiles")
	_check(DragonFire.WAKE.get_shader_uniform_list().size() >= 2, "Wake shader compiles")
	for head: StringName in [&"black", &"blue", &"red", &"green", &"white"]:
		var amount: float = TiamatBreath.DAMAGE[head]
		var line := head in [&"black", &"blue"]
		var health := victim.hp()
		var hip := saved.hp()
		var flank := wide.hp()
		var prev := behind.hp()
		var distal := far.hp()
		saved.combatant.sheet.stats.set_base_value(&"stability", 40 if head == &"green" else 0)
		saved.combatant.sheet.stats.set_base_value(&"flow", 0 if head == &"green" else 40)
		breath.charge(head, mouth, .8)
		_check(plume._charge.visible and victim.hp() == health, "Windup without damage")
		breath.charge(head, mouth, .0)
		breath.advance(.01, head, mouth, Vector3.BACK, 1.0)
		_check(victim.hp() == health, "Travel before contact")
		dodge.combatant.action = &"dodge"
		dodge.combatant.elapsed = .13
		breath.advance(.62, head, mouth, Vector3.BACK, 1.0)
		dodge.combatant.action = &""
		_check(plume._glow.visible and plume._bolt.visible == (head == &"blue"), "Element lights and arc")
		_check(is_equal_approx(plume._reach, 16.9), "Visible jet stops at gate")
		_check(behind.hp() == prev and shielded.hp() == 12000, "Gate and off-axis cover")
		_check(victim.hp() == health - amount or victim.hp() == health - amount * .5, "Valid damage " + head)
		_check(saved.hp() == hip - amount * .5, "Half damage on save " + head)
		_check((wide.hp() == flank) == line and miss.hp() == 12000, "Shape of " + head)
		var feedback := {&"black": "AcidSteam", &"blue": "Electrocution", &"red": "Burning",
				&"green": "PoisonMist", &"white": "ChilledMist"}
		_check(victim.has_node(feedback[head]), "Moving victim feedback " + head)
		var once := victim.hp()
		gate.position.y = -10
		await physics_frame
		await physics_frame
		breath.advance(.48, head, mouth, Vector3.BACK, 1.0)
		_check(victim.hp() == once and dodge.hp() == 12000, "One attack or dodge per cast")
		_check(behind.hp() < prev and (far.hp() < distal) == line, "Range with gate open")
		_check(beyond.hp() == 12000 and observer.hp() == 12000, "Outside and creative immunity")
		breath.advance(.1, head, mouth, Vector3.ZERO, .0)
		breath.advance(.82, head, mouth, Vector3.ZERO, .0)
		_check(not plume._jet.visible and not plume._bolt.visible and not plume._wake.emitting, "Recovery")
		gate.position.y = 1
		await physics_frame
		await physics_frame
	await create_timer(2.2).timeout
	_check(not victim.has_node("Burning") and not victim.has_node("Electrocution")
			and not victim.has_node("ChilledMist"), "Elemental effects expire")
	_stage.free()
	await process_frame
	print("Tiamat breath ", "FAILED" if _bad else "passed")
	quit(int(_bad))
