extends SceneTree
## Authors the player's animation set procedurally and saves it as an AnimationLibrary.
##
##   perl -e 'alarm 120; exec @ARGV' godot --headless --path . --script res://tools/player/bake_animations.gd
##
## How poses are described:
## - Upper body bones get a rotation "D" expressed in model axes as if the bone
##   were at rest (X = character's left, Y = up, Z = forward); children inherit
##   their parent's motion. E.g. D = rotation about X lifts/lowers a limb
##   forwards/backwards.
## - Legs are solved with analytic two-bone IK from ankle targets and foot
##   orientations, so planted feet stay exactly where they were put.
## - Locomotion cycles are generated from foot trajectories: during stance the
##   foot moves backwards at exactly the movement speed (no sliding), with heel
##   strike -> flat foot -> roll over the ball; during swing it follows a
##   Hermite curve with a lift arc. The pelvis height is a gait
##   bob soft-limited by what the legs can reach.
##
## Every locomotion clip is exactly 1 s long and covers ONE gait cycle (left
## heel strike at 0, right at 0.5). Its stride length (metres per cycle) is
## stored as metadata "stride_length"; the controller plays clips at
## (ground speed / stride length) cycles per second, so feet never slide and
## clips blended in a synced BlendSpace1D stay phase-aligned.

const OUT_PATH := "res://assets/models/player/player_animations.res"
const FPS := 30.0

var _rest_global := {}
var _rest_local := {}
var _thigh_length := 0.0
var _shin_length := 0.0
var _reach_violations := {}

# Foot geometry relative to the ground point under the ankle (model space, flat foot).
# (Measured on the MakeHuman-based model: ankle joint 7.5 cm up, heel 6.4 cm behind it,
# ball of the foot 13.2 cm in front of it.)
const ANKLE_ABOVE_GROUND := 0.075
const HEEL_PIVOT := Vector3(0.0, 0.0, -0.045)
const BALL_PIVOT := Vector3(0.0, 0.0, 0.132)
const ANKLE_Z := 0.013

## The clip parameters below were authored for a rig with hip joints at 0.925 m,
## ankles at 0.085 m and the arms 45 degrees below horizontal at rest. Heights and
## arm angles are mapped onto the current rig with these.
const AUTHORED_HIP_HEIGHT := 0.925
const AUTHORED_ANKLE_HEIGHT := 0.085
const AUTHORED_ARM_ANGLE := 45.0
var _arm_angle_offset := 0.0


class Pose:
	## Hips offset from rest (model space) and hips rotation (model axes).
	var hips_offset := Vector3.ZERO
	var hips_rotation := Basis.IDENTITY
	## bone name -> Basis (rotation in model axes, applied at rest orientation).
	var rotations := {}
	## "Left"/"Right" -> {"ankle": Vector3, "foot": Basis, "toe": float (radians, + = toes bent up)}
	var feet := {}

	func rotate(bone_name: String, rotation: Basis) -> void:
		var current: Basis = rotations.get(bone_name, Basis.IDENTITY)
		rotations[bone_name] = rotation * current


func _initialize() -> void:
	for bone_name in PlayerRig.BONE_ORDER:
		_rest_global[bone_name] = PlayerRig.rest_global(bone_name)
		_rest_local[bone_name] = PlayerRig.rest_local(bone_name)
	_thigh_length = PlayerRig.bone_head("LeftUpperLeg").distance_to(PlayerRig.bone_head("LeftLowerLeg"))
	_shin_length = PlayerRig.bone_head("LeftLowerLeg").distance_to(PlayerRig.bone_head("LeftFoot"))
	_arm_angle_offset = PlayerRig.arm_angle_deg() - AUTHORED_ARM_ANGLE

	var library := AnimationLibrary.new()
	for gait_name in GAITS:
		library.add_animation(gait_name, _bake_loop(gait_name, 1.0, _gait_sampler(GAITS[gait_name])))
		library.get_animation(gait_name).set_meta("stride_length", GAITS[gait_name]["stride"])
	library.add_animation("idle", _bake_loop("idle", 6.0, _idle_pose.bind(false)))
	library.add_animation("sneak_idle", _bake_loop("sneak_idle", 6.0, _idle_pose.bind(true)))
	library.add_animation("turn_left", _bake_loop("turn_left", 1.0, _turn_pose.bind(1.0)))
	library.add_animation("turn_right", _bake_loop("turn_right", 1.0, _turn_pose.bind(-1.0)))
	library.add_animation("jump_start", _bake_clip("jump_start", 0.35, _jump_start_pose))
	library.add_animation("fall", _bake_loop("fall", 1.2, _fall_pose))
	library.add_animation("land", _bake_clip("land", 0.5, _land_pose))

	var error := ResourceSaver.save(library, OUT_PATH)
	for clip_name in _reach_violations:
		print("  note: %s exceeded leg reach by up to %.3f m (clamped)" % [clip_name, _reach_violations[clip_name]])
	print("saved %s (%d animations), error %d" % [OUT_PATH, library.get_animation_list().size(), error])
	quit(error)


# ------------------------------------------------------------------ gait definitions

