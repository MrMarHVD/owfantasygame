class_name PlayerAnimator
extends AnimationTree
## Builds and drives the player's blend tree from movement state.
##
## Tree (outputs flow downwards):
##   turn (BlendSpace1D: turn_right / idle / turn_left)   locomotion (BlendSpace1D, synced:
##        \                                               walk/run/sprint by speed) -> loco_rate
##         stand (Blend2) <----------------------------------/
##   sneak_idle + sneak_walk -> sneak_rate -> sneak_move (Blend2)
##   stand + sneak_move -> sneak (Blend2) -> air (Blend2 with fall)
##   -> jump (OneShot jump_start) -> land (OneShot land) -> output
##
## Locomotion clips are 1 s long and cover one gait cycle; their playback rate is
## ground speed / stride length, so feet stay planted at any speed.

const LIBRARY_PATH := "res://assets/models/player/player_animations.res"

## Blend positions are the speeds (m/s) each clip was authored for.
const LOCOMOTION_POINTS := {"walk": 1.4, "run": 3.8, "sprint": 6.5}
const SNEAK_WALK_SPEED := 1.4

var first_person := false
var _longsword: LongswordPose
var _spells: SpellPose
var _swim: SwimPose
var _strides := {}
var _sneak_stride := 1.4
var _move_amount := 0.0
var _sneak_amount := 0.0
var _air_amount := 0.0
var _turn_amount := 0.0


func setup(animation_player: AnimationPlayer) -> void:
	var library: AnimationLibrary = load(LIBRARY_PATH)
	animation_player.add_animation_library("", library)
	anim_player = get_path_to(animation_player)
	for clip_name in LOCOMOTION_POINTS:
		_strides[clip_name] = float(library.get_animation(clip_name).get_meta("stride_length", 1.0))
	_sneak_stride = float(library.get_animation("sneak_walk").get_meta("stride_length", 1.4))
	tree_root = _build_tree()
	active = true


func _build_tree() -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()

	var turn := AnimationNodeBlendSpace1D.new()
	turn.add_blend_point(_clip("turn_right"), -1.0, -1, &"turn_right")
	turn.add_blend_point(_clip("idle"), 0.0, -1, &"idle")
	turn.add_blend_point(_clip("turn_left"), 1.0, -1, &"turn_left")
	turn.min_space = -1.0
	turn.max_space = 1.0
	tree.add_node("turn", turn)

	var locomotion := AnimationNodeBlendSpace1D.new()
	for clip_name in LOCOMOTION_POINTS:
		locomotion.add_blend_point(_clip(clip_name), LOCOMOTION_POINTS[clip_name], -1, StringName(clip_name))
	locomotion.min_space = 0.0
	locomotion.max_space = 8.0
	locomotion.sync = true
	tree.add_node("locomotion", locomotion)
	tree.add_node("loco_rate", AnimationNodeTimeScale.new())
	tree.connect_node("loco_rate", 0, "locomotion")

	tree.add_node("stand", AnimationNodeBlend2.new())
	tree.connect_node("stand", 0, "turn")
	tree.connect_node("stand", 1, "loco_rate")

	tree.add_node("sneak_idle", _clip("sneak_idle"))
	tree.add_node("sneak_walk", _clip("sneak_walk"))
	tree.add_node("sneak_rate", AnimationNodeTimeScale.new())
	tree.connect_node("sneak_rate", 0, "sneak_walk")
	tree.add_node("sneak_move", AnimationNodeBlend2.new())
	tree.connect_node("sneak_move", 0, "sneak_idle")
	tree.connect_node("sneak_move", 1, "sneak_rate")

	tree.add_node("sneak", AnimationNodeBlend2.new())
	tree.connect_node("sneak", 0, "stand")
	tree.connect_node("sneak", 1, "sneak_move")

	tree.add_node("fall", _clip("fall"))
	tree.add_node("air", AnimationNodeBlend2.new())
	tree.connect_node("air", 0, "sneak")
	tree.connect_node("air", 1, "fall")

	var jump := AnimationNodeOneShot.new()
	jump.fadein_time = 0.06
	jump.fadeout_time = 0.15
	tree.add_node("jump", jump)
	tree.add_node("jump_start", _clip("jump_start"))
	tree.connect_node("jump", 0, "air")
	tree.connect_node("jump", 1, "jump_start")

	var land := AnimationNodeOneShot.new()
	land.fadein_time = 0.05
	land.fadeout_time = 0.25
	tree.add_node("land", land)
	tree.add_node("land_clip", _clip("land"))
	tree.connect_node("land", 0, "jump")
	tree.connect_node("land", 1, "land_clip")
	tree.connect_node("output", 0, "land")
	return tree


func _clip(clip_name: String) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = clip_name
	return node


