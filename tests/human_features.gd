extends SceneTree
## godot --headless -s res://tests/human_features.gd
## Refit a live, armed model, including changes to the number of head surfaces.

const MODEL := preload("res://scenes/player/player_model.tscn")
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(valid: bool, issue: String) -> void:
	if not valid:
		push_error(issue)
		_failed = true


func _run() -> void:
	_check_controls()
	var model := MODEL.instantiate() as PlayerAppearance
	var other := MODEL.instantiate() as PlayerAppearance
	root.add_child(model)
	root.add_child(other)
	var tunic := model.get_equipped(PlayerAppearance.Slot.CHEST) as MeshInstance3D
	var wool := (tunic.mesh as ArrayMesh).surface_find_by_name("twill")
	_check(wool >= 0, "Missing tunic wool")
	if wool >= 0:
		var cloth := tunic.get_active_material(wool) as ShaderMaterial
		_check(cloth.get_shader_parameter("weave") is Texture2D, "Missing tunic embroidery")
	var rig := model.skeleton
	var pose := LongswordPose.new(rig)
	var head := rig.get_node("Head") as MeshInstance3D
	var untouched := other.skeleton.get_node("Head") as MeshInstance3D
	var original := _skin(untouched.mesh)
	var chest := rig.find_bone("UpperChest")
	var builds := {}
	var portraits := {}
	var beards := {}
	var hair := rig.get_node("Hair") as MeshInstance3D
	var groom := hair.get_active_material(0) as ShaderMaterial
	_check(groom.get_shader_parameter("strand_texture") is Texture2D, "Missing strand atlas")
	_check(HumanFeatures.SKIN.get_shader_parameter("face_normal") is Texture2D, "Missing facial relief")
	_check(HumanFeatures.SKIN.get_shader_parameter("stubble_texture") is Texture2D, "Missing beard roots")
	for preset in ["lean", "stocky"]:
		var features := load("res://data/characters/" + preset + ".tres") as HumanFeatures
		features.fit(model)
		_check(model.features != features and model.features.jaw_width == features.jaw_width,
				"Fitted profiles must be editable without changing the preset")
		var scale_x := rig.get_bone_skin_scale(chest).x
		_check(scale_x < 1.0 if preset == "lean" else scale_x > 1.0, "Unexpected build " + preset)
		_check(_matches_bake(head.mesh, features.beard), "Preset changed eyes or LODs " + preset)
		_check(_well_formed(_skin(head.mesh), original), "Broken portrait " + preset)
	var local := model.features
	var previous := hash(_skin(head.mesh)[Mesh.ARRAY_VERTEX])
	local.set_control("chin_width", 0.7)
	local.fit(model)
	_check(local == model.features and previous != hash(_skin(head.mesh)[Mesh.ARRAY_VERTEX]),
			"Editing a fitted profile must update the face")
	_check(HumanFeatures.SKIN.get_shader_parameter("face_detail") is Texture2D, "Missing skin detail mask")
	var start := Time.get_ticks_usec()
	for i in 24:
		var features := HumanFeatures.from_seed(i)
		features.fit(model)
		var surface := _skin(head.mesh)
		var fingerprint := hash(surface[Mesh.ARRAY_VERTEX])
		portraits[fingerprint] = true
		builds[rig.get_bone_skin_scale(chest)] = true
		beards[features.beard] = true
		_check(head.mesh != untouched.mesh, "Portrait must be local")
		_check(_matches_bake(head.mesh, features.beard), "Missing LOD, changed eye geometry or wrong beard")
		_check(_well_formed(surface, original), "Broken collar, jaw or normal at seed %d" % i)
		var skin := head.get_active_material(head.mesh.surface_find_by_name("skin")) as ShaderMaterial
		_check(skin.get_shader_parameter("tint") == features.complexion, "Wrong complexion")
		_check(skin.get_shader_parameter("freckles") == features.freckles, "Wrong freckles")
		_check(skin.get_shader_parameter("wrinkles") == features.wrinkles, "Wrong wrinkles")
		var roots: float = skin.get_shader_parameter("stubble_strength")
		_check((roots == 0.0) == (features.beard == HumanFeatures.Beard.SHAVED), "Wrong stubble")
		_check(skin == rig.get_node("Hands").get_active_material(0), "Hand complexion differs")
		var build := rig.get_bone_skin_scale(chest)
		pose.update(&"thrust", 0.45, Vector3.ZERO, true, 1.0 / 60.0)
		_check(build == rig.get_bone_skin_scale(chest), "Pose reset erased proportions")
		_check(_eyes_aligned(model, head.mesh), "Eyelids moved away from eyes after pose reset")
		var left := rig.get_bone_global_pose(rig.find_bone("LeftHand")) * pose.wrist_in_sword(true).affine_inverse()
		var right := rig.get_bone_global_pose(rig.find_bone("RightHand")) * pose.wrist_in_sword(false).affine_inverse()
		_check(left.origin.distance_to(right.origin) < 0.001, "Grip detached")
		HumanFeatures.apply(model, i)
		_check(fingerprint == hash(_skin(head.mesh)[Mesh.ARRAY_VERTEX]), "Fitting twice drifted")
	_check(untouched.mesh == HumanFeatures.HEAD and _skin(untouched.mesh) == original, "Shared head changed")
	_check(other.skeleton.get_bone_skin_scale(chest) == Vector3.ONE, "Shared build changed")
	_check(builds.size() == 24 and portraits.size() == 24 and beards.size() == 3, "Missing variation")
	print("Verified ", portraits.size(), " portraits and ", builds.size(), " builds in ",
			(Time.get_ticks_usec() - start) / 1000, " ms")
	model.free()
	other.free()
	quit(1 if _failed else 0)