## stride: metres per full cycle; stance: fraction of the cycle a foot is on the
## ground; heel_off: when the heel lifts (cycle fraction); strike/toe_off: foot
## pitch in degrees at contact (negative = toes up) and at lift-off; strike_ahead:
## where the foot lands, as a fraction of the stance distance ahead of the hip.
const GAITS := {
	"walk": {
		"stride": 1.36, "stance": 0.60, "flat": 0.10, "heel_off": 0.41, "strike": -16.0, "toe_off": 50.0,
		"strike_ahead": 0.40, "width": 0.062, "toe_out": 5.0, "roll_power": 2.0,
		# Measured on FeetCloth. The sole rolls ahead of the anatomical ball.
		"sole": 0.005, "pivot": Vector3(0.0, 0.0, 0.150),
		"hip_height": 0.912, "bob": 0.025, "bob_phase": 0.265, "reach": 0.9980, "sway": 0.033,
		"yaw": 5.5, "roll": 3.0, "pelvis_pitch": 2.0, "lean": 1.5, "twist": 1.6,
		"arm_lower": 36.5, "arm_swing": 16.0, "arm_forward": -6.0, "elbow": 10.0, "elbow_swing": 13.0,
		"arm_lag": 0.035, "elbow_lag": 0.09, "head_bob": 0.65, "walk": true,
	},
	"run": {
		"stride": 2.70, "stance": 0.34, "flat": 0.06, "heel_off": 0.15, "strike": -6.0, "toe_off": 50.0,
		"strike_ahead": 0.40, "lift": 0.20, "lift_peak": 0.38, "width": 0.07, "toe_out": 4.0,
		"hip_height": 0.885, "bob": 0.028, "bob_phase": -1.0, "reach": 0.975, "sway": 0.010,
		"yaw": 8.0, "roll": 4.0, "pelvis_pitch": 6.0, "lean": 6.0, "twist": 1.5,
		"arm_lower": 28.0, "arm_swing": 30.0, "arm_forward": 3.0, "elbow": 68.0, "elbow_swing": 16.0,
		"head_bob": 1.5,
	},
	"sprint": {
		"stride": 4.10, "stance": 0.25, "flat": 0.0, "heel_off": 0.05, "strike": 4.0, "toe_off": 55.0,
		"strike_ahead": 0.36, "lift": 0.36, "lift_peak": 0.36, "width": 0.06, "toe_out": 3.0,
		"hip_height": 0.875, "bob": 0.032, "bob_phase": -1.0, "reach": 0.975, "sway": 0.008,
		"yaw": 11.0, "roll": 4.0, "pelvis_pitch": 10.0, "lean": 10.0, "twist": 1.5,
		"arm_lower": 27.0, "arm_swing": 42.0, "arm_forward": 5.0, "elbow": 78.0, "elbow_swing": 18.0,
		"head_bob": 2.0,
	},
	"sneak_walk": {
		"stride": 1.40, "stance": 0.66, "flat": 0.12, "heel_off": 0.46, "strike": -8.0, "toe_off": 30.0,
		"strike_ahead": 0.52, "lift": 0.07, "lift_peak": 0.5, "width": 0.12, "toe_out": 10.0,
		"hip_height": 0.69, "bob": 0.010, "bob_phase": 0.33, "reach": 0.97, "sway": 0.025,
		"yaw": 5.0, "roll": 2.0, "pelvis_pitch": 18.0, "lean": 22.0, "twist": 1.2,
		"arm_lower": 30.0, "arm_swing": 10.0, "arm_forward": 22.0, "elbow": 45.0, "elbow_swing": 6.0,
		"head_bob": 0.5, "sneak": true,
	},
}


## Maps a height authored for the original rig's legs onto the current rig.
func _rig_height(authored: float) -> float:
	var hip := PlayerRig.bone_head("LeftUpperLeg").y
	var ankle := PlayerRig.bone_head("LeftFoot").y
	var scale := (hip - ankle) / (AUTHORED_HIP_HEIGHT - AUTHORED_ANKLE_HEIGHT)
	return ankle + (authored - AUTHORED_ANKLE_HEIGHT) * scale


func _gait_sampler(params: Dictionary) -> Callable:
	return func(phase: float) -> Pose: return _gait_pose(phase, params)


