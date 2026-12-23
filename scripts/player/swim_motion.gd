class_name SwimMotion
extends RefCounted
## Still-water buoyancy. Waves are visual only. Use immersion measured from
## the feet, so crossing a lake from a bridge or a jump never teleports us.

const WATERLINE := 1.24
const SPEED := 2.3
const FAST_SPEED := 3.45
const ACCELERATION := 6.0
const DRAG := 4.4

## Standalone maps can supply a local water surface in world coordinates.
var water_query: Callable = WorldGen.get_water_level
var level := -INF
var immersion := 0.0
var swimming := false
var wade_speed := 1.0

var _phase := 0.0
var _splash_delay := 0.0


func sample(body: CharacterBody3D, delta: float) -> void:
	var feet := body.global_position
	level = water_query.call(feet.x, feet.z)
	var previous := immersion
	immersion = maxf(0.0, level - feet.y)
	wade_speed = 1.0 - 0.45 * smoothstep(0.05, WATERLINE, immersion)
	# Separate the thresholds so small vertical strokes near a sloping bank
	# cannot alternate between swimming and walking on successive frames.
	swimming = immersion >= (1.09 if swimming else 1.22)
	_splash_delay = maxf(_splash_delay - delta, 0.0)
	if previous < 0.07 and immersion >= 0.07 and _splash_delay == 0.0:
		_splash_delay = 0.45
		_splash(body, Vector3(feet.x, level, feet.z))


func swim_velocity(delta: float, velocity: Vector3, direction: Vector3, speed: float) -> Vector3:
	var horizontal := Vector3(velocity.x, 0, velocity.z)
	var rate := DRAG if direction.is_zero_approx() else ACCELERATION
	horizontal = horizontal.move_toward(direction * speed, rate * delta)
	_phase = fmod(_phase + delta * (2.3 + horizontal.length() * 0.8), TAU)
	# Damped spring around a small breathing heave. Limit the initial dive
	# from a jump without snapping back to the surface in a single frame.
	var displacement := immersion - WATERLINE + 0.032 * sin(_phase)
	var vertical := maxf(-0.8, velocity.y)
	vertical += (56.0 * displacement - 14.0 * vertical) * delta
	horizontal.y = clampf(vertical, -0.8, 4.0)
	return horizontal


## Drag slows a descent before the feet reach swimming depth, including
## after jumping from a ledge. Positive velocity still lets us climb out.
func limit_descent(vertical: float, delta: float) -> float:
	if immersion <= 0.0 or vertical >= 0.0:
		return vertical
	return maxf(vertical, -maxf(0.8, (WATERLINE - immersion) * minf(7.0, 1.0 / delta)))


## A short world-space spray. Keep the droplets ballistic and omit shadows.
## A gentle step through the shallows lifts less water than a running jump.
func _splash(body: CharacterBody3D, point: Vector3) -> void:
	var energy := clampf((body.velocity.length() - 0.5) / 7.0, 0.0, 1.0)
	var spray := CPUParticles3D.new()
	spray.name = "EntrySplash"
	spray.top_level = true
	spray.position = point
	spray.emitting = false
	spray.one_shot = true
	spray.explosiveness = 0.92
	spray.lifetime = 0.5 + 0.36 * energy
	spray.local_coords = false
	spray.amount = 18 + roundi(energy * 46)
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	spray.emission_sphere_radius = 0.22
	spray.direction = Vector3.UP
	spray.spread = 52.0
	spray.gravity = Vector3.DOWN * 9.8
	spray.initial_velocity_min = 1.0 + 0.7 * energy
	spray.initial_velocity_max = 1.85 + 2.1 * energy
	spray.scale_amount_min = 0.28
	spray.scale_amount_max = 1.0
	spray.particle_flag_align_y = true
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var drop := SphereMesh.new()
	drop.radius = 0.018
	drop.height = 0.074
	drop.radial_segments = 5
	drop.rings = 2
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.74, 0.94, 1.0, 0.70)
	material.roughness = 0.12
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.material = material
	spray.mesh = drop
	body.add_child(spray)
	spray.emitting = true
	spray.create_tween().tween_callback(spray.queue_free).set_delay(spray.lifetime + 0.1)
