extends SceneTree
## Capture the game's fully dressed, posed geometry for a headless fit check.
## godot --headless -s tools/player/fighter_sheet.gd [-- 19 ready 24]
## godot --headless -s tools/player/fighter_sheet.gd -- --mage [0.85]
## Then run tools/blender/player/fighter_sheet.py as documented there.

const OUT := "res://screenshots/creative"
const ACTOR := preload("res://scenes/characters/sparring_partner.tscn")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var args := OS.get_cmdline_user_args()
	var mage := args.size() > 0 and args[0] == "--mage"
	var phase := clampf(float(args[1]), -1, 2) if mage and args.size() > 1 else 0.85
	if mage:
		var chart := preload("res://assets/textures/clothing/mage_chart.svg").get_image()
		chart.save_png(OUT + "/mage_chart.png")
		args.clear()
	var seed_value := int(args[0]) if args.size() > 0 else 19
	var action := StringName(args[1]) if args.size() > 1 else &"ready"
	var frames := maxi(1, int(args[2])) if args.size() > 2 else 24
	var subjects := [&"mage"] if mage else [&"knight", &"skeleton"]
	for side in subjects:
		var actor := ACTOR.instantiate() as CharacterBody3D
		actor.set_script(FactionFighter)
		actor.fighter_seed = seed_value
		actor.faction = &"skeleton" if mage else side
		actor.is_mage = mage
		root.add_child(actor)
		actor.set_physics_process(false)
		ArmorLoadout.outfit(actor)
		for frame in frames:
			if mage:
				actor.animator.update_spells(1.0 / 60.0, Vector3.ZERO, true, &"fireball", &"", true, phase)
			else:
				actor.animator.update_combat(action, frame / 60.0, Vector3.ZERO, true, 1.0 / 60.0)
		await process_frame
		await process_frame
		var file := FileAccess.open(OUT + "/" + side + ".bin", FileAccess.WRITE)
		if not file:
			push_error(error_string(FileAccess.get_open_error()))
			actor.free()
			quit(1)
			return
		if mage:
			var socket: Node3D = actor.animator.spell_socket(true)
			# The Blender proof reconstructs the camera-facing, particle-driven flame.
			var size := 1.0 + smoothstep(0, 1, phase) if phase < 1 else lerpf(.1, 1, smoothstep(1, 2, phase))
			file.store_buffer(PackedVector3Array([socket.global_position]).to_byte_array())
			file.store_float(size)
			for child in socket.get_children():
				child.hide()
		for node: MeshInstance3D in actor.model.find_children("*", "MeshInstance3D", true, false):
			if node.mesh and node.is_visible_in_tree():
				_export_mesh(file, node, actor.model.skeleton)
		if mage:
			print(file.get_path(), "  fireball phase ", phase)
		else:
			print(file.get_path(), "  seed ", seed_value, "  ", action, "  frame ", frames)
		file.close()
		actor.free()
	quit()


## Resolve name-based skin bindings and body scaling in the same space as the
## attached sword. The headless renderer cannot read deformed mesh buffers.
func _export_mesh(file: FileAccess, node: MeshInstance3D, rig: Skeleton3D) -> void:
	var transforms: Array[Transform3D] = []
	if node.skin:
		for i in node.skin.get_bind_count():
			var bone := node.skin.get_bind_bone(i)
			if bone == -1:
				bone = rig.find_bone(node.skin.get_bind_name(i))
			var pose := rig.get_bone_global_pose(bone)
			pose.basis = pose.basis.scaled_local(rig.get_bone_skin_scale(bone))
			transforms.append(rig.global_transform * pose * node.skin.get_bind_pose(i))
	for s in node.mesh.get_surface_count():
		var data := node.mesh.surface_get_arrays(s)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		# Mage hands use the same mesh as sword hands, opened before skinning.
		var release := node.find_blend_shape_by_name(&"Release")
		if release >= 0 and node.get_blend_shape_value(release) > 0:
			var weight := node.get_blend_shape_value(release)
			var shape := node.mesh.surface_get_blend_shape_arrays(s)[release] as Array
			for i in points.size():
				points[i] = points[i].lerp(shape[Mesh.ARRAY_VERTEX][i], weight)
				normals[i] = normals[i].lerp(shape[Mesh.ARRAY_NORMAL][i], weight)
		if not transforms.is_empty() and data[Mesh.ARRAY_BONES] != null:
			var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
			var stride := bones.size() / points.size()
			for i in points.size():
				var p := Vector3.ZERO
				var n := Vector3.ZERO
				for j in stride:
					var k := i * stride + j
					if weights[k] > 0.0:
						var t := transforms[bones[k]]
						p += (t * points[i]) * weights[k]
						n += (t.basis * normals[i]) * weights[k]
				points[i] = p
				normals[i] = n.normalized()
		else:
			points = node.global_transform * points
			normals = Transform3D(node.global_basis, Vector3.ZERO) * normals
		var mat := node.get_active_material(s)
		var info := {"node": node.name, "material": mat.resource_name if mat else ""}
		if mat is BaseMaterial3D:
			info.albedo = _rgb(mat.albedo_color)
			info.metal = mat.metallic
			info.rough = mat.roughness
		elif mat is ShaderMaterial:
			info.shader = mat.shader.resource_path.get_file()
			if info.shader == "knight_gauntlets.gdshader":
				for i in points.size():
					points[i] += normals[i] * .0016
			if info.shader == "mage.gdshader":
				var cloth: PackedColorArray = data[Mesh.ARRAY_COLOR]
				for i in points.size():
					points[i].y -= cloth[i].b * 0.5
			if info.shader == "weathered_bone.gdshader" and node.get_instance_shader_parameter(&"violet_eyes"):
				info.violet = true
				# Bake the local light falloff in bind space before exporting.
				var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
				var rest: PackedFloat32Array = data[Mesh.ARRAY_CUSTOM0]
				for i in colors.size():
					var eye := Vector3(absf(rest[4 * i]), rest[4 * i + 1], rest[4 * i + 2])
					colors[i].a = exp(-eye.distance_squared_to(Vector3(.032, 1.687, .108)) / .00014)
			for key in ["tint", "hair_color"]:
				var color: Variant = mat.get_shader_parameter(key)
				if color is Color:
					info[key] = _rgb(color)
		file.store_pascal_string(JSON.stringify(info))
		var uv := Mesh.ARRAY_TEX_UV2 if info.get("shader") == "mage.gdshader" else Mesh.ARRAY_TEX_UV
		for a in [points, normals, data[Mesh.ARRAY_INDEX], data[Mesh.ARRAY_COLOR], data[uv]]:
			if a == null:
				file.store_32(0)
			else:
				var bytes: PackedByteArray = a.to_byte_array()
				file.store_32(bytes.size())
				file.store_buffer(bytes)


func _rgb(color: Color) -> Array:
	var c := color.srgb_to_linear()
	return [c.r, c.g, c.b]
