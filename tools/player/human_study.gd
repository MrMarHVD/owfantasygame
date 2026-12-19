extends "res://tools/player/fighter_sheet.gd"
## Export the dressed idle pose using the same skinning as the combat proofs.
## Pass -- npcs or -- women to both scripts for the fighter or female study.

const STUDY := "res://screenshots/humans/"
const MODEL := preload("res://scenes/player/player_model.tscn")
const FIGHTERS := [
	[&"knight", 3], [&"soldier", 13], [&"knight_archer", 16],
	[&"knight", 2], [&"soldier", 21], [&"knight_archer", 7],
]


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(STUDY))
	if "npcs" in OS.get_cmdline_user_args():
		quit(0 if _capture_npcs() else 1)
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
	profiles.append(profile)
	return _capture(model, label)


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
	var uv2: PackedVector2Array = scalp.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var lengths := FileAccess.open(STUDY + filename, FileAccess.WRITE)
	if not lengths:
		push_error(error_string(FileAccess.get_open_error()))
		return false
	lengths.store_buffer(uv2.to_byte_array())
	lengths.close()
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
