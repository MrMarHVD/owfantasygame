class_name DragonMotion
extends RefCounted
## Root motion for the +Z facing red dragon. The clips animate the skeleton in
## place. World travel, flight banking and fitting the feet to slopes live here.

# Durations in seconds matched to the push and first footfall of the clips.
const LIFT := 0.95
const TOUCH := 1.95
const CRUISE := 14.0
const RADIUS := 30.0
const ALTITUDE := 24.0
const PASS_HEIGHT := 9.5
const FRONT := 0.70
const REAR := -5.77
const PAW := 1.98
const HEEL := 1.69
const SIDES := [-1.0, 1.0]

var walk_speed := 2.79
var pitch := 0.0
var bank := 0.0
var blocked := false
var pass_target := Vector3.INF

var _body: CharacterBody3D
var _home: Vector3
var _state: StringName
var _phase := 0.0
var _start: Vector3
var _forward: Vector3
var _slope := Vector3.ZERO
var _site := Vector3.INF
var _route := Curve3D.new()
var _turn := 1.0
var _mid_offset := 0.0
var _high := 0.0
var _low := 0.0
var _end_height := 0.0
var _start_pitch := 0.0


func setup(body: CharacterBody3D, airborne: bool) -> void:
	_body = body
	_home = body.global_position
	if airborne:
		_home.y = WorldGen.get_height(_home.x, _home.z)
	_forward = _body.global_basis.z.normalized()


## Only physical ground is landable. In particular, absence of collision
## in streamed-out terrain is not a licence to drop to a procedural height.
static func ground_site(space: PhysicsDirectSpaceState3D, point: Vector3, forward: Vector3) -> Vector3:
	var pose := _footing(space, point, forward)
	return Vector3(point.x, pose.x, point.z) if pose.is_finite() else Vector3.INF


static func _floor_y(space: PhysicsDirectSpaceState3D, p: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 6.0, p - Vector3.UP * 10.0, 1)
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < 0.90 or WorldGen.get_water_depth(p.x, p.z) > 0:
		return INF
	return hit.position.y


static func _obstacle(space: PhysicsDirectSpaceState3D, point: Vector3, forward: Vector3,
		size: Vector3, mask := 2, exclude := RID()) -> bool:
	var box := BoxShape3D.new()
	box.size = size
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = mask
	query.shape = box
	if exclude.is_valid():
		query.exclude = [exclude]
	query.transform = Transform3D(Basis(Vector3.UP, atan2(forward.x, forward.z)), point)
	return not space.intersect_shape(query, 1).is_empty()


## Fit a plane to all four feet. Vector3 stores floor height at the root,
## pitch and roll. Refuse a cliff, a twisted footprint or a submerged foot.
static func _footing(space: PhysicsDirectSpaceState3D, p: Vector3, forward: Vector3) -> Vector3:
	var center := _floor_y(space, p)
	if not is_finite(center):
		return Vector3.INF
	p.y = center
	if _obstacle(space, p + Vector3.UP * 4.0, forward, Vector3(7, 8, 18)):
		return Vector3.INF
	var lateral := Vector3.UP.cross(forward)
	var twist := 0.0
	var fore := 0.0
	var rear := 0.0
	var roll := 0.0
	for side: float in SIDES:
		var a := _floor_y(space, p + lateral * PAW * side + forward * FRONT)
		var b := _floor_y(space, p + lateral * HEEL * side + forward * REAR)
		if maxf(absf(a - center), absf(b - center)) > 0.7:
			return Vector3.INF
		fore += a * 0.5
		rear += b * 0.5
		roll += (a + b) * 0.5 * side
		twist += (a - b) * side
	var slope := (rear - fore) / (FRONT - REAR)
	var tilt := roll / (PAW + HEEL)
	if absf(twist) > 0.69 or absf(tilt) > 0.15 or absf(fore + slope * FRONT - center) > 0.32:
		return Vector3.INF
	return Vector3(fore + slope * FRONT, atan(slope), atan(tilt))


func can_land() -> bool:
	return _site.is_finite()


func advance(delta: float, state: StringName, phase: float, duration: float) -> void:
	if _state != state or phase < _phase:
		_state = state
		_start = _body.global_position
		_forward = _body.global_basis.z.normalized()
		blocked = false
		if state == &"flight":
			_start_pitch = pitch
			_plan_flight()
	elif state == &"flight" and can_land() and phase >= 1.0:
		# The player may have moved, or the floor may have streamed out,
		# since the route was planned. Go around if the threshold is blocked.
		if not _landing_clear(_body.get_world_3d().direct_space_state, _site):
			_site = Vector3.INF
	_phase = phase
	var seconds := phase * duration
	match state:
		&"takeoff": _launch(seconds, duration)
		&"flight": _fly(delta, phase, duration)
		&"landing": _land(seconds)
		_: _ground(delta, state == &"walk")


