extends SceneTree
## godot --headless --fixed-fps 120 -s res://tests/cape_motion.gd
## Also run at 60 Hz to isolate contact pops from inter-frame motion.
## Sample in the modifier signal before Godot restores the original pose.

var _rig: Skeleton3D
var _cape: GarmentDef
var _previous := PackedVector3Array()
var _peak := 0.0
var _distance := 0.0
var _frames := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ground := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100, 1, 100)
	collider.shape = box
	collider.position.y = -0.5
	ground.add_child(collider)
	root.add_child(ground)
	var player := preload("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
	player.position.y = 0.01
	root.add_child(player)
	_rig = player.get_node("Model/Skeleton3D")
	var deflector := _rig.get_node("WoolCapeDeflector") as GarmentDeflector
	_cape = deflector.garment
	for i in 60:
		await physics_frame
	deflector.modification_processed.connect(_sample)
	Input.action_press("move_forward")
	for i in 180:
		await physics_frame
	Input.action_press("sprint")
	for i in 180:
		await physics_frame
	Input.action_release("sprint")
	Input.action_release("move_forward")
	print("Cape peak ", _peak, " travel ", _distance, " samples ", _frames)
	# Six seconds of steady travel should move each hem tip a few metres
	# relative to the wearer. Repeated frame-to-frame reversals inflate
	# that path length even if the cape stays in the same general area.
	var travel := _distance / _cape.chains.size()
	var peak_speed := _peak * _frames / 6.0
	if travel < 1.0 or travel > 8.0 or peak_speed > 6.0:
		push_error("Cape froze or snapped during locomotion")
		quit(1)
	else:
		quit()


func _sample() -> void:
	var hem := PackedVector3Array()
	for chain in _cape.chains:
		var bone := _rig.find_bone(chain.end_bone)
		var tip := _rig.get_bone_global_pose(bone) * (Vector3.UP * chain.end_length)
		if not _previous.is_empty():
			var step := tip.distance_to(_previous[hem.size()])
			_peak = maxf(_peak, step)
			_distance += step
		hem.append(tip)
	_previous = hem
	_frames += 1
