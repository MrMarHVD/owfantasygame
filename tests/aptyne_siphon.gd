extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/aptyne_siphon.gd

var _failed := false


class StationaryAptyne extends Aptyne:
	func _ready() -> void:
		set_process(false)
		model = Node3D.new()
		add_child(model)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		push_error(reason)
		_failed = true


func _combatant(body: CharacterBody3D, faction: StringName) -> Combatant:
	var sheet := CharacterSheet.new()
	sheet.process_ticks = false
	body.add_child(sheet)
	var actor := Combatant.new()
	actor.name = "Combatant"
	actor.faction = faction
	body.add_child(actor)
	actor.setup(sheet)
	return actor


func _run() -> void:
	var caster := StationaryAptyne.new()
	var victim := CharacterBody3D.new()
	root.add_child(caster)
	root.add_child(victim)
	var model := Node3D.new()
	model.name = "Model"
	victim.add_child(model)
	var rig := PlayerRig.build_skeleton()
	model.add_child(rig)
	var source := _combatant(caster, &"skeleton")
	var target := _combatant(victim, &"knight")
	var siphon := AptyneSiphon.new()
	var sheet := source.sheet
	sheet.stats.set_base_value(&"hp", 300.0)
	var mana := sheet.get_stat(&"mana")
	var hp := target.sheet.get_stat(&"hp")
	await physics_frame
	_check(not SpellRules.granted(&"siphon"), "Siphon is unavailable to players")
	sheet.stats.set_base_value(&"mana", 0)
	_check(not siphon.begin(caster, target), "Insufficient mana")
	sheet.stats.set_base_value(&"mana", mana)
	victim.position.z = 6.01
	_check(not siphon.begin(caster, target), "Cannot start beyond six metres")
	victim.position.z = 5.0
	target.faction = source.faction
	_check(not siphon.begin(caster, target), "Cannot siphon an ally")
	target.faction = &"knight"
	_check(siphon.begin(caster, target), "Start an enemy channel")
	_check(siphon.advance(0.3) and siphon.charge() < 1.0, "Telegraph before draining")
	var stream := caster.get_child(-1) as AptyneSiphonFX
	var initial := stream.global_position
	var chest := rig.find_bone("UpperChest")
	rig.set_bone_pose_position(chest, rig.get_bone_pose_position(chest) + Vector3.RIGHT * 0.1)
	siphon.advance(0.01)
	_check(is_equal_approx(initial.distance_to(stream.global_position), 0.1), "Stream follows chest animation")
	sheet.tags.add_tag(&"state.silenced")
	_check(not siphon.advance(0.4) and sheet.get_stat(&"mana") == mana, "Silence interrupts windup for free")
	sheet.tags.remove_tag(&"state.silenced")

	_check(siphon.begin(caster, target) and siphon.advance(0.7), "Hold at close range")
	_check(sheet.get_stat(&"mana") == mana - AptyneSiphon.COST, "Pay once at release")
	_check(target.sheet.get_stat(&"hp") == hp - 20 and sheet.get_stat(&"hp") == 320, "First drain pulse")
	victim.position.z = 6.01
	_check(not siphon.advance(0.25) and target.sheet.get_stat(&"hp") == hp - 20, "Escape by leaving range")
	victim.position.z = 5.0
	_check(siphon.begin(caster, target) and siphon.advance(0.5), "Begin unobstructed")
	var wall := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape = BoxShape3D.new()
	wall.add_child(collision)
	wall.position = Vector3(0, 1.4, 3.0)
	root.add_child(wall)
	await physics_frame
	_check(not siphon.advance(0.25) and target.sheet.get_stat(&"hp") == hp - 20, "Cover severs a live link")
	wall.queue_free()
	await physics_frame
	sheet.stats.set_base_value(&"mana", mana)
	_check(siphon.begin(caster, target), "Channel after cover removed")
	source.react_to_blast()
	_check(not siphon.advance(0.7), "Incoming blast interrupts Siphon")
	source.cancel_action()
	sheet.stats.set_base_value(&"hp", sheet.get_stat(&"max_hp") - 10)
	_check(siphon.begin(caster, target), "Restart after stagger")
	for i in 92:
		siphon.advance(1.0 / 30)
	_check(not siphon.active and target.sheet.get_stat(&"hp") == hp - 280.0, "Thirteen pulses at 30 FPS")
	_check(sheet.get_stat(&"hp") == sheet.get_stat(&"max_hp"), "Healing capped at maximum")

	sheet.stats.set_base_value(&"hp", 300.0)
	target.sheet.stats.set_base_value(&"hp", 6.0)
	_check(siphon.begin(caster, target) and not siphon.advance(1.0), "Death breaks the channel immediately")
	_check(sheet.get_stat(&"hp") == 306.0 and target.action == &"death", "No healing from overkill")
	_check(not siphon.begin(caster, target), "Cannot drain a corpse")
	var survivor := _combatant(victim, &"knight")
	_check(siphon.begin(caster, survivor) and siphon.advance(0.5), "Connect a final channel")
	sheet.stats.set_base_value(&"hp", 0)
	_check(not siphon.advance(0.3) and survivor.sheet.get_stat(&"hp") == hp, "Cannot drain after caster death")
	caster.queue_free()
	victim.queue_free()
	await process_frame
	print("Aptyne Siphon ", "FAILED" if _failed else "passed")
	quit(int(_failed))
