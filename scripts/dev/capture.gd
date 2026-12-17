extends Node
## Dev tool: loads a scene, waits for it to settle, saves a screenshot, quits.
##
## Usage (from project root; needs a window, so do NOT pass --headless):
##   godot --path . --position -20000,-20000 res://scenes/dev/capture.tscn -- --out=/tmp/shot.png \
##       [--scene=res://scenes/main.tscn] [--frames=120] \
##       [--cam=x,h,z] [--look=x,h,z] [--fov=70] [--hide_player]
##       [--player_cam=angle,distance,height[,look_height]]  (orbit the player's head: angle
##        in degrees from the character's facing direction, metres from the head, camera and
##        optional look-at height offsets)
##
## --cam / --look take X and Z in world metres and H as height ABOVE THE
## GROUND at that XZ (via WorldGen.get_height). Without --cam the scene's own
## current camera is used (e.g. the player's third-person camera).

var _options := {
	"out": "/tmp/capture.png",
	"scene": "res://scenes/main.tscn",
	"frames": "120",
	"fov": "70",
}
var _frames_waited := 0
var _frames_to_wait := 120
var _override_camera: Camera3D


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var cleaned: String = argument.trim_prefix("--")
		var parts := cleaned.split("=", true, 1)
		_options[parts[0]] = parts[1] if parts.size() > 1 else "true"

	_frames_to_wait = int(_options["frames"])
	var scene_instance: Node = load(_options["scene"]).instantiate()
	add_child(scene_instance)

	if _options.has("hide_player"):
		for player in get_tree().get_nodes_in_group("player"):
			player.visible = false

	if _options.has("cam") or _options.has("player_cam"):
		_override_camera = Camera3D.new()
		_override_camera.fov = float(_options["fov"])
		_override_camera.far = 2000.0
		add_child(_override_camera)


func _process(_delta: float) -> void:
	if _override_camera and _options.has("player_cam"):
		_place_player_camera()
	elif _override_camera:
		var camera_position := _ground_relative_point(_options["cam"])
		_override_camera.global_position = camera_position
		if _options.has("look"):
			_override_camera.look_at(_ground_relative_point(_options["look"]))
		_override_camera.make_current()

	_frames_waited += 1
	if _frames_waited < _frames_to_wait:
		return
	set_process(false)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(_options["out"])
	print("capture saved: ", _options["out"], " (error code ", error, ")")
	get_tree().quit()


func _ground_relative_point(value: String) -> Vector3:
	var numbers := value.split_floats(",")
	var x := numbers[0]
	var z := numbers[2]
	return Vector3(x, WorldGen.get_height(x, z) + numbers[1], z)


## Orbits the override camera around the player's head bone (--player_cam).
func _place_player_camera() -> void:
	var skeletons := get_tree().get_first_node_in_group("player").find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	var head_index := skeleton.find_bone("Head")
	var head := skeleton.global_transform * skeleton.get_bone_global_pose(head_index).origin + Vector3(0.0, 0.07, 0.0)
	var numbers := String(_options["player_cam"]).split_floats(",")
	if numbers.size() > 3:
		head.y += numbers[3]
	var forward := skeleton.global_transform.basis.z.normalized()
	var direction := forward.rotated(Vector3.UP, deg_to_rad(numbers[0]))
	_override_camera.global_position = head + direction * numbers[1] + Vector3(0.0, numbers[2], 0.0)
	_override_camera.look_at(head)
	_override_camera.make_current()