func _gait_pose(phase: float, g: Dictionary) -> Pose:
	var pose := Pose.new()
	var tau := TAU
	var walk: bool = g.get("walk", false)

	# --- pelvis
	var yaw := deg_to_rad(g["yaw"]) * -cos(tau * phase)  # left hip forward at left heel strike
	var roll := deg_to_rad(g["roll"]) * sin(tau * phase)
	var pitch := deg_to_rad(g["pelvis_pitch"])
	pose.hips_rotation = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch)
	var sway: float = g["sway"] * sin(tau * phase)

	# Gait heights are given for the hip joints; convert to the hips bone origin.
	var joint_to_origin: float = _rest_global["Hips"].origin.y - PlayerRig.bone_head("LeftUpperLeg").y
	var nominal_height: float
	if g["bob_phase"] < 0.0:
		# Running: lowest at mid-stance of each foot, highest in flight.
		var mid_stance: float = g["stance"] * 0.5
		nominal_height = _rig_height(g["hip_height"]) + joint_to_origin - g["bob"] * cos(2.0 * tau * (phase - mid_stance))
	else:
		# Walking: highest at mid-stance (vaulting over the stance leg).
		nominal_height = _rig_height(g["hip_height"]) + joint_to_origin + g["bob"] * cos(2.0 * tau * (phase - g["bob_phase"]))

	for side in ["Left", "Right"]:
		var foot_phase := fposmod(phase + (0.0 if side == "Left" else 0.5), 1.0)
		pose.feet[side] = _gait_foot(foot_phase, side, g)

	# Soft-limit the pelvis height so both feet stay reachable with a slightly bent knee.
	var rest_hips: Vector3 = _rest_global["Hips"].origin
	var height := nominal_height
	for side in ["Left", "Right"]:
		var hip_offset: Vector3 = pose.hips_rotation * (PlayerRig.bone_head(side + "UpperLeg") - rest_hips)
		var ankle: Vector3 = pose.feet[side]["ankle"]
		var horizontal := Vector2(ankle.x - (sway + hip_offset.x), ankle.z - hip_offset.z).length()
		var reach: float = (_thigh_length + _shin_length) * g["reach"]
		var limit := ankle.y - hip_offset.y + sqrt(maxf(reach * reach - horizontal * horizontal, 0.0))
		# Let the walking pelvis descend with the swinging foot before contact.
		# Other gaits permit a short reach in flight.
		if not walk:
			limit += (1.0 - float(pose.feet[side]["planted"])) * 0.6
		height = _soft_min(height, limit, 0.002 if walk else 0.012)
	pose.hips_offset = Vector3(sway, height - rest_hips.y, 0.0)

	# --- spine: counter-rotate the chest against the pelvis, lean forward.
	var lean := deg_to_rad(g["lean"])
	var twist: float = g["twist"]
	pose.rotate("Spine", Basis(Vector3.UP, -yaw * twist * 0.35) * Basis(Vector3.RIGHT, lean * 0.4 - pitch * 0.3))
	pose.rotate("Chest", Basis(Vector3.UP, -yaw * twist * 0.35) * Basis(Vector3.BACK, -roll * 0.6) * Basis(Vector3.RIGHT, lean * 0.3))
	pose.rotate("UpperChest", Basis(Vector3.UP, -yaw * twist * 0.35) * Basis(Vector3.BACK, -roll * 0.3) * Basis(Vector3.RIGHT, lean * 0.3))
	var total_yaw := yaw * (1.0 - twist * 1.05)
	var total_pitch := pitch + lean * 1.0 - pitch * 0.3
	var head_nod := deg_to_rad(g["head_bob"]) * cos(2.0 * tau * phase)
	pose.rotate("Neck", Basis(Vector3.UP, -total_yaw * 0.5) * Basis(Vector3.RIGHT, -total_pitch * 0.45))
	pose.rotate("Head", Basis(Vector3.UP, -total_yaw * 0.5) * Basis(Vector3.RIGHT, -total_pitch * 0.45 + head_nod))

	# --- arms: swing opposite to the legs (left arm forward when the right leg is).
	for side in ["Left", "Right"]:
		var sign := 1.0 if side == "Left" else -1.0
		var arm_phase := phase + (0.0 if side == "Left" else 0.5)
		# The arm follows the opposite heel, then the forearm catches up.
		var forward_amount := -cos(tau * (arm_phase - float(g.get("arm_lag", 0.0))))
		var swing: float = -deg_to_rad(g["arm_swing"] * forward_amount + g["arm_forward"])
		var lower := deg_to_rad(g["arm_lower"] - _arm_angle_offset)
		if walk:
			# Let the hand arc around the tunic before returning in front.
			lower -= deg_to_rad(3.1) * (1.0 - _smoothstep(0.15, 0.95, forward_amount))
		pose.rotate(side + "UpperArm", Basis(Vector3.RIGHT, swing) * Basis(Vector3.BACK, -sign * lower))
		var flex := -cos(tau * (arm_phase - float(g.get("elbow_lag", 0.0))))
		var elbow: float = g["elbow"] + g["elbow_swing"] * (flex * 0.5 + 0.5)
		pose.rotate(side + "LowerArm", _elbow_rotation(side, deg_to_rad(elbow)))
		pose.rotate(side + "Hand", Basis(Vector3.RIGHT, deg_to_rad(-6.0)))
		pose.rotate(side + "Shoulder", Basis(Vector3.UP, sign * deg_to_rad(3.0) * forward_amount))
	return pose


