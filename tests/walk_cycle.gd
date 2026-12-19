extends SceneTree
## Measure the baked walk on the humanoid rig, including between animation keys.
## godot --headless --path . -s res://tests/walk_cycle.gd

const BOOTS: ArrayMesh = preload("res://assets/models/player/baked/feet_cloth.res")
const SKIN: Skin = preload("res://assets/models/player/baked/player_skin.tres")

var _sole := BOOTS.surface_get_arrays(1)
var _rig := PlayerRig.build_skeleton()
var _player := AnimationPlayer.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _run() -> void:
	root.add_child(_rig)
	root.add_child(_player)
	var library: AnimationLibrary = load(PlayerAnimator.LIBRARY_PATH)
	var clip := library.get_animation("walk")
	_check(clip.length == 1.0 and clip.loop_mode == Animation.LOOP_LINEAR, "Expected one-second walk loop")
	_player.add_animation_library("", library)
	_player.play("walk")
	# AnimationPlayer wraps a seek at clip.length back to zero. Compare
	# the actual endpoint keys to catch discontinuities across the seam.
	for track in clip.get_track_count():
		var last := clip.track_get_key_count(track) - 1
		var first_key: Variant = clip.track_get_key_value(track, 0)
		var last_key: Variant = clip.track_get_key_value(track, last)
		_check(first_key.is_equal_approx(last_key), "Loop seam at %s" % clip.track_get_path(track))
	var stride: float = clip.get_meta("stride_length")
	_step("Left", 0.0, stride)
	_step("Right", 0.5, stride)
	quit(int(_failed))


func _bone(bone: String) -> Transform3D:
	return _rig.get_bone_global_pose(_rig.find_bone(bone))


## Skin the sole because vertices near the heel and ball blend multiple bones.
func _lowest_point(left: bool) -> float:
	var transforms: Array[Transform3D] = []
	for bind in SKIN.get_bind_count():
		transforms.append(_bone(SKIN.get_bind_name(bind)) * SKIN.get_bind_pose(bind))
	var points: PackedVector3Array = _sole[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = _sole[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = _sole[Mesh.ARRAY_WEIGHTS]
	var influences := bones.size() / points.size()
	var height := INF
	for i in points.size():
		if (points[i].x > 0) != left:
			continue
		var y := 0.0
		for j in influences:
			var k := i * influences + j
			y += (transforms[bones[k]] * points[i]).y * weights[k]
		height = minf(height, y)
	return height


## Add root travel back to the foot pivots and compare with the flat step at 25%.
## Sample indices are percentages of the stride starting with this heel strike.
func _step(side: String, offset: float, stride: float) -> void:
	var foot := side + "Foot"
	var ankle := PlayerRig.bone_head(foot)
	var heel := Vector3(ankle.x, 0, ankle.z - .045)
	var ball := Vector3(ankle.x, 0, ankle.z + .15)
	var flex: Array[float] = []
	var height: Array[float] = []
	var clearance: Array[float] = []
	var wrist: Array[float] = []
	var drift := 0.0
	var max_step := 0.0
	_player.seek(offset + .25, true)
	var flat := _bone(foot) * PlayerRig.rest_global(foot).affine_inverse()
	for i in 101:
		var phase := i / 100.0
		_player.seek(fposmod(phase + offset, 1.0), true)
		var pelvis := _bone("Hips").origin
		var hip := _bone(side + "UpperLeg").origin
		var knee := _bone(side + "LowerLeg").origin
		var sole := _bone(foot) * PlayerRig.rest_global(foot).affine_inverse()
		flex.append(rad_to_deg((knee - hip).angle_to(_bone(foot).origin - knee)))
		wrist.append(_bone(side + "Hand").origin.z)
		height.append(pelvis.y)
		clearance.append(_lowest_point(side == "Left"))
		if i > 0:
			max_step = maxf(max_step, absf(pelvis.y - height[i - 1]))
		if phase <= .6:
			var pivot := heel if phase < .2 else ball
			var travel := Vector3.BACK * stride * (phase - .25)
			var support := sole * pivot + travel
			drift = maxf(drift, support.distance_to(flat * pivot))

	var rise: float = height.max() - height.min()
	var stance := clearance.slice(0, 61)
	print("%s knee at contact %.1f°, loading %.1f°, midstance %.1f°, peak %.1f°" % [
			side, flex[0], flex[10], flex[30], flex.max()])
	print("%s passing clearance %.1f mm, pivot drift %.1f mm, hip rise %.1f mm" % [
			side, clearance[80] * 1000, drift * 1000, rise * 1000])
	print("%s boot stance %.1f to %.1f mm" % [side, stance.min() * 1000, stance.max() * 1000])
	_check(stance.max() < .008, side + " stance foot lost ground contact")
	_check(drift < .005, side + " stance foot slid")
	_check(clearance.min() > -.005, side + " sole sank through floor")
	_check(clearance.slice(67, 93).min() > .005, side + " swing foot dragged")
	_check(clearance[80] < .04, side + " exaggerated passing height")
	_check(flex[0] < 14 and flex[30] < 14, side + " knee stayed bent throughout stance")
	_check(flex[10] > flex[0] + 3 and flex[10] < 26, side + " knee failed to absorb weight")
	_check(flex.max() > 48 and flex.max() < 72, side + " swing knee outside walking range")
	_check(rise > .02 and rise < .065 and max_step < .007, side + " pelvis movement abrupt or out of range")
	_check(wrist[50] > wrist[0] + .2, side + " arm failed to counter the stride")
