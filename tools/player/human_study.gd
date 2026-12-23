extends "res://tools/player/fighter_sheet.gd"
## Export the dressed idle pose using the same skinning as the combat proofs.
## Pass -- npcs, -- women, -- cower or -- villagers to both scripts for a specific study.

const STUDY := "res://screenshots/humans/"
const MODEL := preload("res://scenes/player/player_model.tscn")
const VILLAGER_SEEDS := [9402, 515]
const FIGHTERS := [
	[&"knight", 3], [&"soldier", 13], [&"knight_archer", 16],
	[&"knight", 2], [&"soldier", 21], [&"knight_archer", 7],
]


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(STUDY))
	if "npcs" in OS.get_cmdline_user_args():
		quit(0 if _capture_npcs() else 1)
		return
	var cower := "cower" in OS.get_cmdline_user_args()
	if cower or "villagers" in OS.get_cmdline_user_args():
		var ok := await _capture_villagers(cower)
		quit(0 if ok else 1)
		return
	var model := MODEL.instantiate() as PlayerAppearance
	root.add_child(model)
	var player := AnimationPlayer.new()
	model.add_child(player)
	player.add_animation_library("", load("res://assets/models/player/player_animations.res"))
	player.play("idle")
	player.seek(0.3, true)
	player.pause()
	if "women" in OS.get_cmdline_user_args():
		var ok := await _capture_women(model)
		model.free()
		quit(0 if ok else 1)
		return
	for frame in 12:
		await physics_frame
	if not _capture_hair(model):
		model.free()
		quit(1)
		return
	for preset in ["C", "A", "B"]:
		if preset != "C":
			var path := "lean" if preset == "A" else "stocky"
			var features := load("res://data/characters/" + path + ".tres") as HumanFeatures
			features.fit(model)
		if not _capture(model, preset):
			model.free()
			quit(1)
			return
	model.free()
	quit()


func _capture_women(model: PlayerAppearance) -> bool:
	var profiles := []
	var preset := load("res://data/characters/female.tres") as HumanFeatures
	if not preset:
		return false
	var variants := [preset, HumanFeatures.from_seed(7, HumanFeatures.BodyType.FEMALE),
			HumanFeatures.from_seed(14, HumanFeatures.BodyType.FEMALE)]
	for i in variants.size():
		var features: HumanFeatures = variants[i]
		features.fit(model)
		# Let the garments settle against the newly fitted body.
		for frame in 12:
			await physics_frame
		if not _capture_profile(model, "woman%d" % i, profiles):
			return false
	return _write_profiles("women", profiles)


func _capture_villagers(cower: bool) -> bool:
	var scene := load("res://scenes/characters/villager.tscn") as PackedScene
	var profiles := []
	for i in VILLAGER_SEEDS.size():
		var actor := scene.instantiate() as Villager
		actor.appearance_seed = VILLAGER_SEEDS[i]
		root.add_child(actor)
		# Keep the NPC's seeded idle and wardrobe but suspend navigation and gravity.
		actor.set_physics_process(false)
		for frame in (48 if cower else 12):
			if cower:
				actor.animator.update_state(1.0/60, 0, true, false, 0)
				actor._pose.update(1.0/60, true)
			await physics_frame
		var model := actor.model
		var tunic := model.get_equipped(PlayerAppearance.Slot.CHEST)
		if not tunic or tunic.name != &"VillagerTunic" or not tunic.is_visible_in_tree():
			push_error("Villager %d did not equip the work tunic." % VILLAGER_SEEDS[i])
			actor.free()
			return false
		var label := ("cower%d" if cower else "villager%d") % i
		var details := {"seed": VILLAGER_SEEDS[i], "dyes": {}}
		for surface in tunic.mesh.get_surface_count():
			var mat := tunic.get_active_material(surface) as ShaderMaterial
			if mat and mat.resource_name != "skin":
				details.dyes[mat.resource_name] = _rgb(mat.get_shader_parameter("albedo"))
				if mat.resource_name == "wool":
					details.seam_file = label + "_seams.bin"
					if not _capture_uv2(tunic, surface, details.seam_file):
						actor.free()
						return false
		# Capture the deflected hem before the cloth modifier restores its transforms.
		var count := profiles.size()
		model.skeleton.skeleton_updated.connect(func() -> void:
			_capture_profile(model, label, profiles, details), CONNECT_ONE_SHOT)
		await physics_frame
		await physics_frame
		var ok := profiles.size() > count
		actor.free()
		if not ok:
			return false
	return _write_profiles("cower" if cower else "villagers", profiles)


