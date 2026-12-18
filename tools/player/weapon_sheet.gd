extends "res://tools/player/fighter_sheet.gd"
## Pose the actual armour, rigs and handheld equipment for weapon_sheet.py.
## godot --headless -s tools/player/weapon_sheet.gd [-- battleaxe heavy 38 skeleton]
## godot --headless -s tools/player/weapon_sheet.gd -- soldier

const MASKS := {
	"shield.gdshader": "emblem",
	"shortsword.gdshader": "inlay",
	"battleaxe.gdshader": "crest",
}


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var args := OS.get_cmdline_user_args()
	if args.has("soldier"):
		await _capture(&"shortsword", &"idle", 24, &"knight", "soldier")
		await _capture(&"shortsword", &"ready", 24, &"knight", "soldier_armed")
	elif args.size() >= 4:
		await _capture(args[0], args[1], int(args[2]), args[3])
	else:
		await _capture(&"shortsword", &"ready", 24, &"knight")
		await _capture(&"battleaxe", &"heavy", 42, &"skeleton")
		await _capture(&"bow", &"draw", 38, &"knight")
		await _capture(&"bow", &"draw", 38, &"skeleton")
	quit()


func _capture(kind: StringName, action: StringName, frames: int, faction: StringName,
		label := "") -> void:
	var actor := ACTOR.instantiate() as CharacterBody3D
	actor.set_script(FactionFighter)
	actor.is_soldier = label.begins_with("soldier")
	actor.fighter_seed = 477 if actor.is_soldier else 19
	actor.faction = faction
	actor.weapon_kind = kind
	root.add_child(actor)
	actor.set_physics_process(false)
	ArmorLoadout.outfit(actor)
	var step := 1.0 / 60.0
	var idle := label == "soldier"
	if idle:
		actor.animator.sheathe_longsword()
		actor.animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		actor.animator.advance(step * frames)
	for frame in (0 if idle else frames):
		if kind == &"bow":
			var duration := BowHands.DRAW if action == &"draw" else BowHands.NOCK
			actor.bow._pose.update(step, Vector3.ZERO, true, action, minf(frame * step / duration, 1), Vector3.BACK)
		else:
			actor.animator.update_combat(action, frame * step, Vector3.ZERO, true, step)
	await process_frame
	await process_frame
	if label.is_empty():
		label = "skeleton_archer" if kind == &"bow" and faction == &"skeleton" else String(kind)
	var file := FileAccess.open(OUT + "/" + label + ".bin", FileAccess.WRITE)
	if not file:
		push_error(error_string(FileAccess.get_open_error()))
		actor.free()
		quit(1)
		return
	for node: MeshInstance3D in actor.model.find_children("*", "MeshInstance3D", true, false):
		if node.mesh and node.is_visible_in_tree():
			_bake_weapon(node)
			_export_mesh(file, node, actor.model.skeleton)
	print(file.get_path(), "  ", action, "  frame ", frames)
	file.close()
	actor.free()


## Godot's dummy renderer skips vertex shaders. Reproduce limb flex and
## transfer the local-space enamel and steel mask coordinates before skinning.
func _bake_weapon(node: MeshInstance3D) -> void:
	var mat := node.get_active_material(0) as ShaderMaterial
	if not mat:
		return
	var shader := mat.shader.resource_path.get_file()
	if shader not in MASKS and shader != "bow_stave.gdshader":
		return
	var arrays := node.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv := PackedVector2Array()
	for i in points.size():
		var p := points[i]
		match shader:
			"shield.gdshader":
				uv.append(Vector2(.5 + p.x/.64, (.35 - p.y)/.84) if p.z >= .10 - .57*p.x*p.x else Vector2(-1, -1))
			"shortsword.gdshader":
				uv.append(Vector2(.5 + p.x/.064, (p.y-.096)/.512))
			"battleaxe.gdshader":
				uv.append(Vector2((p.x+.220)/.20, (.912-p.y)/.30))
			_:
				uv.append(Vector2(.5 + p.x/.06, absf(p.y)/.8))
				var bend: float = node.get_instance_shader_parameter("bend")
				var angle := -signf(p.y) * bend * smoothstep(.15, .48, absf(p.y))
				var pivot := Vector3(0, .29*signf(p.y), .012)
				points[i] = pivot + (p-pivot).rotated(Vector3.RIGHT, angle)
				normals[i] = normals[i].rotated(Vector3.RIGHT, angle)
	if shader in MASKS:
		var mask := mat.get_shader_parameter(MASKS[shader]) as Texture2D
		mask.get_image().save_png(OUT + "/" + shader.get_basename() + "_mask.png")
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	var copy := ArrayMesh.new()
	copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	copy.surface_set_material(0, mat)
	node.mesh = copy
