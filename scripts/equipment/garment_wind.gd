class_name GarmentWind
extends RefCounted
## World wind as seen by garment physics. Mirrors the defaults and gust wave of
## assets/shaders/foliage_wind.gdshaderinc (direction, strength, speed and the slow
## travelling gust), so capes lean and gust with the trees and grass around them.
## Systems that change the world's wind should call set_wind() as well.

## Horizontal wind direction (x, z) and strength, same units as the foliage shader.
static var direction := Vector2(1.0, 0.35)
static var strength := 0.6
static var speed := 1.0
## Wind speed in m/s that corresponds to strength 1.0 (a fresh breeze).
const METRES_PER_SECOND_AT_FULL_STRENGTH := 7.0


static func set_wind(new_direction: Vector2, new_strength: float, new_speed: float = 1.0) -> void:
	direction = new_direction
	strength = new_strength
	speed = new_speed


## Wind velocity (m/s, world space) at a world position and time, including the
## foliage shader's slow travelling gust and faster turbulence.
static func velocity_at(world_position: Vector3, time: float) -> Vector3:
	var flat := direction.normalized()
	var world_wind := Vector3(flat.x, 0.0, flat.y)
	var t := time * speed
	var gust := 0.65 + 0.35 * sin(Vector2(world_position.x, world_position.z).dot(flat) * 0.05 - t * 0.9)
	var turbulence := 0.18 * sin(t * 1.7 + 1.3) + 0.12 * sin(t * 3.1 + 0.4) + 0.07 * sin(t * 5.3 + 2.1)
	var base := strength * METRES_PER_SECOND_AT_FULL_STRENGTH
	return world_wind * base * maxf(gust + turbulence, 0.05)
