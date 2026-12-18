class_name GarmentEquipper
extends RefCounted
## Instantiates a GarmentDef on a skeleton: adds the garment's extra bones,
## creates the skinned MeshInstance3D and, if the garment has chains, its
## GarmentPhysics (spring chains) and GarmentDeflector (collision pass, kinematic
## chains). Used by PlayerAppearance.equip_garment().


## Returns the garment's MeshInstance3D (a child of `skeleton`). Its physics and
## deflector nodes, if any, are stored in the "garment_physics" / "garment_deflector"
## metas and follow the mesh's visibility.
static func instantiate(skeleton: Skeleton3D, garment: GarmentDef) -> MeshInstance3D:
	add_bones(skeleton, garment)
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = String(garment.garment_id).to_pascal_case()
	mesh_instance.mesh = garment.mesh
	mesh_instance.skin = garment.skin
	skeleton.add_child(mesh_instance)
	mesh_instance.skeleton = NodePath("..")
	mesh_instance.set_meta("hidden_regions", garment.hidden_regions)
	mesh_instance.set_meta("garment_def", garment)
	var has_springs := false
	var has_samples := false
	for chain in garment.chains:
		has_springs = has_springs or chain.mode == GarmentChain.Mode.SPRING
		has_samples = has_samples or not chain.bone_samples.is_empty()
	if has_springs:
		var physics := GarmentPhysics.new()
		physics.setup(garment)
		skeleton.add_child(physics)
		mesh_instance.set_meta("garment_physics", physics)
		mesh_instance.visibility_changed.connect(
			func() -> void:
				physics.active = mesh_instance.visible
				if mesh_instance.visible:
					physics.reset_motion())
	if has_samples:
		# Added after the physics node: modifiers run in child order.
		var deflector := GarmentDeflector.new()
		deflector.setup(garment)
		skeleton.add_child(deflector)
		mesh_instance.set_meta("garment_deflector", deflector)
		mesh_instance.visibility_changed.connect(
			func() -> void:
				deflector.active = mesh_instance.visible
				if mesh_instance.visible:
					deflector.reset_motion())
	return mesh_instance


## Gives every garment's physics the layer_colliders of the visible garments worn
## underneath it. Call after equipping or unequipping anything.
static func refresh_layer_colliders(skeleton: Skeleton3D) -> void:
	var worn: Array[GarmentDef] = []
	for child in skeleton.get_children():
		if child is MeshInstance3D and child.visible and child.has_meta("garment_def"):
			worn.append(child.get_meta("garment_def"))
	for child in skeleton.get_children():
		var owner_garment: GarmentDef = null
		if child is GarmentPhysics:
			owner_garment = (child as GarmentPhysics).garment
		elif child is GarmentDeflector:
			owner_garment = (child as GarmentDeflector).garment
		else:
			continue
		var colliders: Array[GarmentCollider] = []
		for other in worn:
			if other != owner_garment and other.layer < owner_garment.layer:
				colliders.append_array(other.layer_colliders)
		child.call("set_layer_colliders", colliders)


## Adds the garment's bones that the skeleton doesn't have yet (shared bones, e.g.
## two garments using the same cape chain, are added once).
static func add_bones(skeleton: Skeleton3D, garment: GarmentDef) -> void:
	for index in garment.bone_names.size():
		var bone_name := garment.bone_names[index]
		if skeleton.find_bone(bone_name) != -1:
			continue
		var parent_index := skeleton.find_bone(garment.bone_parents[index])
		if parent_index == -1:
			push_error("Garment %s: parent bone %s missing" % [garment.garment_id, garment.bone_parents[index]])
			continue
		var bone := skeleton.add_bone(bone_name)
		skeleton.set_bone_parent(bone, parent_index)
		var rest := skeleton.get_bone_global_rest(parent_index).affine_inverse() * garment.bone_rests[index]
		skeleton.set_bone_rest(bone, rest)
		skeleton.set_bone_pose(bone, rest)