## Foot target at its own phase (0 = heel strike). Returns ankle, foot basis and toe bend.
func _gait_foot(foot_phase: float, side: String, g: Dictionary) -> Dictionary:
	var stance: float = g["stance"]
	if foot_phase < stance:
		return _stance_foot(foot_phase, side, g)
	var s := (foot_phase - stance) / (1.0 - stance)
	var swing_duration := 1.0 - stance
	var epsilon := 0.002
	var lift_off := _stance_foot(stance, side, g)
	var before_lift := _stance_foot(stance - epsilon, side, g)
	var strike := _stance_foot(0.0, side, g)
	var after_strike := _stance_foot(epsilon, side, g)

	var start_velocity: Vector3 = (lift_off["ankle"] - before_lift["ankle"]) / epsilon * swing_duration
	var end_velocity: Vector3 = (after_strike["ankle"] - strike["ankle"]) / epsilon * swing_duration
	# Keep only part of the backward push-off velocity, otherwise the Hermite curve
	# overshoots far behind the body before swinging forward.
	start_velocity.z *= 0.35
	end_velocity.z *= 0.6
	var ankle := _hermite_v(lift_off["ankle"], start_velocity, strike["ankle"], end_velocity, s)
	if g.get("walk", false):
		ankle.y = _walk_ankle_height(s, lift_off["ankle"].y, strike["ankle"].y)
	else:
		var peak: float = g["lift_peak"]
		var lift_shape := sin(PI * pow(s, log(0.5) / log(peak)))
		ankle.y += g["lift"] * lift_shape

	var pitch_start: float = lift_off["pitch"]
	var pitch_end: float = strike["pitch"]
	var pitch_start_rate: float = (lift_off["pitch"] - before_lift["pitch"]) / epsilon * swing_duration
	var pitch := _hermite(pitch_start, clampf(pitch_start_rate, -2.0, 2.0) * 0.5, pitch_end, 0.0, s)
	# Dorsiflex a little mid-swing for toe clearance.
	pitch -= deg_to_rad(8.0) * sin(PI * s)
	var toe := float(lift_off["toe"]) * (1.0 - _smoothstep(0.0, 0.35, s))
	var planted := 1.0 - _smoothstep(0.0, 0.2, s) * (1.0 - _smoothstep(0.8, 1.0, s))
	return {"ankle": ankle, "foot": _foot_basis(side, pitch, g), "toe": toe, "pitch": pitch, "planted": planted}


## Lift the heel early, then let the boot pass low as the toes turn up.
## The tangents at the passing pose share a slope scaled by each interval.
func _walk_ankle_height(s: float, lift_off: float, strike: float) -> float:
	const PEAK := 0.222
	const PASSING := 0.146
	if s < 0.20:
		return _hermite(lift_off, 0.064, PEAK, 0.0, s / 0.20)
	if s < 0.52:
		return _hermite(PEAK, 0.0, PASSING, -0.042, (s - 0.20) / 0.32)
	return _hermite(PASSING, -0.063, strike, -0.080, (s - 0.52) / 0.48)


func _stance_foot(q: float, side: String, g: Dictionary) -> Dictionary:
	var stance: float = g["stance"]
	var stride: float = g["stride"]
	var sign := 1.0 if side == "Left" else -1.0
	var stance_distance := stride * stance
	var ground_z: float = stance_distance * g["strike_ahead"] - stride * q
	var ground := Vector3(sign * g["width"], g.get("sole", 0.0), ground_z + ANKLE_Z)

	var strike := deg_to_rad(g["strike"])
	var toe_off := deg_to_rad(g["toe_off"])
	var flat_end: float = g["flat"]
	var heel_off: float = g["heel_off"]
	var pitch := 0.0
	if q < flat_end:
		pitch = strike * (1.0 - _smoothstep(0.0, flat_end, q))
	elif q < heel_off:
		pitch = 0.0
	else:
		var u := clampf((q - heel_off) / (stance - heel_off), 0.0, 1.0)
		pitch = toe_off * pow(u, g.get("roll_power", 1.7))
	if flat_end <= 0.0 and q < heel_off:
		# Fore-foot strike: settle from the strike angle to flat by heel_off.
		pitch = strike * (1.0 - _smoothstep(0.0, maxf(heel_off, 0.01), q))
	var foot := _foot_basis(side, pitch, g)
	var pivot := HEEL_PIVOT if pitch < 0.0 else BALL_PIVOT
	if pitch > 0.0:
		pivot = g.get("pivot", BALL_PIVOT)
	var yaw_only := Basis(Vector3.UP, sign * deg_to_rad(g["toe_out"]))
	var pivot_world := ground + yaw_only * pivot
	var ankle := pivot_world + foot * (Vector3(0.0, ANKLE_ABOVE_GROUND, 0.0) - pivot)
	var toe := maxf(pitch, 0.0)
	return {"ankle": ankle, "foot": foot, "toe": toe, "pitch": pitch, "planted": 1.0}


func _foot_basis(side: String, pitch: float, g: Dictionary) -> Basis:
	var sign := 1.0 if side == "Left" else -1.0
	return Basis(Vector3.UP, sign * deg_to_rad(g.get("toe_out", 6.0))) * Basis(Vector3.RIGHT, pitch)


func _elbow_rotation(side: String, flex: float) -> Basis:
	var direction: Vector3 = (PlayerRig.bone_tail(side + "LowerArm") - PlayerRig.bone_head(side + "LowerArm")).normalized()
	var axis := direction.cross(Vector3.BACK).normalized()
	return Basis(axis, flex)