## Called every physics frame by the controller.
## ground_speed: horizontal speed in m/s; turn_rate: model yaw rate in rad/s.
func update_state(delta: float, ground_speed: float, is_sneaking: bool, is_airborne: bool, turn_rate: float) -> void:
	var blend_rate := 1.0 - exp(-delta * 10.0)
	var target_move := clampf(ground_speed / 0.9, 0.0, 1.0)
	_move_amount = lerpf(_move_amount, target_move, blend_rate)
	_sneak_amount = lerpf(_sneak_amount, 1.0 if is_sneaking else 0.0, 1.0 - exp(-delta * 6.0))
	_air_amount = lerpf(_air_amount, 1.0 if is_airborne else 0.0, 1.0 - exp(-delta * 12.0))
	var target_turn := 0.0
	if ground_speed < 0.5:
		target_turn = clampf(turn_rate / 3.0, -1.0, 1.0)
	_turn_amount = lerpf(_turn_amount, target_turn, blend_rate)

	var locomotion_position := clampf(ground_speed, LOCOMOTION_POINTS["walk"], LOCOMOTION_POINTS["sprint"])
	set("parameters/locomotion/blend_position", locomotion_position)
	set("parameters/loco_rate/scale", maxf(ground_speed, 0.4) / _stride_at(locomotion_position))
	set("parameters/sneak_rate/scale", maxf(ground_speed, 0.3) / _sneak_stride)
	set("parameters/stand/blend_amount", _move_amount)
	set("parameters/sneak_move/blend_amount", clampf(ground_speed / 0.6, 0.0, 1.0) if is_sneaking else _move_amount)
	set("parameters/sneak/blend_amount", _sneak_amount)
	set("parameters/air/blend_amount", _air_amount)
	set("parameters/turn/blend_position", _turn_amount)
	if _swim:
		# The tree restarts its gait clock when enabled. Blend over each
		# sampled gait pose to avoid a jump when the lead foot changes.
		_swim.find_footing(delta)
		if not mixer_applied.is_connected(_blend_land):
			mixer_applied.connect(_blend_land)
		active = true


func _blend_land() -> void:
	if _swim.apply_exit():
		finish_swim()


func finish_swim() -> void:
	if mixer_applied.is_connected(_blend_land):
		mixer_applied.disconnect(_blend_land)
	_swim = null


## Swim without advancing the walk, jump and landing clips underneath.
func update_swim(delta: float, velocity: Vector3, eyes: bool) -> void:
	if active:
		active = false
		if mixer_applied.is_connected(_blend_land):
			mixer_applied.disconnect(_blend_land)
	if not _swim:
		_swim = SwimPose.new(get_parent().get_node("Skeleton3D"))
	_swim.update(delta, velocity, eyes)


func play_jump() -> void:
	set("parameters/jump/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func play_land() -> void:
	set("parameters/land/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Stride length (m per cycle) the synced blend space produces at this speed.
func _stride_at(speed: float) -> float:
	var walk_speed: float = LOCOMOTION_POINTS["walk"]
	var run_speed: float = LOCOMOTION_POINTS["run"]
	var sprint_speed: float = LOCOMOTION_POINTS["sprint"]
	if speed <= run_speed:
		return lerpf(_strides["walk"], _strides["run"], inverse_lerp(walk_speed, run_speed, speed))
	return lerpf(_strides["run"], _strides["sprint"], inverse_lerp(run_speed, sprint_speed, speed))


## Armed actors use the combat clock for all poses, including weapon contact.
func equip_longsword(axe := false) -> void:
	equip_weapon(&"longsword", axe)


func equip_weapon(kind: StringName, felling := false) -> void:
	finish_swim()
	active = false
	if _longsword == null:
		_longsword = LongswordPose.new(get_parent().get_node("Skeleton3D"), kind)
	else:
		_longsword.select_weapon(kind)
	if kind == &"longsword":
		_longsword.select_axe(felling)


func sheathe_longsword() -> void:
	_longsword.set_drawn(false)
	active = true


func stop_chop(time: float) -> void:
	_longsword.chop_stop = time


func stain_blade() -> void:
	if _longsword:
		_longsword.stain_blade()


func update_combat(action: StringName, elapsed: float, local_velocity: Vector3, grounded: bool,
		delta: float, follow_up: StringName = &"", opponent: Node3D = null) -> void:
	_longsword.first_person = first_person
	_longsword.update(action, elapsed, local_velocity, grounded, delta, follow_up, opponent)


func blade_segment() -> PackedVector3Array:
	return _longsword.blade_segment()


func haft_segment() -> PackedVector3Array:
	return _longsword.haft_segment() if _longsword else PackedVector3Array()


func _spell_pose() -> SpellPose:
	if not _spells:
		_spells = SpellPose.new(get_parent().get_node("Skeleton3D"))
	return _spells


## The same socket drives the hand effect and the projectile's release point.
func spell_socket(left: bool) -> Node3D:
	return _spell_pose().socket(left)


## Charge occupies phase 0..1, follow-through 1..2, idle is -1.
func update_spells(delta: float, local_velocity: Vector3, grounded: bool,
		left_id: StringName, right_id: StringName, cast_left: bool, phase: float,
		action: StringName = &"ready", elapsed: float = 0.0, other_phase := -1.0) -> void:
	if _swim:
		finish_swim()
	active = false
	_spell_pose().update(delta, local_velocity, grounded, left_id, right_id,
			cast_left, phase, action, elapsed, first_person, other_phase)


func sheathe_spells() -> void:
	if _spells:
		_spells.reset()
	active = true
