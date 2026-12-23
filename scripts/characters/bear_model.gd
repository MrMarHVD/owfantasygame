extends AnimalModel
## A plantigrade walk with an ipsilateral weight shift. Strides follow the
## distance covered, including the arc swept by the shoulders during a turn.

const COAT := preload("res://assets/shaders/bear_coat.gdshader")
const GROOM := preload("res://assets/shaders/bear_groom.gdshader")
const NOSE := preload("res://assets/shaders/bear_nose.gdshader")
const LEGS := [
	["HindL", "StifleL", "HockL"], ["FrontL", "ElbowL", "WristL"],
	["HindR", "StifleR", "HockR"], ["FrontR", "ElbowR", "WristR"],
]

var height_query: Callable
var _coat: ShaderMaterial
var _time := 0.0
var _phase := 0.0
var _speed := 0.0
var _heading := INF
var _turn := 0.0
var _sniff := 0.0
var _eat := 0.0
var _alert := 0.0
var _hit_time := 1.0


func _ready() -> void:
	_rig = $Anatomy/BearRig/Skeleton3D
	var skin: MeshInstance3D = _rig.get_node("Bear")
	for i in _rig.get_bone_count():
		_bones[_rig.get_bone_name(i)] = i
	_coat = ShaderMaterial.new()
	_coat.shader = COAT
	skin.set_surface_override_material(skin.mesh.surface_find_by_name("Coat"), _coat)
	var nose := ShaderMaterial.new()
	nose.shader = NOSE
	skin.set_surface_override_material(skin.mesh.surface_find_by_name("Leather"), nose)
	set_coat(_seed)


func set_coat(seed_value: int) -> void:
	_seed = seed_value
	if not _coat:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_time = rng.randf_range(0, 23)
	_phase = rng.randf()
	var tint := Vector3(.68, .75, .83).lerp(Vector3(.99, 1.0, 1.04), rng.randf())
	_coat.set_shader_parameter("tint", tint)
	_coat.set_shader_parameter("weathering", rng.randf_range(.13, .48))
	_coat.set_shader_parameter("seed_offset", rng.randf_range(0, 100))
	AnimalGroom.configure(_rig, GROOM, _coat)
	var groom: MeshInstance3D = _rig.get_node("Groom")
	groom.visibility_range_end = 24


func head_position() -> Vector3:
	return _rig.get_bone_global_pose(_bones.Head) * Vector3(0, .02, .055)


func muzzle_position() -> Vector3:
	return _rig.get_bone_global_pose(_bones.Head) * Vector3(0, -.08, .44)


## The alpine surface is independent of WorldGen. Settle on the same inclined
## support plane used to orient the bear before the hit.
func begin_fall(velocity: Vector3) -> void:
	_fall = AnimalFall.new(_rig, _seed, global_basis.inverse() * velocity, false)


func update_pose(state: StringName, delta: float, speed: float) -> void:
	if state == &"death":
		_collapse(delta)
		return
	_time += delta
	_sniff = move_toward(_sniff, float(state == &"sniff"), delta * 1.55)
	_eat = move_toward(_eat, float(state == &"eat"), delta * 1.85)
	_alert = move_toward(_alert, float(state == &"alert"), delta * 3.1)
	if state == &"hit" and _hit_time >= 1.0:
		_hit_time = 0.0
	elif state != &"hit" and _hit_time >= .32:
		_hit_time = 1.0
	else:
		_hit_time += delta
	var recoil := sin(PI * clampf(_hit_time / .32, 0, 1))
	var sniff := smoothstep(0, 1, _sniff)
	var eat := smoothstep(0, 1, _eat)
	var alert := smoothstep(0, 1, _alert)
	var heading := atan2(global_basis.z.x, global_basis.z.z)
	if is_finite(_heading) and delta > 0:
		var rate := angle_difference(_heading, heading) / delta
		_turn = lerpf(_turn, clampf(rate, -4, 4), 1.0 - exp(-delta * 12.0))
	_heading = heading
	_speed = move_toward(_speed, speed, delta * 12)
	var pace := _speed + .68 * absf(_turn)
	var run := smoothstep(1.6, 4.7, _speed)
	var stride := .78 + .50 * smoothstep(0, 1.1, pace) + 1.25 * run
	# A pivot needs shorter steps and a wider base so that the inside
	# forepaw can clear its planted partner while the chest turns.
	var pivot := (.68 * absf(_turn) / maxf(.01, pace)) * smoothstep(.05, .6, pace)
	var cadence := pace / (stride * (1 - .48 * pivot))
	_phase = fposmod(_phase + cadence * delta, 1.0)
	var moving := smoothstep(0, .62, pace)
	var sway := cos((_phase - .37) * TAU) * moving * (1.0 - .78 * run)
	var beat := sin((_phase - .08) * 2.0 * TAU) * moving
	var breath := sin(_time * 1.82 + .24 * sin(_time * .97))
	var bob := .009 * breath + .018 * beat + .042 * run * sin(_phase * TAU)
	var pitch := .043 * sniff + .017 * eat + .017 * beat + .063 * run * cos(_phase * TAU)
	var rest := _rig.get_bone_rest(_bones.Body).origin
	var shift := Vector3(.038 * sway, bob - .033 * sniff - .048 * recoil, .032 * eat - .064 * recoil)
	var roll := -.057 * sway - .031 * _turn
	var body := Transform3D(Basis.from_euler(Vector3(pitch, .027 * sway, roll)), rest + shift)
	_rig.set_bone_pose(_bones.Body, body)
	_head(sniff, eat, alert, recoil, beat, breath)
	_rotate(_bones.Tail, .07 * beat, .11 * sin(_time * 2.6))
	var period := moving / maxf(cadence, .01)
	for i in 4:
		var offset := (.5 if i >= 2 else 0.0) + (lerpf(.18, .42, run) if i % 2 else 0.0)
		_step(i, fposmod(_phase - offset, 1.0), body, period, moving, run, pivot)