func _arm_rest_pose(pose: Pose, lower_deg: float, elbow_deg: float, forward_deg: float) -> void:
	for side in ["Left", "Right"]:
		var sign := 1.0 if side == "Left" else -1.0
		pose.rotate(side + "UpperArm", Basis(Vector3.RIGHT, -deg_to_rad(forward_deg))
			* Basis(Vector3.BACK, -sign * deg_to_rad(lower_deg - _arm_angle_offset)))
		pose.rotate(side + "LowerArm", _elbow_rotation(side, deg_to_rad(elbow_deg)))
		pose.rotate(side + "Hand", Basis(Vector3.RIGHT, deg_to_rad(-8.0)))


func _planted_foot(side: String, position_z: float, width: float, toe_out_deg: float, lift := 0.0, pitch := 0.0) -> Dictionary:
	var sign := 1.0 if side == "Left" else -1.0
	var g := {"toe_out": toe_out_deg}
	var foot := _foot_basis(side, pitch, g)
	var ground := Vector3(sign * width, lift, position_z + ANKLE_Z)
	# A raised heel pivots about the ball of the foot, which stays down.
	var pivot := BALL_PIVOT if pitch > 0.0 else Vector3.ZERO
	var yaw_only := Basis(Vector3.UP, sign * deg_to_rad(toe_out_deg))
	var ankle := ground + yaw_only * pivot + foot * (Vector3(0.0, ANKLE_ABOVE_GROUND, 0.0) - pivot)
	return {"ankle": ankle, "foot": foot, "toe": maxf(pitch, 0.0) if lift <= 0.0 else 0.0}


# ------------------------------------------------------------------ other clips

func _idle_pose(phase: float, sneaking: bool) -> Pose:
	var pose := Pose.new()
	var tau := TAU
	var breath := sin(tau * phase * 2.0)        # 2 breaths per 6 s loop
	var shift := sin(tau * phase)               # one slow weight shift per loop
	var drift := sin(tau * phase * 3.0 + 1.0)   # small extra variation
	var rest_hips: Vector3 = _rest_global["Hips"].origin
	if sneaking:
		pose.hips_offset = Vector3(0.012 * shift, _rig_height(0.73) - rest_hips.y + 0.006 * breath, -0.04)
		pose.hips_rotation = Basis(Vector3.UP, deg_to_rad(2.0 * shift)) * Basis(Vector3.RIGHT, deg_to_rad(18.0))
		pose.feet["Left"] = _planted_foot("Left", 0.10, 0.13, 12.0)
		pose.feet["Right"] = _planted_foot("Right", -0.12, 0.13, 14.0)
		pose.rotate("Spine", Basis(Vector3.RIGHT, deg_to_rad(10.0 + 1.0 * breath)))
		pose.rotate("Chest", Basis(Vector3.RIGHT, deg_to_rad(8.0 - 1.5 * breath)))
		pose.rotate("UpperChest", Basis(Vector3.RIGHT, deg_to_rad(5.0 - 1.0 * breath)))
		pose.rotate("Neck", Basis(Vector3.RIGHT, deg_to_rad(-18.0)) * Basis(Vector3.UP, deg_to_rad(6.0 * drift)))
		pose.rotate("Head", Basis(Vector3.RIGHT, deg_to_rad(-16.0)) * Basis(Vector3.UP, deg_to_rad(8.0 * drift)))
		_arm_rest_pose(pose, 30.0, 48.0, 22.0)
	else:
		pose.hips_offset = Vector3(0.018 * shift, -0.012 + 0.003 * breath + 0.004 * absf(shift), 0.0)
		pose.hips_rotation = Basis(Vector3.BACK, deg_to_rad(-2.5 * shift)) * Basis(Vector3.UP, deg_to_rad(1.5 * shift))
		pose.feet["Left"] = _planted_foot("Left", 0.03, 0.115, 9.0)
		pose.feet["Right"] = _planted_foot("Right", -0.03, 0.115, 11.0)
		pose.rotate("Spine", Basis(Vector3.BACK, deg_to_rad(1.5 * shift)) * Basis(Vector3.RIGHT, deg_to_rad(0.5 * breath)))
		pose.rotate("Chest", Basis(Vector3.BACK, deg_to_rad(1.0 * shift)) * Basis(Vector3.RIGHT, deg_to_rad(-1.2 * breath)))
		pose.rotate("UpperChest", Basis(Vector3.RIGHT, deg_to_rad(-1.0 * breath)))
		pose.rotate("Neck", Basis(Vector3.UP, deg_to_rad(4.0 * drift)) * Basis(Vector3.RIGHT, deg_to_rad(0.8 * breath)))
		pose.rotate("Head", Basis(Vector3.UP, deg_to_rad(6.0 * drift)) * Basis(Vector3.BACK, deg_to_rad(1.5 * shift)))
		_arm_rest_pose(pose, 39.0, 12.0 + 2.0 * breath, 2.0)
	for side in ["Left", "Right"]:
		var sign := 1.0 if side == "Left" else -1.0
		pose.rotate(side + "Shoulder", Basis(Vector3.BACK, sign * deg_to_rad(1.2 * breath)))
	return pose


