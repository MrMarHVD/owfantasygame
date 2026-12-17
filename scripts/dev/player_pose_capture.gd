extends Node3D
## Dev tool: renders the player model in animation poses to PNGs for review.
##
##   perl -e 'alarm 120; exec @ARGV' godot --path . res://scenes/dev/player_pose_capture.tscn -- \
##       --anims=walk,run --times=0,0.25,0.5,0.75 --views=front,side --out=/tmp/fw_player
##
## Writes <out>_<anim>_<time>_<view>.png. "--anims=rest" renders the bind pose,
## "--anims=testpose" a hand-made pose exercising the main joints.
## --size=WxH sets the image size, --zoom=full|upper|feet|head frames the shot.
## --sheet additionally combines every capture of one run into <out>_sheet.png
## (one row per animation+view, one column per time).
## --unequip=chest,legs,feet removes those default clothing items (bare body check).

const MODEL_SCENE := "res://scenes/player/player_model.tscn"
const LIBRARY_PATH := "res://assets/models/player/player_animations.res"

const VIEWS := {
	"front": Vector3(0.0, 0.0, 1.0),
	"back": Vector3(0.0, 0.0, -1.0),
	"side": Vector3(1.0, 0.0, 0.0),
	"rside": Vector3(-1.0, 0.0, 0.0),
	"three": Vector3(0.7, 0.0, 0.7),
	"backthree": Vector3(-0.6, 0.0, -0.8),
}
const ZOOMS := {
	"full": [Vector3(0.0, 0.95, 0.0), 3.6],
	"upper": [Vector3(0.0, 1.35, 0.0), 1.7],
	"head": [Vector3(0.0, 1.66, 0.0), 0.75],
	"face": [Vector3(0.0, 1.67, 0.04), 0.34],
	"feet": [Vector3(0.0, 0.25, 0.1), 1.4],
	"legs": [Vector3(0.0, 0.55, 0.0), 2.0],
}

var _options := {
	"anims": "rest",
	"times": "0",
	"views": "front,side",
	"out": "/tmp/fw_player",
	"size": "640x800",
	"zoom": "full",
}
var _camera: Camera3D
var _model: Node3D
var _skeleton: Skeleton3D
var _player: AnimationPlayer


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		_options[parts[0]] = parts[1] if parts.size() > 1 else "true"
	var size_parts: PackedStringArray = String(_options["size"]).split("x")
	get_window().size = Vector2i(int(size_parts[0]), int(size_parts[1]))

	_build_stage()
	_model = load(MODEL_SCENE).instantiate()
	add_child(_model)
	_skeleton = _model.get_node("Skeleton3D")
	_player = AnimationPlayer.new()
	_model.add_child(_player)
	if ResourceLoader.exists(LIBRARY_PATH):
		_player.add_animation_library("", load(LIBRARY_PATH))
	if _options.has("unequip"):
		await get_tree().process_frame  # let PlayerAppearance equip its defaults first
		for slot_name in String(_options["unequip"]).split(","):
			_model.unequip(PlayerAppearance.Slot[slot_name.to_upper()])
	_run.call_deferred()


func _build_stage() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.55, 0.62, 0.7)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.6, 0.65, 0.75)
	environment.ambient_light_energy = 0.6
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 35.0, 0.0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(8.0, 8.0)
	ground.mesh = plane
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.35, 0.4, 0.3)
	ground.material_override = ground_material
	add_child(ground)

	# A metre grid on the ground makes foot sliding easy to spot.
	for i in range(-4, 5):
		for axis in 2:
			var line := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(8.0, 0.002, 0.01) if axis == 0 else Vector3(0.01, 0.002, 8.0)
			line.mesh = box
			line.position = Vector3(0.0, 0.001, i * 0.5) if axis == 0 else Vector3(i * 0.5, 0.001, 0.0)
			var line_material := StandardMaterial3D.new()
			line_material.albedo_color = Color(0.2, 0.25, 0.18)
			line.material_override = line_material
			add_child(line)

	_camera = Camera3D.new()
	_camera.fov = 35.0
	add_child(_camera)
	_camera.make_current()