func _capture_npcs() -> bool:
	var profiles := []
	for i in FIGHTERS.size():
		var kind: StringName = FIGHTERS[i][0]
		var fighter_seed: int = FIGHTERS[i][1]
		var actor := FighterSpawner.make_fighter(kind, fighter_seed, 0) as FactionFighter
		actor.faction = ItemCatalog.SPAWN_FACTIONS[kind]
		root.add_child(actor)
		actor.set_physics_process(false)
		var bag := ArmorLoadout.outfit(actor)
		var model := actor.model as PlayerAppearance
		if not bag.toggle_armour(PlayerInventory.PACK):
			actor.free()
			return false
		actor.animator.active = false
		var player := model.get_node("AnimationPlayer") as AnimationPlayer
		player.play("idle")
		player.seek(0.3, true)
		player.pause()
		var ok := _capture_profile(model, "npc%d" % i, profiles, {"kind": kind, "seed": fighter_seed})
		actor.free()
		if not ok:
			return false
	return _write_profiles("npcs", profiles)


func _capture_profile(model: PlayerAppearance, label: String, profiles: Array, details := {}) -> bool:
	# Hairstyles can differ within one group and need their own strand coordinates.
	var profile := {"hair_file": label + "_hair.bin"}
	profile.merge(details)
	if not _capture_hair(model, profile.hair_file):
		return false
	var head := model.skeleton.get_node("Head") as MeshInstance3D
	for surface in head.mesh.get_surface_count():
		var mat := head.get_active_material(surface) as ShaderMaterial
		if mat.resource_name == "skin":
			for key in ["stubble_strength", "wrinkles", "freckles"]:
				profile[key] = mat.get_shader_parameter(key)
		elif mat.resource_name == "eye":
			profile.iris = _rgb(mat.get_shader_parameter("iris_pigment"))
	if not _capture(model, label):
		return false
	profiles.append(profile)
	return true


func _write_profiles(label: String, profiles: Array) -> bool:
	var file := FileAccess.open(STUDY + label + ".json", FileAccess.WRITE)
	if not file:
		push_error(error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(profiles))
	file.close()
	return true


func _capture_hair(model: PlayerAppearance, filename := "hair.bin") -> bool:
	# UV.y can start halfway into a strand atlas tile.
	# UV2.y gives the actual distance along each card for the shader's root fade.
	var scalp := model.skeleton.get_node("Hair") as MeshInstance3D
	return _capture_uv2(scalp, 0, filename)


func _capture_uv2(node: MeshInstance3D, surface: int, filename: String) -> bool:
	var uv2: PackedVector2Array = node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_TEX_UV2]
	var file := FileAccess.open(STUDY + filename, FileAccess.WRITE)
	if not file:
		push_error(error_string(FileAccess.get_open_error()))
		return false
	file.store_buffer(uv2.to_byte_array())
	file.close()
	return true


func _capture(model: PlayerAppearance, preset: String) -> bool:
	var file := FileAccess.open(STUDY + preset + ".bin", FileAccess.WRITE)
	if not file:
		push_error(error_string(FileAccess.get_open_error()))
		return false
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if node.mesh and node.is_visible_in_tree():
			_export_mesh(file, node, model.skeleton)
	file.close()
	return true