func _turn_pose(phase: float, direction: float) -> Pose:
	# Stepping in place while the controller rotates the body: each foot lifts
	# briefly in turn, the upper body leads the turn slightly.
	var pose := Pose.new()
	var tau := TAU
	var rest_hips: Vector3 = _rest_global["Hips"].origin
	var left_lift := maxf(sin(tau * phase), 0.0)
	var right_lift := maxf(-sin(tau * phase), 0.0)
	pose.hips_offset = Vector3(0.015 * (right_lift - left_lift), -0.025 - 0.008 * (left_lift + right_lift), 0.0)
	pose.hips_rotation = Basis(Vector3.UP, direction * deg_to_rad(6.0))
	pose.feet["Left"] = _planted_foot("Left", 0.02, 0.11, 8.0 + direction * 6.0 * left_lift, 0.05 * left_lift, deg_to_rad(10.0) * left_lift)
	pose.feet["Right"] = _planted_foot("Right", -0.02, 0.11, 8.0 - direction * 6.0 * right_lift, 0.05 * right_lift, deg_to_rad(10.0) * right_lift)
	pose.rotate("Spine", Basis(Vector3.UP, direction * deg_to_rad(4.0)))
	pose.rotate("Chest", Basis(Vector3.UP, direction * deg_to_rad(4.0)))
	pose.rotate("Neck", Basis(Vector3.UP, direction * deg_to_rad(6.0)))
	pose.rotate("Head", Basis(Vector3.UP, direction * deg_to_rad(8.0)))
	_arm_rest_pose(pose, 37.0, 18.0, 4.0)
	return pose


func _air_pose(pose: Pose, amount: float, flail: float) -> void:
	# The airborne pose (amount 0..1 blends in from standing).
	var rest_hips: Vector3 = _rest_global["Hips"].origin
	pose.hips_offset = Vector3(0.0, lerpf(-0.01, 0.0, amount), 0.0)
	pose.hips_rotation = Basis(Vector3.RIGHT, deg_to_rad(lerpf(0.0, 4.0, amount)))
	var left_ankle := Vector3(0.10, lerpf(0.085, 0.38, amount) + 0.02 * flail, lerpf(0.03, 0.14, amount) - 0.025)
	var right_ankle := Vector3(-0.10, lerpf(0.085, 0.27, amount) - 0.02 * flail, lerpf(-0.03, -0.14, amount) - 0.025)
	pose.feet["Left"] = {"ankle": left_ankle, "foot": _foot_basis("Left", deg_to_rad(lerpf(0.0, 25.0, amount)), {"toe_out": 8.0}), "toe": 0.0}
	pose.feet["Right"] = {"ankle": right_ankle, "foot": _foot_basis("Right", deg_to_rad(lerpf(0.0, 35.0, amount)), {"toe_out": 8.0}), "toe": 0.0}
	pose.rotate("Spine", Basis(Vector3.RIGHT, deg_to_rad(lerpf(0.0, 4.0, amount))))
	pose.rotate("Chest", Basis(Vector3.RIGHT, deg_to_rad(lerpf(0.0, -3.0, amount))))
	pose.rotate("Neck", Basis(Vector3.RIGHT, deg_to_rad(lerpf(0.0, -4.0, amount))))
	for side in ["Left", "Right"]:
		var sign := 1.0 if side == "Left" else -1.0
		var lower := lerpf(39.0, 24.0, amount) + 4.0 * flail * sign
		pose.rotate(side + "UpperArm", Basis(Vector3.RIGHT, deg_to_rad(lerpf(-2.0, -18.0, amount) - 4.0 * flail * sign))
			* Basis(Vector3.BACK, -sign * deg_to_rad(lower)))
		pose.rotate(side + "LowerArm", _elbow_rotation(side, deg_to_rad(lerpf(12.0, 35.0, amount))))
		pose.rotate(side + "Hand", Basis(Vector3.RIGHT, deg_to_rad(-10.0)))


func _jump_start_pose(t: float) -> Pose:
	# 0..1 over 0.35 s: brief push-off crouch, extension, then tuck into the air pose.
	var pose := Pose.new()
	var push := sin(PI * clampf(t / 0.45, 0.0, 1.0))
	_air_pose(pose, _smoothstep(0.25, 1.0, t), 0.0)
	pose.hips_offset.y -= 0.07 * push
	pose.hips_rotation = Basis(Vector3.RIGHT, deg_to_rad(10.0 * push)) * pose.hips_rotation
	pose.rotate("Spine", Basis(Vector3.RIGHT, deg_to_rad(8.0 * push)))
	pose.rotate("Neck", Basis(Vector3.RIGHT, deg_to_rad(-8.0 * push)))
	if t < 0.4:
		# Feet still on the ground during the push.
		pose.feet["Left"] = _planted_foot("Left", 0.03, 0.10, 8.0, 0.0, deg_to_rad(25.0) * _smoothstep(0.15, 0.4, t))
		pose.feet["Right"] = _planted_foot("Right", -0.03, 0.10, 8.0, 0.0, deg_to_rad(25.0) * _smoothstep(0.15, 0.4, t))
		var air := _air_feet(_smoothstep(0.25, 1.0, t))
		for side in ["Left", "Right"]:
			var blend := _smoothstep(0.3, 0.4, t)
			pose.feet[side]["ankle"] = pose.feet[side]["ankle"].lerp(air[side]["ankle"], blend)
	return pose