func _skin(mesh: ArrayMesh) -> Array:
	return mesh.surface_get_arrays(mesh.surface_find_by_name("skin"))


func _matches_bake(mesh: ArrayMesh, beard: HumanFeatures.Beard) -> bool:
	if mesh.get_surface_count() != 5 + beard:
		return false
	for i in mesh.get_surface_count():
		var part := mesh.surface_get_name(i)
		var base := HumanFeatures.HEAD.surface_find_by_name(part)
		var before := RenderingServer.mesh_get_surface(HumanFeatures.HEAD.get_rid(), base)
		var after := RenderingServer.mesh_get_surface(mesh.get_rid(), i)
		if before.get("lods", []) != after.get("lods", []):
			return false
		if part in ["eye", "cornea"]:
			var eyes := HumanFeatures.HEAD.surface_get_arrays(base)
			if eyes[Mesh.ARRAY_VERTEX] != mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				return false
	return true


func _well_formed(skin: Array, original: Array) -> bool:
	var points: PackedVector3Array = skin[Mesh.ARRAY_VERTEX]
	var base: PackedVector3Array = original[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = skin[Mesh.ARRAY_NORMAL]
	var chin := false
	for i in points.size():
		if not points[i].is_finite() or not normals[i].is_normalized():
			return false
		if base[i].y < 1.55 and base[i] != points[i]:
			return false
		# A clothed rig hides the torso. The underside of the chin must
		# remain on the head to avoid a gap on clean-shaven characters.
		if absf(base[i].x) < 0.01 and base[i].z > 0.13 and base[i].y < 1.58:
			chin = true
	return chin


func _check_controls() -> void:
	var controls := HumanFeatures.controls()
	var face := HumanFeatures.new()
	var a := HumanFeatures.from_seed(231)
	var b := HumanFeatures.from_seed(231)
	var c := HumanFeatures.from_seed(12)
	var shapes := {}
	for key: String in controls:
		var spec: Dictionary = controls[key]
		_check(spec.label != "" and spec.group != "" and spec.default == face.get(key), "Metadata " + key)
		_check(a.get(key) == b.get(key), "Seed drift " + key)
		if spec.type != TYPE_FLOAT:
			continue
		_check(spec.min == -1 and spec.max == 1 and is_equal_approx(spec.step, 0.01), "Limits " + key)
		_check(absf(a.get(key)) <= 1 and a.get(key) != c.get(key), "Random range " + key)
		if spec.group in ["Build", "Skin"]:
			continue
		_check(face.set_control(key, 2) and face.get(key) == 1, "Slider clamp " + key)
		var positions := _skin(face._portrait())[Mesh.ARRAY_VERTEX] as PackedVector3Array
		_check(positions != _skin(HumanFeatures.HEAD)[Mesh.ARRAY_VERTEX], "Inactive morph " + key)
		shapes[hash(positions)] = true
		face.set_control(key, 0)
	_check(shapes.size() == 18, "Expected 18 distinct face shapes")
	_check(face.set_control("beard", HumanFeatures.Beard.SHORT) and not face.set_control("beard", 5)
			and face.beard == HumanFeatures.Beard.SHORT, "Beard options")
	_check(face.set_control("iris", Color.TEAL) and face.iris == Color.TEAL, "Iris colour")
	_check(not face.set_control("script", null) and not face.set_control("brow", NAN)
			and not face.set_control("hair", 1.0), "Invalid edits accepted")
	var copy := a.duplicate()
	for key: String in controls:
		_check(copy.get(key) == a.get(key), "Lost field on copy " + key)


func _eyes_aligned(model: PlayerAppearance, mesh: ArrayMesh) -> bool:
	var rig := model.skeleton
	var shifts := {}
	for side in ["LeftEye", "RightEye"]:
		var bone := rig.find_bone(side)
		if not rig.get_bone_pose_position(bone).is_equal_approx(rig.get_bone_rest(bone).origin):
			return false
		var shift := rig.get_bone_global_rest(bone).origin - PlayerRig.rest_global(side).origin
		var sign_x := 1.0 if side == "LeftEye" else -1.0
		var expected := Vector3(sign_x * model.features.eye_spacing * 0.0025,
				model.features.eye_height * 0.00165, 0)
		if shift.distance_to(expected) > 0.000001:
			return false
		shifts[sign_x] = shift
	var base := HumanFeatures.HEAD
	var original: PackedVector3Array = base.surface_get_arrays(base.surface_find_by_name("lash"))[Mesh.ARRAY_VERTEX]
	var lashes: PackedVector3Array = mesh.surface_get_arrays(mesh.surface_find_by_name("lash"))[Mesh.ARRAY_VERTEX]
	for i in lashes.size():
		if (lashes[i] - original[i]).distance_to(shifts[signf(original[i].x)]) > 0.000001:
			return false
	return true