func _run() -> void:
	var zoom: Array = ZOOMS[_options["zoom"]]
	var target: Vector3 = zoom[0]
	var distance: float = zoom[1] / tan(deg_to_rad(_camera.fov * 0.5)) * 0.5
	var sheet_rows: Array = []
	for anim_name in String(_options["anims"]).split(","):
		var row_images := {}
		for time_text in String(_options["times"]).split(","):
			var normalized_time := float(time_text)
			_apply_pose(anim_name, normalized_time)
			for view_name in String(_options["views"]).split(","):
				var direction: Vector3 = VIEWS[view_name]
				_camera.global_position = target + direction.normalized() * distance + Vector3(0.0, 0.15, 0.0)
				_camera.look_at(target)
				for i in 3:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var path := "%s_%s_%s_%s.png" % [_options["out"], anim_name, time_text, view_name]
				var image := get_viewport().get_texture().get_image()
				image.save_png(path)
				print("saved ", path)
				if not row_images.has(view_name):
					row_images[view_name] = []
				row_images[view_name].append(image)
		for view_name in row_images:
			sheet_rows.append(row_images[view_name])
	if _options.has("sheet"):
		_save_sheet(sheet_rows)
	get_tree().quit()


func _save_sheet(rows: Array) -> void:
	var cell: Image = rows[0][0]
	var columns := 0
	for row in rows:
		columns = maxi(columns, row.size())
	var sheet := Image.create(cell.get_width() * columns, cell.get_height() * rows.size(), false, cell.get_format())
	for row_index in rows.size():
		for column_index in rows[row_index].size():
			var image: Image = rows[row_index][column_index]
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(column_index * cell.get_width(), row_index * cell.get_height()))
	var path: String = _options["out"] + "_sheet.png"
	sheet.save_png(path)
	print("saved ", path)


func _apply_pose(anim_name: String, normalized_time: float) -> void:
	_skeleton.reset_bone_poses()
	_model.position = Vector3.ZERO
	if anim_name == "rest":
		return
	if anim_name == "testpose":
		_apply_test_pose()
		return
	if not _player.has_animation(anim_name):
		push_error("No animation " + anim_name)
		return
	_player.play(anim_name)
	var animation := _player.get_animation(anim_name)
	_player.seek(normalized_time * animation.length, true)
	_player.pause()


func _rotate_bone_world(bone_name: String, world_rotation: Basis) -> void:
	# Rotates a bone by a rotation expressed in model axes at its rest orientation.
	var bone := _skeleton.find_bone(bone_name)
	var rest_global := PlayerRig.rest_global(bone_name).basis
	var delta := rest_global.inverse() * world_rotation * rest_global
	var rest := _skeleton.get_bone_rest(bone)
	_skeleton.set_bone_pose_rotation(bone, (rest.basis * delta).get_rotation_quaternion())


func _apply_test_pose() -> void:
	_rotate_bone_world("LeftUpperArm", Basis(Vector3.BACK, deg_to_rad(-38.0)) * Basis.IDENTITY)
	_rotate_bone_world("RightUpperArm", Basis(Vector3.BACK, deg_to_rad(38.0)))
	_rotate_bone_world("LeftLowerArm", Basis(Vector3(-0.707, -0.707, 0.0), deg_to_rad(-70.0)))
	_rotate_bone_world("LeftUpperLeg", Basis(Vector3.RIGHT, deg_to_rad(-50.0)))
	_rotate_bone_world("LeftLowerLeg", Basis(Vector3.RIGHT, deg_to_rad(80.0)))
	_rotate_bone_world("RightUpperLeg", Basis(Vector3.RIGHT, deg_to_rad(20.0)))
	_rotate_bone_world("Spine", Basis(Vector3.UP, deg_to_rad(15.0)))
	_rotate_bone_world("Head", Basis(Vector3.UP, deg_to_rad(30.0)))