func _air_feet(amount: float) -> Dictionary:
	var pose := Pose.new()
	_air_pose(pose, amount, 0.0)
	return pose.feet


func _fall_pose(phase: float) -> Pose:
	var pose := Pose.new()
	_air_pose(pose, 1.0, sin(TAU * phase))
	return pose


func _land_pose(t: float) -> Pose:
	# Impact absorption: knees bend, hips drop, arms come down, then recover to idle.
	var pose := Pose.new()
	var impact := _smoothstep(0.0, 0.18, t) * (1.0 - _smoothstep(0.3, 1.0, t))
	var settle := _smoothstep(0.0, 0.25, t)
	var rest_hips: Vector3 = _rest_global["Hips"].origin
	pose.hips_offset = Vector3(0.0, -0.012 - 0.16 * impact, -0.02 * impact)
	pose.hips_rotation = Basis(Vector3.RIGHT, deg_to_rad(16.0 * impact))
	var air := _air_feet(1.0 - settle)
	var left := _planted_foot("Left", 0.03, 0.115, 9.0)
	var right := _planted_foot("Right", -0.03, 0.115, 11.0)
	left["ankle"] = air["Left"]["ankle"].lerp(left["ankle"], settle)
	right["ankle"] = air["Right"]["ankle"].lerp(right["ankle"], settle)
	pose.feet["Left"] = left
	pose.feet["Right"] = right
	pose.rotate("Spine", Basis(Vector3.RIGHT, deg_to_rad(10.0 * impact)))
	pose.rotate("Chest", Basis(Vector3.RIGHT, deg_to_rad(6.0 * impact)))
	pose.rotate("Neck", Basis(Vector3.RIGHT, deg_to_rad(-14.0 * impact)))
	pose.rotate("Head", Basis(Vector3.RIGHT, deg_to_rad(-8.0 * impact)))
	_arm_rest_pose(pose, lerpf(20.0, 39.0, settle), 12.0 + 30.0 * impact, 2.0 + 18.0 * impact)
	return pose


# ------------------------------------------------------------------ solving and baking

func _bake_loop(clip_name: String, length: float, sampler: Callable) -> Animation:
	var animation := _bake(clip_name, length, sampler)
	animation.loop_mode = Animation.LOOP_LINEAR
	return animation


func _bake_clip(clip_name: String, length: float, sampler: Callable) -> Animation:
	var animation := _bake(clip_name, length, sampler)
	animation.loop_mode = Animation.LOOP_NONE
	return animation


func _bake(clip_name: String, length: float, sampler: Callable) -> Animation:
	var animation := Animation.new()
	animation.length = length
	var frame_count := int(round(length * FPS))
	if clip_name == "walk":
		# Resolve heel contact and toe-off at the physics tick rate.
		frame_count *= 2
	var rotation_tracks := {}
	for bone_name in PlayerRig.BONE_ORDER:
		if bone_name.ends_with("Eye"):
			continue  # Locomotion leaves gaze under independent control.
		var track := animation.add_track(Animation.TYPE_ROTATION_3D)
		animation.track_set_path(track, NodePath("Skeleton3D:" + bone_name))
		animation.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
		animation.track_set_interpolation_loop_wrap(track, true)
		rotation_tracks[bone_name] = track
	var position_track := animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(position_track, NodePath("Skeleton3D:Hips"))

	for frame in frame_count + 1:
		var normalized := float(frame) / float(frame_count)
		var time := normalized * length
		if frame == frame_count:
			time = length
		var pose: Pose = sampler.call(normalized)
		var solved := _solve(pose, clip_name)
		for bone_name: String in rotation_tracks:
			animation.rotation_track_insert_key(rotation_tracks[bone_name], time, solved["rotations"][bone_name])
		animation.position_track_insert_key(position_track, time, solved["hips_position"])
	return animation


## Converts a Pose into local bone rotations (+ hips position) for Skeleton3D.
func _solve(pose: Pose, clip_name: String) -> Dictionary:
	var globals := {}
	var rotations := {}
	var hips_rest: Transform3D = _rest_global["Hips"]
	globals["Hips"] = Transform3D(pose.hips_rotation * hips_rest.basis, hips_rest.origin + pose.hips_offset)

	for bone_name in PlayerRig.BONE_ORDER:
		if bone_name == "Hips":
			continue
		if bone_name.ends_with("UpperLeg"):
			var side := bone_name.trim_suffix("UpperLeg")
			_solve_leg(side, pose, globals, clip_name)
			continue
		if bone_name.ends_with("LowerLeg") or bone_name.ends_with("Foot") or bone_name.ends_with("Toes"):
			continue  # solved together with the upper leg
		var parent := PlayerRig.bone_parent(bone_name)
		globals[bone_name] = globals[parent] * _rest_local[bone_name] * Transform3D(_delta(bone_name, pose.rotations.get(bone_name, Basis.IDENTITY)), Vector3.ZERO)

	for bone_name in PlayerRig.BONE_ORDER:
		var parent := PlayerRig.bone_parent(bone_name)
		var global_basis: Basis = globals[bone_name].basis
		var local_basis: Basis = global_basis if parent.is_empty() else globals[parent].basis.inverse() * global_basis
		rotations[bone_name] = local_basis.orthonormalized().get_rotation_quaternion()
	return {"rotations": rotations, "hips_position": globals["Hips"].origin}