func _ground(delta: float, walking: bool) -> void:
	var point := _body.global_position
	var f := _body.global_basis.z.normalized()
	if walking:
		point += f * walk_speed * delta
	var pose := _footing(_body.get_world_3d().direct_space_state, point, f)
	if not pose.is_finite():
		blocked = true
		return
	_slope = pose
	point.y = pose.x
	_body.global_position = point
	pitch = pose.y
	bank = pose.z


func _launch(seconds: float, duration: float) -> void:
	var time := maxf(0.0, seconds - LIFT)
	var fraction := time / (duration - LIFT)
	var run := 0.5 * CRUISE * time * fraction
	var point := _start + _forward * run
	# The initial impulse lifts the tucked rear claws clear of the ground.
	point.y += 12.0 * fraction * (0.80 + 0.40 * fraction - 0.20 * fraction * fraction)
	_body.global_position = point
	pitch = lerpf(_slope.y, -0.30, smoothstep(0.0, 0.75, fraction))
	bank = _slope.z * (1.0 - fraction)


func _land(seconds: float) -> void:
	var t := minf(1.0, seconds / TOUCH)
	var remaining := 1.0 - t
	var point := _site - _forward * (0.5 * CRUISE * TOUCH * remaining * remaining)
	point.y = lerpf(_site.y, _start.y, remaining * (0.5 + remaining - 0.5 * remaining * remaining))
	_body.global_position = point
	pitch = lerpf(0.19, _slope.y, smoothstep(0.15, 1.0, t)) - 0.19 * sin(PI * t)
	bank = _slope.z * smoothstep(0.0, 1.0, t)


func _landing_clear(space: PhysicsDirectSpaceState3D, candidate: Vector3) -> bool:
	var pose := _footing(space, candidate, _forward)
	if not pose.is_finite():
		return false
	candidate.y = pose.x
	if _obstacle(space, candidate + Vector3.UP * 4.0, _forward, Vector3(6, 8, 14),
			4 | 8 | 16, _body.get_rid()):
		return false
	# Reserve clearance for folded shoulders, tail and final wing flare.
	var approach := candidate - _forward * 8.0
	if _obstacle(space, approach + Vector3.UP * 7.5, _forward, Vector3(16, 14, 32)):
		return false
	_slope = pose
	return true


func _plan_flight() -> void:
	var space := _body.get_world_3d().direct_space_state
	var side := Vector3.UP.cross(_forward)
	_site = Vector3.INF
	for offset: Vector2 in [Vector2.ZERO, Vector2(8, 0), Vector2(-8, 0), Vector2(0, -10),
			Vector2(0, 10), Vector2(16, -8), Vector2(-16, -8), Vector2(0, -22)]:
		var candidate := _home + side * offset.x + _forward * offset.y
		if _landing_clear(space, candidate):
			_site = candidate
			_site.y = _slope.x
			break
	var approach := _site - _forward * (0.5 * CRUISE * TOUCH) if can_land() else _start
	_end_height = _site.y + 12.0 if can_land() else _start.y
	approach.y = _start.y
	_mid_offset = 0.0
	if pass_target.is_finite():
		_attack_run(approach)
		_sample_altitudes(space)
		return
	_turn = -_turn
	# Two rounded returns joined by a straight run across the far side.
	var middle := (_start + approach) * 0.5 + side * (2.0 * RADIUS * _turn)
	var leg := maxf(0.0, (_start - approach).dot(_forward))
	var arm := _forward * RADIUS * (4.0 / 3.0)
	_route.clear_points()
	_route.add_point(_start, Vector3.ZERO, arm)
	_route.add_point(middle + _forward * leg * 0.5, arm, -_forward * leg / 3.0)
	if leg > 0.1:
		_route.add_point(middle - _forward * leg * 0.5, _forward * leg / 3.0, -arm)
	else:
		_route.set_point_out(1, -arm)
	_route.add_point(approach, -arm)
	_sample_altitudes(space)


## Each half of a strike has eight seconds of flight. Connect two headings
## with circular turns and a common tangent, choosing the turn directions
## that keep the speed close to cruise. This avoids reversing at the prey.
class Leg:
	const BEND := 16.0
	var first := 0.0
	var straight := 0.0
	var last := 0.0
	var length := INF

	func _init(a: Vector3, heading: Vector3, b: Vector3, finish: Vector3) -> void:
		for u: float in SIDES:
			for v: float in SIDES:
				var start := a + Vector3.UP.cross(heading) * BEND * u
				var end := b + Vector3.UP.cross(finish) * BEND * v
				var gap := (v - u) * BEND
				var chord := start.distance_to(end)
				if chord <= absf(gap) + 0.01:
					continue
				var line := start.direction_to(end).rotated(Vector3.UP, -asin(gap / chord))
				var turn_in := fposmod(heading.signed_angle_to(line, Vector3.UP) * u, TAU)
				var turn_out := fposmod(line.signed_angle_to(finish, Vector3.UP) * v, TAU)
				var span := sqrt(chord * chord - gap * gap)
				var travel := span + BEND * (turn_in + turn_out)
				if absf(travel - 8 * CRUISE) < absf(length - 8 * CRUISE):
					first = turn_in * u
					straight = span
					last = turn_out * v
					length = travel

	func add_to(path: Curve3D, heading: Vector3) -> void:
		_arc(path, heading, first)
		var line := heading.rotated(Vector3.UP, first)
		path.add_point(path.get_point_position(path.point_count - 1) + line * straight)
		_arc(path, line, last)

	func _arc(path: Curve3D, heading: Vector3, angle: float) -> void:
		var count := ceili(absf(angle) / (PI / 2.0))
		if not count:
			return
		var step := angle / count
		var handle := BEND * (4.0 / 3.0) * tan(absf(step) / 4.0)
		for i in count:
			var index := path.point_count - 1
			var radial := Vector3.UP.cross(heading) * BEND * signf(angle)
			var center := path.get_point_position(index) + radial
			path.set_point_out(index, heading * handle)
			heading = heading.rotated(Vector3.UP, step)
			path.add_point(center - radial.rotated(Vector3.UP, step), -heading * handle)