func _rotate(bone: int, pitch: float, yaw := 0.0) -> void:
	_rig.set_bone_pose_rotation(bone, Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.RIGHT, pitch))


## Reach through the branches, pull back with the fruit, then chew twice.
## The nose traces a much wider arc close to the ground when scenting.
func _head(sniff: float, eat: float, alert: float, recoil: float, beat: float, breath: float) -> void:
	var cycle := fposmod(_time * .62, 1.0)
	var pluck := smoothstep(0, .26, cycle) - smoothstep(.34, .55, cycle)
	var chew := .5 - .5 * cos(TAU * 3 * cycle)
	var sweep := .25 * sniff * sin(_time * 3.7) + .085 * eat * sin(_time * 2.1)
	var look := (.125 * sin(_time * .84) + .052 * sin(_time * 1.65)) * (1 - maxf(alert, eat))
	look += sweep + .11 * _turn - .23 * recoil
	# Carry the muzzle below the withers while ambling. Sniffing, eating
	# and alertness each require their own absolute reach.
	var carry := (1.0 - maxf(sniff, maxf(eat, alert))) * (.09 + .06 * smoothstep(0, .85, _speed))
	var nod := .012 * breath + .023 * beat + .026 * sniff * sin(_time * 12.2)
	_rotate(_bones.Neck, carry * .46 + .98 * sniff + (.28 + .14 * pluck) * eat - .26 * alert - .17 * recoil + nod, .43 * look)
	_rotate(_bones.Head, carry * .9 - .19 * sniff + .035 * eat * chew + .11 * alert - .14 * recoil + nod, .57 * look)
	_rotate(_bones.Jaw, eat * chew * (.13 + .13 * pluck) + .08 * recoil)
	var left := pow(maxf(0, sin(_time * 2.13)), 26)
	var right := pow(maxf(0, sin(_time * 1.64 + .8)), 24)
	_rotate(_bones.EarL, -.29 * left - .5 * recoil, .36 * left - .16 * alert)
	_rotate(_bones.EarR, -.24 * right - .5 * recoil, -.33 * right + .16 * alert)


## During stance the paw travels back at ground speed. The bear rolls over
## the toe, curls the wrist and sets the pad down flat again for contact.
func _step(i: int, phase: float, body: Transform3D, period: float, moving: float, run: float, pivot: float) -> void:
	var upper: int = _bones[LEGS[i][0]]
	var joint: int = _bones[LEGS[i][1]]
	var paw: int = _bones[LEGS[i][2]]
	var stance := lerpf(.62, .31, run)
	var swing := clampf((phase - stance) / (1 - stance), 0, 1)
	var lift := sin(PI * swing) * moving
	var reach := (.5 * stance - phase + smoothstep(0, 1, swing)) * period
	var yaw := reach * _turn
	var stride := Vector3.BACK.rotated(Vector3.UP, yaw * .5) * (reach * _speed)
	var rest := _rig.get_bone_global_rest(paw).origin
	rest.x = lerpf(rest.x, signf(rest.x) * .345, pivot)
	var goal := rest.rotated(Vector3.UP, yaw) + stride
	if height_query.is_valid():
		var sample := to_global(Vector3(goal.x, 0, goal.z))
		var ground: float = height_query.call(sample.x, sample.z)
		goal.y += clampf((ground - sample.y) * global_basis.y.y, -.13, .13)
	goal.y += (.128 + .091 * run) * lift
	var curl := lift * (.42 - .67 * smoothstep(.28, .85, swing))
	if i % 2:
		# The long front claws trail under the wrist before the pad rolls flat.
		goal.y += .056 * lift
		curl = lift * (.82 - 1.04 * smoothstep(.35, .9, swing))
	var anchor := _rig.get_bone_rest(upper).origin
	anchor.z += .28 * (goal.z - rest.z)
	_solve(upper, joint, paw, body, anchor, goal, Basis.from_euler(Vector3(curl, yaw, 0)))


## Keep the two bones at their bind lengths. The shoulder blade glides down
## when reaching off a shelf. Elbows fold back and stifles fold forward.
func _solve(upper: int, joint: int, paw: int, body: Transform3D, anchor: Vector3, goal: Vector3, pad: Basis) -> void:
	var a := _rig.get_bone_rest(joint).origin
	var b := _rig.get_bone_rest(paw).origin
	var start := body * anchor
	var axis := goal - start
	var length := a.length() + b.length() - .003
	if axis.length() > length:
		axis = axis.limit_length(length)
		start = goal - axis
	_rig.set_bone_pose_position(upper, body.affine_inverse() * start)
	var forward := axis.normalized()
	var bend := Vector3.FORWARD if anchor.z > 0 else Vector3.BACK
	var along := (a.length_squared() - b.length_squared() + axis.length_squared()) / (2 * axis.length())
	var height := sqrt(maxf(0, a.length_squared() - along * along))
	var elbow := forward * along + bend.slide(forward).normalized() * height
	var thigh := Quaternion(a.normalized(), elbow.normalized())
	var shin := Quaternion(b.normalized(), (axis - elbow).normalized())
	_rig.set_bone_pose_rotation(upper, body.basis.get_rotation_quaternion().inverse() * thigh)
	_rig.set_bone_pose_rotation(joint, thigh.inverse() * shin)
	_rig.set_bone_pose_rotation(paw, shin.inverse() * pad.get_rotation_quaternion())
