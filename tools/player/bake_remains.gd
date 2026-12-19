extends "res://tools/player/bake_ossuary.gd"
## godot --headless -s res://tools/player/bake_remains.gd
## One motionless interment pose shared by vertical and horizontal niches.
## Discard the eyes, animation channels and unused vertices before instancing.

const DEAD := "res://assets/models/characters/catacomb_dead.res"


func _initialize() -> void:
	var source := SkeletonBody.MESH.surface_get_arrays(0)
	var relaxed := SkeletonBody.MESH.surface_get_blend_shape_arrays(0)[0]
	var positions: PackedVector3Array = relaxed[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = relaxed[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = source[Mesh.ARRAY_COLOR]
	var bones: PackedInt32Array = source[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = source[Mesh.ARRAY_WEIGHTS]
	var pose := _fold()
	for i in positions.size():
		var p := Vector3.ZERO
		var n := Vector3.ZERO
		for j in range(i * 4, i * 4 + 4):
			var transform := pose[bones[j]]
			p += (transform * positions[i]) * weights[j]
			n += (transform.basis * normals[i]) * weights[j]
		positions[i] = p
		normals[i] = n.normalized()
	var indices := PackedInt32Array()
	for i in source[Mesh.ARRAY_INDEX]:
		if colors[i].b < .5:
			indices.append(i)
	for i in colors.size():
		var tint := Color("beaa87").lerp(Color("e2d6ac"), colors[i].g)
		colors[i] = tint * Color(colors[i].r, colors[i].r, colors[i].r)
	source[Mesh.ARRAY_VERTEX] = positions
	source[Mesh.ARRAY_NORMAL] = normals
	source[Mesh.ARRAY_COLOR] = colors
	var sculpt := _compact(source, indices)
	var reduced := ImporterMesh.new()
	reduced.add_surface(Mesh.PRIMITIVE_TRIANGLES, sculpt)
	reduced.generate_lods(30.0, 65.0, [])
	for j in reduced.get_surface_lod_count(0):
		var level := reduced.get_surface_lod_indices(0, j)
		if level.size() >= 15000 and level.size() < sculpt[Mesh.ARRAY_INDEX].size():
			sculpt[Mesh.ARRAY_INDEX] = level
	var mesh := ImporterMesh.new()
	mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, _compact(sculpt, sculpt[Mesh.ARRAY_INDEX]))
	mesh.generate_lods(30.0, 65.0, [])
	print("Remains triangles ", sculpt[Mesh.ARRAY_INDEX].size() / 3, " LODs ", mesh.get_surface_lod_count(0), " ",mesh.get_mesh().get_aabb())
	quit(ResourceSaver.save(mesh.get_mesh(), DEAD, ResourceSaver.FLAG_COMPRESS))


func _fold() -> Array[Transform3D]:
	var pose: Array[Transform3D] = []
	pose.resize(PlayerRig.BONE_ORDER.size())
	pose.fill(Transform3D.IDENTITY)
	var head := PlayerRig.bone_head("Head")
	var dip := Basis(Vector3.RIGHT, .28) * Basis(Vector3.UP, .14)
	pose[PlayerRig.BONE_ORDER.find("Head")] = Transform3D(dip, head - dip * head)
	for side: String in ["Left", "Right"]:
		var s := 1.0 if side == "Left" else -1.0
		var shoulder := PlayerRig.bone_head(side + "UpperArm")
		var elbow := PlayerRig.bone_head(side + "LowerArm")
		var hand := PlayerRig.bone_head(side + "Hand")
		var wrist := Vector3(s * .098, 1.169 + .011 * s, .218 + .031 * s)
		# Bend the elbows outwards while keeping both hands over the belly.
		var axis := shoulder.direction_to(wrist)
		var length := shoulder.distance_to(wrist)
		var a := shoulder.distance_to(elbow)
		var b := elbow.distance_to(hand)
		var along := (a*a - b*b + length*length) / (2.0 * length)
		var pole := Vector3(s * .61, -1, -.45).slide(axis).normalized()
		var bend := shoulder + along*axis + pole * sqrt(a*a - along*along)
		var upper := Basis(Quaternion(shoulder.direction_to(elbow), shoulder.direction_to(bend)))
		var lower := Basis(Quaternion(elbow.direction_to(hand), bend.direction_to(wrist)))
		var palm := Basis(Vector3(.53*s,-.848,0), Vector3(.848*s,.53,0), Vector3.BACK).orthonormalized()
		var fold := Basis(Vector3.LEFT*s, Vector3.BACK, Vector3.UP) * palm.inverse()
		pose[PlayerRig.BONE_ORDER.find(side+"UpperArm")] = Transform3D(upper, shoulder - upper*shoulder)
		pose[PlayerRig.BONE_ORDER.find(side+"LowerArm")] = Transform3D(lower, bend - lower*elbow)
		pose[PlayerRig.BONE_ORDER.find(side+"Hand")] = Transform3D(fold, wrist - fold*hand)
		var hip := PlayerRig.bone_head(side + "UpperLeg")
		var close := Basis(Vector3.BACK, -.157*s)
		for joint in ["UpperLeg", "LowerLeg", "Foot", "Toes"]:
			pose[PlayerRig.BONE_ORDER.find(side+joint)] = Transform3D(close, hip - close*hip)
	return pose