func _attack_run(approach: Vector3) -> void:
	var cost := INF
	var inbound: Leg
	var outbound: Leg
	var axis: Vector3
	for i in 24:
		var heading := _forward.rotated(Vector3.UP, TAU * i / 24.0)
		# At mid-beat the muzzle is eleven metres ahead and directs fire
		# down at 45 degrees from twelve metres above the victim's chest.
		var strike := pass_target - heading * 23.0
		strike.y = _start.y
		var entry := Leg.new(_start, _forward, strike, heading)
		var exit := Leg.new(strike, heading, approach, _forward)
		var error := absf(entry.length - exit.length) + absf(entry.length - 8 * CRUISE) + absf(exit.length - 8 * CRUISE)
		if error < cost:
			cost = error
			inbound = entry
			outbound = exit
			axis = heading
	_route.clear_points()
	_route.add_point(_start)
	inbound.add_to(_route, _forward)
	outbound.add_to(_route, axis)
	_mid_offset = (inbound.length - outbound.length) * 0.5


## Sample the corridor once per circuit. Only lower into a fire pass if
## the wing path clears surrounding crowns and the surface underneath.
func _sample_altitudes(space: PhysicsDirectSpaceState3D) -> void:
	_high = maxf(_start.y, _end_height)
	_low = -INF
	for i in 33:
		var t := i / 32.0
		var point := _route.sample_baked(_route.get_baked_length() * t + _mid_offset * sin(PI * t))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				point + Vector3.UP * 50, point - Vector3.UP * 110, 1))
		var height: float = hit.position.y if hit else WorldGen.get_height(point.x, point.z)
		var surface := maxf(height, WorldGen.get_water_level_at_height(point.x, point.z, height))
		point.y = surface + 10.0
		var trees := _obstacle(space, point, _forward, Vector3(26, 16, 26))
		if not hit and WorldGen.get_biome(point.x, point.z) == WorldGen.Biome.FOREST:
			trees = true
		_high = maxf(_high, surface + (32.0 if trees else ALTITUDE))
		if t >= 0.25 and t <= 0.75:
			_low = maxf(_low, surface + (32.0 if trees else PASS_HEIGHT))
	_high = maxf(_high, _low)


func _fly(delta: float, phase: float, duration: float) -> void:
	var length := _route.get_baked_length()
	var distance := length * phase + _mid_offset * sin(PI * phase)
	var point := _route.sample_baked(distance, true)
	var back := _route.sample_baked(maxf(0.0, distance - 1.4), true)
	var next := _route.sample_baked(minf(length, distance + 1.4), true)
	var direction := (next - back).normalized()
	# The chord becomes one-sided at either end. Ease it into the exact
	# launch and landing heading to avoid a small yaw jump on tight turns.
	var edge := minf(distance, length - distance)
	if edge < 1.4:
		direction = _forward.slerp(direction, clampf(edge / 1.4, 0.0, 1.0))
	var climb := smoothstep(0.0, 0.25, phase)
	var descent := smoothstep(0.75, 1.0, phase)
	var dive := smoothstep(0.25, 0.375, phase) * (1.0 - smoothstep(0.625, 0.75, phase))
	point.y = lerpf(lerpf(_start.y, _high, climb), _end_height, descent)
	point.y = lerpf(point.y, _low, dive)
	var tilt := atan2(_body.global_position.y - point.y, maxf(0.01, length * delta / duration))
	var turn_rate := direction.signed_angle_to(_body.global_basis.z, Vector3.UP) / delta
	var lean := atan(turn_rate * length / duration / 9.81)
	var ease := smoothstep(0.0, 0.15, phase) * (1.0 - smoothstep(0.85, 1.0, phase))
	bank = lerpf(bank, clampf(lean, -0.54, 0.54) * ease * (1.0 - dive), 1.0 - exp(-4.5 * delta))
	var pitch_bias := lerpf(_start_pitch * (1.0 - climb), 0.19, descent)
	pitch = pitch_bias + clampf(tilt, -0.22, 0.22) * (1.0 - dive) * ease
	_body.global_position = point
	_body.global_rotation.y = atan2(direction.x, direction.z)