## Rotation D (model axes at rest) converted into the bone's own rest frame.
func _delta(bone_name: String, model_rotation: Basis) -> Basis:
	var rest_basis: Basis = _rest_global[bone_name].basis
	return rest_basis.inverse() * model_rotation * rest_basis


func _solve_leg(side: String, pose: Pose, globals: Dictionary, clip_name: String) -> void:
	var upper := side + "UpperLeg"
	var lower := side + "LowerLeg"
	var foot_bone := side + "Foot"
	var toes := side + "Toes"
	var hip: Vector3 = (globals["Hips"] * _rest_local[upper]).origin
	var target: Dictionary = pose.feet.get(side, _planted_foot(side, 0.0, absf(PlayerRig.bone_head(foot_bone).x), 0.0))
	var ankle_target: Vector3 = target["ankle"]
	var foot_rotation: Basis = target["foot"]
	var sign := 1.0 if side == "Left" else -1.0
	# Knees point over the toes: pole follows the foot's yaw, slightly outward.
	var foot_forward := foot_rotation * Vector3.BACK
	var pole := Vector3(foot_forward.x + sign * 0.08, 0.0, foot_forward.z).normalized()

	var posed := _two_bone(hip, ankle_target, pole, clip_name)
	var rest := _two_bone(PlayerRig.bone_head(upper), PlayerRig.bone_head(foot_bone), Vector3(sign * 0.08, 0.0, 1.0).normalized(), "")
	# Map the IK frames onto the rest bases so a rest-pose target reproduces the rest pose exactly.
	var upper_basis: Basis = posed["upper"] * (rest["upper"].inverse() * _rest_global[upper].basis)
	var lower_basis: Basis = posed["lower"] * (rest["lower"].inverse() * _rest_global[lower].basis)
	globals[upper] = Transform3D(upper_basis, hip)
	globals[lower] = Transform3D(lower_basis, posed["knee"])
	globals[foot_bone] = Transform3D(foot_rotation * _rest_global[foot_bone].basis, posed["ankle"])
	var toe_bend: float = target.get("toe", 0.0)
	globals[toes] = globals[foot_bone] * _rest_local[toes] * Transform3D(_delta(toes, Basis(Vector3.RIGHT, -toe_bend)), Vector3.ZERO)


## Analytic two-bone IK. Returns knee/ankle positions and frames (Y along the bone, X = hinge).
func _two_bone(hip: Vector3, ankle: Vector3, pole: Vector3, clip_name: String) -> Dictionary:
	var to_ankle := ankle - hip
	var distance := to_ankle.length()
	var max_reach := (_thigh_length + _shin_length) * 0.9995
	if distance > max_reach:
		if not clip_name.is_empty():
			_reach_violations[clip_name] = maxf(_reach_violations.get(clip_name, 0.0), distance - max_reach)
		distance = max_reach
	distance = maxf(distance, absf(_thigh_length - _shin_length) + 0.01)
	var direction := to_ankle.normalized()
	var cos_hip := clampf((_thigh_length * _thigh_length + distance * distance - _shin_length * _shin_length) / (2.0 * _thigh_length * distance), -1.0, 1.0)
	var bend_direction := (pole - direction * pole.dot(direction)).normalized()
	var knee := hip + direction * _thigh_length * cos_hip + bend_direction * _thigh_length * sqrt(1.0 - cos_hip * cos_hip)
	var reached_ankle := knee + (hip + direction * distance - knee).normalized() * _shin_length
	var upper_y := (knee - hip).normalized()
	var hinge := upper_y.cross(bend_direction).normalized()
	var upper_frame := Basis(hinge, upper_y, hinge.cross(upper_y).normalized())
	var lower_y := (reached_ankle - knee).normalized()
	var lower_x := (hinge - lower_y * hinge.dot(lower_y)).normalized()
	var lower_frame := Basis(lower_x, lower_y, lower_x.cross(lower_y).normalized())
	return {"knee": knee, "ankle": reached_ankle, "upper": upper_frame, "lower": lower_frame}


# ------------------------------------------------------------------ math helpers

func _smoothstep(edge_from: float, edge_to: float, value: float) -> float:
	var t := clampf((value - edge_from) / (edge_to - edge_from), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _soft_min(a: float, b: float, softness: float) -> float:
	var low := minf(a, b)
	return low - softness * log(exp(-(a - low) / softness) + exp(-(b - low) / softness))


func _hermite(p0: float, m0: float, p1: float, m1: float, t: float) -> float:
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * p0 + (t3 - 2.0 * t2 + t) * m0 + (-2.0 * t3 + 3.0 * t2) * p1 + (t3 - t2) * m1


func _hermite_v(p0: Vector3, m0: Vector3, p1: Vector3, m1: Vector3, t: float) -> Vector3:
	return Vector3(_hermite(p0.x, m0.x, p1.x, m1.x, t), _hermite(p0.y, m0.y, p1.y, m1.y, t), _hermite(p0.z, m0.z, p1.z, m1.z, t))
