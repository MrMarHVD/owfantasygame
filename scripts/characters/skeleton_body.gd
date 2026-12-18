class_name SkeletonBody
extends RefCounted
## Replace a dressed, armed humanoid's visible body while retaining its rig,
## sword sockets and named hand meshes used by LongswordPose and ragdoll.

const MESH := preload("res://assets/models/characters/skeleton.res")


static func apply(model: PlayerAppearance, mage := false) -> void:
	if model.has_meta("skeletal"):
		return
	model.set_meta("skeletal", true)
	for slot in PlayerAppearance.Slot.values():
		model.unequip(slot)
	var rig := model.skeleton
	for region in ["Head", "Hair", "Torso", "Hands", "Legs", "Feet"]:
		rig.get_node(region).hide()
	var bones := MeshInstance3D.new()
	bones.name = "Bones"
	bones.mesh = MESH
	bones.skin = rig.get_node("Torso").skin
	rig.add_child(bones)
	bones.skeleton = NodePath("..")
	if mage:
		bones.set_instance_shader_parameter(&"violet_eyes", true)
		bones.set(&"blend_shapes/Release", 1.0)
	var fighter := model.get_node_or_null("../Combatant") as Combatant
	if fighter:
		fighter.impact.connect(func(kind: StringName) -> void:
			if kind == &"death":
				bones.set_instance_shader_parameter(&"ember_strength", 0.0)
				if mage:
					return
				# The weapon leaves its socket on the next physics tick.
				var tween := bones.create_tween().set_trans(Tween.TRANS_SINE)
				tween.tween_property(bones, "blend_shapes/Release", 1.0, 0.23))
